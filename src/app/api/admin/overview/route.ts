import { and, count, eq, gt, isNull, or, sql } from "drizzle-orm";
import { db } from "@/db";
import { dailyUsage, licenses, licenseSessions, robloxAccounts, securityEvents } from "@/db/schema";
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
  const [online] = await db.select({ value: count(sql`distinct ${licenses.robloxUserId}`) }).from(licenseSessions)
    .innerJoin(licenses, eq(licenses.id, licenseSessions.licenseId))
    .where(and(isNull(licenseSessions.revokedAt), gt(licenseSessions.expiresAt, now), gt(licenseSessions.lastSeenAt, since), eq(licenses.status, "active"), or(isNull(licenses.expiresAt), gt(licenses.expiresAt, now))));
  const [usage] = await db.select({ value: sql<number>`coalesce(sum(${dailyUsage.playsCount}), 0)` }).from(dailyUsage).where(eq(dailyUsage.usageDate, today));
  const [banned] = await db.select({ value: sql<number>`(SELECT count(*)::int FROM (SELECT DISTINCT ON (roblox_user_id) roblox_user_id, event_type FROM diplo_security_events WHERE roblox_user_id IS NOT NULL AND event_type IN ('admin.user_banned', 'admin.user_unbanned') ORDER BY roblox_user_id, created_at DESC) latest WHERE event_type = 'admin.user_banned')` }).from(securityEvents);
  return {
    total_users: accounts.value, banned_users: Number(banned.value ?? 0), active_licenses: active.value,
    premium_licenses: premium.value, free_licenses: free.value,
    online_now: online.value, plays_today: Number(usage.value ?? 0),
    generated_at: now.toISOString(),
  };
});
