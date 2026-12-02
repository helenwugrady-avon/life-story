-- ============================================================
-- 人生故事 · 回忆录 (Life Story) — Family links setup
-- ============================================================
-- What this file does, in plain words:
--   It adds the two tables behind the "family" feature —
--     * invites      : one row for each invitation a member sends
--                      to a relative (a personal link / QR code).
--     * family_links : one row for each confirmed family link
--                      between two accounts.
--   A member invites a relative with a link. The link already
--   says who the relative is in the family — father's sister
--   （姑姑）, mother's sister （阿姨）, and so on. The relative
--   opens the link, signs in, checks the family word, and taps
--   "confirm". Only then does the link exist, for both people.
--   Later, the family tree page draws the tree from these links.
--
-- How to use it (do this once, AFTER the main supabase-schema.sql):
--   1. Open https://supabase.com and sign in.
--   2. Open the "lifestory" project.
--   3. On the left, open "SQL Editor" -> "New query".
--   4. Paste this whole file in and press "Run".
--   It is safe to run more than once — existing tables and
--   data are left alone.
--
-- Privacy, in plain words:
--   * An invite link is for ONE person. It carries a long random
--     token nobody can guess, it expires, and the sender can
--     cancel （撤销） it at any time before it is used.
--   * Nobody can see anyone else's invites or family links.
--     The database rules below (RLS) enforce that.
--   * A family link is only ever created by the accept_family_
--     invite function at the bottom, when the invited person
--     confirms. There is no way to add a link silently.
--   * This file says nothing about stories. A person's private
--     stories stay private; the tree page (a later step) only
--     ever lists stories the writer chose to share, under the
--     same sharing rules as the main schema.
-- ============================================================

-- Needed for generating unique ids and random invite tokens.
create extension if not exists "pgcrypto";

-- ------------------------------------------------------------
-- invites: one row per invitation.
--   relation_key     : who the invited person is to the inviter,
--                      using the word list in family-relations_
--                      MUSE.md (e.g. 'gugu' = father's sister).
--                      The website turns the key into the family
--                      word the inviter sees （姑姑）.
--   side             : which side of the family —
--                      'father' （父系）, 'mother' （母系）,
--                      'own' （自己一辈： brothers, sisters, spouse),
--                      'children' （下一辈）, 'grandchildren' （孙辈）.
--   generation_offset: +1 one generation up (parents, uncles,
--                      aunts), 0 same generation, -1 children
--                      and nephews/nieces, -2 grandchildren.
--                      The tree page groups people by this.
--   invitee_name     : optional — the name the inviter types for
--                      the relative ("my aunt Li"), shown on the
--                      invite page so the right person knows the
--                      link is meant for them. Display only.
--   token            : the secret in the link / QR code. Long
--                      and random; knowing the token is what
--                      lets a visitor peek at the invite (see
--                      invite_preview below) — nothing more.
-- ------------------------------------------------------------
create table if not exists public.invites (
  id                uuid primary key default gen_random_uuid(),
  inviter_id        uuid not null references auth.users (id) on delete cascade,
  relation_key      text not null,
  side              text not null
                      check (side in ('father', 'mother', 'own', 'children', 'grandchildren')),
  generation_offset integer not null default 0
                      check (generation_offset between -2 and 2),
  invitee_name      text not null default '',
  token             text not null unique
                      default encode(gen_random_bytes(24), 'hex'),
  status            text not null default 'pending'
                      check (status in ('pending', 'accepted', 'revoked')),
  expires_at        timestamptz not null default (now() + interval '30 days'),
  accepted_by       uuid references auth.users (id) on delete set null,
  accepted_at       timestamptz,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);

create index if not exists invites_inviter_idx on public.invites (inviter_id);
create index if not exists invites_token_idx   on public.invites (token);

