import { z } from "zod";
import { authed } from "@/server/auth";
import { readJson, route } from "@/server/http";
import { authorizePlay, songIdSchema } from "@/server/music";

export const dynamic = "force-dynamic";

const body = z.object({ song_id: songIdSchema }).strict();

export const POST = route(async (c) => {
  const ctx = await authed(c, 60);
  const { song_id } = await readJson(c.req, body);
  return authorizePlay(ctx, song_id);
});
