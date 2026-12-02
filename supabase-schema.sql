-- ============================================================
-- 人生故事 · 回忆录 (Life Story) — Supabase database setup
-- ============================================================
-- What this file does, in plain words:
--   It creates the two tables the website needs —
--     * profiles : one row for each writer (their name on the book cover)
--     * stories  : one row for each story, poem or free-writing piece
--   and it turns on Row Level Security (RLS). RLS is the lock on the
--   database itself: even if someone found the website's public key,
--   the database would still only show each person what the sharing
--   rules allow.
--
-- How to use it (do this once):
--   1. Open https://supabase.com and sign in.
--   2. Open the "lifestory" project.
--   3. On the left, open "SQL Editor" -> "New query".
--   4. Paste this whole file in and press "Run".
--   Nothing else needs changing. It is safe to run it more than
--   once — existing tables and data are left alone.
--
-- The four sharing levels, and how the rules below enforce them:
--   private  （只有我）   only the writer can see it. This is the default.
--   members  （所有成员）  any signed-in member of the site can read it.
--   chosen   （我选的人）  only the writer, plus the people listed in the
--                        story's shared_with list (their account ids).
--                        The writer types names on the website for
--                        display (sharing_names); the matching account
--                        ids go into shared_with.
--   public   （所有人）   anyone can read it, even without an account.
-- Writers can always read, change and delete their OWN pieces,
-- whatever the sharing level. Nobody can change anyone else's.
-- ============================================================

-- Needed for generating unique ids for new rows.
create extension if not exists "pgcrypto";

-- ------------------------------------------------------------
-- profiles: one row per writer, created automatically when a
-- person first signs up (see the trigger at the bottom).
-- ------------------------------------------------------------
create table if not exists public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  display_name text not null default '',   -- the name printed on the book cover
  phone        text,                        -- the phone number they signed up with
  created_at   timestamptz not null default now()
);

-- ------------------------------------------------------------
-- stories: one row per piece of writing.
--   kind  = 'story' (answers a question) | 'poem' | 'free'
--   method = 'voice' (told by recording) | 'text' (typed)
-- For poems and free writing, "question" holds the writer's own
-- title and "chapter" is 诗歌 or 自由写.
-- photo_data / audio_data hold the picture / recording as a
-- data URL for now (fine for small files); a later version can
-- move them to Supabase Storage buckets instead.
-- ------------------------------------------------------------
create table if not exists public.stories (
  id            uuid primary key default gen_random_uuid(),
  owner_id      uuid not null references auth.users (id) on delete cascade,
  question      text not null,
  chapter       text not null,
  kind          text not null default 'story'
                  check (kind in ('story', 'poem', 'free')),
  method        text not null default 'text'
                  check (method in ('voice', 'text')),
  body          text not null default '',
  photo_data    text,
  audio_data    text,
  sharing       text not null default 'private'
                  check (sharing in ('private', 'members', 'chosen', 'public')),
  sharing_names text not null default '',       -- names the writer typed (display only)
  shared_with   uuid[] not null default '{}',   -- account ids allowed when sharing = 'chosen'
  is_sample     boolean not null default false,
  sort_order    integer not null default 0,     -- position inside its chapter in the book
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz                     -- set instead of deleting, so "undo" can bring it back
);

create index if not exists stories_owner_idx on public.stories (owner_id);
create index if not exists stories_sharing_idx on public.stories (sharing);

-- Optional extra column, added later: for a story told by dictation,
-- "body" holds the lightly tidied reading version and original_body
-- keeps the words exactly as they were spoken (word-for-word).
-- The website works without it (saving is retried without the column),
-- but run this line once so the verbatim copy is stored in the
-- database too. Safe to re-run.
alter table public.stories add column if not exists original_body text;

-- One extra column for stories that carry MORE THAN ONE photo: the
-- photos column holds all of a story's photos as JSON text (the
-- first one is still the cover, and still also saved in photo_data).
-- Same story as original_body above: until this line is run, saving
-- still works — the cover photo saves as before, and only the extra
-- photos stay on the writer's own device. Safe to run any time;
-- running it twice is harmless.
alter table public.stories add column if not exists photos text;

-- The helper's name: at sign-up each writer names their little
-- conversational helper （小青 by default), and the name is kept in
-- their profile row so it follows them across devices. Until this
-- line is run, the website keeps the name on the writer's own
-- device only — everything works either way.
alter table public.profiles add column if not exists assistant_name text;

-- ------------------------------------------------------------
-- Turn the locks on.
-- ------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.stories  enable row level security;

-- ------------------------------------------------------------
-- profiles rules: a person can see and change only their own row.
-- ------------------------------------------------------------
drop policy if exists "profiles: read own" on public.profiles;
create policy "profiles: read own"
  on public.profiles for select
  using (auth.uid() = id);

drop policy if exists "profiles: insert own" on public.profiles;
create policy "profiles: insert own"
  on public.profiles for insert
  with check (auth.uid() = id);

drop policy if exists "profiles: update own" on public.profiles;
create policy "profiles: update own"
  on public.profiles for update
  using (auth.uid() = id)
  with check (auth.uid() = id);

-- ------------------------------------------------------------
-- stories rules.
-- ------------------------------------------------------------

-- READING — this one policy is the four sharing levels:
--   * the writer can always read their own pieces (even deleted
--     ones are hidden, because of the deleted_at check);
--   * 'public'  pieces can be read by anyone, signed in or not;
--   * 'members' pieces need a signed-in account (auth.uid() set);
--   * 'chosen'  pieces need the reader's account id in shared_with.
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
    )
  );

-- WRITING — only the writer can add pieces, and only as themselves.
drop policy if exists "stories: insert own" on public.stories;
create policy "stories: insert own"
  on public.stories for insert
  with check (owner_id = auth.uid());

-- CHANGING — only the writer can change their own pieces
-- (this also covers soft-deleting by setting deleted_at).
drop policy if exists "stories: update own" on public.stories;
create policy "stories: update own"
  on public.stories for update
  using (owner_id = auth.uid())
  with check (owner_id = auth.uid());

-- DELETING — only the writer can truly delete their own pieces.
drop policy if exists "stories: delete own" on public.stories;
create policy "stories: delete own"
  on public.stories for delete
  using (owner_id = auth.uid());

-- ------------------------------------------------------------
-- Housekeeping: keep updated_at honest, and give every new
-- account its profile row automatically when they sign up.
-- ------------------------------------------------------------
create or replace function public.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists stories_touch_updated_at on public.stories;
create trigger stories_touch_updated_at
  before update on public.stories
  for each row execute function public.touch_updated_at();

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, phone)
  values (new.id, new.phone)
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Done. After running this, the website can save stories to
-- Supabase as soon as phone sign-in is switched on.
