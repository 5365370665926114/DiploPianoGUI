import {
  bigint,
  boolean,
  date,
  index,
  integer,
  jsonb,
  pgTable,
  text,
  timestamp,
  unique,
  uniqueIndex,
  uuid,
} from "drizzle-orm/pg-core";

/**
 * DiploPianoGUI schema.
 *
 * Every table has RLS enabled with NO policies => deny-by-default for any
 * non-privileged role (e.g. Supabase `anon`/`authenticated`). The executor
 * never talks to the database; only the server (privileged connection) does.
 */

const ts = (name: string) => timestamp(name, { withTimezone: true, mode: "date" });
const userId = (name: string) => bigint(name, { mode: "number" });

export const robloxAccounts = pgTable(
  "roblox_accounts",
  {
    id: uuid("id").primaryKey().defaultRandom(),
    robloxUserId: userId("roblox_user_id").notNull().unique(),
    username: text("username").notNull(),
    displayName: text("display_name").notNull(),
    avatarUrl: text("avatar_url"),
    identityVerifiedAt: ts("identity_verified_at"),
    identityProofMethod: text("identity_proof_method"),
    createdAt: ts("created_at").notNull().defaultNow(),
    updatedAt: ts("updated_at").notNull().defaultNow(),
  },
).enableRLS();

export const identityChallenges = pgTable(
  "roblox_identity_challenges",
  {
    id: uuid("id").primaryKey().defaultRandom(),
    robloxUserId: userId("roblox_user_id").notNull(),
    challengeHash: text("challenge_hash").notNull(),
    expiresAt: ts("expires_at").notNull(),
    consumedAt: ts("consumed_at"),
    attemptCount: integer("attempt_count").notNull().default(0),
    createdAt: ts("created_at").notNull().defaultNow(),
  },
  (t) => [
    index("idx_challenges_user").on(t.robloxUserId, t.createdAt),
    uniqueIndex("uq_challenges_hash").on(t.challengeHash),
  ],
).enableRLS();

export const licenses = pgTable(
  "diplo_licenses",
  {
    id: uuid("id").primaryKey().defaultRandom(),
    robloxUserId: userId("roblox_user_id").notNull(),
    keyHash: text("key_hash").notNull(),
    keyPrefix: text("key_prefix").notNull(),
    plan: text("plan").notNull(), // 'free' | 'premium'
    status: text("status").notNull().default("active"), // 'active' | 'revoked'
    identityProof: text("identity_proof").notNull().default("unverified"),
    permissionsVersion: integer("permissions_version").notNull().default(1),
    createdAt: ts("created_at").notNull().defaultNow(),
    expiresAt: ts("expires_at"),
    lastVerifiedAt: ts("last_verified_at"),
    revokedAt: ts("revoked_at"),
    revocationReason: text("revocation_reason"),
  },
  (t) => [
    uniqueIndex("uq_licenses_key_hash").on(t.keyHash),
    index("idx_licenses_user").on(t.robloxUserId, t.plan, t.status),
  ],
).enableRLS();

export const keyGenerations = pgTable(
  "diplo_key_generation",
  {
    id: uuid("id").primaryKey().defaultRandom(),
    robloxUserId: userId("roblox_user_id").notNull(),
    plan: text("plan").notNull(),
    generationDate: date("generation_date", { mode: "string" }).notNull(),
    idempotencyKeyHash: text("idempotency_key_hash").notNull(),
    licenseId: uuid("license_id").notNull(),
    createdAt: ts("created_at").notNull().defaultNow(),
  },
  (t) => [
    // one issuance per user / plan / local day (hard backstop for concurrency)
    unique("uq_keygen_user_plan_date").on(t.robloxUserId, t.plan, t.generationDate),
    index("idx_keygen_idem").on(t.idempotencyKeyHash),
  ],
).enableRLS();

export const keyDeliveries = pgTable(
  "diplo_key_delivery",
  {
    id: uuid("id").primaryKey().defaultRandom(),
    licenseId: uuid("license_id").notNull(),
    encryptedKey: text("encrypted_key"), // AES-256-GCM, nulled after ack/TTL
    expiresAt: ts("expires_at").notNull(),
    acknowledgedAt: ts("acknowledged_at"),
  },
  (t) => [uniqueIndex("uq_delivery_license").on(t.licenseId)],
).enableRLS();

export const licenseSessions = pgTable(
  "diplo_license_sessions",
  {
    id: uuid("id").primaryKey().defaultRandom(),
    licenseId: uuid("license_id").notNull(),
    sessionHash: text("session_hash").notNull(),
    createdAt: ts("created_at").notNull().defaultNow(),
    expiresAt: ts("expires_at").notNull(),
    revokedAt: ts("revoked_at"),
    lastSeenAt: ts("last_seen_at"),
  },
  (t) => [
    uniqueIndex("uq_sessions_hash").on(t.sessionHash),
    index("idx_sessions_license").on(t.licenseId, t.revokedAt),
  ],
).enableRLS();

export const dailyUsage = pgTable(
  "diplo_daily_usage",
  {
    id: uuid("id").primaryKey().defaultRandom(),
    robloxUserId: userId("roblox_user_id").notNull(),
    usageDate: date("usage_date", { mode: "string" }).notNull(),
    playsCount: integer("plays_count").notNull().default(0),
  },
  (t) => [unique("uq_usage_user_date").on(t.robloxUserId, t.usageDate)],
).enableRLS();

