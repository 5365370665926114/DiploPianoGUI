/**
 * Integration tests: real PostgreSQL, mocked Roblox HTTP (injected fetch).
 * Run: npx tsx --test tests/*.test.ts
 * Test data uses Roblox user ids >= 8e12 and song ids prefixed "zztest-"; both are purged.
 * Mock data exists ONLY here; production code never fabricates Roblox responses.
 */
import "dotenv/config";
import assert from "node:assert/strict";
import { after, before, beforeEach, describe, it } from "node:test";
import { and, eq, gte, like, sql } from "drizzle-orm";
import { db, pool } from "@/db";
import { dailyUsage, favorites, keyDeliveries, licenses, licenseSessions, playHistory, playTickets, robloxAccounts, songs } from "@/db/schema";
import { adminLogin, requireAdmin } from "@/server/admin";
import { createAdmin } from "@/server/admin";
import { ApiError } from "@/server/http";
import { createChallenge, verifyChallenge } from "@/server/identity";
import { authenticateToken, issueFree, issuePremium, revokeLicense, validateLicense, acknowledgeKey, type AuthContext } from "@/server/licenses";
import { authorizePlay, addFavorite, catalogQuerySchema, clearHistory, confirmStart, listCatalog, listFavorites, listHistory, removeFavorite } from "@/server/music";
import { usageDate } from "@/server/plans";
import { rateLimit } from "@/server/ratelimit";
import { checkGamePass, lookupUsername, resetGamePassBreaker, setRobloxFetch, setRobloxTuning } from "@/server/roblox";
import { decryptSecret, encryptSecret, generateTotpSecret, hashLicenseKey, LICENSE_KEY_REGEX, signPayload, totpCode, verifyPayload, verifyTotp } from "@/server/crypto";

const MIN_TEST_UID = 8_000_000_000_000;
let uidCounter = MIN_TEST_UID + Math.floor(Math.random() * 500_000_000);
const uid = () => ++uidCounter;
const idem = () => `idem_${Math.random().toString(36).slice(2)}${Date.now().toString(36)}_xxxxxxxx`.slice(0, 40);
const GP = "1234567";

/* ---------------- mock Roblox ---------------- */
interface MockState {
  users: Map<string, { id: number; name: string; displayName: string }>;
  descriptions: Map<number, string | null>;
  avatar: "ok" | "fail";
  usernamesStatus: number;
  usernamesBody: unknown;
  gamepass: (userId: number, url: URL, headers: Record<string, string>) => Response;
}
const js = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });
let mock: MockState;
let lastGpRequest: { url: string; key: string | undefined } | null = null;

