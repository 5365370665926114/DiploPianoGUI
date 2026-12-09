import { and, asc, desc, eq, inArray, isNull, lt, sql } from "drizzle-orm";
import { db } from "@/db";
import {
  dailyUsage,
  keyDeliveries,
  keyGenerations,
  licenses,
  licenseSessions,
  securityEvents,
  robloxAccounts,
} from "@/db/schema";
import { gamepassConfig, TIMINGS, type Plan } from "./config";
import {
  decryptSecret,
  encryptSecret,
  generateLicenseKey,
  hashLicenseKey,
  hmacHex,
  LICENSE_KEY_REGEX,
  normalizeKey,
  randomToken,
  signPayload,
  verifyPayload,
} from "./crypto";
import { ApiError } from "./http";
import { assertIdentityProof } from "./identity";
import { getPlanLimits, usageDate } from "./plans";
import { checkGamePass, lastOwnedAt } from "./roblox";

export async function logEvent(eventType: string, data: { userId?: number | null; licenseId?: string | null; metadata?: Record<string, unknown> } = {}) {
  try {
    await db.insert(securityEvents).values({
      eventType,
      robloxUserId: data.userId ?? null,
      licenseId: data.licenseId ?? null,
      metadata: data.metadata ?? {},
    });
  } catch {
    /* auditing must never break the request path */
  }
}

/* ------------------------------------------------------------------ */
/* Issuance (transactional + idempotent)                               */
/* ------------------------------------------------------------------ */

export interface IssuedLicense {
  licenseId: string;
  key: string;
  keyPrefix: string;
  plan: Plan;
  expiresAt: Date | null;
  deliveryExpiresAt: Date;
  replay: boolean;
}

async function purgeExpiredDeliveries(now: Date) {
  await db
    .update(keyDeliveries)
    .set({ encryptedKey: null })
    .where(and(lt(keyDeliveries.expiresAt, now), sql`${keyDeliveries.encryptedKey} IS NOT NULL`));
}

/**
 * Internal. Callers must already have established the right to this plan
 * (FREE: identity policy; PREMIUM: Game Pass `owned`). Not exposed via HTTP directly.
 */