-- ------------------------------------------------------------
-- family_links: one row per confirmed link between two people.
--   person_one / person_two : the two accounts. Person one is
--                      the one who sent the invite.
--   key_one_calls_two: the family word person one uses for
--                      person two (from the invite, or as
--                      corrected by person two at confirm time).
--   key_two_calls_one: the word back the other way. This is
--                      stored, not worked out on the fly, because
--                      the word back sometimes depends on things
--                      only the family knows — e.g. an aunt （姑姑）
--                      calls her brother's child 侄子 or 侄女
--                      depending on the child's sex. At confirm
--                      time the website shows the word it expects
--                      and the invited person can fix it; what
--                      they confirm is what gets stored here.
--   A pair of people can only be linked once — the unique index
--   below covers the pair in either order.
-- ------------------------------------------------------------
create table if not exists public.family_links (
  id                uuid primary key default gen_random_uuid(),
  person_one        uuid not null references auth.users (id) on delete cascade,
  person_two        uuid not null references auth.users (id) on delete cascade,
  key_one_calls_two text not null,
  key_two_calls_one text not null,
  side              text not null
                      check (side in ('father', 'mother', 'own', 'children', 'grandchildren')),
  generation_offset integer not null default 0
                      check (generation_offset between -2 and 2),
  source_invite_id  uuid references public.invites (id) on delete set null,
  created_at        timestamptz not null default now(),
  check (person_one <> person_two)
);

create unique index if not exists family_links_pair_idx
  on public.family_links (least(person_one, person_two), greatest(person_one, person_two));
create index if not exists family_links_one_idx on public.family_links (person_one);
create index if not exists family_links_two_idx on public.family_links (person_two);

-- ------------------------------------------------------------
-- Turn the locks on.
-- ------------------------------------------------------------
alter table public.invites      enable row level security;
alter table public.family_links enable row level security;

-- ------------------------------------------------------------
-- invites rules: the sender manages their own invites.
-- The invited person can also see an invite they accepted
-- (so their family page can show where a link came from).
-- Note there is NO rule letting a signed-in user look an invite
-- up by token — peeking at an invite before sign-in goes through
-- invite_preview() below, and accepting goes through
-- accept_family_invite(). Both check the token themselves.
-- ------------------------------------------------------------
drop policy if exists "invites: read own" on public.invites;
create policy "invites: read own"
  on public.invites for select
  using (auth.uid() = inviter_id or auth.uid() = accepted_by);

drop policy if exists "invites: insert own" on public.invites;
create policy "invites: insert own"
  on public.invites for insert
  with check (auth.uid() = inviter_id and status = 'pending' and accepted_by is null);

drop policy if exists "invites: update own" on public.invites;
create policy "invites: update own"
  on public.invites for update
  using (auth.uid() = inviter_id)
  with check (auth.uid() = inviter_id);

drop policy if exists "invites: delete own" on public.invites;
create policy "invites: delete own"
  on public.invites for delete
  using (auth.uid() = inviter_id);

-- ------------------------------------------------------------
-- family_links rules: each person can see the links they are
-- part of, and either person can remove （解除） a link.
-- There is deliberately NO insert or update rule: new links are
-- created only by accept_family_invite() below, which runs with
-- the database's own permission after checking the invite.
-- ------------------------------------------------------------
drop policy if exists "family_links: read own" on public.family_links;
create policy "family_links: read own"
  on public.family_links for select
  using (auth.uid() = person_one or auth.uid() = person_two);

drop policy if exists "family_links: delete own" on public.family_links;
create policy "family_links: delete own"
  on public.family_links for delete
  using (auth.uid() = person_one or auth.uid() = person_two);

