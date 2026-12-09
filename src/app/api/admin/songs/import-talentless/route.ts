import { sql } from "drizzle-orm";
import { db } from "@/db";
import { songs } from "@/db/schema";
import { requireAdmin } from "@/server/admin";
import { route } from "@/server/http";
import { ensureSongMetadataColumns, logEvent } from "@/server/music-admin";

export const dynamic = "force-dynamic";

const TALENTLESS_SONGS = [
  { id: "talentless-golden-hour", title: "Golden Hour", artist: "JVKE", category: "beautiful", slug: "GOLDEN_HOUR", bpm: 94 },
  { id: "talentless-young-girl-a", title: "Young Girl A", artist: "Siinamota", category: "anime jpop", slug: "YOUNG_GIRL_A", bpm: 130 },
  { id: "talentless-moonlight-sonata-3", title: "Moonlight Sonata - Third Movement", artist: "Ludwig van Beethoven", category: "classical", slug: "WHAT_THE_FUCKK", bpm: 163 },
  { id: "talentless-undertale", title: "Undertale", artist: "Toby Fox", category: "video games", slug: "UNDERTALE", bpm: 100 },
  { id: "talentless-turkish-march", title: "Turkish March", artist: "Wolfgang Amadeus Mozart", category: "classical", slug: "TURKISH", bpm: 92 },
  { id: "talentless-unravel-animenz", title: "Unravel (Animenz Arrangement)", artist: "TK / Animenz", category: "epic", slug: "UNRAVEL_EPIC", bpm: 132 },
  { id: "talentless-snowfall", title: "Snowfall", artist: "oneheart", category: "beautiful", slug: "SNOWFALL", bpm: 96 },
  { id: "talentless-bohemian-rhapsody", title: "Bohemian Rhapsody", artist: "Queen", category: "rock", slug: "BOHEMIAN_RHAPSODY", bpm: 80 },
  { id: "talentless-renai-circulation", title: "Renai Circulation", artist: "Kana Hanazawa", category: "anime jpop", slug: "RENAI_CIRCULATION", bpm: 120 },
  { id: "talentless-we-not-like-you", title: "We Not Like You", artist: "Nettspend", category: "pop hiphop", slug: "WE_NOT_LIKE_U", bpm: 155 },
  { id: "talentless-flight-man-of-steel", title: "Flight (Man of Steel)", artist: "Hans Zimmer", category: "movies tv", slug: "FLIGHT", bpm: 80 },
] as const;

export const POST = route(async (c) => {
  const admin = await requireAdmin(c.req, "admin");
  await db.execute(sql`ALTER TABLE public.diplo_songs
    ADD COLUMN IF NOT EXISTS bpm integer,
    ADD COLUMN IF NOT EXISTS source_url text`);
  await db.transaction(async (tx) => {
    for (const song of TALENTLESS_SONGS) {
      const sourceUrl = `https://hellohellohell0.com/talentless-raw/SONGS/${song.slug}`;
      await tx.insert(songs).values({
        id: song.id,
        title: song.title,
        artist: song.artist,
        category: song.category,
        catalogType: "community",
        songPayload: song.slug,
        payloadFormat: "talentless_remote_v1",
        bpm: song.bpm,
        sourceUrl,
        isActive: true,
        updatedAt: new Date(),
      }).onConflictDoUpdate({
        target: songs.id,
        set: {
          title: song.title,
          artist: song.artist,
          category: song.category,
          catalogType: "community",
          songPayload: song.slug,
          payloadFormat: "talentless_remote_v1",
          bpm: song.bpm,
          sourceUrl,
          isActive: true,
          updatedAt: new Date(),
        },
      });
    }
  });
  await logEvent("admin.talentless_catalog_imported", {
    metadata: { admin: admin.username, count: TALENTLESS_SONGS.length, credit: "hellohellohell012321 / TALENTLESS" },
  });
  return { imported: TALENTLESS_SONGS.length, source: "TALENTLESS", credit: "hellohellohell012321" };
});
