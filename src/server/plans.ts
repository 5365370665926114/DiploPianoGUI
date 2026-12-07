import { eq } from "drizzle-orm";
import { db } from "@/db";
import { planSettings } from "@/db/schema";
import { planDefaults, usageTimezone, type Plan, type PlanLimits } from "./config";

/** Defaults from env, with admin overrides from diplo_plan_settings (null column = use default). */
export async function getPlanLimits(plan: Plan): Promise<PlanLimits> {
  const base = planDefaults(plan);
  const [row] = await db.select().from(planSettings).where(eq(planSettings.plan, plan)).limit(1);
  if (!row) return base;
  return {
    ...base,
    dailyPlayLimit: row.dailyPlayLimit ?? base.dailyPlayLimit,
    historyLimit: row.historyLimit ?? base.historyLimit,
    favoritesLimit: row.favoritesLimit ?? base.favoritesLimit,
  };
}

/** YYYY-MM-DD in the usage timezone (server clock only; the client date is never trusted). */
export function usageDate(now: Date = new Date()): string {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: usageTimezone(),
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(now);
  const get = (t: string) => parts.find((p) => p.type === t)?.value ?? "";
  return `${get("year")}-${get("month")}-${get("day")}`;
}