export async function issueLicense(input: { userId: number; plan: Plan; idempotencyKey: string; now?: Date }): Promise<IssuedLicense> {
  const now = input.now ?? new Date();
  if (await isUserBanned(input.userId)) throw new ApiError(403, "USER_BANNED", "Esta conta foi banida do DiploPiano.");
  const proof = await assertIdentityProof(input.userId, input.plan, now);
  const [acc] = await db.select({ id: robloxAccounts.id }).from(robloxAccounts).where(eq(robloxAccounts.robloxUserId, input.userId)).limit(1);
  if (!acc) throw new ApiError(404, "ACCOUNT_NOT_FOUND", "Look up the Roblox account first.");

  const day = usageDate(now);
  const idemHash = hmacHex("idempotency", `${input.userId}:${input.plan}:${input.idempotencyKey}`);
  const limits = await getPlanLimits(input.plan);
  await purgeExpiredDeliveries(now);

  try {
    return await db.transaction(async (tx) => {
      // serialise concurrent requests for the same user/plan/day
      await tx.execute(sql`SELECT pg_advisory_xact_lock(hashtextextended(${`issue:${input.userId}:${input.plan}:${day}`}, 0))`);

      const [existing] = await tx
        .select()
        .from(keyGenerations)
        .where(and(eq(keyGenerations.robloxUserId, input.userId), eq(keyGenerations.plan, input.plan), eq(keyGenerations.generationDate, day)))
        .limit(1);

      if (existing) {
        if (existing.idempotencyKeyHash === idemHash) {
          const [d] = await tx.select().from(keyDeliveries).where(eq(keyDeliveries.licenseId, existing.licenseId)).limit(1);
          const [lic] = await tx.select().from(licenses).where(eq(licenses.id, existing.licenseId)).limit(1);
          if (d?.encryptedKey && !d.acknowledgedAt && d.expiresAt > now && lic?.status === "active") {
            return {
              licenseId: lic.id,
              key: decryptSecret("key-delivery", d.encryptedKey),
              keyPrefix: lic.keyPrefix,
              plan: input.plan,
              expiresAt: lic.expiresAt,
              deliveryExpiresAt: d.expiresAt,
              replay: true,
            };
          }
        }
        throw new ApiError(
          409,
          "ALREADY_ISSUED_TODAY",
          input.plan === "free"
            ? "A FREE key was already issued for this account today. It is shown only once; you can request a new one tomorrow."
            : "A PREMIUM key was already issued for this account today. It is shown only once; you can request a new one tomorrow.",
        );
      }

      // new key supersedes older active keys of the same plan (and kills their sessions)
      const old = await tx
        .update(licenses)
        .set({ status: "revoked", revokedAt: now, revocationReason: "superseded" })
        .where(and(eq(licenses.robloxUserId, input.userId), eq(licenses.plan, input.plan), eq(licenses.status, "active")))
        .returning({ id: licenses.id });
      for (const o of old) {
        await tx.update(licenseSessions).set({ revokedAt: now }).where(and(eq(licenseSessions.licenseId, o.id), isNull(licenseSessions.revokedAt)));
      }

      const { key, prefix } = generateLicenseKey(input.plan);
      const expiresAt = limits.licenseTtlDays ? new Date(now.getTime() + limits.licenseTtlDays * 86_400_000) : null;
      const [lic] = await tx
        .insert(licenses)
        .values({
          robloxUserId: input.userId,
          keyHash: hashLicenseKey(key),
          keyPrefix: prefix,
          plan: input.plan,
          identityProof: proof,
          createdAt: now,
          expiresAt,
        })
        .returning();
      await tx.insert(keyGenerations).values({
        robloxUserId: input.userId,
        plan: input.plan,
        generationDate: day,
        idempotencyKeyHash: idemHash,
        licenseId: lic.id,
        createdAt: now,
      });
      const deliveryExpiresAt = new Date(now.getTime() + TIMINGS.deliveryTtlSeconds * 1000);
      await tx.insert(keyDeliveries).values({
        licenseId: lic.id,
        encryptedKey: encryptSecret("key-delivery", key),
        expiresAt: deliveryExpiresAt,
      });
      await tx.insert(securityEvents).values({
        eventType: "license.issued",
        robloxUserId: input.userId,
        licenseId: lic.id,
        metadata: { plan: input.plan, proof },
      });
      return { licenseId: lic.id, key, keyPrefix: prefix, plan: input.plan, expiresAt, deliveryExpiresAt, replay: false };
    });
  } catch (e) {
    if (e instanceof ApiError) throw e;
    if ((e as { code?: string })?.code === "23505" || (e as { cause?: { code?: string } })?.cause?.code === "23505") {
      throw new ApiError(409, "ALREADY_ISSUED_TODAY", "A key was already issued for this account today.");
    }
    throw e;
  }
}

export async function issueFree(input: { userId: number; idempotencyKey: string; now?: Date }) {
  return issueLicense({ ...input, plan: "free" });
}

export type PremiumOutcome =
  | { kind: "issued"; license: IssuedLicense }
  | { kind: "denied"; status: "not_owned" | "unavailable" | "invalid_user" | "rate_limited" | "misconfigured" };

/** Only Game Pass `owned` can issue Premium. Every other state (including uncertainty) denies. */
export async function issuePremium(input: { userId: number; idempotencyKey: string; now?: Date }): Promise<PremiumOutcome> {
  // Check identity first so we don't spend Roblox quota for unproven requests.
  await assertIdentityProof(input.userId, "premium", input.now);
  const gp = await checkGamePass(input.userId);
  await logEvent("premium.verification", { userId: input.userId, metadata: { status: gp.status, http: gp.httpStatus, cached: gp.cached } });
  if (gp.status !== "owned") return { kind: "denied", status: gp.status };
  const license = await issueLicense({ ...input, plan: "premium" });
  return { kind: "issued", license };
}

/** Latest administrative ban event is authoritative. */
export async function isUserBanned(userId: number): Promise<boolean> {
  const [event] = await db.select({ eventType: securityEvents.eventType })
    .from(securityEvents)
    .where(and(eq(securityEvents.robloxUserId, userId), inArray(securityEvents.eventType, ["admin.user_banned", "admin.user_unbanned"])))
    .orderBy(desc(securityEvents.createdAt)).limit(1);
  return event?.eventType === "admin.user_banned";
}

