import { and, asc, desc, eq, inArray, lt, sql, type SQL } from "drizzle-orm";
import { z } from "zod";
import { db } from "@/db";
import { dailyUsage, favorites, playHistory, playTickets, songs } from "@/db/schema";
import { TIMINGS } from "./config";
import { hmacHex } from "./crypto";
import { ApiError } from "./http";
import { type AuthContext } from "./licenses";
import { getPlanLimits, usageDate } from "./plans";
import { fetchTalentlessPayload } from "./talentless";

export const songIdSchema = z.string().regex(/^[A-Za-z0-9_.:-]{1,64}$/, "Invalid song id");

export const catalogQuerySchema = z
  .object({
    q: z.string().trim().max(64).optional(),
    category: z.string().trim().regex(/^[\p{L}\p{N} _.-]{1,32}$/u).optional(),
    catalog: z.enum(["official", "community", "all"]).default("all"),
    sort: z.enum(["title", "artist", "recent"]).default("title"),
    order: z.enum(["asc", "desc"]).default("asc"),
    page: z.coerce.number().int().min(1).max(10_000).default(1),
    page_size: z.coerce.number().int().min(1).max(50).default(20),
  })
  .strict();
export type CatalogQuery = z.infer<typeof catalogQuerySchema>;

const escapeLike = (s: string) => s.replace(/[\\%_]/g, (c) => `\\${c}`);

let songMetadataSchemaReady: Promise<void> | null = null;
export async function ensureSongMetadataColumns() {
  if (!songMetadataSchemaReady) {
    songMetadataSchemaReady = db.execute(sql`ALTER TABLE public.diplo_songs
      ADD COLUMN IF NOT EXISTS bpm integer,
      ADD COLUMN IF NOT EXISTS source_url text`)
      .then(() => undefined)
      .catch((error) => { songMetadataSchemaReady = null; throw error; });
  }
  await songMetadataSchemaReady;
}

/** Catalog types the license is allowed to see. Enforced in SQL, not hidden in the client. */
async function allowedCatalogs(ctx: AuthContext): Promise<("official" | "community")[]> {
  const limits = await getPlanLimits(ctx.plan);
  return limits.communityAccess ? ["official", "community"] : ["official"];
}

export interface SongSummary {
  id: string;
  title: string;
  artist: string | null;
  category: string | null;
  catalog: string;
  cover_url: string | null;
  bpm: number | null;
  source_url: string | null;
  source: string | null;
  favorite: boolean;
}

export async function listCatalog(ctx: AuthContext, query: CatalogQuery) {
  await ensureSongMetadataColumns();
  const allowed = await allowedCatalogs(ctx);
  if (query.catalog === "community" && !allowed.includes("community")) {
    throw new ApiError(403, "PLAN_REQUIRED", "The community library requires the PREMIUM plan.");
  }
  const catalogs = query.catalog === "all" ? allowed : [query.catalog];
  const conds: SQL[] = [eq(songs.isActive, true), inArray(songs.catalogType, catalogs)];
  if (query.q) {
    const like = `%${escapeLike(query.q)}%`;
    conds.push(sql`(${songs.title} ILIKE ${like} OR coalesce(${songs.artist}, '') ILIKE ${like})`);
  }
  if (query.category) conds.push(eq(songs.category, query.category));
  const where = and(...conds);

  const sortCol = query.sort === "artist" ? songs.artist : query.sort === "recent" ? songs.createdAt : songs.title;
  const dir = query.order === "desc" ? desc : asc;

  const [{ total }] = await db.select({ total: sql<number>`count(*)::int` }).from(songs).where(where);
  const rows = await db
    .select({
      id: songs.id,
      title: songs.title,
      artist: songs.artist,
      category: songs.category,
      catalog: songs.catalogType,
      cover_url: songs.coverUrl,
      bpm: songs.bpm,
      source_url: songs.sourceUrl,
      fav: sql<boolean>`EXISTS (SELECT 1 FROM diplo_favorites f WHERE f.song_id = diplo_songs.id AND f.roblox_user_id = ${ctx.userId})`,
    })
    .from(songs)
    .where(where)
    .orderBy(dir(sortCol), asc(songs.id))
    .limit(query.page_size)
    .offset((query.page - 1) * query.page_size);

  const cats = await db
    .selectDistinct({ category: songs.category })
    .from(songs)
    .where(and(eq(songs.isActive, true), inArray(songs.catalogType, allowed)))
    .orderBy(asc(songs.category));

  const items: SongSummary[] = rows.map((r) => ({ id: r.id, title: r.title, artist: r.artist, category: r.category, catalog: r.catalog, cover_url: r.cover_url, bpm: r.bpm, source_url: r.source_url, source: r.source_url?.includes("hellohellohell0.com/talentless-raw/") ? "TALENTLESS" : null, favorite: Boolean(r.fav) }));
  return {
    items,
    page: query.page,
    page_size: query.page_size,
    total,
    categories: cats.map((c) => c.category).filter((c): c is string => Boolean(c)),
  };
}