-- ------------------------------------------------------------
-- invite_preview: what a visitor holding an invite link may see
-- BEFORE signing in — and nothing more.
--
-- Why a function? The visitor has no account yet, so the normal
-- rules (which ask "who is signed in?") cannot let them read the
-- invites table at all. This function runs with the database's
-- own permission ("security definer") and hands back only three
-- harmless facts — the inviter's display name, the family-word
-- key, and which side — plus the invite's state, so the page can
-- say "this link has expired" instead of failing silently.
-- It never returns the inviter's account id, phone, or anything
-- about stories. Knowing the long random token is the key; the
-- token is the secret in the link itself.
-- ------------------------------------------------------------
create or replace function public.invite_preview(p_token text)
returns table (
  inviter_name text,
  relation_key text,
  side         text,
  invite_state text    -- 'ok', 'used', 'revoked' or 'expired'
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_invite public.invites%rowtype;
begin
  select * into v_invite from public.invites where token = p_token;
  if not found then
    return query select null::text, null::text, null::text, 'unknown'::text;
    return;
  end if;

  inviter_name := coalesce(
    (select display_name from public.profiles where id = v_invite.inviter_id), '');
  relation_key := v_invite.relation_key;
  side         := v_invite.side;
  invite_state := case
    when v_invite.status = 'accepted' then 'used'
    when v_invite.status = 'revoked'  then 'revoked'
    when v_invite.expires_at < now()  then 'expired'
    else 'ok'
  end;
  return next;
end;
$$;

-- ------------------------------------------------------------
-- accept_family_invite: the invited person confirms.
-- Called by the website after sign-in, when the relative taps
-- "confirm" on the invite page. It checks everything in one go —
-- signed in, invite still pending, not expired, not your own
-- invite, not already linked — then creates the family link and
-- marks the invite accepted together, so the two can never get
-- out of step.
--
--   p_token          : the secret from the link.
--   p_relation_key   : the family word as confirmed on screen —
--                      the invite's key, or the corrected one if
--                      the relative fixed it.
--   p_reciprocal_key : the word back the other way, as shown and
--                      confirmed on screen (see family_links).
-- Returns the new link's id, or raises an error with a short
-- reason the website can show.
-- ------------------------------------------------------------
create or replace function public.accept_family_invite(
  p_token          text,
  p_relation_key   text,
  p_reciprocal_key text
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_invite public.invites%rowtype;
  v_me     uuid := auth.uid();
  v_link   uuid;
begin
  if v_me is null then
    raise exception 'not_signed_in';
  end if;

  select * into v_invite from public.invites where token = p_token for update;
  if not found then
    raise exception 'invite_not_found';
  end if;
  if v_invite.status = 'revoked' then
    raise exception 'invite_revoked';
  end if;
  if v_invite.status = 'accepted' then
    raise exception 'invite_already_used';
  end if;
  if v_invite.expires_at < now() then
    raise exception 'invite_expired';
  end if;
  if v_invite.inviter_id = v_me then
    raise exception 'own_invite';
  end if;
  if exists (
    select 1 from public.family_links
    where (person_one = v_invite.inviter_id and person_two = v_me)
       or (person_one = v_me and person_two = v_invite.inviter_id)
  ) then
    raise exception 'already_linked';
  end if;

  insert into public.family_links (
    person_one, person_two, key_one_calls_two, key_two_calls_one,
    side, generation_offset, source_invite_id
  ) values (
    v_invite.inviter_id, v_me, p_relation_key, p_reciprocal_key,
    v_invite.side, v_invite.generation_offset, v_invite.id
  )
  returning id into v_link;

  update public.invites
     set status = 'accepted', accepted_by = v_me,
         accepted_at = now(), updated_at = now()
   where id = v_invite.id;

  return v_link;
end;
$$;

-- ------------------------------------------------------------
-- Housekeeping: keep invites' updated_at honest (same helper
-- the main schema defines for stories — redefining it here with
-- "or replace" is harmless and keeps this file runnable alone).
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

drop trigger if exists invites_touch_updated_at on public.invites;
create trigger invites_touch_updated_at
  before update on public.invites
  for each row execute function public.touch_updated_at();

-- Done. After running this, the website's family pages can be
-- switched on: members can send invite links, relatives can
-- confirm them, and the family tree can be drawn from the links.

-- ------------------------------------------------------------
-- One older line, added so today finishes both jobs at once:
-- let a story's original (word-for-word) words save in the cloud
-- too, not only on the phone. Safe to run again.
-- ------------------------------------------------------------
alter table public.stories add column if not exists original_body text;
