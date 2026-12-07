import { randomUUID } from "node:crypto";
import { and, desc, eq, gt, inArray } from "drizzle-orm";
import { z } from "zod";
import { db } from "@/db";
import { gamepassVerifications, robloxAccounts } from "@/db/schema";
import { env, gamepassConfig, TIMINGS } from "./config";
import { ApiError } from "./http";

/* ------------------------------------------------------------------ */
/* Injectable transport (tests replace fetch; production uses global)  */
/* ------------------------------------------------------------------ */

type FetchFn = (url: string, init?: RequestInit) => Promise<Response>;
let fetchImpl: FetchFn = (url, init) => fetch(url, init);
const tuning = { timeoutMs: 8000, backoffMs: 250, retries: 2, breakerThreshold: 5, breakerOpenMs: 30_000 };

export function setRobloxFetch(fn: FetchFn | null) {
  fetchImpl = fn ?? ((url, init) => fetch(url, init));
}
export function setRobloxTuning(t: Partial<typeof tuning>) {
  Object.assign(tuning, t);
}

async function timedFetch(url: string, init: RequestInit = {}): Promise<Response> {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), tuning.timeoutMs);
  try {
    return await fetchImpl(url, { ...init, signal: ctrl.signal, cache: "no-store" });
  } finally {
    clearTimeout(timer);
  }
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

/* ------------------------------------------------------------------ */
/* Public profile lookup                                               */
/* ------------------------------------------------------------------ */

export const usernameSchema = z.string().trim().regex(/^[A-Za-z0-9_]{3,20}$/, "Invalid Roblox username");

export interface RobloxProfile {
  userId: number;
  username: string;
  displayName: string;
  avatarUrl: string | null;
}

const lookupResponse = z.object({
  data: z.array(z.object({ id: z.number().int().positive(), name: z.string(), displayName: z.string() })),
});
const thumbResponse = z.object({
  data: z.array(z.object({ targetId: z.number(), state: z.string(), imageUrl: z.string().nullable().optional() })),
});
const userResponse = z.object({
  id: z.number().int().positive(),
  name: z.string(),
  displayName: z.string(),
  description: z.string().nullable().optional(),
  isBanned: z.boolean().optional(),
});

function mapHttpFailure(status: number): ApiError {
  if (status === 429) return new ApiError(503, "ROBLOX_RATE_LIMITED", "Roblox is rate limiting requests. Try again in a minute.");
  return new ApiError(502, "ROBLOX_UNAVAILABLE", "Could not reach the Roblox API. Try again shortly.");
}

async function robloxJson(url: string, init?: RequestInit): Promise<{ status: number; json: unknown }> {
  let res: Response;
  try {
    res = await timedFetch(url, init);
  } catch {
    throw new ApiError(502, "ROBLOX_UNAVAILABLE", "Could not reach the Roblox API. Try again shortly.");
  }
  if (res.status === 404) return { status: 404, json: null };
  if (!res.ok) throw mapHttpFailure(res.status);
  try {
    return { status: res.status, json: await res.json() };
  } catch {
    throw new ApiError(502, "ROBLOX_BAD_RESPONSE", "Unexpected response from Roblox.");
  }
}

export async function fetchAvatar(userId: number): Promise<string | null> {
  try {
    const { json } = await robloxJson(
      `https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds=${userId}&size=150x150&format=Png&isCircular=false`,
    );
    const parsed = thumbResponse.safeParse(json);
    if (!parsed.success) return null;
    const item = parsed.data.data.find((d) => d.targetId === userId);
    if (!item || item.state !== "Completed" || !item.imageUrl) return null;
    const u = new URL(item.imageUrl);
    if (u.protocol !== "https:" || !(u.hostname.endsWith(".rbxcdn.com") || u.hostname === "rbxcdn.com")) return null;
    return u.toString();
  } catch {
    return null; // avatar is cosmetic; never blocks the flow
  }
}