/** Admin-only issuance: Game Pass is intentionally bypassed, but caller must requireAdmin("admin"). */
export async function issueAdminLicense(input: { userId: number; plan: Plan; now?: Date }): Promise<IssuedLicense> {
  const now = input.now ?? new Date();
  const [account] = await db.select({ id: robloxAccounts.id }).from(robloxAccounts)
    .where(eq(robloxAccounts.robloxUserId, input.userId)).limit(1);
  if (!account) throw new ApiError(404, "ACCOUNT_NOT_FOUND", "Faça a verificação/localização da conta Roblox antes de emitir uma key.");
  if (await isUserBanned(input.userId)) throw new ApiError(403, "USER_BANNED", "Desbane o usuário antes de emitir uma licença.");
  const limits = await getPlanLimits(input.plan);
  return db.transaction(async (tx) => {
    await tx.execute(sql`SELECT pg_advisory_xact_lock(hashtextextended(${`admin-issue:${input.userId}`}, 0))`);
    const old = await tx.update(licenses)
      .set({ status: "revoked", revokedAt: now, revocationReason: "admin_reissued" })
      .where(and(eq(licenses.robloxUserId, input.userId), eq(licenses.status, "active")))
      .returning({ id: licenses.id });
    for (const item of old) {
      await tx.update(licenseSessions).set({ revokedAt: now })
        .where(and(eq(licenseSessions.licenseId, item.id), isNull(licenseSessions.revokedAt)));
      await tx.update(keyDeliveries).set({ encryptedKey: null }).where(eq(keyDeliveries.licenseId, item.id));
    }
    const { key, prefix } = generateLicenseKey(input.plan);
    const expiresAt = input.plan === "premium" ? null
      : limits.licenseTtlDays ? new Date(now.getTime() + limits.licenseTtlDays * 86_400_000) : null;
    const [license] = await tx.insert(licenses).values({
      robloxUserId: input.userId, keyHash: hashLicenseKey(key), keyPrefix: prefix,
      plan: input.plan, status: "active", identityProof: "admin_grant",
      permissionsVersion: 1, createdAt: now, expiresAt,
    }).returning();
    const deliveryExpiresAt = new Date(now.getTime() + TIMINGS.deliveryTtlSeconds * 1000);
    await tx.insert(keyDeliveries).values({
      licenseId: license.id, encryptedKey: encryptSecret("key-delivery", key), expiresAt: deliveryExpiresAt,
    });
    await tx.insert(securityEvents).values({
      eventType: "admin.license_issued", robloxUserId: input.userId, licenseId: license.id,
      metadata: { plan: input.plan, permanent: input.plan === "premium" },
    });
    return { licenseId: license.id, key, keyPrefix: prefix, plan: input.plan, expiresAt, deliveryExpiresAt, replay: false };
  });
}

export async function acknowledgeKey(rawKey: string, now = new Date()): Promise<boolean> {
  const key = normalizeKey(rawKey);
  if (!LICENSE_KEY_REGEX.test(key)) return false;
  const [lic] = await db.select({ id: licenses.id }).from(licenses).where(eq(licenses.keyHash, hashLicenseKey(key))).limit(1);
  if (!lic) return false;
  await db.update(keyDeliveries).set({ encryptedKey: null, acknowledgedAt: now }).where(eq(keyDeliveries.licenseId, lic.id));
  await logEvent("license.acknowledged", { licenseId: lic.id });
  return true;
}

/* ------------------------------------------------------------------ */
/* Validation & sessions                                               */
/* ------------------------------------------------------------------ */

export interface SessionInfo {
  token: string;
  expiresAt: Date;
  plan: Plan;
  licensePrefix: string;
  licenseExpiresAt: Date | null;
  permissions: { community: boolean; dailyPlayLimit: number | null; historyLimit: number; favoritesLimit: number };
  usage: { used: number; limit: number | null; date: string };
  serverTime: Date;
}