export const songs = pgTable(
  "diplo_songs",
  {
    id: text("id").primaryKey(), // stable id
    title: text("title").notNull(),
    artist: text("artist"),
    category: text("category"),
    catalogType: text("catalog_type").notNull(), // 'official' | 'community'
    /** Opaque payload in the ORIGINAL piano engine format. Never returned by /catalog. */
    songPayload: text("song_payload").notNull(),
    payloadFormat: text("payload_format").notNull().default("original"),
    coverUrl: text("cover_url"),
    bpm: integer("bpm"),
    sourceUrl: text("source_url"),
    isActive: boolean("is_active").notNull().default(true),
    createdAt: ts("created_at").notNull().defaultNow(),
    updatedAt: ts("updated_at").notNull().defaultNow(),
  },
  (t) => [index("idx_songs_catalog").on(t.catalogType, t.isActive, t.title), index("idx_songs_category").on(t.category)],
).enableRLS();

export const playTickets = pgTable(
  "diplo_play_tickets",
  {
    id: uuid("id").primaryKey().defaultRandom(),
    licenseId: uuid("license_id").notNull(),
    robloxUserId: userId("roblox_user_id").notNull(),
    songId: text("song_id").notNull(),
    status: text("status").notNull().default("issued"), // issued | started
    expiresAt: ts("expires_at").notNull(),
    startedAt: ts("started_at"),
    idempotencyKeyHash: text("idempotency_key_hash"),
    createdAt: ts("created_at").notNull().defaultNow(),
  },
  (t) => [index("idx_tickets_license").on(t.licenseId, t.createdAt), index("idx_tickets_song").on(t.songId)],
).enableRLS();

export const playHistory = pgTable(
  "diplo_play_history",
  {
    id: uuid("id").primaryKey().defaultRandom(),
    robloxUserId: userId("roblox_user_id").notNull(),
    songId: text("song_id").notNull(),
    songTitle: text("song_title").notNull(),
    artist: text("artist"),
    plan: text("plan").notNull(),
    ticketId: uuid("ticket_id").notNull(),
    playedAt: ts("played_at").notNull().defaultNow(),
  },
  (t) => [
    uniqueIndex("uq_history_ticket").on(t.ticketId),
    index("idx_history_user").on(t.robloxUserId, t.playedAt),
  ],
).enableRLS();

export const favorites = pgTable(
  "diplo_favorites",
  {
    id: uuid("id").primaryKey().defaultRandom(),
    robloxUserId: userId("roblox_user_id").notNull(),
    songId: text("song_id").notNull(),
    createdAt: ts("created_at").notNull().defaultNow(),
  },
  (t) => [unique("uq_favorites_user_song").on(t.robloxUserId, t.songId), index("idx_favorites_user").on(t.robloxUserId, t.createdAt)],
).enableRLS();

export const gamepassVerifications = pgTable(
  "diplo_gamepass_verifications",
  {
    id: uuid("id").primaryKey().defaultRandom(),
    robloxUserId: userId("roblox_user_id").notNull(),
    gamepassId: bigint("gamepass_id", { mode: "number" }).notNull(),
    verificationStatus: text("verification_status").notNull(),
    verifiedAt: ts("verified_at").notNull().defaultNow(),
    responseCode: integer("response_code"),
    requestId: text("request_id"),
  },
  (t) => [index("idx_gpv_user").on(t.robloxUserId, t.gamepassId, t.verifiedAt)],
).enableRLS();

export const securityEvents = pgTable(
  "diplo_security_events",
  {
    id: uuid("id").primaryKey().defaultRandom(),
    robloxUserId: userId("roblox_user_id"),
    licenseId: uuid("license_id"),
    eventType: text("event_type").notNull(),
    metadata: jsonb("metadata").notNull().default({}),
    createdAt: ts("created_at").notNull().defaultNow(),
  },
  (t) => [index("idx_events_created").on(t.createdAt), index("idx_events_type").on(t.eventType, t.createdAt)],
).enableRLS();

export const admins = pgTable(
  "diplo_admins",
  {
    id: uuid("id").primaryKey().defaultRandom(),
    username: text("username").notNull().unique(),
    passwordHash: text("password_hash").notNull(), // scrypt
    totpSecretEnc: text("totp_secret_enc").notNull(), // AES-256-GCM
    role: text("role").notNull().default("admin"), // owner | admin | viewer
    createdAt: ts("created_at").notNull().defaultNow(),
  },
).enableRLS();

export const rateLimits = pgTable(
  "diplo_rate_limits",
  {
    bucket: text("bucket").primaryKey(), // "<scope>:<id-hash>:<window-start>"
    count: integer("count").notNull().default(0),
    expiresAt: ts("expires_at").notNull(),
  },
  (t) => [index("idx_rate_expires").on(t.expiresAt)],
).enableRLS();

export const planSettings = pgTable(
  "diplo_plan_settings",
  {
    plan: text("plan").primaryKey(),
    dailyPlayLimit: integer("daily_play_limit"), // null = unlimited
    historyLimit: integer("history_limit"), // null = default / unlimited per config
    favoritesLimit: integer("favorites_limit"),
    updatedAt: ts("updated_at").notNull().defaultNow(),
  },
).enableRLS();
