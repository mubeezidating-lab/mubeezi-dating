-- Mubeezi Dating Admin security and Premium membership controls
-- Run this entire file in Supabase SQL Editor.
-- Only the administrator account UUID below can use these functions.
-- Admin account UUID: 162034cb-4dc6-4faf-b51f-1bbf04887e63

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS is_premium boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS premium_expires_at timestamptz,
  ADD COLUMN IF NOT EXISTS premium_plan text,
  ADD COLUMN IF NOT EXISTS premium_granted_at timestamptz,
  ADD COLUMN IF NOT EXISTS premium_granted_by uuid;

CREATE OR REPLACE FUNCTION public.mubeezi_admin_check()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT auth.uid() = '162034cb-4dc6-4faf-b51f-1bbf04887e63'::uuid;
$$;

CREATE OR REPLACE FUNCTION public.mubeezi_admin_search_members(search_term text DEFAULT '')
RETURNS TABLE (
  id uuid,
  username text,
  full_name text,
  display_name text,
  country text,
  profile_photo text,
  is_premium boolean,
  premium_plan text,
  premium_expires_at timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF auth.uid() IS DISTINCT FROM '162034cb-4dc6-4faf-b51f-1bbf04887e63'::uuid THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  RETURN QUERY
  SELECT p.id, p.username, p.full_name, p.display_name, p.country,
         p.profile_photo, COALESCE(p.is_premium, false),
         p.premium_plan, p.premium_expires_at
  FROM public.profiles p
  WHERE COALESCE(search_term, '') = ''
     OR COALESCE(p.username, '') ILIKE '%' || search_term || '%'
     OR COALESCE(p.full_name, '') ILIKE '%' || search_term || '%'
     OR COALESCE(p.display_name, '') ILIKE '%' || search_term || '%'
  ORDER BY p.created_at DESC NULLS LAST
  LIMIT 50;
END;
$$;

CREATE OR REPLACE FUNCTION public.mubeezi_admin_grant_premium(member_id uuid, plan text)
RETURNS timestamptz
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  plan_days integer;
  expiry timestamptz;
BEGIN
  IF auth.uid() IS DISTINCT FROM '162034cb-4dc6-4faf-b51f-1bbf04887e63'::uuid THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  plan_days := CASE lower(trim(plan))
    WHEN 'daily' THEN 1
    WHEN 'weekly' THEN 7
    WHEN 'monthly' THEN 30
    WHEN '6 months' THEN 180
    WHEN 'yearly' THEN 365
    ELSE NULL
  END;
  IF plan_days IS NULL THEN RAISE EXCEPTION 'Invalid Premium plan'; END IF;

  UPDATE public.profiles
  SET is_premium = true,
      premium_plan = trim(plan),
      premium_granted_at = now(),
      premium_granted_by = auth.uid(),
      premium_expires_at = GREATEST(COALESCE(premium_expires_at, now()), now())
                            + make_interval(days => plan_days),
      updated_at = now()
  WHERE id = member_id
  RETURNING premium_expires_at INTO expiry;

  IF expiry IS NULL THEN RAISE EXCEPTION 'Member profile was not found'; END IF;
  RETURN expiry;
END;
$$;

CREATE OR REPLACE FUNCTION public.mubeezi_admin_revoke_premium(member_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF auth.uid() IS DISTINCT FROM '162034cb-4dc6-4faf-b51f-1bbf04887e63'::uuid THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  UPDATE public.profiles
  SET is_premium = false,
      premium_expires_at = now(),
      updated_at = now()
  WHERE id = member_id;
  RETURN FOUND;
END;
$$;

REVOKE ALL ON FUNCTION public.mubeezi_admin_check() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.mubeezi_admin_search_members(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.mubeezi_admin_grant_premium(uuid, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.mubeezi_admin_revoke_premium(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mubeezi_admin_check() TO authenticated;
GRANT EXECUTE ON FUNCTION public.mubeezi_admin_search_members(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.mubeezi_admin_grant_premium(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.mubeezi_admin_revoke_premium(uuid) TO authenticated;