export async function lookupUsername(usernameRaw: string): Promise<RobloxProfile> {
  const username = usernameSchema.parse(usernameRaw);
  const { json } = await robloxJson("https://users.roblox.com/v1/usernames/users", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ usernames: [username], excludeBannedUsers: true }),
  });
  const parsed = lookupResponse.safeParse(json);
  if (!parsed.success) throw new ApiError(502, "ROBLOX_BAD_RESPONSE", "Unexpected response from Roblox.");
  const user = parsed.data.data[0];
  if (!user) throw new ApiError(404, "USER_NOT_FOUND", "No Roblox user found with that username.");
  const avatarUrl = await fetchAvatar(user.id);
  // UserId is the definitive identifier: username / display name are refreshed on every lookup.
  await db
    .insert(robloxAccounts)
    .values({ robloxUserId: user.id, username: user.name, displayName: user.displayName, avatarUrl })
    .onConflictDoUpdate({
      target: robloxAccounts.robloxUserId,
      set: { username: user.name, displayName: user.displayName, avatarUrl, updatedAt: new Date() },
    });
  return { userId: user.id, username: user.name, displayName: user.displayName, avatarUrl };
}

/** Public "About" text. Returns null when Roblox does not expose it (never bypasses privacy). */
export async function fetchProfileDescription(userId: number): Promise<string | null> {
  const { status, json } = await robloxJson(`https://users.roblox.com/v1/users/${userId}`);
  if (status === 404) throw new ApiError(404, "USER_NOT_FOUND", "Roblox user not found.");
  const parsed = userResponse.safeParse(json);
  if (!parsed.success) throw new ApiError(502, "ROBLOX_BAD_RESPONSE", "Unexpected response from Roblox.");
  if (parsed.data.id !== userId) throw new ApiError(502, "ROBLOX_BAD_RESPONSE", "Unexpected response from Roblox.");
  return typeof parsed.data.description === "string" ? parsed.data.description : null;
}

/* ------------------------------------------------------------------ */
/* Game Pass ownership (Open Cloud Inventory API)                      */
/* ------------------------------------------------------------------ */

export type GamePassStatus = "owned" | "not_owned" | "unavailable" | "invalid_user" | "rate_limited" | "misconfigured";

export interface GamePassResult {
  status: GamePassStatus;
  httpStatus: number | null;
  cached: boolean;
}

const inventoryResponse = z.object({
  inventoryItems: z.array(z.record(z.string(), z.unknown())).default([]),
  nextPageToken: z.string().optional().nullable(),
});

function extractGamePassId(item: Record<string, unknown>): string | null {
  const d = item.gamePassDetails;
  if (d && typeof d === "object") {
    const rec = d as Record<string, unknown>;
    const v = rec.gamePassId ?? rec.id;
    if (typeof v === "string" || typeof v === "number") return String(v);
  }
  return null;
}

const breaker = { failures: 0, openUntil: 0 };
export function resetGamePassBreaker() {
  breaker.failures = 0;
  breaker.openUntil = 0;
}

async function queryOpenCloud(userId: number, gamepassId: string, apiKey: string): Promise<{ status: GamePassStatus; httpStatus: number | null }> {
  let pageToken = "";
  for (let page = 0; page < 10; page++) {
    let attempt = 0;
    let res: Response | null = null;
    let lastStatus: number | null = null;
    for (;;) {
      try {
        const qs = new URLSearchParams({ filter: `gamePassIds=${gamepassId}`, maxPageSize: "100" });
        if (pageToken) qs.set("pageToken", pageToken);
        res = await timedFetch(`https://apis.roblox.com/cloud/v2/users/${userId}/inventory-items?${qs}`, {
          headers: { "x-api-key": apiKey, Accept: "application/json" },
        });
        lastStatus = res.status;
        if (res.status < 500 && res.status !== 408) break; // 5xx / timeout are retried
      } catch {
        res = null;
      }
      if (attempt >= tuning.retries) break;
      await sleep(tuning.backoffMs * 2 ** attempt);
      attempt++;
    }
    if (!res) return { status: "unavailable", httpStatus: null };
    const code = res.status;
    if (code === 401 || code === 403) return { status: "misconfigured", httpStatus: code };
    if (code === 404) return { status: "invalid_user", httpStatus: code };
    if (code === 429) return { status: "rate_limited", httpStatus: code };
    if (code === 400) return { status: "misconfigured", httpStatus: code };
    if (code !== 200) return { status: "unavailable", httpStatus: lastStatus };
    let parsed: z.infer<typeof inventoryResponse>;
    try {
      const body = inventoryResponse.safeParse(await res.json());
      if (!body.success) return { status: "unavailable", httpStatus: 200 };
      parsed = body.data;
    } catch {
      return { status: "unavailable", httpStatus: 200 };
    }
    for (const item of parsed.inventoryItems) {
      const id = extractGamePassId(item);
      if (id === null) return { status: "unavailable", httpStatus: 200 }; // unrecognised shape: never guess
      if (id === gamepassId) return { status: "owned", httpStatus: 200 };
    }
    if (!parsed.nextPageToken || parsed.inventoryItems.length === 0) return { status: "not_owned", httpStatus: 200 };
    pageToken = parsed.nextPageToken;
  }
  return { status: "unavailable", httpStatus: 200 };
}

