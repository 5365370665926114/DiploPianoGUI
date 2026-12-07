import { sql } from "drizzle-orm";
import { db } from "@/db";
import { hmacHex } from "./crypto";

export class RateLimitedError extends Error {
  status = 429;
  code = "RATE_LIMITED";
  constructor(public retryAfter: number) {
    super("Too many requests. Try again later.");
  }
}

/**
 * Distributed fixed-window rate limiter backed by PostgreSQL (atomic upsert),
 * so it works across serverless instances. Identifiers are HMAC-hashed.
 */
export async function rateLimit(scope: string, id: string, max: number, windowSeconds: number): Promise<void> {
  const nowSec = Math.floor(Date.now() / 1000);
  const windowStart = nowSec - (nowSec % windowSeconds);
  const bucket = `${scope}:${hmacHex("rl", id).slice(0, 32)}:${windowStart}`;
  const expiresAt = new Date((windowStart + windowSeconds + 60) * 1000);
  const res = await db.execute<{ count: number }>(sql`
    INSERT INTO diplo_rate_limits (bucket, count, expires_at)
    VALUES (${bucket}, 1, ${expiresAt.toISOString()})
    ON CONFLICT (bucket) DO UPDATE SET count = diplo_rate_limits.count + 1
    RETURNING count`);
  const count = Number(res.rows[0]?.count ?? 1);
  if (Math.random() < 0.02) {
    // opportunistic cleanup of stale buckets
    await db.execute(sql`DELETE FROM diplo_rate_limits WHERE expires_at < now()`).catch(() => undefined);
  }
  if (count > max) {
    const { ApiError } = await import("./http");
    throw new ApiError(429, "RATE_LIMITED", "Too many requests. Try again later.", {
      retryAfter: windowStart + windowSeconds - nowSec,
    });
  }
}