/* ------------------------------------------------------------------ */
/* Play tickets & quota                                                */
/* ------------------------------------------------------------------ */

export async function authorizePlay(ctx: AuthContext, songId: string, now = new Date()) {
  await ensureSongMetadataColumns();
  const [song] = await db.select().from(songs).where(and(eq(songs.id, songId), eq(songs.isActive, true))).limit(1);
  if (!song) throw new ApiError(404, "SONG_NOT_FOUND", "Song not found.");
  const allowed = await allowedCatalogs(ctx);
  if (!allowed.includes(song.catalogType as "official" | "community")) {
    throw new ApiError(403, "PLAN_REQUIRED", "This song is only available on the PREMIUM plan.");
  }
  const limits = await getPlanLimits(ctx.plan);
  const date = usageDate(now);
  if (limits.dailyPlayLimit !== null) {
    const [u] = await db
      .select({ n: dailyUsage.playsCount })
      .from(dailyUsage)
      .where(and(eq(dailyUsage.robloxUserId, ctx.userId), eq(dailyUsage.usageDate, date)))
      .limit(1);
    if ((u?.n ?? 0) >= limits.dailyPlayLimit) {
      throw new ApiError(429, "DAILY_LIMIT_REACHED", `Daily limit of ${limits.dailyPlayLimit} plays reached. It resets at midnight (Sao Paulo time).`);
    }
  }
  let payload = song.songPayload;
  let payloadFormat = song.payloadFormat;
  let bpm = song.bpm;
  let sourceUrl = song.sourceUrl;
  if (song.payloadFormat === "talentless_remote_v1") {
    const loaded = await fetchTalentlessPayload(song.songPayload, song.bpm ?? 100);
    payload = loaded.payload;
    payloadFormat = loaded.payload_format;
    bpm = loaded.bpm;
    sourceUrl = loaded.source_url;
  }

  // housekeeping: drop stale, never-started tickets
  await db.delete(playTickets).where(and(eq(playTickets.status, "issued"), lt(playTickets.expiresAt, new Date(now.getTime() - 3600_000))));
  const expiresAt = new Date(now.getTime() + TIMINGS.playTicketTtlSeconds * 1000);
  const [ticket] = await db
    .insert(playTickets)
    .values({ licenseId: ctx.licenseId, robloxUserId: ctx.userId, songId: song.id, expiresAt, createdAt: now })
    .returning({ id: playTickets.id });
  return {
    ticket_id: ticket.id,
    expires_at: expiresAt.toISOString(),
    song: {
      id: song.id,
      title: song.title,
      artist: song.artist,
      category: song.category,
      cover_url: song.coverUrl,
      payload_format: payloadFormat,
      payload,
      bpm,
      source_url: sourceUrl,
    },
  };
}

