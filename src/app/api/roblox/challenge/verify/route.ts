import { z } from "zod";
import { userIdSchema } from "@/server/auth";
import { readJson, route } from "@/server/http";
import { verifyChallenge } from "@/server/identity";
import { logEvent } from "@/server/licenses";

export const dynamic = "force-dynamic";

const body = z.object({ user_id: userIdSchema, nonce: z.string().min(10).max(40) }).strict();

export const POST = route(async (c) => {
  await c.limit("chal-verify:ip", c.ip, 40, 600);
  const { user_id, nonce } = await readJson(c.req, body);
  await c.limit("chal-verify:user", String(user_id), 25, 600);
  const r = await verifyChallenge(user_id, nonce.trim().toUpperCase());
  await logEvent("identity.verified", { userId: user_id, metadata: { method: "profile_challenge" } });
  return { verified: true, verified_at: r.verifiedAt.toISOString() };
});
