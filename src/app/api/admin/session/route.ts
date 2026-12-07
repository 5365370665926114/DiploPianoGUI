import { requireAdmin } from "@/server/admin";
import { route } from "@/server/http";

export const dynamic = "force-dynamic";

export const GET = route(async (c) => {
  const a = await requireAdmin(c.req);
  return { username: a.username, role: a.role };
});
