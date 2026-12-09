import { and, count, eq, gt, isNull, or, sql } from "drizzle-orm";
import { db } from "@/db";
import { dailyUsage, licenses, licenseSessions, robloxAccounts } from "@/db/schema";
import { requireAdmin } from "@/server/admin";
import { route } from "@/server/http";
import { usageDate } from "@/server/plans";

export const dynamic = "force-dynamic";

export const GET = route(async (c) => {
  await requireAdmin(c.req, "viewer");
  const now = new Date();
  const since = new Date(now.getTime() - 2 * 60 * 1000);
  const today = usageDate(now);
  const [accounts] = await db.select({ value: count() }).from(robloxAccounts);
  const [active] = await db.select({ value: count() }).from(licenses).where(and(eq(licenses.status, "active"), or(isNull(licenses.expiresAt), gt(licenses.expiresAt, now))));
  const [premium] = await db.select({ value: count() }).from(licenses).where(and(eq(licenses.status, "active"), eq(licenses.plan, "premium"), or(isNull(licenses.expiresAt), gt(licenses.expiresAt, now))));
  const [free] = await db.select({ value: count() }).from(licenses).where(and(eq(licenses.status, "active"), eq(licenses.plan, "free"), or(isNull(licenses.expiresAt), gt(licenses.expiresAt, now))));
  const [online] = await db.select({ value: count(sql`distinct ${licenseSessions.licenseId}`) }).from(licenseSessions)
    .where(and(isNull(licenseSessions.revokedAt), gt(licenseSessions.expiresAt, now), gt(licenseSessions.lastSeenAt, since)));
  const [usage] = await db.select({ value: sql<number>`coalesce(sum(${dailyUsage.playsCount}), 0)` }).from(dailyUsage).where(eq(dailyUsage.usageDate, today));
  return {
    total_users: accounts.value, active_licenses: active.value,
    premium_licenses: premium.value, free_licenses: free.value,
    online_now: online.value, plays_today: Number(usage.value ?? 0),
    generated_at: now.toISOString(),
  };
});
