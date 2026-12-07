import { and, desc, eq, like, type SQL } from "drizzle-orm";
import { z } from "zod";
import { db } from "@/db";
import { securityEvents } from "@/db/schema";
import { requireAdmin } from "@/server/admin";
import { readQuery, route } from "@/server/http";

export const dynamic = "force-dynamic";

const query = z
  .object({
    type: z.string().regex(/^[a-z_.]{1,48}$/).optional(),
    user_id: z.coerce.number().int().positive().optional(),
    limit: z.coerce.number().int().min(1).max(200).default(50),
  })
  .strict();

export const GET = route(async (c) => {
  await requireAdmin(c.req, "viewer");
  const q = readQuery(c.req, query);
  const conds: SQL[] = [];
  if (q.type) conds.push(like(securityEvents.eventType, `${q.type}%`));
  if (q.user_id) conds.push(eq(securityEvents.robloxUserId, q.user_id));
  const rows = await db
    .select()
    .from(securityEvents)
    .where(and(...conds))
    .orderBy(desc(securityEvents.createdAt))
    .limit(q.limit);
  return { items: rows };
});
