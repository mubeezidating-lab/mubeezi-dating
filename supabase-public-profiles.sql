-- Mubeezi Dating: public member directory
-- Run this script once in Supabase Dashboard > SQL Editor.
-- Only public profile-card fields are exposed. Hidden or inactive profiles remain hidden.
-- This view uses the view owner's table privileges (default PostgreSQL view behavior),
-- so visitors can read this limited view without opening the protected profiles table.

create or replace view public.public_member_profiles
with (security_barrier = true)
as
select
  id,
  display_name,
  full_name,
  username,
  country,
  profile_photo,
  created_at
from public.profiles
where coalesce(profile_visible, true) = true
  and coalesce(is_active, true) = true;

grant select on public.public_member_profiles to anon, authenticated;
