import { z } from "zod";
import { readJson, route } from "@/server/http";
import { acknowledgeKey } from "@/server/licenses";

export const dynamic = "force-dynamic";

const body = z.object({ license_key: z.string().trim().min(20).max(120) }).strict();

export const POST = route(async (c) => {
  await c.limit("ack:ip", c.ip, 20, 600);
  const { license_key } = await readJson(c.req, body);
  const done = await acknowledgeKey(license_key);
  // same response either way: do not reveal whether a key exists
  return { acknowledged: true, processed: done };
});