/**
 * Confirms that playback started. Counts at most once per ticket, atomically.
 * NOTE: the confirmation comes from the (untrusted) executor client; see THREAT_MODEL.md.
 */
export async function confirmStart(ctx: AuthContext, ticketId: string, idempotencyKey: string, now = new Date()) {
  const idemHash = hmacHex("play-start", `${ticketId}:${idempotencyKey}`);
  const limits = await getPlanLimits(ctx.plan);
  const date = usageDate(now);
  return db.transaction(async (tx) => {
    const locked = await tx.execute<{ id: string }>(
      sql`SELECT id FROM diplo_play_tickets WHERE id = ${ticketId} AND license_id = ${ctx.licenseId} FOR UPDATE`,
    );
    if (locked.rows.length === 0) throw new ApiError(404, "TICKET_NOT_FOUND", "Play ticket not found.");
    const [t] = await tx.select().from(playTickets).where(eq(playTickets.id, ticketId)).limit(1);
    const usageNow = async () => {
      const [u] = await tx
        .select({ n: dailyUsage.playsCount })
        .from(dailyUsage)
        .where(and(eq(dailyUsage.robloxUserId, ctx.userId), eq(dailyUsage.usageDate, date)))
        .limit(1);
      return { used: u?.n ?? 0, limit: limits.dailyPlayLimit };
    };
    if (t.status === "started") {
      if (t.idempotencyKeyHash === idemHash) return { counted: false, replay: true, usage: await usageNow() };
      throw new ApiError(409, "TICKET_ALREADY_USED", "This play ticket was already used.");
    }
    if (t.expiresAt <= now) throw new ApiError(410, "TICKET_EXPIRED", "Play ticket expired. Start the song again.");

    const [song] = await tx.select().from(songs).where(eq(songs.id, t.songId)).limit(1);
    if (!song) throw new ApiError(404, "SONG_NOT_FOUND", "Song not found.");

    // atomic quota check + increment (row lock via ON CONFLICT serialises concurrent starts)
    let used: number;
    if (limits.dailyPlayLimit === null) {
      const r = await tx.execute<{ plays_count: number }>(sql`
        INSERT INTO diplo_daily_usage (roblox_user_id, usage_date, plays_count) VALUES (${ctx.userId}, ${date}, 1)
        ON CONFLICT (roblox_user_id, usage_date) DO UPDATE SET plays_count = diplo_daily_usage.plays_count + 1
        RETURNING plays_count`);
      used = Number(r.rows[0].plays_count);
    } else {
      const r = await tx.execute<{ plays_count: number }>(sql`
        INSERT INTO diplo_daily_usage (roblox_user_id, usage_date, plays_count) VALUES (${ctx.userId}, ${date}, 1)
        ON CONFLICT (roblox_user_id, usage_date) DO UPDATE SET plays_count = diplo_daily_usage.plays_count + 1
          WHERE diplo_daily_usage.plays_count < ${limits.dailyPlayLimit}
        RETURNING plays_count`);
      if (r.rows.length === 0) {
        throw new ApiError(429, "DAILY_LIMIT_REACHED", `Daily limit of ${limits.dailyPlayLimit} plays reached.`);
      }
      used = Number(r.rows[0].plays_count);
    }

    await tx.update(playTickets).set({ status: "started", startedAt: now, idempotencyKeyHash: idemHash }).where(eq(playTickets.id, ticketId));
    await tx.insert(playHistory).values({
      robloxUserId: ctx.userId,
      songId: song.id,
      songTitle: song.title,
      artist: song.artist,
      plan: ctx.plan,
      ticketId,
      playedAt: now,
    });
    // retention: keep only the newest N entries for this plan
    await tx.execute(sql`
      DELETE FROM diplo_play_history WHERE roblox_user_id = ${ctx.userId} AND id NOT IN (
        SELECT id FROM diplo_play_history WHERE roblox_user_id = ${ctx.userId} ORDER BY played_at DESC, id DESC LIMIT ${limits.historyLimit})`);
    return { counted: true, replay: false, usage: { used, limit: limits.dailyPlayLimit } };
  });
}

