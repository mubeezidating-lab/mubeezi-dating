-- MUBEEZI DATING: BLOCKING, DAILY FREE MESSAGE LIMITS, AND PHOTO-ONLY PREMIUM ATTACHMENTS
-- Run this complete script once in Supabase Dashboard -> SQL Editor -> New query.

-- A member can block another member only once.
CREATE UNIQUE INDEX IF NOT EXISTS blocked_members_blocker_blocked_uidx
ON public.blocked_members (blocker_id, blocked_id);

ALTER TABLE public.messages
  ADD COLUMN IF NOT EXISTS attachment_url text,
  ADD COLUMN IF NOT EXISTS attachment_type text;

-- Private block list access: each member manages only their own blocks.
ALTER TABLE public.blocked_members ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Members can view their own blocks" ON public.blocked_members;
CREATE POLICY "Members can view their own blocks"
ON public.blocked_members FOR SELECT TO authenticated
USING (blocker_id = auth.uid());

DROP POLICY IF EXISTS "Members can block others" ON public.blocked_members;
CREATE POLICY "Members can block others"
ON public.blocked_members FOR INSERT TO authenticated
WITH CHECK (blocker_id = auth.uid() AND blocked_id <> auth.uid());

DROP POLICY IF EXISTS "Members can unblock others" ON public.blocked_members;
CREATE POLICY "Members can unblock others"
ON public.blocked_members FOR DELETE TO authenticated
USING (blocker_id = auth.uid());

-- Photo storage. Videos are not accepted by the message trigger below.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('message-photos', 'message-photos', true, 8388608,
        ARRAY['image/jpeg','image/png','image/webp','image/avif'])
ON CONFLICT (id) DO UPDATE
SET public = true,
    file_size_limit = 8388608,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS "Members upload their own chat photos" ON storage.objects;
CREATE POLICY "Members upload their own chat photos"
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'message-photos'
  AND (storage.foldername(name))[1] = auth.uid()::text
);

DROP POLICY IF EXISTS "Chat photos are publicly readable" ON storage.objects;
CREATE POLICY "Chat photos are publicly readable"
ON storage.objects FOR SELECT TO public
USING (bucket_id = 'message-photos');

DROP POLICY IF EXISTS "Members delete their own chat photos" ON storage.objects;
CREATE POLICY "Members delete their own chat photos"
ON storage.objects FOR DELETE TO authenticated
USING (
  bucket_id = 'message-photos'
  AND (storage.foldername(name))[1] = auth.uid()::text
);

-- Database enforcement cannot be bypassed by using another device or editing browser code.
CREATE OR REPLACE FUNCTION public.mubeezi_enforce_message_rules()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  sender_is_premium boolean := false;
  daily_message_count integer := 0;
  chat_photo_count integer := 0;
BEGIN
  IF auth.uid() IS NOT NULL AND auth.uid() <> NEW.sender_id THEN
    RAISE EXCEPTION 'SENDER_ID_MUST_MATCH_SIGNED_IN_USER';
  END IF;

  IF NEW.sender_id IS NULL OR NEW.recipient_id IS NULL OR NEW.sender_id = NEW.recipient_id THEN
    RAISE EXCEPTION 'INVALID_MESSAGE_PARTICIPANTS';
  END IF;

  -- Serialize sends by member so two simultaneous requests cannot exceed a daily/photo limit.
  PERFORM pg_advisory_xact_lock(hashtextextended(NEW.sender_id::text, 0));

  -- Preserve old conversation history, but block all new messages in either direction.
  IF EXISTS (
    SELECT 1 FROM public.blocked_members b
    WHERE (b.blocker_id = NEW.sender_id AND b.blocked_id = NEW.recipient_id)
       OR (b.blocker_id = NEW.recipient_id AND b.blocked_id = NEW.sender_id)
  ) THEN
    RAISE EXCEPTION 'USER_BLOCKED';
  END IF;

  SELECT COALESCE(bool_or(e.is_premium AND (e.expires_at IS NULL OR e.expires_at > now())), false)
  INTO sender_is_premium
  FROM public.member_entitlements e
  WHERE e.user_id = NEW.sender_id;

  IF NEW.attachment_type IS NOT NULL THEN
    IF NEW.attachment_type <> 'photo' OR NEW.attachment_url IS NULL OR NEW.attachment_url = ''
       OR NEW.attachment_url NOT LIKE '%/storage/v1/object/public/message-photos/%' THEN
      RAISE EXCEPTION 'ONLY_PHOTO_ATTACHMENTS_ALLOWED';
    END IF;
    IF NOT sender_is_premium THEN
      RAISE EXCEPTION 'PREMIUM_PHOTOS_ONLY';
    END IF;
    SELECT count(*) INTO chat_photo_count
    FROM public.messages m
    WHERE m.sender_id = NEW.sender_id
      AND m.recipient_id = NEW.recipient_id
      AND m.attachment_type = 'photo';
    IF chat_photo_count >= 2 THEN
      RAISE EXCEPTION 'CHAT_PHOTO_LIMIT_REACHED';
    END IF;
    RETURN NEW;
  END IF;

  IF COALESCE(length(trim(NEW.content)), 0) = 0 THEN
    RAISE EXCEPTION 'MESSAGE_CANNOT_BE_EMPTY';
  END IF;

  IF NOT sender_is_premium THEN
    IF NEW.content ~ '[0-9]' THEN
      RAISE EXCEPTION 'NUMBERS_NOT_ALLOWED';
    END IF;

    SELECT count(*) INTO daily_message_count
    FROM public.messages m
    WHERE m.sender_id = NEW.sender_id
      AND m.created_at >= date_trunc('day', now())
      AND m.created_at < date_trunc('day', now()) + interval '1 day'
      AND m.attachment_type IS NULL;

    IF daily_message_count >= 2 THEN
      RAISE EXCEPTION 'FREE_MESSAGE_LIMIT_REACHED';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS mubeezi_enforce_message_rules_trigger ON public.messages;
CREATE TRIGGER mubeezi_enforce_message_rules_trigger
BEFORE INSERT ON public.messages
FOR EACH ROW
EXECUTE FUNCTION public.mubeezi_enforce_message_rules();

