import { z } from "zod";
import { bearer, type RouteCtx } from "./http";
import { authenticateToken, type AuthContext } from "./licenses";

export const userIdSchema = z.number().int().positive().max(9_999_999_999_999);
export const idempotencySchema = z.string().regex(/^[A-Za-z0-9_-]{16,64}$/, "idempotency_key must be 16-64 chars [A-Za-z0-9_-]");

/** Authenticates the Bearer access token, then rate-limits per license. */
export async function authed(c: RouteCtx, perMinute = 120): Promise<AuthContext> {
  const auth = await authenticateToken(bearer(c.req));
  await c.limit("lic", auth.licenseId, perMinute, 60);
  return auth;
}