/* ------------------------------------------------------------------ */
/* History                                                             */
/* ------------------------------------------------------------------ */

export async function listHistory(ctx: AuthContext) {
  const limits = await getPlanLimits(ctx.plan);
  const rows = await db
    .select({
      id: playHistory.id,
      song_id: playHistory.songId,
      title: playHistory.songTitle,
      artist: playHistory.artist,
      played_at: playHistory.playedAt,
      cover_url: songs.coverUrl,
    })
    .from(playHistory)
    .leftJoin(songs, eq(songs.id, playHistory.songId))
    .where(eq(playHistory.robloxUserId, ctx.userId))
    .orderBy(desc(playHistory.playedAt), desc(playHistory.id))
    .limit(limits.historyLimit);
  return { items: rows.map((r) => ({ ...r, played_at: r.played_at.toISOString() })), limit: limits.historyLimit };
}

export async function clearHistory(ctx: AuthContext) {
  const res = await db.delete(playHistory).where(eq(playHistory.robloxUserId, ctx.userId)).returning({ id: playHistory.id });
  return { deleted: res.length };
}

/* ------------------------------------------------------------------ */
/* Favorites                                                           */
/* ------------------------------------------------------------------ */

export async function listFavorites(ctx: AuthContext) {
  const allowed = await allowedCatalogs(ctx);
  const rows = await db
    .select({
      id: songs.id,
      title: songs.title,
      artist: songs.artist,
      category: songs.category,
      catalog: songs.catalogType,
      cover_url: songs.coverUrl,
    })
    .from(favorites)
    .innerJoin(songs, eq(songs.id, favorites.songId))
    .where(and(eq(favorites.robloxUserId, ctx.userId), eq(songs.isActive, true), inArray(songs.catalogType, allowed)))
    .orderBy(desc(favorites.createdAt))
    .limit(500);
  const limits = await getPlanLimits(ctx.plan);
  return { items: rows.map((r) => ({ ...r, favorite: true })), limit: limits.favoritesLimit };
}

export async function addFavorite(ctx: AuthContext, songId: string) {
  const allowed = await allowedCatalogs(ctx);
  const [song] = await db.select({ id: songs.id, catalog: songs.catalogType }).from(songs).where(and(eq(songs.id, songId), eq(songs.isActive, true))).limit(1);
  if (!song) throw new ApiError(404, "SONG_NOT_FOUND", "Song not found.");
  if (!allowed.includes(song.catalog as "official" | "community")) throw new ApiError(403, "PLAN_REQUIRED", "This song is only available on the PREMIUM plan.");
  const limits = await getPlanLimits(ctx.plan);
  await db.transaction(async (tx) => {
    await tx.execute(sql`SELECT pg_advisory_xact_lock(hashtextextended(${`fav:${ctx.userId}`}, 0))`);
    const [exists] = await tx.select({ id: favorites.id }).from(favorites).where(and(eq(favorites.robloxUserId, ctx.userId), eq(favorites.songId, songId))).limit(1);
    if (exists) return;
    const [{ n }] = await tx.select({ n: sql<number>`count(*)::int` }).from(favorites).where(eq(favorites.robloxUserId, ctx.userId));
    if (n >= limits.favoritesLimit) throw new ApiError(409, "FAVORITES_LIMIT", `Favorites limit (${limits.favoritesLimit}) reached.`);
    await tx.insert(favorites).values({ robloxUserId: ctx.userId, songId });
  });
  return { song_id: songId, favorite: true };
}

export async function removeFavorite(ctx: AuthContext, songId: string) {
  await db.delete(favorites).where(and(eq(favorites.robloxUserId, ctx.userId), eq(favorites.songId, songId)));
  return { song_id: songId, favorite: false };
}
