-- Mubeezi Dating: private administrator statistics
-- Run this file once in Supabase SQL Editor.
-- Only the Mubeezi administrator UUID can retrieve the statistics.

CREATE OR REPLACE FUNCTION public.mubeezi_admin_member_statistics()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  result jsonb;
BEGIN
  IF auth.uid() IS DISTINCT FROM '40e7b132-230d-42cf-ac05-e24ad2253c6d'::uuid THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  SELECT jsonb_build_object(
    'total_members',
      (SELECT count(*) FROM public.profiles),
    'free_members',
      (SELECT count(*) FROM public.profiles p
       WHERE COALESCE(p.is_premium, false) = false
          OR (p.premium_expires_at IS NOT NULL AND p.premium_expires_at <= now())),
    'premium_members',
      (SELECT count(*) FROM public.profiles p
       WHERE COALESCE(p.is_premium, false) = true
         AND (p.premium_expires_at IS NULL OR p.premium_expires_at > now())),
    'active_members',
      (SELECT count(*) FROM public.profiles p
       WHERE COALESCE(p.is_active, true) = true),
    'blocked_members',
      (SELECT count(DISTINCT bm.blocked_id) FROM public.blocked_members bm),
    'expired_members',
      (SELECT count(*) FROM public.profiles p
       WHERE COALESCE(p.is_premium, false) = true
         AND p.premium_expires_at IS NOT NULL
         AND p.premium_expires_at <= now()),
    'yearly_members',
      (SELECT count(*) FROM public.profiles p
       WHERE COALESCE(p.is_premium, false) = true
         AND p.premium_expires_at > now()
         AND lower(trim(COALESCE(p.premium_plan, ''))) IN ('yearly', 'year', '12 months', '1 year')),
    'six_month_members',
      (SELECT count(*) FROM public.profiles p
       WHERE COALESCE(p.is_premium, false) = true
         AND p.premium_expires_at > now()
         AND lower(trim(COALESCE(p.premium_plan, ''))) IN ('6 months', 'six months', '6 month'))
  )
  INTO result;

  RETURN result;
END;
$$;

REVOKE ALL ON FUNCTION public.mubeezi_admin_member_statistics() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mubeezi_admin_member_statistics() TO authenticated;