/**
 * Checks ownership of the configured Premium Game Pass. Only `owned` may grant Premium.
 * `unavailable`, `rate_limited`, `misconfigured` are never treated as `not_owned`
 * and are never cached as such.
 */
export async function checkGamePass(userId: number, opts: { skipCache?: boolean } = {}): Promise<GamePassResult> {
  const cfg = gamepassConfig();
  if (!cfg || !cfg.apiKey) return { status: "misconfigured", httpStatus: null, cached: false };
  const gpId = Number(cfg.gamepassId);

  if (!opts.skipCache) {
    const now = Date.now();
    const rows = await db
      .select()
      .from(gamepassVerifications)
      .where(
        and(
          eq(gamepassVerifications.robloxUserId, userId),
          eq(gamepassVerifications.gamepassId, gpId),
          inArray(gamepassVerifications.verificationStatus, ["owned", "not_owned"]),
          gt(gamepassVerifications.verifiedAt, new Date(now - TIMINGS.gamepassPositiveCacheSeconds * 1000)),
        ),
      )
      .orderBy(desc(gamepassVerifications.verifiedAt))
      .limit(1);
    const row = rows[0];
    if (row) {
      const age = (now - row.verifiedAt.getTime()) / 1000;
      const ttl = row.verificationStatus === "owned" ? TIMINGS.gamepassPositiveCacheSeconds : TIMINGS.gamepassNegativeCacheSeconds;
      if (age < ttl) return { status: row.verificationStatus as GamePassStatus, httpStatus: row.responseCode, cached: true };
    }
  }

  if (Date.now() < breaker.openUntil) return { status: "unavailable", httpStatus: null, cached: false };

  const result = await queryOpenCloud(userId, cfg.gamepassId, cfg.apiKey);
  if (result.status === "unavailable" || result.status === "rate_limited") {
    breaker.failures++;
    if (breaker.failures >= tuning.breakerThreshold) breaker.openUntil = Date.now() + tuning.breakerOpenMs;
  } else {
    breaker.failures = 0;
  }
  await db.insert(gamepassVerifications).values({
    robloxUserId: userId,
    gamepassId: gpId,
    verificationStatus: result.status,
    responseCode: result.httpStatus,
    requestId: randomUUID(),
  });
  return { ...result, cached: false };
}

/** Last time ownership was positively confirmed (any request), or null. */
export async function lastOwnedAt(userId: number): Promise<Date | null> {
  const cfg = gamepassConfig();
  if (!cfg) return null;
  const [row] = await db
    .select({ at: gamepassVerifications.verifiedAt })
    .from(gamepassVerifications)
    .where(
      and(
        eq(gamepassVerifications.robloxUserId, userId),
        eq(gamepassVerifications.gamepassId, Number(cfg.gamepassId)),
        eq(gamepassVerifications.verificationStatus, "owned"),
      ),
    )
    .orderBy(desc(gamepassVerifications.verifiedAt))
    .limit(1);
  return row?.at ?? null;
}

export function robloxEnvConfigured(): boolean {
  return Boolean(env("ROBLOX_OPEN_CLOUD_API_KEY") && gamepassConfig());
}
