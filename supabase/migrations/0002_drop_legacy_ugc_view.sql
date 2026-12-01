-- Yala Flood Watch — Gate 2 Shared Supabase Security Hardening (DEC-025)
-- Aligns Shared Supabase Project #2 with 0% UGC / Data Not Collected policy (DEC-020)
-- and resolves Supabase Security Advisor `SECURITY DEFINER` view ERROR blocking EV in 1 Beta QA.
--
-- Non-destructive & idempotent:
--   - Drops legacy unused view `public.public_community_reports`
--   - Revokes PUBLIC / anon / authenticated EXECUTE on legacy `public.submit_community_report(...)`
--   - Preserves `public.community_reports` table & `public.purge_expired_reports()` intact
--   - Zero impact on EV in 1 tables (`station_reports`, `handoff_events`) or bucket (`ev-snapshots`)

DROP VIEW IF EXISTS public.public_community_reports;

DO $$
BEGIN
  IF to_regprocedure('public.submit_community_report(text, text, double precision, double precision, text, integer, text)') IS NOT NULL THEN
    REVOKE EXECUTE ON FUNCTION public.submit_community_report(
      TEXT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION, TEXT, INTEGER, TEXT
    ) FROM PUBLIC, anon, authenticated;
  END IF;
END
$$;
