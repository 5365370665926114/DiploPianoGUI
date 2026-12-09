--
-- PostgreSQL database dump
--

\restrict aE2xTLYUjAJzGlPg0y7IZLzVxF5onwcym9aJYLr3F3ojjtcVA3c7a6iyxDjL0Ic

-- Dumped from database version 15.19 (Debian 15.19-0+deb12u1)
-- Dumped by pg_dump version 15.19 (Debian 15.19-0+deb12u1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: diplo_admins; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.diplo_admins (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    username text NOT NULL,
    password_hash text NOT NULL,
    totp_secret_enc text NOT NULL,
    role text DEFAULT 'admin'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: diplo_daily_usage; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.diplo_daily_usage (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    roblox_user_id bigint NOT NULL,
    usage_date date NOT NULL,
    plays_count integer DEFAULT 0 NOT NULL
);


--
-- Name: diplo_favorites; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.diplo_favorites (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    roblox_user_id bigint NOT NULL,
    song_id text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: diplo_gamepass_verifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.diplo_gamepass_verifications (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    roblox_user_id bigint NOT NULL,
    gamepass_id bigint NOT NULL,
    verification_status text NOT NULL,
    verified_at timestamp with time zone DEFAULT now() NOT NULL,
    response_code integer,
    request_id text
);


--
-- Name: diplo_key_delivery; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.diplo_key_delivery (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    license_id uuid NOT NULL,
    encrypted_key text,
    expires_at timestamp with time zone NOT NULL,
    acknowledged_at timestamp with time zone
);


--
-- Name: diplo_key_generation; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.diplo_key_generation (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    roblox_user_id bigint NOT NULL,
    plan text NOT NULL,
    generation_date date NOT NULL,
    idempotency_key_hash text NOT NULL,
    license_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: diplo_license_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.diplo_license_sessions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    license_id uuid NOT NULL,
    session_hash text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    revoked_at timestamp with time zone,
    last_seen_at timestamp with time zone
);


--
-- Name: diplo_licenses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.diplo_licenses (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    roblox_user_id bigint NOT NULL,
    key_hash text NOT NULL,
    key_prefix text NOT NULL,
    plan text NOT NULL,
    status text DEFAULT 'active'::text NOT NULL,
    identity_proof text DEFAULT 'unverified'::text NOT NULL,
    permissions_version integer DEFAULT 1 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    expires_at timestamp with time zone,
    last_verified_at timestamp with time zone,
    revoked_at timestamp with time zone,
    revocation_reason text
);


--
-- Name: diplo_plan_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.diplo_plan_settings (
    plan text NOT NULL,
    daily_play_limit integer,
    history_limit integer,
    favorites_limit integer,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: diplo_play_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.diplo_play_history (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    roblox_user_id bigint NOT NULL,
    song_id text NOT NULL,
    song_title text NOT NULL,
    artist text,
    plan text NOT NULL,
    ticket_id uuid NOT NULL,
    played_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: diplo_play_tickets; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.diplo_play_tickets (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    license_id uuid NOT NULL,
    roblox_user_id bigint NOT NULL,
    song_id text NOT NULL,
    status text DEFAULT 'issued'::text NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    started_at timestamp with time zone,
    idempotency_key_hash text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: diplo_rate_limits; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.diplo_rate_limits (
    bucket text NOT NULL,
    count integer DEFAULT 0 NOT NULL,
    expires_at timestamp with time zone NOT NULL
);


--
-- Name: diplo_security_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.diplo_security_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    roblox_user_id bigint,
    license_id uuid,
    event_type text NOT NULL,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: diplo_songs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.diplo_songs (
    id text NOT NULL,
    title text NOT NULL,
    artist text,
    category text,
    catalog_type text NOT NULL,
    song_payload text NOT NULL,
    payload_format text DEFAULT 'original'::text NOT NULL,
    cover_url text,
    bpm integer,
    source_url text,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: roblox_accounts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.roblox_accounts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    roblox_user_id bigint NOT NULL,
    username text NOT NULL,
    display_name text NOT NULL,
    avatar_url text,
    identity_verified_at timestamp with time zone,
    identity_proof_method text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: roblox_identity_challenges; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.roblox_identity_challenges (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    roblox_user_id bigint NOT NULL,
    challenge_hash text NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    consumed_at timestamp with time zone,
    attempt_count integer DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: diplo_admins diplo_admins_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_admins
    ADD CONSTRAINT diplo_admins_pkey PRIMARY KEY (id);


--
-- Name: diplo_admins diplo_admins_username_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_admins
    ADD CONSTRAINT diplo_admins_username_unique UNIQUE (username);


--
-- Name: diplo_daily_usage diplo_daily_usage_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_daily_usage
    ADD CONSTRAINT diplo_daily_usage_pkey PRIMARY KEY (id);


--
-- Name: diplo_favorites diplo_favorites_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_favorites
    ADD CONSTRAINT diplo_favorites_pkey PRIMARY KEY (id);


--
-- Name: diplo_gamepass_verifications diplo_gamepass_verifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_gamepass_verifications
    ADD CONSTRAINT diplo_gamepass_verifications_pkey PRIMARY KEY (id);


--
-- Name: diplo_key_delivery diplo_key_delivery_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_key_delivery
    ADD CONSTRAINT diplo_key_delivery_pkey PRIMARY KEY (id);


--
-- Name: diplo_key_generation diplo_key_generation_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_key_generation
    ADD CONSTRAINT diplo_key_generation_pkey PRIMARY KEY (id);


--
-- Name: diplo_license_sessions diplo_license_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_license_sessions
    ADD CONSTRAINT diplo_license_sessions_pkey PRIMARY KEY (id);


--
-- Name: diplo_licenses diplo_licenses_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_licenses
    ADD CONSTRAINT diplo_licenses_pkey PRIMARY KEY (id);


--
-- Name: diplo_plan_settings diplo_plan_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_plan_settings
    ADD CONSTRAINT diplo_plan_settings_pkey PRIMARY KEY (plan);


--
-- Name: diplo_play_history diplo_play_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_play_history
    ADD CONSTRAINT diplo_play_history_pkey PRIMARY KEY (id);


--
-- Name: diplo_play_tickets diplo_play_tickets_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_play_tickets
    ADD CONSTRAINT diplo_play_tickets_pkey PRIMARY KEY (id);


--
-- Name: diplo_rate_limits diplo_rate_limits_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_rate_limits
    ADD CONSTRAINT diplo_rate_limits_pkey PRIMARY KEY (bucket);


--
-- Name: diplo_security_events diplo_security_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_security_events
    ADD CONSTRAINT diplo_security_events_pkey PRIMARY KEY (id);


--
-- Name: diplo_songs diplo_songs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_songs
    ADD CONSTRAINT diplo_songs_pkey PRIMARY KEY (id);


--
-- Name: roblox_accounts roblox_accounts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roblox_accounts
    ADD CONSTRAINT roblox_accounts_pkey PRIMARY KEY (id);


--
-- Name: roblox_accounts roblox_accounts_roblox_user_id_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roblox_accounts
    ADD CONSTRAINT roblox_accounts_roblox_user_id_unique UNIQUE (roblox_user_id);


--
-- Name: roblox_identity_challenges roblox_identity_challenges_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roblox_identity_challenges
    ADD CONSTRAINT roblox_identity_challenges_pkey PRIMARY KEY (id);


--
-- Name: diplo_favorites uq_favorites_user_song; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_favorites
    ADD CONSTRAINT uq_favorites_user_song UNIQUE (roblox_user_id, song_id);


--
-- Name: diplo_key_generation uq_keygen_user_plan_date; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_key_generation
    ADD CONSTRAINT uq_keygen_user_plan_date UNIQUE (roblox_user_id, plan, generation_date);


--
-- Name: diplo_daily_usage uq_usage_user_date; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.diplo_daily_usage
    ADD CONSTRAINT uq_usage_user_date UNIQUE (roblox_user_id, usage_date);


--
-- Name: idx_challenges_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_challenges_user ON public.roblox_identity_challenges USING btree (roblox_user_id, created_at);


--
-- Name: idx_events_created; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_events_created ON public.diplo_security_events USING btree (created_at);


--
-- Name: idx_events_type; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_events_type ON public.diplo_security_events USING btree (event_type, created_at);


--
-- Name: idx_favorites_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_favorites_user ON public.diplo_favorites USING btree (roblox_user_id, created_at);


--
-- Name: idx_gpv_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_gpv_user ON public.diplo_gamepass_verifications USING btree (roblox_user_id, gamepass_id, verified_at);


--
-- Name: idx_history_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_history_user ON public.diplo_play_history USING btree (roblox_user_id, played_at);


--
-- Name: idx_keygen_idem; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_keygen_idem ON public.diplo_key_generation USING btree (idempotency_key_hash);


--
-- Name: idx_licenses_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_licenses_user ON public.diplo_licenses USING btree (roblox_user_id, plan, status);


--
-- Name: idx_rate_expires; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_rate_expires ON public.diplo_rate_limits USING btree (expires_at);


--
-- Name: idx_sessions_license; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_sessions_license ON public.diplo_license_sessions USING btree (license_id, revoked_at);


--
-- Name: idx_songs_catalog; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_songs_catalog ON public.diplo_songs USING btree (catalog_type, is_active, title);


--
-- Name: idx_songs_category; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_songs_category ON public.diplo_songs USING btree (category);


--
-- Name: idx_tickets_license; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_tickets_license ON public.diplo_play_tickets USING btree (license_id, created_at);


--
-- Name: idx_tickets_song; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_tickets_song ON public.diplo_play_tickets USING btree (song_id);


--
-- Name: uq_challenges_hash; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_challenges_hash ON public.roblox_identity_challenges USING btree (challenge_hash);


--
-- Name: uq_delivery_license; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_delivery_license ON public.diplo_key_delivery USING btree (license_id);


--
-- Name: uq_history_ticket; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_history_ticket ON public.diplo_play_history USING btree (ticket_id);


--
-- Name: uq_licenses_key_hash; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_licenses_key_hash ON public.diplo_licenses USING btree (key_hash);


--
-- Name: uq_sessions_hash; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_sessions_hash ON public.diplo_license_sessions USING btree (session_hash);


--
-- Name: diplo_admins; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.diplo_admins ENABLE ROW LEVEL SECURITY;

--
-- Name: diplo_daily_usage; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.diplo_daily_usage ENABLE ROW LEVEL SECURITY;

--
-- Name: diplo_favorites; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.diplo_favorites ENABLE ROW LEVEL SECURITY;

--
-- Name: diplo_gamepass_verifications; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.diplo_gamepass_verifications ENABLE ROW LEVEL SECURITY;

--
-- Name: diplo_key_delivery; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.diplo_key_delivery ENABLE ROW LEVEL SECURITY;

--
-- Name: diplo_key_generation; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.diplo_key_generation ENABLE ROW LEVEL SECURITY;

--
-- Name: diplo_license_sessions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.diplo_license_sessions ENABLE ROW LEVEL SECURITY;

--
-- Name: diplo_licenses; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.diplo_licenses ENABLE ROW LEVEL SECURITY;

--
-- Name: diplo_plan_settings; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.diplo_plan_settings ENABLE ROW LEVEL SECURITY;

--
-- Name: diplo_play_history; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.diplo_play_history ENABLE ROW LEVEL SECURITY;

--
-- Name: diplo_play_tickets; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.diplo_play_tickets ENABLE ROW LEVEL SECURITY;

--
-- Name: diplo_rate_limits; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.diplo_rate_limits ENABLE ROW LEVEL SECURITY;

--
-- Name: diplo_security_events; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.diplo_security_events ENABLE ROW LEVEL SECURITY;

--
-- Name: diplo_songs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.diplo_songs ENABLE ROW LEVEL SECURITY;

--
-- Name: roblox_accounts; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.roblox_accounts ENABLE ROW LEVEL SECURITY;

--
-- Name: roblox_identity_challenges; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.roblox_identity_challenges ENABLE ROW LEVEL SECURITY;

--
-- PostgreSQL database dump complete
--

\unrestrict aE2xTLYUjAJzGlPg0y7IZLzVxF5onwcym9aJYLr3F3ojjtcVA3c7a6iyxDjL0Ic