function installMock() {
  mock = {
    users: new Map(),
    descriptions: new Map(),
    avatar: "ok",
    usernamesStatus: 200,
    usernamesBody: null,
    gamepass: () => js({ inventoryItems: [], nextPageToken: "" }),
  };
  setRobloxFetch(async (rawUrl, init) => {
    const url = new URL(rawUrl);
    if (url.hostname === "users.roblox.com" && url.pathname === "/v1/usernames/users") {
      if (mock.usernamesStatus !== 200) return js({}, mock.usernamesStatus);
      if (mock.usernamesBody !== null) return js(mock.usernamesBody);
      const body = JSON.parse(String(init?.body));
      const u = mock.users.get(String(body.usernames[0]).toLowerCase());
      return js({ data: u ? [u] : [] });
    }
    const m = /^\/v1\/users\/(\d+)$/.exec(url.pathname);
    if (url.hostname === "users.roblox.com" && m) {
      const id = Number(m[1]);
      const d = mock.descriptions.get(id);
      const u = [...mock.users.values()].find((x) => x.id === id);
      if (d === undefined && !u) return js({}, 404);
      return js({ id, name: u?.name ?? "x", displayName: u?.displayName ?? "x", ...(d === null ? {} : { description: d ?? "" }) });
    }
    if (url.hostname === "thumbnails.roblox.com") {
      const id = Number(url.searchParams.get("userIds"));
      return mock.avatar === "ok"
        ? js({ data: [{ targetId: id, state: "Completed", imageUrl: "https://tr.rbxcdn.com/abc/150/150/AvatarHeadshot/Png" }] })
        : js({ data: [{ targetId: id, state: "Blocked", imageUrl: null }] });
    }
    if (url.hostname === "apis.roblox.com") {
      const id = Number(/users\/(\d+)\//.exec(url.pathname)?.[1]);
      const headers = (init?.headers ?? {}) as Record<string, string>;
      lastGpRequest = { url: rawUrl, key: headers["x-api-key"] };
      return mock.gamepass(id, url, headers);
    }
    return js({}, 404);
  });
}

async function expectApi(p: Promise<unknown>, code: string) {
  await assert.rejects(p, (e: unknown) => e instanceof ApiError && e.code === code, `expected ApiError ${code}`);
}

async function addAccount(userId: number, proven = true) {
  await db
    .insert(robloxAccounts)
    .values({ robloxUserId: userId, username: `tester${userId}`, displayName: "Tester", identityVerifiedAt: proven ? new Date() : null, identityProofMethod: proven ? "profile_challenge" : null })
    .onConflictDoUpdate({ target: robloxAccounts.robloxUserId, set: { identityVerifiedAt: proven ? new Date() : null } });
}

async function newSession(plan: "free" | "premium" = "free", opts: { userId?: number } = {}) {
  const userId = opts.userId ?? uid();
  await addAccount(userId);
  let key: string;
  if (plan === "free") key = (await issueFree({ userId, idempotencyKey: idem() })).key;
  else {
    mock.gamepass = () => js({ inventoryItems: [{ path: "x", gamePassDetails: { gamePassId: GP } }] });
    const out = await issuePremium({ userId, idempotencyKey: idem() });
    assert.equal(out.kind, "issued");
    key = (out as { license: { key: string } }).license.key;
  }
  const s = await validateLicense({ key, declaredUserId: userId });
  const ctx = await authenticateToken(s.token);
  return { userId, key, session: s, ctx };
}

async function purge() {
  await db.delete(playTickets).where(gte(playTickets.robloxUserId, MIN_TEST_UID));
  await db.delete(playHistory).where(gte(playHistory.robloxUserId, MIN_TEST_UID));
  await db.delete(favorites).where(gte(favorites.robloxUserId, MIN_TEST_UID));
  await db.delete(dailyUsage).where(gte(dailyUsage.robloxUserId, MIN_TEST_UID));
  await db.execute(sql`DELETE FROM diplo_license_sessions WHERE license_id IN (SELECT id FROM diplo_licenses WHERE roblox_user_id >= ${MIN_TEST_UID})`);
  await db.execute(sql`DELETE FROM diplo_key_delivery WHERE license_id IN (SELECT id FROM diplo_licenses WHERE roblox_user_id >= ${MIN_TEST_UID})`);
  await db.execute(sql`DELETE FROM diplo_key_generation WHERE roblox_user_id >= ${MIN_TEST_UID}`);
  await db.delete(licenses).where(gte(licenses.robloxUserId, MIN_TEST_UID));
  await db.execute(sql`DELETE FROM roblox_identity_challenges WHERE roblox_user_id >= ${MIN_TEST_UID}`);
  await db.execute(sql`DELETE FROM diplo_gamepass_verifications WHERE roblox_user_id >= ${MIN_TEST_UID}`);
  await db.execute(sql`DELETE FROM diplo_security_events WHERE roblox_user_id >= ${MIN_TEST_UID}`);
  await db.delete(robloxAccounts).where(gte(robloxAccounts.robloxUserId, MIN_TEST_UID));
  await db.delete(songs).where(like(songs.id, "zztest-%"));
  await db.execute(sql`DELETE FROM diplo_admins WHERE username LIKE 'zztest-%'`);
  await db.execute(sql`DELETE FROM diplo_rate_limits WHERE bucket LIKE 'zztest%'`);
}

before(async () => {
  process.env.ROBLOX_OPEN_CLOUD_API_KEY = "test-only-key-not-a-real-credential";
  process.env.ROBLOX_PREMIUM_GAMEPASS_ID = GP;
  process.env.ROBLOX_GAMEPASS_URL = `https://www.roblox.com/game-pass/${GP}/DiploPiano`;
  process.env.ROBLOX_IDENTITY_PROOF_MODE = "required";
  process.env.FREE_DAILY_PLAY_LIMIT = "100";
  process.env.FREE_HISTORY_LIMIT = "10";
  setRobloxTuning({ backoffMs: 0, retries: 1, timeoutMs: 2000 });
  await purge();
  await db.insert(songs).values([
    { id: "zztest-off-1", title: "ZZTEST Official One", artist: "A", category: "classic", catalogType: "official", songPayload: "TEST-PAYLOAD-1" },
    { id: "zztest-off-2", title: "ZZTEST Official Two", artist: "B", category: "pop", catalogType: "official", songPayload: "TEST-PAYLOAD-2" },
    { id: "zztest-com-1", title: "ZZTEST Community One", artist: "C", category: "pop", catalogType: "community", songPayload: "TEST-PAYLOAD-3" },
  ]);
});
beforeEach(() => {
  installMock();
  resetGamePassBreaker();
});
after(async () => {
  await purge();
  setRobloxFetch(null);
  await pool.end();
});

/* ================= Roblox account ================= */
describe("Roblox account lookup & ownership challenge", () => {
  it("1 resolves a valid username (profile + persisted)", async () => {
    const id = uid();
    mock.users.set("zztest_user", { id, name: "ZZTest_User", displayName: "ZZ" });
    const p = await lookupUsername("ZZTest_User");
    assert.equal(p.userId, id);
    assert.equal(p.displayName, "ZZ");
    assert.ok(p.avatarUrl?.includes("rbxcdn.com"));
  });
  it("2 unknown username -> USER_NOT_FOUND", async () => {
    await expectApi(lookupUsername("nobody_here"), "USER_NOT_FOUND");
  });
  it("3 renamed user: same UserId, row refreshed", async () => {
    const id = uid();
    await addAccount(id);
    mock.users.set("zz_newname", { id, name: "ZZ_NewName", displayName: "Renamed" });
    await lookupUsername("ZZ_NewName");
    const [row] = await db.select().from(robloxAccounts).where(eq(robloxAccounts.robloxUserId, id));
    assert.equal(row.username, "ZZ_NewName");
    assert.equal(row.displayName, "Renamed");
  });
  it("4 unavailable avatar does not block the flow", async () => {
    mock.avatar = "fail";
    mock.users.set("zz_noavatar", { id: uid(), name: "ZZ_NoAvatar", displayName: "N" });
    const p = await lookupUsername("ZZ_NoAvatar");
    assert.equal(p.avatarUrl, null);
  });
  it("5 invalid / failing API responses are rejected", async () => {
    mock.usernamesBody = { unexpected: true };
    await expectApi(lookupUsername("zz_badshape"), "ROBLOX_BAD_RESPONSE");
    mock.usernamesBody = null;
    mock.usernamesStatus = 500;
    await expectApi(lookupUsername("zz_down"), "ROBLOX_UNAVAILABLE");
    mock.usernamesStatus = 429;
    await expectApi(lookupUsername("zz_limited"), "ROBLOX_RATE_LIMITED");
    await assert.rejects(lookupUsername("bad name!"));
  });
  it("6 valid profile challenge verifies and records proof", async () => {
    const id = uid();
    await addAccount(id, false);
    const ch = await createChallenge(id);
    mock.descriptions.set(id, `hello ${ch.nonce} bye`);
    const r = await verifyChallenge(id, ch.nonce);
    assert.ok(r.verifiedAt);
    const [row] = await db.select().from(robloxAccounts).where(eq(robloxAccounts.robloxUserId, id));
    assert.equal(row.identityProofMethod, "profile_challenge");
  });
  it("7 wrong code in profile is rejected", async () => {
    const id = uid();
    await addAccount(id, false);
    const ch = await createChallenge(id);
    mock.descriptions.set(id, "DIPLO-AAAA-AAAA-AAAA-AAAA");
    await expectApi(verifyChallenge(id, ch.nonce), "CHALLENGE_NOT_IN_PROFILE");
    const [row] = await db.select().from(robloxAccounts).where(eq(robloxAccounts.robloxUserId, id));
    assert.equal(row.identityVerifiedAt, null);
  });
  it("8 expired challenge is rejected", async () => {
    const id = uid();
    await addAccount(id, false);
    const ch = await createChallenge(id, new Date(Date.now() - 3600_000));
    mock.descriptions.set(id, ch.nonce);
    await expectApi(verifyChallenge(id, ch.nonce), "CHALLENGE_EXPIRED");
  });
  it("9 a nonce cannot be reused; older challenges are invalidated", async () => {
    const id = uid();
    await addAccount(id, false);
    const first = await createChallenge(id);
    const second = await createChallenge(id);
    mock.descriptions.set(id, `${first.nonce} ${second.nonce}`);
    await expectApi(verifyChallenge(id, first.nonce), "CHALLENGE_EXPIRED"); // superseded
    await verifyChallenge(id, second.nonce);
    await expectApi(verifyChallenge(id, second.nonce), "CHALLENGE_ALREADY_USED");
  });
  it("10 private / unavailable description never verifies", async () => {
    const id = uid();
    await addAccount(id, false);
    const ch = await createChallenge(id);
    mock.descriptions.set(id, null);
    await expectApi(verifyChallenge(id, ch.nonce), "PROFILE_DESCRIPTION_UNAVAILABLE");
  });
  it("a challenge of one user cannot be verified for another", async () => {
    const a = uid();
    const b = uid();
    await addAccount(a, false);
    await addAccount(b, false);
    const ch = await createChallenge(a);
    mock.descriptions.set(b, ch.nonce);
    await expectApi(verifyChallenge(b, ch.nonce), "CHALLENGE_NOT_FOUND");
  });
});

/* ================= Licenses ================= */
describe("Licenses", () => {
  it("11 FREE issuance: format, only HMAC stored, ciphertext not plaintext", async () => {
    const userId = uid();
    await addAccount(userId);
    const lic = await issueFree({ userId, idempotencyKey: idem() });
    assert.match(lic.key, LICENSE_KEY_REGEX);
    assert.ok(lic.key.startsWith("DPL-FREE-"));
    assert.ok(!lic.key.includes(String(userId)));
    const [row] = await db.select().from(licenses).where(eq(licenses.id, lic.licenseId));
    assert.equal(row.keyHash, hashLicenseKey(lic.key));
    assert.notEqual(row.keyHash, lic.key);
    const dump = JSON.stringify(row);
    assert.ok(!dump.includes(lic.key));
    const [d] = await db.select().from(keyDeliveries).where(eq(keyDeliveries.licenseId, lic.licenseId));
    assert.ok(d.encryptedKey && !d.encryptedKey.includes(lic.key));
  });
  it("identity proof is enforced in required mode", async () => {
    const userId = uid();
    await addAccount(userId, false);
    await expectApi(issueFree({ userId, idempotencyKey: idem() }), "IDENTITY_PROOF_REQUIRED");
  });
  it("12 second issuance on the same day is refused", async () => {
    const userId = uid();
    await addAccount(userId);
    await issueFree({ userId, idempotencyKey: idem() });
    await expectApi(issueFree({ userId, idempotencyKey: idem() }), "ALREADY_ISSUED_TODAY");
  });
  it("13 concurrent issuance creates exactly one license", async () => {
    const userId = uid();
    await addAccount(userId);
    const results = await Promise.allSettled(Array.from({ length: 10 }, () => issueFree({ userId, idempotencyKey: idem() })));
    assert.equal(results.filter((r) => r.status === "fulfilled").length, 1);
    const rows = await db.select().from(licenses).where(eq(licenses.robloxUserId, userId));
    assert.equal(rows.length, 1);
  });
  it("14 idempotent retry returns the same key without a new license", async () => {
    const userId = uid();
    await addAccount(userId);
    const k = idem();
    const [a, b, c] = await Promise.all([issueFree({ userId, idempotencyKey: k }), issueFree({ userId, idempotencyKey: k }), issueFree({ userId, idempotencyKey: k })]);
    assert.equal(a.key, b.key);
    assert.equal(b.key, c.key);
    const rows = await db.select().from(licenses).where(eq(licenses.robloxUserId, userId));
    assert.equal(rows.length, 1);
  });
  it("15 invalid key", async () => {
    await expectApi(validateLicense({ key: "not-a-key-at-all-not-a-key", declaredUserId: 1 }), "INVALID_KEY");
    await expectApi(validateLicense({ key: "DPL-FREE-" + Array(13).fill("0000").join("-"), declaredUserId: 1 }), "INVALID_KEY");
  });
  it("16 revoked key", async () => {
    const { key, userId, ctx } = await newSession();
    await revokeLicense(ctx.licenseId, "test");
    await expectApi(validateLicense({ key, declaredUserId: userId }), "LICENSE_REVOKED");
  });
  it("17 expired key", async () => {
    const { key, userId, ctx } = await newSession();
    await db.update(licenses).set({ expiresAt: new Date(Date.now() - 1000) }).where(eq(licenses.id, ctx.licenseId));
    await expectApi(validateLicense({ key, declaredUserId: userId }), "LICENSE_EXPIRED");
  });
  it("18 key used with another declared UserId", async () => {
    const { key, userId } = await newSession();
    await expectApi(validateLicense({ key, declaredUserId: userId + 1 }), "USER_MISMATCH");
  });
  it("19 brute force is rate limited", async () => {
    for (let i = 0; i < 3; i++) await rateLimit("zztest-bf", "1.2.3.4", 3, 60);
    await expectApi(rateLimit("zztest-bf", "1.2.3.4", 3, 60), "RATE_LIMITED");
  });
  it("20 expired / tampered / foreign tokens are rejected", async () => {
    const { session } = await newSession();
    await expectApi(authenticateToken(session.token, new Date(Date.now() + 11 * 60_000)), "TOKEN_EXPIRED");
    const [v, body, sig] = session.token.split(".");
    const flipped = body.slice(0, 5) + (body[5] === "A" ? "B" : "A") + body.slice(6);
    await expectApi(authenticateToken(`${v}.${flipped}.${sig}`), "TOKEN_INVALID"); // payload tampered
    await expectApi(authenticateToken(`${v}.${body}.${sig.slice(0, -1)}`), "TOKEN_INVALID"); // signature truncated
    const alt = sig.slice(0, -1) + (sig.endsWith("A") ? "B" : "A");
    await expectApi(authenticateToken(`${v}.${body}.${alt}`), "TOKEN_INVALID"); // non-canonical/forged signature
    await expectApi(authenticateToken(null), "TOKEN_MISSING");
    const forged = signPayload("ADMIN_AUTH_SECRET", { sid: "x", lid: "y", plan: "premium", pv: 1, exp: Math.floor(Date.now() / 1000) + 600 });
    await expectApi(authenticateToken(forged), "TOKEN_INVALID");
  });
  it("21 revoked session is rejected", async () => {
    const { session, ctx } = await newSession();
    await db.update(licenseSessions).set({ revokedAt: new Date() }).where(eq(licenseSessions.id, ctx.sessionId));
    await expectApi(authenticateToken(session.token), "SESSION_REVOKED");
  });
  it("22 acknowledgement wipes the temporary ciphertext", async () => {
    const userId = uid();
    await addAccount(userId);
    const lic = await issueFree({ userId, idempotencyKey: idem() });
    assert.equal(await acknowledgeKey(lic.key), true);
    const [d] = await db.select().from(keyDeliveries).where(eq(keyDeliveries.licenseId, lic.licenseId));
    assert.equal(d.encryptedKey, null);
    assert.ok(d.acknowledgedAt);
  });
  it("plan comes from the server, never from the token claim", async () => {
    const { session } = await newSession("free");
    const p = verifyPayload<Record<string, unknown>>("LICENSE_TOKEN_SECRET", session.token)!;
    const forged = signPayload("LICENSE_TOKEN_SECRET", { ...p, plan: "premium" });
    const ctx = await authenticateToken(forged);
    assert.equal(ctx.plan, "free");
  });
  it("limits active sessions per license", async () => {
    const { key, userId, session } = await newSession();
    for (let i = 0; i < 3; i++) await validateLicense({ key, declaredUserId: userId });
    await expectApi(authenticateToken(session.token), "SESSION_REVOKED");
  });
  it("crypto helpers round-trip", () => {
    assert.equal(decryptSecret("key-delivery", encryptSecret("key-delivery", "hello")), "hello");
    assert.throws(() => decryptSecret("admin-totp", encryptSecret("key-delivery", "hello")));
  });
});

/* ================= Game Pass ================= */
describe("Game Pass verification", () => {
  const owned = () => js({ inventoryItems: [{ path: "p", gamePassDetails: { gamePassId: GP } }], nextPageToken: "" });
  it("23 owned (sends x-api-key + exact filter)", async () => {
    mock.gamepass = owned;
    const r = await checkGamePass(uid());
    assert.equal(r.status, "owned");
    assert.equal(lastGpRequest?.key, process.env.ROBLOX_OPEN_CLOUD_API_KEY);
    assert.ok(decodeURIComponent(lastGpRequest!.url).includes(`filter=gamePassIds=${GP}`));
  });
  it("24 not owned", async () => {
    assert.equal((await checkGamePass(uid())).status, "not_owned");
  });
  it("25 invalid user", async () => {
    mock.gamepass = () => js({}, 404);
    assert.equal((await checkGamePass(uid())).status, "invalid_user");
  });
  it("26 API unavailable (5xx and network error)", async () => {
    mock.gamepass = () => js({}, 503);
    assert.equal((await checkGamePass(uid())).status, "unavailable");
    mock.gamepass = () => {
      throw new Error("network");
    };
    assert.equal((await checkGamePass(uid())).status, "unavailable");
  });
  it("27 401/403 is misconfigured, never not_owned", async () => {
    mock.gamepass = () => js({}, 401);
    assert.equal((await checkGamePass(uid())).status, "misconfigured");
    mock.gamepass = () => js({}, 403);
    assert.equal((await checkGamePass(uid())).status, "misconfigured");
  });
  it("28 429 is rate_limited", async () => {
    mock.gamepass = () => js({}, 429);
    assert.equal((await checkGamePass(uid())).status, "rate_limited");
  });
  it("29 malformed responses are unavailable", async () => {
    mock.gamepass = () => new Response("<html>nope</html>", { status: 200 });
    assert.equal((await checkGamePass(uid())).status, "unavailable");
    mock.gamepass = () => js({ inventoryItems: [{ path: "p", somethingElse: 1 }] });
    assert.equal((await checkGamePass(uid())).status, "unavailable");
    mock.gamepass = () => js({ inventoryItems: "nope" });
    assert.equal((await checkGamePass(uid())).status, "unavailable");
  });
  it("30 divergent Game Pass id does not count", async () => {
    mock.gamepass = () => js({ inventoryItems: [{ path: "p", gamePassDetails: { gamePassId: "999" } }], nextPageToken: "" });
    assert.equal((await checkGamePass(uid())).status, "not_owned");
  });
  it("paginates until the pass is found", async () => {
    mock.gamepass = (_u, url) =>
      url.searchParams.get("pageToken")
        ? owned()
        : js({ inventoryItems: [{ path: "p", gamePassDetails: { gamePassId: "111" } }], nextPageToken: "next" });
    assert.equal((await checkGamePass(uid())).status, "owned");
  });
  it("31 only `owned` grants Premium; every other state grants nothing", async () => {
    const cases: [string, () => Response][] = [
      ["not_owned", () => js({ inventoryItems: [], nextPageToken: "" })],
      ["invalid_user", () => js({}, 404)],
      ["unavailable", () => js({}, 500)],
      ["misconfigured", () => js({}, 403)],
      ["rate_limited", () => js({}, 429)],
      ["unavailable", () => new Response("garbage", { status: 200 })],
    ];
    for (const [expected, fn] of cases) {
      resetGamePassBreaker();
      const userId = uid();
      await addAccount(userId);
      mock.gamepass = fn;
      const out = await issuePremium({ userId, idempotencyKey: idem() });
      assert.equal(out.kind, "denied");
      assert.equal((out as { status: string }).status, expected);
      const rows = await db.select().from(licenses).where(eq(licenses.robloxUserId, userId));
      assert.equal(rows.length, 0);
    }
    const userId = uid();
    await addAccount(userId);
    mock.gamepass = owned;
    const out = await issuePremium({ userId, idempotencyKey: idem() });
    assert.equal(out.kind, "issued");
  });
  it("premium requires identity proof before any Roblox call", async () => {
    const userId = uid();
    await addAccount(userId, false);
    mock.gamepass = owned;
    await expectApi(issuePremium({ userId, idempotencyKey: idem() }), "IDENTITY_PROOF_REQUIRED");
  });
  it("circuit breaker opens after repeated failures and `unavailable` is not cached as not_owned", async () => {
    mock.gamepass = () => js({}, 500);
    for (let i = 0; i < 5; i++) await checkGamePass(uid());
    let called = false;
    mock.gamepass = () => {
      called = true;
      return js({ inventoryItems: [], nextPageToken: "" });
    };
    const r = await checkGamePass(uid());
    assert.equal(r.status, "unavailable");
    assert.equal(called, false);
    resetGamePassBreaker();
  });
  it("revalidation revokes a Premium license whose Game Pass is gone (refund)", async () => {
    const { key, userId, ctx } = await newSession("premium");
    await db.update(licenses).set({ lastVerifiedAt: new Date(Date.now() - 7 * 3600_000) }).where(eq(licenses.id, ctx.licenseId));
    await db.execute(sql`DELETE FROM diplo_gamepass_verifications WHERE roblox_user_id = ${userId}`);
    mock.gamepass = () => js({ inventoryItems: [], nextPageToken: "" });
    await expectApi(validateLicense({ key, declaredUserId: userId }), "LICENSE_REVOKED");
  });
});

/* ================= Quotas, tickets ================= */
async function play(ctx: AuthContext, songId = "zztest-off-1", now = new Date()) {
  const t = await authorizePlay(ctx, songId, now);
  return confirmStart(ctx, t.ticket_id, idem(), now);
}
async function setUsage(userId: number, n: number, date = usageDate()) {
  await db.insert(dailyUsage).values({ robloxUserId: userId, usageDate: date, playsCount: n }).onConflictDoUpdate({ target: [dailyUsage.robloxUserId, dailyUsage.usageDate], set: { playsCount: n } });
}

describe("Quotas & play tickets", () => {
  it("32 first FREE play is counted and recorded", async () => {
    const { ctx, userId } = await newSession();
    const r = await play(ctx);
    assert.equal(r.usage.used, 1);
    assert.equal(r.usage.limit, 100);
    const h = await listHistory(ctx);
    assert.equal(h.items.length, 1);
    assert.equal(h.items[0].song_id, "zztest-off-1");
    assert.equal((await db.select().from(playHistory).where(eq(playHistory.robloxUserId, userId))).length, 1);
  });
  it("33/34 100th play succeeds, 101st is blocked", async () => {
    const { ctx } = await newSession();
    await setUsage(ctx.userId, 99);
    const r = await play(ctx);
    assert.equal(r.usage.used, 100);
    await expectApi(authorizePlay(ctx, "zztest-off-1"), "DAILY_LIMIT_REACHED");
  });
  it("35 quota resets at midnight in America/Sao_Paulo", async () => {
    assert.equal(usageDate(new Date("2025-03-10T02:59:59Z")), "2025-03-09");
    assert.equal(usageDate(new Date("2025-03-10T03:00:00Z")), "2025-03-10");
    const { ctx } = await newSession();
    const tomorrow = new Date(Date.now() + 24 * 3600_000);
    await setUsage(ctx.userId, 100);
    await expectApi(authorizePlay(ctx, "zztest-off-1"), "DAILY_LIMIT_REACHED");
    const r = await play(ctx, "zztest-off-1", tomorrow);
    assert.equal(r.usage.used, 1);
  });
  it("36 concurrent starts never exceed the quota", async () => {
    const { ctx, userId } = await newSession();
    await setUsage(userId, 90);
    const tickets = await Promise.all(Array.from({ length: 25 }, () => authorizePlay(ctx, "zztest-off-1")));
    const res = await Promise.allSettled(tickets.map((t) => confirmStart(ctx, t.ticket_id, idem())));
    assert.equal(res.filter((r) => r.status === "fulfilled").length, 10);
    const [u] = await db.select().from(dailyUsage).where(and(eq(dailyUsage.robloxUserId, userId), eq(dailyUsage.usageDate, usageDate())));
    assert.equal(u.playsCount, 100);
  });
  it("37 duplicate ticket confirmation counts once; a different key is refused", async () => {
    const { ctx, userId } = await newSession();
    const t = await authorizePlay(ctx, "zztest-off-1");
    const k = idem();
    const a = await confirmStart(ctx, t.ticket_id, k);
    const b = await confirmStart(ctx, t.ticket_id, k);
    assert.equal(a.counted, true);
    assert.equal(b.counted, false);
    await expectApi(confirmStart(ctx, t.ticket_id, idem()), "TICKET_ALREADY_USED");
    const [u] = await db.select().from(dailyUsage).where(eq(dailyUsage.robloxUserId, userId));
    assert.equal(u.playsCount, 1);
    const par = await authorizePlay(ctx, "zztest-off-2");
    const kk = idem();
    await Promise.all([confirmStart(ctx, par.ticket_id, kk), confirmStart(ctx, par.ticket_id, kk), confirmStart(ctx, par.ticket_id, kk)]);
    const [u2] = await db.select().from(dailyUsage).where(eq(dailyUsage.robloxUserId, userId));
    assert.equal(u2.playsCount, 2);
  });
  it("38 expired ticket cannot start", async () => {
    const { ctx } = await newSession();
    const t = await authorizePlay(ctx, "zztest-off-1", new Date(Date.now() - 10 * 60_000));
    await expectApi(confirmStart(ctx, t.ticket_id, idem()), "TICKET_EXPIRED");
  });
  it("39 PREMIUM has no daily quota", async () => {
    const { ctx, userId } = await newSession("premium");
    await setUsage(userId, 5000);
    const r = await play(ctx, "zztest-com-1");
    assert.equal(r.usage.limit, null);
    assert.equal(r.usage.used, 5001);
  });
  it("40 authorize without confirmation (load failure) records nothing; unknown songs get no ticket", async () => {
    const { ctx, userId } = await newSession();
    await authorizePlay(ctx, "zztest-off-1");
    const usage = await db.select().from(dailyUsage).where(eq(dailyUsage.robloxUserId, userId));
    assert.equal(usage.length, 0);
    assert.equal((await listHistory(ctx)).items.length, 0);
    await expectApi(authorizePlay(ctx, "zztest-nope"), "SONG_NOT_FOUND");
  });
});

/* ================= Library, history, favorites ================= */
describe("Library, history and favorites", () => {
  const q = (o: object = {}) => catalogQuerySchema.parse({ q: "ZZTEST", ...o });
  it("41 FREE cannot reach the community library (catalog, authorize, favorites)", async () => {
    const { ctx } = await newSession();
    const all = await listCatalog(ctx, q());
    assert.deepEqual(all.items.map((i) => i.id).sort(), ["zztest-off-1", "zztest-off-2"]);
    assert.ok(all.items.every((i) => !("payload" in i) && !("song_payload" in i)));
    await expectApi(listCatalog(ctx, q({ catalog: "community" })), "PLAN_REQUIRED");
    await expectApi(authorizePlay(ctx, "zztest-com-1"), "PLAN_REQUIRED");
    await expectApi(addFavorite(ctx, "zztest-com-1"), "PLAN_REQUIRED");
  });
  it("42 PREMIUM reaches the community library", async () => {
    const { ctx } = await newSession("premium");
    const all = await listCatalog(ctx, q());
    assert.equal(all.items.length, 3);
    const com = await listCatalog(ctx, q({ catalog: "community" }));
    assert.deepEqual(com.items.map((i) => i.id), ["zztest-com-1"]);
    const t = await authorizePlay(ctx, "zztest-com-1");
    assert.equal(t.song.payload, "TEST-PAYLOAD-3");
  });
  it("43 FREE history is capped at 10", async () => {
    const { ctx } = await newSession();
    for (let i = 0; i < 12; i++) await play(ctx, i % 2 ? "zztest-off-1" : "zztest-off-2");
    const h = await listHistory(ctx);
    assert.equal(h.items.length, 10);
  });
  it("44 favorites persist; filters and search work", async () => {
    const { ctx } = await newSession();
    await addFavorite(ctx, "zztest-off-1");
    await addFavorite(ctx, "zztest-off-1");
    assert.equal((await listFavorites(ctx)).items.length, 1);
    const cat = await listCatalog(ctx, q({ category: "classic" }));
    assert.deepEqual(cat.items.map((i) => [i.id, i.favorite]), [["zztest-off-1", true]]);
    await removeFavorite(ctx, "zztest-off-1");
    assert.equal((await listFavorites(ctx)).items.length, 0);
    const s = await listCatalog(ctx, q({ q: "two" }));
    assert.equal(s.items.length, 1);
    const wild = await listCatalog(ctx, q({ q: "%" }));
    assert.equal(wild.items.length, 0); // LIKE wildcards are escaped
  });
  it("45 users cannot read or use another account's data (IDOR)", async () => {
    const a = await newSession();
    const b = await newSession();
    await addFavorite(a.ctx, "zztest-off-1");
    await play(a.ctx);
    assert.equal((await listFavorites(b.ctx)).items.length, 0);
    assert.equal((await listHistory(b.ctx)).items.length, 0);
    const t = await authorizePlay(a.ctx, "zztest-off-2");
    await expectApi(confirmStart(b.ctx, t.ticket_id, idem()), "TICKET_NOT_FOUND");
    await clearHistory(b.ctx);
    assert.equal((await listHistory(a.ctx)).items.length, 1);
    await clearHistory(a.ctx);
    assert.equal((await listHistory(a.ctx)).items.length, 0);
  });
  it("46 invalid pagination, filters and sorting are rejected", () => {
    for (const bad of [{ page_size: 1000 }, { page: 0 }, { sort: "payload" }, { order: "sideways" }, { evil: "1" }, { category: "a;drop" }, { q: "x".repeat(65) }, { catalog: "secret" }]) {
      assert.equal(catalogQuerySchema.safeParse(bad).success, false, JSON.stringify(bad));
    }
  });
});

/* ================= Admin ================= */
describe("Admin auth", () => {
  it("RFC 6238 TOTP vector", () => {
    const secret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ";
    assert.equal(totpCode(secret, 59_000), "287082");
    assert.ok(verifyTotp(secret, "287082", 59_000));
    assert.ok(!verifyTotp(secret, "000000", 59_000));
    assert.match(generateTotpSecret(), /^[A-Z2-7]{32}$/);
  });
  it("requires password + TOTP and enforces roles", async () => {
    const totp = generateTotpSecret();
    await createAdmin("zztest-viewer", "correct horse battery", totp, "viewer");
    await expectApi(adminLogin("zztest-viewer", "wrong password!!", totpCode(totp, Date.now())), "INVALID_CREDENTIALS");
    await expectApi(adminLogin("zztest-viewer", "correct horse battery", "000000"), "INVALID_CREDENTIALS");
    await expectApi(adminLogin("zztest-nobody", "correct horse battery", totpCode(totp, Date.now())), "INVALID_CREDENTIALS");
    const { cookie } = await adminLogin("zztest-viewer", "correct horse battery", totpCode(totp, Date.now()));
    const req = new Request("http://x/api/admin/session", { headers: { cookie: `dp_admin=${cookie}` } });
    assert.equal((await requireAdmin(req, "viewer")).role, "viewer");
    await expectApi(requireAdmin(req, "admin"), "FORBIDDEN");
    await expectApi(requireAdmin(new Request("http://x/")), "ADMIN_AUTH_REQUIRED");
    await expectApi(requireAdmin(new Request("http://x/", { headers: { cookie: `dp_admin=${signPayload("LICENSE_TOKEN_SECRET", { aid: "x", exp: 9999999999 })}` } })), "ADMIN_AUTH_REQUIRED");
  });
});
