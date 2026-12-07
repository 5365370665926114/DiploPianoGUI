import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import path from "node:path";
import { env } from "@/server/config";
import { route } from "@/server/http";

export const dynamic = "force-dynamic";

/**
 * Serves the executor bundle as a FILE DOWNLOAD (the user pastes/executes it manually).
 * The client never fetches or evaluates remote code at runtime. The only edit made
 * here is substituting this portal's own URL for the build-time placeholder.
 */
export const GET = route(async (c) => {
  const file = path.join(process.cwd(), "executor", "dist", "DiploPianoGUI.lua");
  const raw = await readFile(file, "utf8");
  // Prefer the configured site URL; otherwise derive the public origin from the proxy headers.
  const host = c.req.headers.get("x-forwarded-host") ?? c.req.headers.get("host");
  const proto = c.req.headers.get("x-forwarded-proto") ?? "https";
  const derived = host && /^[A-Za-z0-9.-]+(:\d+)?$/.test(host) ? `${proto === "http" ? "http" : "https"}://${host}` : new URL(c.req.url).origin;
  const base = (env("NEXT_PUBLIC_SITE_URL") ?? derived).replace(/\/+$/, "");
  const body = raw.split("__DIPLO_API_BASE__").join(base);
  return new Response(body, {
    headers: {
      "Content-Type": "text/plain; charset=utf-8",
      "Content-Disposition": 'attachment; filename="DiploPianoGUI.lua"',
      "X-Content-SHA256": createHash("sha256").update(body).digest("hex"),
      "Cache-Control": "no-store",
      "X-Content-Type-Options": "nosniff",
    },
  });
});
