import { eq } from "drizzle-orm";
import { z } from "zod";
import { db } from "@/db";
import { robloxAccounts } from "@/db/schema";
import { userIdSchema } from "@/server/auth";
import { ApiError, readJson, route } from "@/server/http";
import { createChallenge } from "@/server/identity";
import { logEvent } from "@/server/licenses";

export const dynamic = "force-dynamic";

const body = z.object({ user_id: userIdSchema }).strict();

export const POST = route(async (c) => {
  await c.limit("chal-create:ip", c.ip, 15, 600);
  const { user_id } = await readJson(c.req, body);
  await c.limit("chal-create:user", String(user_id), 6, 3600);
  const [acc] = await db.select({ id: robloxAccounts.id }).from(robloxAccounts).where(eq(robloxAccounts.robloxUserId, user_id)).limit(1);
  if (!acc) throw new ApiError(404, "ACCOUNT_NOT_FOUND", "Look up the Roblox account first.");
  const ch = await createChallenge(user_id);
  await logEvent("identity.challenge_created", { userId: user_id });
  return { nonce: ch.nonce, expires_at: ch.expiresAt.toISOString() };
});
