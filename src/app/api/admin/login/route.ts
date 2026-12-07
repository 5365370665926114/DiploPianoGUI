import { z } from "zod";
import { adminCookieHeader, adminLogin } from "@/server/admin";
import { ok, readJson, route } from "@/server/http";

export const dynamic = "force-dynamic";

const body = z.object({ username: z.string().trim().min(3).max(40), password: z.string().min(8).max(200), totp: z.string().regex(/^[0-9]{6}$/) }).strict();

export const POST = route(async (c) => {
  await c.limit("admin-login:ip", c.ip, 10, 900);
  const { username, password, totp } = await readJson(c.req, body);
  await c.limit("admin-login:user", username.toLowerCase(), 8, 900);
  const { cookie, admin } = await adminLogin(username, password, totp);
  const res = ok({ username: admin.username, role: admin.role });
  res.headers.append("Set-Cookie", adminCookieHeader(cookie));
  return res;
});
