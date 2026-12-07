import { authed } from "@/server/auth";
import { readQuery, route } from "@/server/http";
import { catalogQuerySchema, listCatalog } from "@/server/music";

export const dynamic = "force-dynamic";

export const GET = route(async (c) => {
  const ctx = await authed(c);
  const q = readQuery(c.req, catalogQuerySchema);
  return listCatalog(ctx, q);
});
