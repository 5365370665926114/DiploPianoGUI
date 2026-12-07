import { z } from "zod";
import { userIdSchema } from "@/server/auth";
import { hashLicenseKey } from "@/server/crypto";
import { readJson, route } from "@/server/http";
import { validateLicense } from "@/server/licenses";

export const dynamic = "force-dynamic";

const body = z.object({ license_key: z.string().trim().min(20).max(120), user_id: userIdSchema }).strict();

export const POST = route(async (c) => {
  await c.limit("validate:ip", c.ip, 30, 600);
  const { license_key, user_id } = await readJson(c.req, body);
  await c.limit("validate:user", String(user_id), 40, 600);
  await c.limit("validate:key", hashLicenseKey(license_key), 30, 600);
  const s = await validateLicense({ key: license_key, declaredUserId: user_id });
  return {
    token: s.token,
    expires_at: s.expiresAt.toISOString(),
    plan: s.plan,
    license: { prefix: s.licensePrefix, expires_at: s.licenseExpiresAt?.toISOString() ?? null },
    permissions: {
      community: s.permissions.community,
      daily_play_limit: s.permissions.dailyPlayLimit,
      history_limit: s.permissions.historyLimit,
      favorites_limit: s.permissions.favoritesLimit,
    },
    usage: s.usage,
    server_time: s.serverTime.toISOString(),
  };
});
