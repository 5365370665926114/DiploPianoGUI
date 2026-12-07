import { z } from "zod";
import { idempotencySchema, userIdSchema } from "@/server/auth";
import { ApiError, readJson, route } from "@/server/http";
import { issuePremium } from "@/server/licenses";

export const dynamic = "force-dynamic";

const body = z.object({ user_id: userIdSchema, idempotency_key: idempotencySchema }).strict();

export const POST = route(async (c) => {
  await c.limit("verify-premium:ip", c.ip, 12, 600);
  const { user_id, idempotency_key } = await readJson(c.req, body);
  await c.limit("verify-premium:user", String(user_id), 10, 600);
  const out = await issuePremium({ userId: user_id, idempotencyKey: idempotency_key });
  if (out.kind === "issued") {
    const lic = out.license;
    return {
      verified: true,
      license_key: lic.key,
      key_prefix: lic.keyPrefix,
      plan: lic.plan,
      expires_at: lic.expiresAt?.toISOString() ?? null,
      delivery_expires_at: lic.deliveryExpiresAt.toISOString(),
      replay: lic.replay,
    };
  }
  switch (out.status) {
    case "not_owned":
      return { verified: false, status: "not_owned", message: "Game Pass not found in this account's inventory. Complete the purchase and try again." };
    case "invalid_user":
      throw new ApiError(404, "USER_NOT_FOUND", "Roblox user not found.");
    case "rate_limited":
      throw new ApiError(503, "GAMEPASS_RATE_LIMITED", "Roblox is limiting verification requests. Try again in a minute.", { retryAfter: 60 });
    case "misconfigured":
      throw new ApiError(
        503,
        "PREMIUM_UNAVAILABLE",
        "Premium verification is unavailable (server configuration, or your inventory is private). Nothing was granted.",
      );
    default:
      throw new ApiError(503, "GAMEPASS_UNAVAILABLE", "Could not verify the Game Pass right now. Nothing was granted; try again shortly.", { retryAfter: 30 });
  }
});
