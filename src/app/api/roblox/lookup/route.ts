import { z } from "zod";
import { readJson, route } from "@/server/http";
import { lookupUsername } from "@/server/roblox";

export const dynamic = "force-dynamic";

const body = z.object({ username: z.string().trim().min(3).max(20) }).strict();

export const POST = route(async (c) => {
  await c.limit("lookup:ip", c.ip, 20, 60);
  const { username } = await readJson(c.req, body);
  const p = await lookupUsername(username);
  return { user_id: p.userId, username: p.username, display_name: p.displayName, avatar_url: p.avatarUrl };
});
