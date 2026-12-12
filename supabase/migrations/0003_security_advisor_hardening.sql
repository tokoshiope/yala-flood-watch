-- Yala Flood Watch — Phase 3 Shared Supabase #2 Security Advisor Hardening
-- Strictly YALA objects only — ZERO impact on EV in 1 tables or buckets.
-- Non-destructive & idempotent:
--   1. Pins `SET search_path = public, pg_temp` on legacy YALA SECURITY DEFINER functions from 0001.
--   2. Explicitly revokes all privileges on `public.community_reports` from PUBLIC, anon, and authenticated.

DO $$
BEGIN
  IF to_regprocedure('public.submit_community_report(text, text, double precision, double precision, text, integer, text)') IS NOT NULL THEN
    ALTER FUNCTION public.submit_community_report(
      TEXT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION, TEXT, INTEGER, TEXT
    ) SET search_path = public, pg_temp;
  END IF;

  IF to_regprocedure('public.purge_expired_reports()') IS NOT NULL THEN
    ALTER FUNCTION public.purge_expired_reports()
      SET search_path = public, pg_temp;
  END IF;

  IF to_regclass('public.community_reports') IS NOT NULL THEN
    REVOKE ALL ON TABLE public.community_reports FROM PUBLIC, anon, authenticated;
  END IF;
END
$$;
