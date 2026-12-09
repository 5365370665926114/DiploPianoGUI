import { z } from "zod";
import { requireAdmin } from "@/server/admin";
import { readJson, route } from "@/server/http";
import { issueAdminLicense, logEvent } from "@/server/licenses";

export const dynamic = "force-dynamic";

const body = z.object({
  user_id: z.number().int().positive().max(9_999_999_999_999),
  plan: z.enum(["free", "premium"]),
}).strict();

export const POST = route(async (c) => {
  const admin = await requireAdmin(c.req, "admin");
  await c.limit("admin-key-issue", admin.id, 30, 3600);
  const input = await readJson(c.req, body);
  const issued = await issueAdminLicense({ userId: input.user_id, plan: input.plan });
  await logEvent("admin.key_generated", {
    userId: input.user_id, licenseId: issued.licenseId,
    metadata: { admin: admin.username, plan: input.plan },
  });
  // The full key is returned only in this issuance response.
  return {
    key: issued.key, prefix: issued.keyPrefix, plan: issued.plan,
    expires_at: issued.expiresAt?.toISOString() ?? null,
    license_id: issued.licenseId,
  };
});
