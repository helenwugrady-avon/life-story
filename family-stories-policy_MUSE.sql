-- ============================================================
-- 人生故事 · 回忆录 (Life Story) — Family sharing setup
-- (a SECOND, shorter paste — run AFTER supabase-schema.sql
--  and AFTER family-schema.sql)
-- ============================================================
-- What this file does, in plain words:
--   The family tables (invites + family_links) already exist.
--   This file connects them to the stories:
--
--   1. It adds one new sharing level for stories: 'family'
--      （跟家人分享）. Until this line is run, the database
--      refuses to save a story at that level (its list of
--      allowed levels does not include 'family' yet) — the
--      website then keeps the story on the writer's phone
--      instead, so nothing is ever lost, but the family
--      cannot see it.
--
--   2. It teaches the story reading rule one new sentence:
--      a 'family' story can be read by its writer and by
--      people linked to the writer in family_links — nobody
--      else. The check happens inside the database (RLS),
--      not just on the web page, so a private or family story
--      cannot leak by guessing.
--
--   3. It adds one helper, my_family(), that hands a signed-in
--      person their own family list WITH NAMES. (The profiles
--      rules only let a person read their own name row, so the
--      family page cannot fetch a relative's name directly;
--      this helper returns only the caller's own links, with
--      the words and generation already turned around to face
--      the caller.)
--
-- How to use it (do this once):
--   1. Open https://supabase.com and sign in.
--   2. Open the "lifestory" project.
--   3. On the left, open "SQL Editor" -> "New query".
--   4. Paste this whole file in and press "Run".
--   It is safe to run more than once.
-- ============================================================

-- ------------------------------------------------------------
-- 1. Allow 'family' as a story sharing level.
--    The original list lives in a check constraint created
--    with the stories table; replace it with the longer list.
-- ------------------------------------------------------------
alter table public.stories drop constraint if exists stories_sharing_check;
alter table public.stories
  add constraint stories_sharing_check
  check (sharing in ('private', 'family', 'members', 'chosen', 'public'));

-- ------------------------------------------------------------
-- 2. is_family(viewer, author): are these two accounts linked
--    as family (in either direction)? Runs with the database's
--    own permission so the story rule below can ask it without
--    tripping over the family_links rules themselves.
-- ------------------------------------------------------------
create or replace function public.is_family(viewer uuid, author uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select viewer is not null
     and author is not null
     and viewer <> author
     and exists (
       select 1 from public.family_links
       where (person_one = viewer and person_two = author)
          or (person_one = author and person_two = viewer)
     );
$$;

-- ------------------------------------------------------------
-- 3. The story reading rule, with the family sentence added.
--    Everything else is exactly the rule from
--    supabase-schema.sql — writer, public, members, chosen —
--    plus: 'family' pieces need a confirmed family link.
-- ------------------------------------------------------------
drop policy if exists "stories: read by sharing level" on public.stories;
create policy "stories: read by sharing level"
  on public.stories for select
  using (
    deleted_at is null
    and (
      owner_id = auth.uid()
      or sharing = 'public'
      or (sharing = 'members' and auth.uid() is not null)
      or (sharing = 'chosen' and auth.uid() = any (shared_with))
      or (sharing = 'family' and public.is_family(auth.uid(), owner_id))
    )
  );

-- ------------------------------------------------------------
-- 4. my_family(): the caller's own family list, with names,
--    already turned around to face the caller:
--      i_call_them / they_call_me — the family words from the
--        caller's side of the link;
--      gen_offset — the relative's generation relative to the
--        CALLER (+1 up, 0 same, -1 down, -2 grandchildren),
--        whichever side of the link the caller is on.
--    It returns nothing for anyone not signed in, and only
--    ever the caller's own links.
-- ------------------------------------------------------------
create or replace function public.my_family()
returns table (
  link_id     uuid,
  other_id    uuid,
  other_name  text,
  i_call_them text,
  they_call_me text,
  side        text,
  gen_offset  integer,
  created_at  timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select
    l.id,
    case when l.person_one = auth.uid() then l.person_two else l.person_one end,
    coalesce(p.display_name, ''),
    case when l.person_one = auth.uid() then l.key_one_calls_two else l.key_two_calls_one end,
    case when l.person_one = auth.uid() then l.key_two_calls_one else l.key_one_calls_two end,
    l.side,
    case when l.person_one = auth.uid() then l.generation_offset else -l.generation_offset end,
    l.created_at
  from public.family_links l
  join public.profiles p
    on p.id = (case when l.person_one = auth.uid() then l.person_two else l.person_one end)
  where auth.uid() is not null
    and (l.person_one = auth.uid() or l.person_two = auth.uid());
$$;

-- Done. After running this, stories saved as 跟家人分享 are
-- stored in the database and readable by linked family only,
-- and the family page can show relatives' names.
