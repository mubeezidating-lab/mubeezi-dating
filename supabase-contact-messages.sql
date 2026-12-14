-- Mubeezi Dating: Contact Us form -> Admin inbox
-- Run this complete script in Supabase SQL Editor.

CREATE TABLE IF NOT EXISTS public.contact_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid,
  name text NOT NULL,
  email text NOT NULL,
  reason text NOT NULL,
  subject text NOT NULL,
  message text NOT NULL,
  status text NOT NULL DEFAULT 'new',
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Add any missing columns if the table was created earlier.
ALTER TABLE public.contact_messages
  ADD COLUMN IF NOT EXISTS user_id uuid,
  ADD COLUMN IF NOT EXISTS name text,
  ADD COLUMN IF NOT EXISTS email text,
  ADD COLUMN IF NOT EXISTS reason text,
  ADD COLUMN IF NOT EXISTS subject text,
  ADD COLUMN IF NOT EXISTS message text,
  ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'new',
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now();

CREATE INDEX IF NOT EXISTS contact_messages_created_at_idx
  ON public.contact_messages(created_at DESC);

ALTER TABLE public.contact_messages ENABLE ROW LEVEL SECURITY;

-- Rebuild policies on this table so public visitors can submit,
-- but only the administrator can read the submitted messages.
DO $$
DECLARE policy_row record;
BEGIN
  FOR policy_row IN
    SELECT policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'contact_messages'
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.contact_messages',
                   policy_row.policyname);
  END LOOP;
END;
$$;

CREATE POLICY "Anyone can submit contact messages"
ON public.contact_messages
FOR INSERT
TO anon, authenticated
WITH CHECK (
  (user_id IS NULL OR user_id = auth.uid())
  AND length(trim(COALESCE(name, ''))) > 0
  AND length(trim(COALESCE(email, ''))) > 0
  AND length(trim(COALESCE(reason, ''))) > 0
  AND length(trim(COALESCE(subject, ''))) > 0
  AND length(trim(COALESCE(message, ''))) > 0
);

CREATE POLICY "Only Mubeezi admin can read contact messages"
ON public.contact_messages
FOR SELECT
TO authenticated
USING (auth.uid() = '40e7b132-230d-42cf-ac05-e24ad2253c6d'::uuid);

GRANT INSERT ON public.contact_messages TO anon, authenticated;
GRANT SELECT ON public.contact_messages TO authenticated;


-- Member-controlled notification preferences (all enabled by default).
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS notification_preferences jsonb NOT NULL
  DEFAULT '{"likes":true,"matches":true,"messages":true,"account":true,"sound":true,"browser":true}'::jsonb;

UPDATE public.profiles
SET notification_preferences = '{"likes":true,"matches":true,"messages":true,"account":true,"sound":true,"browser":true}'::jsonb
WHERE notification_preferences IS NULL;
