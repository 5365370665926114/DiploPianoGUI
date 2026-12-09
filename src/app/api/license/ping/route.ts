import { authed } from "@/server/auth";
import { route } from "@/server/http";

export const dynamic = "force-dynamic";

/** Executor heartbeat: refreshes last_seen_at so the admin dashboard can show active clients. */
export const GET = route(async (c) => {
  const auth = await authed(c, 240);
  return { online: true, plan: auth.plan };
});
