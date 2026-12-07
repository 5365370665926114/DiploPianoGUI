-- Optional housekeeping (schedule with pg_cron on Supabase, or any cron). Safe to run repeatedly.
-- The application also performs opportunistic cleanup; this makes retention explicit.
create or replace function public.diplo_maintenance() returns void
language sql
security invoker
set search_path = public
as $$
  -- temporary key ciphertext must never outlive its TTL
  update diplo_key_delivery set encrypted_key = null where encrypted_key is not null and expires_at < now();
  delete from diplo_rate_limits where expires_at < now();
  delete from diplo_play_tickets where status = 'issued' and expires_at < now() - interval '1 hour';
  delete from roblox_identity_challenges where expires_at < now() - interval '1 day';
  delete from diplo_license_sessions where expires_at < now() - interval '7 days';
  delete from diplo_gamepass_verifications where verified_at < now() - interval '30 days';
  delete from diplo_security_events where created_at < now() - interval '180 days';
$$;
revoke all on function public.diplo_maintenance() from public;
-- Supabase only (roles exist there):  revoke all on function public.diplo_maintenance() from anon, authenticated;
-- select cron.schedule('diplo-maintenance', '*/15 * * * *', 'select public.diplo_maintenance()');
