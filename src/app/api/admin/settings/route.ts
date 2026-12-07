import { z } from "zod";
import { db } from "@/db";
import { planSettings } from "@/db/schema";
import { requireAdmin } from "@/server/admin";
import { readJson, route } from "@/server/http";
import { logEvent } from "@/server/licenses";
import { getPlanLimits } from "@/server/plans";

export const dynamic = "force-dynamic";

export const GET = route(async (c) => {
  await requireAdmin(c.req, "viewer");
  return { free: await getPlanLimits("free"), premium: await getPlanLimits("premium") };
});

const body = z
  .object({
    plan: z.enum(["free", "premium"]),
    daily_play_limit: z.number().int().min(1).max(100000).nullable().optional(),
    history_limit: z.number().int().min(1).max(1000).nullable().optional(),
    favorites_limit: z.number().int().min(1).max(5000).nullable().optional(),
  })
  .strict();

/** null / omitted = fall back to the environment default. Owner only. */
export const POST = route(async (c) => {
  const admin = await requireAdmin(c.req, "owner");
  const b = await readJson(c.req, body);
  const values = {
    plan: b.plan,
    dailyPlayLimit: b.daily_play_limit ?? null,
    historyLimit: b.history_limit ?? null,
    favoritesLimit: b.favorites_limit ?? null,
    updatedAt: new Date(),
  };
  await db.insert(planSettings).values(values).onConflictDoUpdate({ target: planSettings.plan, set: values });
  await logEvent("admin.settings_changed", { metadata: { admin: admin.username, ...b } });
  return { saved: true, limits: await getPlanLimits(b.plan) };
});
