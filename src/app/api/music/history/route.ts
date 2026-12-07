import { z } from "zod";
import { authed } from "@/server/auth";
import { readJson, route } from "@/server/http";
import { clearHistory, listHistory } from "@/server/music";
import { logEvent } from "@/server/licenses";

export const dynamic = "force-dynamic";

export const GET = route(async (c) => {
  const ctx = await authed(c);
  return listHistory(ctx);
});

const del = z.object({ confirm: z.literal(true) }).strict();

export const DELETE = route(async (c) => {
  const ctx = await authed(c, 20);
  await readJson(c.req, del);
  const r = await clearHistory(ctx);
  await logEvent("history.cleared", { userId: ctx.userId, licenseId: ctx.licenseId, metadata: { deleted: r.deleted } });
  return r;
});