async function revalidatePremium(lic: typeof licenses.$inferSelect, now: Date) {
  if (!lic.lastVerifiedAt && !lic.createdAt) return;
  const last = lic.lastVerifiedAt ?? lic.createdAt;
  if (now.getTime() - last.getTime() < TIMINGS.premiumRevalidateSeconds * 1000) return;
  if (!gamepassConfig()) return;
  const gp = await checkGamePass(lic.robloxUserId);
  if (gp.status === "owned") return;
  if (gp.status === "not_owned") {
    await db.update(licenses).set({ status: "revoked", revokedAt: now, revocationReason: "gamepass_not_owned" }).where(eq(licenses.id, lic.id));
    await db.update(licenseSessions).set({ revokedAt: now }).where(and(eq(licenseSessions.licenseId, lic.id), isNull(licenseSessions.revokedAt)));
    await logEvent("license.revoked_gamepass", { userId: lic.robloxUserId, licenseId: lic.id });
    throw new ApiError(403, "LICENSE_REVOKED", "Premium is no longer active for this account (Game Pass not owned).");
  }
  // inconclusive: keep access only within a bounded grace period after the last confirmed ownership
  const owned = (await lastOwnedAt(lic.robloxUserId)) ?? lic.createdAt;
  if (now.getTime() - owned.getTime() > TIMINGS.premiumGraceSeconds * 1000) {
    throw new ApiError(503, "SERVICE_UNAVAILABLE", "Could not re-verify Premium right now. Try again shortly.");
  }
}

export async function validateLicense(input: { key: string; declaredUserId: number; now?: Date }): Promise<SessionInfo> {
  const now = input.now ?? new Date();
  const key = normalizeKey(input.key);
  const invalid = new ApiError(401, "INVALID_KEY", "Invalid license key.");
  if (!LICENSE_KEY_REGEX.test(key)) throw invalid;
  const [lic] = await db.select().from(licenses).where(eq(licenses.keyHash, hashLicenseKey(key))).limit(1);
  if (!lic) {
    await logEvent("license.invalid_key", { userId: input.declaredUserId });
    throw invalid;
  }
  if (await isUserBanned(lic.robloxUserId)) throw new ApiError(403, "USER_BANNED", "Esta conta foi banida do DiploPiano.");
  if (lic.status !== "active") throw new ApiError(403, "LICENSE_REVOKED", "This license was revoked or replaced by a newer key.");
  if (lic.expiresAt && lic.expiresAt <= now) throw new ApiError(403, "LICENSE_EXPIRED", "This license has expired. Request a new key in the portal.");
  // Consistency check only: the executor cannot prove LocalPlayer identity (see docs/THREAT_MODEL.md).
  if (lic.robloxUserId !== input.declaredUserId) {
    await logEvent("license.user_mismatch", { licenseId: lic.id, userId: input.declaredUserId });
    throw new ApiError(403, "USER_MISMATCH", "This key belongs to a different Roblox account.");
  }
  if (lic.plan === "premium" && lic.identityProof !== "admin_grant") await revalidatePremium(lic, now);

  const sid = randomToken(24);
  const expiresAt = new Date(now.getTime() + TIMINGS.accessTokenSeconds * 1000);
  await db.transaction(async (tx) => {
    await tx.insert(licenseSessions).values({ licenseId: lic.id, sessionHash: hmacHex("session", sid), createdAt: now, expiresAt, lastSeenAt: now });
    // keep at most N active sessions per license (limits casual key sharing)
    const active = await tx
      .select({ id: licenseSessions.id })
      .from(licenseSessions)
      .where(and(eq(licenseSessions.licenseId, lic.id), isNull(licenseSessions.revokedAt), sql`${licenseSessions.expiresAt} > ${now.toISOString()}`))
      .orderBy(asc(licenseSessions.createdAt));
    const excess = active.length - TIMINGS.maxActiveSessionsPerLicense;
    for (const s of active.slice(0, Math.max(0, excess))) {
      await tx.update(licenseSessions).set({ revokedAt: now }).where(eq(licenseSessions.id, s.id));
    }
    await tx.update(licenses).set({ lastVerifiedAt: now }).where(eq(licenses.id, lic.id));
  });

  const plan = lic.plan as Plan;
  const token = signPayload("LICENSE_TOKEN_SECRET", {
    sid,
    lid: lic.id,
    plan,
    pv: lic.permissionsVersion,
    exp: Math.floor(expiresAt.getTime() / 1000),
  });
  const limits = await getPlanLimits(plan);
  const date = usageDate(now);
  const [usage] = await db
    .select({ n: dailyUsage.playsCount })
    .from(dailyUsage)
    .where(and(eq(dailyUsage.robloxUserId, lic.robloxUserId), eq(dailyUsage.usageDate, date)))
    .limit(1);
  return {
    token,
    expiresAt,
    plan,
    licensePrefix: lic.keyPrefix,
    licenseExpiresAt: lic.expiresAt,
    permissions: {
      community: limits.communityAccess,
      dailyPlayLimit: limits.dailyPlayLimit,
      historyLimit: limits.historyLimit,
      favoritesLimit: limits.favoritesLimit,
    },
    usage: { used: usage?.n ?? 0, limit: limits.dailyPlayLimit, date },
    serverTime: now,
  };
}

