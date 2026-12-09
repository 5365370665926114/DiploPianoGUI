import { and, desc, eq, gt, isNull, or } from "drizzle-orm";
import { z } from "zod";
import { db } from "@/db";
import { licenses, licenseSessions, robloxAccounts } from "@/db/schema";
import { requireAdmin } from "@/server/admin";
import { readJson, readQuery, route } from "@/server/http";
import { isUserBanned, logEvent, revokeLicense } from "@/server/licenses";

export const dynamic = "force-dynamic";

const query = z.object({
  user_id: z.coerce.number().int().positive().optional(),
  search: z.string().trim().max(40).optional(),
}).strict();

export const GET = route(async (c) => {
  await requireAdmin(c.req, "viewer");
  const q = readQuery(c.req, query);
  const accounts = await db.select().from(robloxAccounts)
    .where(q.user_id ? eq(robloxAccounts.robloxUserId, q.user_id) : undefined)
    .orderBy(desc(robloxAccounts.createdAt)).limit(100);
  const items = await Promise.all(accounts.map(async (account) => {
    const [license] = await db.select({
      id: licenses.id, plan: licenses.plan, status: licenses.status,
      key_prefix: licenses.keyPrefix, expires_at: licenses.expiresAt,
      last_verified_at: licenses.lastVerifiedAt, created_at: licenses.createdAt,
    }).from(licenses).where(eq(licenses.robloxUserId, account.robloxUserId))
      .orderBy(desc(licenses.createdAt)).limit(1);
    const now = new Date();
    const [session] = await db.select({ id: licenseSessions.id }).from(licenseSessions)
      .innerJoin(licenses, eq(licenses.id, licenseSessions.licenseId))
      .where(and(
        eq(licenses.robloxUserId, account.robloxUserId), eq(licenses.status, "active"),
        isNull(licenseSessions.revokedAt), gt(licenseSessions.expiresAt, now),
        gt(licenseSessions.lastSeenAt, new Date(now.getTime() - 2 * 60 * 1000)),
        or(isNull(licenses.expiresAt), gt(licenses.expiresAt, now)),
      )).limit(1);
    return {
      user_id: account.robloxUserId, username: account.username,
      display_name: account.displayName, avatar_url: account.avatarUrl,
      created_at: account.createdAt, banned: await isUserBanned(account.robloxUserId),
      online: Boolean(session), license: license ?? null,
    };
  }));
  const needle = q.search?.toLowerCase();
  return { items: needle ? items.filter(x => x.username.toLowerCase().includes(needle) || x.display_name.toLowerCase().includes(needle) || String(x.user_id).includes(needle)) : items };
});

const actionBody = z.object({
  action: z.enum(["ban", "unban"]),
  user_id: z.number().int().positive().max(9_999_999_999_999),
  reason: z.string().trim().min(3).max(200).optional(),
}).strict();

export const POST = route(async (c) => {
  const admin = await requireAdmin(c.req, "admin");
  const b = await readJson(c.req, actionBody);
  if (b.action === "ban") {
    await logEvent("admin.user_banned", {
      userId: b.user_id, metadata: { admin: admin.username, reason: b.reason ?? "Sem motivo informado" },
    });
    const rows = await db.select({ id: licenses.id }).from(licenses)
      .where(and(eq(licenses.robloxUserId, b.user_id), eq(licenses.status, "active")));
    for (const row of rows) await revokeLicense(row.id, "user_banned");
  } else {
    await logEvent("admin.user_unbanned", {
      userId: b.user_id, metadata: { admin: admin.username, reason: b.reason ?? "Desbanimento administrativo" },
    });
  }
  return { success: true, action: b.action, user_id: b.user_id };
});
