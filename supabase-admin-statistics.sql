-- Mubeezi Dating: installation and sign-out event tracking
-- Run this complete file once in Supabase SQL Editor.

CREATE TABLE IF NOT EXISTS public.app_installations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  installation_id text NOT NULL UNIQUE,
  user_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  platform text NOT NULL DEFAULT 'Web PWA',
  user_agent text,
  installed_at timestamptz NOT NULL DEFAULT now(),
  last_seen_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.member_signout_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  installation_id text,
  signed_out_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS member_signout_events_user_idx
  ON public.member_signout_events(user_id);
CREATE INDEX IF NOT EXISTS member_signout_events_date_idx
  ON public.member_signout_events(signed_out_at);
ALTER TABLE public.app_installations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.member_signout_events ENABLE ROW LEVEL SECURITY;

-- Installation reporting is callable by visitors and signed-in members.
CREATE OR REPLACE FUNCTION public.mubeezi_record_app_installation(
  p_installation_id text,
  p_platform text DEFAULT 'Web PWA',
  p_user_agent text DEFAULT NULL
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF p_installation_id IS NULL OR length(trim(p_installation_id)) < 8
     OR length(p_installation_id) > 120 THEN
    RAISE EXCEPTION 'Invalid installation identifier';
  END IF;

  INSERT INTO public.app_installations
    (installation_id, user_id, platform, user_agent, installed_at, last_seen_at)
  VALUES
    (trim(p_installation_id), auth.uid(),
     COALESCE(NULLIF(left(trim(p_platform), 40), ''), 'Web PWA'),
     left(COALESCE(p_user_agent, ''), 500), now(), now())
  ON CONFLICT (installation_id) DO UPDATE SET
    user_id = COALESCE(EXCLUDED.user_id, app_installations.user_id),
    platform = EXCLUDED.platform,
    user_agent = EXCLUDED.user_agent,
    last_seen_at = now();

  RETURN true;
END;
$$;

-- Sign-out must be recorded before the Supabase session is ended.
CREATE OR REPLACE FUNCTION public.mubeezi_record_member_signout(
  p_installation_id text DEFAULT NULL
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'You must be signed in to record a sign-out';
  END IF;

  INSERT INTO public.member_signout_events(user_id, installation_id)
  VALUES (auth.uid(), NULLIF(left(trim(COALESCE(p_installation_id, '')), 120), ''));

  RETURN true;
END;
$$;

-- Admin-only statistics, including the membership metrics.
CREATE OR REPLACE FUNCTION public.mubeezi_admin_member_statistics()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE result jsonb;
BEGIN
  IF auth.uid() IS DISTINCT FROM '40e7b132-230d-42cf-ac05-e24ad2253c6d'::uuid THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  SELECT jsonb_build_object(
    'total_members', (SELECT count(*) FROM public.profiles),
    'free_members', (SELECT count(*) FROM public.profiles p
      WHERE COALESCE(p.is_premium, false) = false
         OR (p.premium_expires_at IS NOT NULL AND p.premium_expires_at <= now())),
    'premium_members', (SELECT count(*) FROM public.profiles p
      WHERE COALESCE(p.is_premium, false) = true
        AND (p.premium_expires_at IS NULL OR p.premium_expires_at > now())),
    'active_members', (SELECT count(*) FROM public.profiles p
      WHERE COALESCE(p.is_active, true) = true),
    'blocked_members', (SELECT count(DISTINCT bm.blocked_id) FROM public.blocked_members bm),
    'expired_members', (SELECT count(*) FROM public.profiles p
      WHERE COALESCE(p.is_premium, false) = true
        AND p.premium_expires_at IS NOT NULL AND p.premium_expires_at <= now()),
    'yearly_members', (SELECT count(*) FROM public.profiles p
      WHERE COALESCE(p.is_premium, false) = true AND p.premium_expires_at > now()
        AND lower(trim(COALESCE(p.premium_plan, ''))) IN ('yearly','year','12 months','1 year')),
    'six_month_members', (SELECT count(*) FROM public.profiles p
      WHERE COALESCE(p.is_premium, false) = true AND p.premium_expires_at > now()
        AND lower(trim(COALESCE(p.premium_plan, ''))) IN ('6 months','six months','6 month')),
    'app_installations', (SELECT count(*) FROM public.app_installations),
    'signed_out_members', (SELECT count(DISTINCT user_id) FROM public.member_signout_events),
    'sign_out_events', (SELECT count(*) FROM public.member_signout_events)
  ) INTO result;

  RETURN result;
END;
$$;

REVOKE ALL ON FUNCTION public.mubeezi_record_app_installation(text,text,text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.mubeezi_record_member_signout(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.mubeezi_admin_member_statistics() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mubeezi_record_app_installation(text,text,text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.mubeezi_record_member_signout(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.mubeezi_admin_member_statistics() TO authenticated;
