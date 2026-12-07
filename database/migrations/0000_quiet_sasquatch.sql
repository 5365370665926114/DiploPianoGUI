CREATE TABLE "diplo_admins" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"username" text NOT NULL,
	"password_hash" text NOT NULL,
	"totp_secret_enc" text NOT NULL,
	"role" text DEFAULT 'admin' NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "diplo_admins_username_unique" UNIQUE("username")
);
--> statement-breakpoint
ALTER TABLE "diplo_admins" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE TABLE "diplo_daily_usage" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"roblox_user_id" bigint NOT NULL,
	"usage_date" date NOT NULL,
	"plays_count" integer DEFAULT 0 NOT NULL,
	CONSTRAINT "uq_usage_user_date" UNIQUE("roblox_user_id","usage_date")
);
--> statement-breakpoint
ALTER TABLE "diplo_daily_usage" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE TABLE "diplo_favorites" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"roblox_user_id" bigint NOT NULL,
	"song_id" text NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "uq_favorites_user_song" UNIQUE("roblox_user_id","song_id")
);
--> statement-breakpoint
ALTER TABLE "diplo_favorites" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE TABLE "diplo_gamepass_verifications" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"roblox_user_id" bigint NOT NULL,
	"gamepass_id" bigint NOT NULL,
	"verification_status" text NOT NULL,
	"verified_at" timestamp with time zone DEFAULT now() NOT NULL,
	"response_code" integer,
	"request_id" text
);
--> statement-breakpoint
ALTER TABLE "diplo_gamepass_verifications" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE TABLE "roblox_identity_challenges" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"roblox_user_id" bigint NOT NULL,
	"challenge_hash" text NOT NULL,
	"expires_at" timestamp with time zone NOT NULL,
	"consumed_at" timestamp with time zone,
	"attempt_count" integer DEFAULT 0 NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "roblox_identity_challenges" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE TABLE "diplo_key_delivery" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"license_id" uuid NOT NULL,
	"encrypted_key" text,
	"expires_at" timestamp with time zone NOT NULL,
	"acknowledged_at" timestamp with time zone
);
--> statement-breakpoint
ALTER TABLE "diplo_key_delivery" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE TABLE "diplo_key_generation" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"roblox_user_id" bigint NOT NULL,
	"plan" text NOT NULL,
	"generation_date" date NOT NULL,
	"idempotency_key_hash" text NOT NULL,
	"license_id" uuid NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "uq_keygen_user_plan_date" UNIQUE("roblox_user_id","plan","generation_date")
);
--> statement-breakpoint
ALTER TABLE "diplo_key_generation" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE TABLE "diplo_license_sessions" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"license_id" uuid NOT NULL,
	"session_hash" text NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"expires_at" timestamp with time zone NOT NULL,
	"revoked_at" timestamp with time zone,
	"last_seen_at" timestamp with time zone
);
--> statement-breakpoint
ALTER TABLE "diplo_license_sessions" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE TABLE "diplo_licenses" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"roblox_user_id" bigint NOT NULL,
	"key_hash" text NOT NULL,
	"key_prefix" text NOT NULL,
	"plan" text NOT NULL,
	"status" text DEFAULT 'active' NOT NULL,
	"identity_proof" text DEFAULT 'unverified' NOT NULL,
	"permissions_version" integer DEFAULT 1 NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"expires_at" timestamp with time zone,
	"last_verified_at" timestamp with time zone,
	"revoked_at" timestamp with time zone,
	"revocation_reason" text
);
--> statement-breakpoint
ALTER TABLE "diplo_licenses" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE TABLE "diplo_plan_settings" (
	"plan" text PRIMARY KEY NOT NULL,
	"daily_play_limit" integer,
	"history_limit" integer,
	"favorites_limit" integer,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "diplo_plan_settings" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE TABLE "diplo_play_history" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"roblox_user_id" bigint NOT NULL,
	"song_id" text NOT NULL,
	"song_title" text NOT NULL,
	"artist" text,
	"plan" text NOT NULL,
	"ticket_id" uuid NOT NULL,
	"played_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "diplo_play_history" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE TABLE "diplo_play_tickets" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"license_id" uuid NOT NULL,
	"roblox_user_id" bigint NOT NULL,
	"song_id" text NOT NULL,
	"status" text DEFAULT 'issued' NOT NULL,
	"expires_at" timestamp with time zone NOT NULL,
	"started_at" timestamp with time zone,
	"idempotency_key_hash" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "diplo_play_tickets" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE TABLE "diplo_rate_limits" (
	"bucket" text PRIMARY KEY NOT NULL,
	"count" integer DEFAULT 0 NOT NULL,
	"expires_at" timestamp with time zone NOT NULL
);
--> statement-breakpoint
ALTER TABLE "diplo_rate_limits" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE TABLE "roblox_accounts" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"roblox_user_id" bigint NOT NULL,
	"username" text NOT NULL,
	"display_name" text NOT NULL,
	"avatar_url" text,
	"identity_verified_at" timestamp with time zone,
	"identity_proof_method" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "roblox_accounts_roblox_user_id_unique" UNIQUE("roblox_user_id")
);
--> statement-breakpoint
ALTER TABLE "roblox_accounts" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE TABLE "diplo_security_events" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"roblox_user_id" bigint,
	"license_id" uuid,
	"event_type" text NOT NULL,
	"metadata" jsonb DEFAULT '{}'::jsonb NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "diplo_security_events" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE TABLE "diplo_songs" (
	"id" text PRIMARY KEY NOT NULL,
	"title" text NOT NULL,
	"artist" text,
	"category" text,
	"catalog_type" text NOT NULL,
	"song_payload" text NOT NULL,
	"payload_format" text DEFAULT 'original' NOT NULL,
	"cover_url" text,
	"is_active" boolean DEFAULT true NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "diplo_songs" ENABLE ROW LEVEL SECURITY;--> statement-breakpoint
CREATE INDEX "idx_favorites_user" ON "diplo_favorites" USING btree ("roblox_user_id","created_at");--> statement-breakpoint
CREATE INDEX "idx_gpv_user" ON "diplo_gamepass_verifications" USING btree ("roblox_user_id","gamepass_id","verified_at");--> statement-breakpoint
CREATE INDEX "idx_challenges_user" ON "roblox_identity_challenges" USING btree ("roblox_user_id","created_at");--> statement-breakpoint
CREATE UNIQUE INDEX "uq_challenges_hash" ON "roblox_identity_challenges" USING btree ("challenge_hash");--> statement-breakpoint
CREATE UNIQUE INDEX "uq_delivery_license" ON "diplo_key_delivery" USING btree ("license_id");--> statement-breakpoint
CREATE INDEX "idx_keygen_idem" ON "diplo_key_generation" USING btree ("idempotency_key_hash");--> statement-breakpoint
CREATE UNIQUE INDEX "uq_sessions_hash" ON "diplo_license_sessions" USING btree ("session_hash");--> statement-breakpoint
CREATE INDEX "idx_sessions_license" ON "diplo_license_sessions" USING btree ("license_id","revoked_at");--> statement-breakpoint
CREATE UNIQUE INDEX "uq_licenses_key_hash" ON "diplo_licenses" USING btree ("key_hash");--> statement-breakpoint
CREATE INDEX "idx_licenses_user" ON "diplo_licenses" USING btree ("roblox_user_id","plan","status");--> statement-breakpoint
CREATE UNIQUE INDEX "uq_history_ticket" ON "diplo_play_history" USING btree ("ticket_id");--> statement-breakpoint
CREATE INDEX "idx_history_user" ON "diplo_play_history" USING btree ("roblox_user_id","played_at");--> statement-breakpoint
CREATE INDEX "idx_tickets_license" ON "diplo_play_tickets" USING btree ("license_id","created_at");--> statement-breakpoint
CREATE INDEX "idx_tickets_song" ON "diplo_play_tickets" USING btree ("song_id");--> statement-breakpoint
CREATE INDEX "idx_rate_expires" ON "diplo_rate_limits" USING btree ("expires_at");--> statement-breakpoint
CREATE INDEX "idx_events_created" ON "diplo_security_events" USING btree ("created_at");--> statement-breakpoint
CREATE INDEX "idx_events_type" ON "diplo_security_events" USING btree ("event_type","created_at");--> statement-breakpoint
CREATE INDEX "idx_songs_catalog" ON "diplo_songs" USING btree ("catalog_type","is_active","title");--> statement-breakpoint
CREATE INDEX "idx_songs_category" ON "diplo_songs" USING btree ("category");