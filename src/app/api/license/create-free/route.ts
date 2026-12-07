import { z } from "zod";
import { idempotencySchema, userIdSchema } from "@/server/auth";
import { readJson, route } from "@/server/http";
import { issueFree } from "@/server/licenses";

export const dynamic = "force-dynamic";

const body = z.object({ user_id: userIdSchema, idempotency_key: idempotencySchema }).strict();

export const POST = route(async (c) => {
  await c.limit("create-free:ip", c.ip, 10, 3600);
  const { user_id, idempotency_key } = await readJson(c.req, body);
  await c.limit("create-free:user", String(user_id), 10, 3600);
  const lic = await issueFree({ userId: user_id, idempotencyKey: idempotency_key });
  return {
    license_key: lic.key, // shown once; only HMAC is stored
    key_prefix: lic.keyPrefix,
    plan: lic.plan,
    expires_at: lic.expiresAt?.toISOString() ?? null,
    delivery_expires_at: lic.deliveryExpiresAt.toISOString(),
    replay: lic.replay,
  };
});
