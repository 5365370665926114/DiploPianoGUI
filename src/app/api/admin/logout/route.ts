import { adminCookieHeader } from "@/server/admin";
import { ok, route } from "@/server/http";

export const dynamic = "force-dynamic";

export const POST = route(async () => {
  const res = ok({ logged_out: true });
  res.headers.append("Set-Cookie", adminCookieHeader(null));
  return res;
});
