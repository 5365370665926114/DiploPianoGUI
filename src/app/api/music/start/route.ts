import { z } from "zod";
import { authed, idempotencySchema } from "@/server/auth";
import { readJson, route } from "@/server/http";
import { confirmStart } from "@/server/music";

export const dynamic = "force-dynamic";

const body = z.object({ ticket_id: z.string().uuid(), idempotency_key: idempotencySchema }).strict();

export const POST = route(async (c) => {
  const ctx = await authed(c, 60);
  const { ticket_id, idempotency_key } = await readJson(c.req, body);
  return confirmStart(ctx, ticket_id, idempotency_key);
});
