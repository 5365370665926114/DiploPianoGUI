import { desc, eq } from "drizzle-orm";
import { z } from "zod";
import { db } from "@/db";
import { songs } from "@/db/schema";
import { requireAdmin } from "@/server/admin";
import { readJson, route } from "@/server/http";
import { logEvent } from "@/server/licenses";
import { ensureSongMetadataColumns, songIdSchema } from "@/server/music";

export const dynamic = "force-dynamic";

export const GET = route(async (c) => {
  await requireAdmin(c.req, "viewer");
  await ensureSongMetadataColumns();
  const rows = await db
    .select({
      id: songs.id,
      title: songs.title,
      artist: songs.artist,
      category: songs.category,
      catalog_type: songs.catalogType,
      payload_format: songs.payloadFormat,
      cover_url: songs.coverUrl,
      bpm: songs.bpm,
      source_url: songs.sourceUrl,
      is_active: songs.isActive,
      updated_at: songs.updatedAt,
    })
    .from(songs)
    .orderBy(desc(songs.updatedAt))
    .limit(200);
  return { items: rows };
});

const upsert = z
  .object({
    id: songIdSchema,
    title: z.string().trim().min(1).max(120),
    artist: z.string().trim().max(120).nullable().optional(),
    category: z.string().trim().regex(/^[\p{L}\p{N} _.-]{1,32}$/u).nullable().optional(),
    catalog_type: z.enum(["official", "community"]),
    /** Opaque payload in the ORIGINAL piano engine format; stored as-is. */
    song_payload: z.string().min(1).max(1_500_000),
    payload_format: z.string().trim().regex(/^[A-Za-z0-9_.-]{1,32}$/).default("original"),
    cover_url: z.string().url().max(300).startsWith("https://").nullable().optional(),
    bpm: z.number().int().min(20).max(300).nullable().optional(),
    source_url: z.string().url().max(400).startsWith("https://").nullable().optional(),
    is_active: z.boolean().default(true),
  })
  .strict();

export const POST = route(async (c) => {
  const admin = await requireAdmin(c.req, "admin");
  await ensureSongMetadataColumns();
  const b = await readJson(c.req, upsert, 2_000_000);
  const values = {
    id: b.id,
    title: b.title,
    artist: b.artist ?? null,
    category: b.category ?? null,
    catalogType: b.catalog_type,
    songPayload: b.song_payload,
    payloadFormat: b.payload_format,
    coverUrl: b.cover_url ?? null,
    bpm: b.bpm ?? null,
    sourceUrl: b.source_url ?? null,
    isActive: b.is_active,
    updatedAt: new Date(),
  };
  await db.insert(songs).values(values).onConflictDoUpdate({ target: songs.id, set: values });
  await logEvent("admin.song_upserted", { metadata: { admin: admin.username, song_id: b.id, catalog: b.catalog_type } });
  return { id: b.id };
});

export const DELETE = route(async (c) => {
  const admin = await requireAdmin(c.req, "admin");
  const id = songIdSchema.parse(new URL(c.req.url).searchParams.get("id"));
  await db.update(songs).set({ isActive: false, updatedAt: new Date() }).where(eq(songs.id, id));
  await logEvent("admin.song_deactivated", { metadata: { admin: admin.username, song_id: id } });
  return { id, is_active: false };
});