/* ------------------------------------------------------------------ */
/* Per-request authentication of the access token                      */
/* ------------------------------------------------------------------ */

export interface AuthContext {
  licenseId: string;
  userId: number;
  plan: Plan;
  sessionId: string;
}

export async function authenticateToken(token: string | null, now = new Date()): Promise<AuthContext> {
  if (!token) throw new ApiError(401, "TOKEN_MISSING", "Authentication required.");
  const p = verifyPayload<{ sid: string; lid: string; plan: string; pv: number; exp: number }>("LICENSE_TOKEN_SECRET", token);
  if (!p || typeof p.sid !== "string" || typeof p.lid !== "string") throw new ApiError(401, "TOKEN_INVALID", "Invalid session token.");
  if (typeof p.exp !== "number" || p.exp * 1000 <= now.getTime()) throw new ApiError(401, "TOKEN_EXPIRED", "Session expired. Validate your license again.");
  const [row] = await db
    .select({ session: licenseSessions, license: licenses })
    .from(licenseSessions)
    .innerJoin(licenses, eq(licenses.id, licenseSessions.licenseId))
    .where(eq(licenseSessions.sessionHash, hmacHex("session", p.sid)))
    .limit(1);
  if (!row || row.license.id !== p.lid) throw new ApiError(401, "TOKEN_INVALID", "Invalid session token.");
  if (row.session.revokedAt) throw new ApiError(401, "SESSION_REVOKED", "This session was revoked. Validate your license again.");
  if (row.session.expiresAt <= now) throw new ApiError(401, "TOKEN_EXPIRED", "Session expired. Validate your license again.");
  if (row.license.status !== "active") throw new ApiError(403, "LICENSE_REVOKED", "This license was revoked.");
  if (await isUserBanned(row.license.robloxUserId)) throw new ApiError(403, "USER_BANNED", "Esta conta foi banida do DiploPiano.");
  if (row.license.expiresAt && row.license.expiresAt <= now) throw new ApiError(403, "LICENSE_EXPIRED", "This license has expired.");
  if (row.license.permissionsVersion !== p.pv) throw new ApiError(401, "TOKEN_EXPIRED", "Permissions changed. Validate your license again.");
  await db.update(licenseSessions).set({ lastSeenAt: now }).where(eq(licenseSessions.id, row.session.id));
  // plan always comes from the database, never from the token alone or the client
  return { licenseId: row.license.id, userId: row.license.robloxUserId, plan: row.license.plan as Plan, sessionId: row.session.id };
}

export async function revokeLicense(licenseId: string, reason: string, now = new Date()): Promise<boolean> {
  const res = await db
    .update(licenses)
    .set({ status: "revoked", revokedAt: now, revocationReason: reason.slice(0, 200) })
    .where(and(eq(licenses.id, licenseId), eq(licenses.status, "active")))
    .returning({ id: licenses.id, userId: licenses.robloxUserId });
  if (res.length === 0) return false;
  await db.update(licenseSessions).set({ revokedAt: now }).where(and(eq(licenseSessions.licenseId, licenseId), isNull(licenseSessions.revokedAt)));
  await db.update(keyDeliveries).set({ encryptedKey: null }).where(eq(keyDeliveries.licenseId, licenseId));
  return true;
}
