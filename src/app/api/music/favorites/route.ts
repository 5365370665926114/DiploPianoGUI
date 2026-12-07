import { z } from "zod";
import { authed } from "@/server/auth";
import { readJson, route } from "@/server/http";
import { addFavorite, listFavorites, removeFavorite, songIdSchema } from "@/server/music";

export const dynamic = "force-dynamic";

const body = z.object({ song_id: songIdSchema }).strict();

export const GET = route(async (c) => {
  const ctx = await authed(c);
  return listFavorites(ctx);
});

export const POST = route(async (c) => {
  const ctx = await authed(c, 60);
  const { song_id } = await readJson(c.req, body);
  return addFavorite(ctx, song_id);
});

export const DELETE = route(async (c) => {
  const ctx = await authed(c, 60);
  const fromQuery = new URL(c.req.url).searchParams.get("song_id");
  const songId = fromQuery !== null ? songIdSchema.parse(fromQuery) : (await readJson(c.req, body)).song_id;
  return removeFavorite(ctx, songId);
});
