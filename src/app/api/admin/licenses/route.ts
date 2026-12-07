import { and, desc, eq, type SQL } from "drizzle-orm";
import { z } from "zod";
import { db } from "@/db";
import { licenses } from "@/db/schema";
import { requireAdmin } from "@/server/admin";
import { readJson, readQuery, route } from "@/server/http";
import { logEvent, revokeLicense } from "@/server/licenses";

export const dynamic = "force-dynamic";

const query = z
  .object({
    status: z.enum(["active", "revoked"]).optional(),
    plan: z.enum(["free", "premium"]).optional(),
    user_id: z.coerce.number().int().positive().optional(),
    page: z.coerce.number().int().min(1).max(10_000).default(1),
  })
  .strict();

/** Never returns key material: only the non-secret prefix. */
export const GET = route(async (c) => {
  await requireAdmin(c.req, "viewer");
  const q = readQuery(c.req, query);
  const conds: SQL[] = [];
  if (q.status) conds.push(eq(licenses.status, q.status));
  if (q.plan) conds.push(eq(licenses.plan, q.plan));
  if (q.user_id) conds.push(eq(licenses.robloxUserId, q.user_id));
  const rows = await db
    .select({
      id: licenses.id,
      user_id: licenses.robloxUserId,
      key_prefix: licenses.keyPrefix,
      plan: licenses.plan,
      status: licenses.status,
      identity_proof: licenses.identityProof,
      created_at: licenses.createdAt,
      expires_at: licenses.expiresAt,
      last_verified_at: licenses.lastVerifiedAt,
      revoked_at: licenses.revokedAt,
      revocation_reason: licenses.revocationReason,
    })
    .from(licenses)
    .where(and(...conds))
    .orderBy(desc(licenses.createdAt))
    .limit(25)
    .offset((q.page - 1) * 25);
  return { items: rows, page: q.page };
});

const revoke = z.object({ license_id: z.string().uuid(), reason: z.string().trim().min(3).max(200), confirm: z.literal(true) }).strict();

export const POST = route(async (c) => {
  const admin = await requireAdmin(c.req, "admin");
  const b = await readJson(c.req, revoke);
  const done = await revokeLicense(b.license_id, b.reason);
  await logEvent("admin.license_revoked", { licenseId: b.license_id, metadata: { admin: admin.username, reason: b.reason, changed: done } });
  return { revoked: done };
});
