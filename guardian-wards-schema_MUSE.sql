-- ============================================================
-- 人生故事 · 回忆录 (Life Story) — Guardian wards setup
-- (a THIRD paste — run AFTER supabase-schema.sql,
--  family-schema.sql and family-stories-policy_MUSE.sql)
-- ============================================================
-- What this file does, in plain words:
--   Some children are too young for an account of their own.
--   On this site the rule is:
--
--   * Under 12 — a child has NO account and cannot sign in.
--     A parent or grandparent (the guardian) signs the child
--     up instead: the child lives in this new table as a
--     "ward" record under the guardian's name, appears on the
--     Family Story Tree hanging from the guardian, marked
--     监护人代管 (in the guardian's care), and writes together
--     with the guardian, on the guardian's account.
--
--   * 12 to 18 — a child MAY register an account of their own.
--     A guardian can still keep a ward record for them in the
--     meantime. Once the child has registered, the guardian
--     deletes the ward record and the two link up the normal
--     way instead (an invite link, like any other relative) —
--     from then on the child is a person on the tree with
--     their own account, not a ward.
--
--   This file:
--   1. Makes one small table, guardian_wards: one row for each
--      child a guardian has signed up — the child's name, an
--      optional year of birth, and the family word for what
--      the GUARDIAN calls the child (儿子, 孙女, 侄子 …), using
--      the same relation keys the invites and family links use.
--
--   2. Locks the table down: a signed-in person can read,
--      add, change and remove ONLY their own ward rows —
--      the rows where they are the guardian. Nobody else can
--      touch them, not even other family members.
--
--   3. Adds one helper, my_family_wards(), that hands a
--      signed-in person every ward they are allowed to see on
--      their Family Story Tree: their own wards, plus the
--      wards of relatives they are linked to in family_links
--      (so a grandmother can see the grandchild her daughter
--      signed up, hanging from the daughter). It returns
--      nothing for anyone not signed in.
--
-- How to use it (do this once):
--   1. Open https://supabase.com and sign in.
--   2. Open the "lifestory" project.
--   3. On the left, open "SQL Editor" -> "New query".
--   4. Paste this whole file in and press "Run".
--   It is safe to run more than once.
-- ============================================================

-- ------------------------------------------------------------
-- 1. The wards table: one row per child signed up by a
--    guardian. relation_key is what the GUARDIAN calls the
--    child (the site's existing REL keys); side is the same
--    side word the invites carry (children / grandchildren).
-- ------------------------------------------------------------
create table if not exists public.guardian_wards (
  id           uuid primary key default gen_random_uuid(),
  guardian_id  uuid not null references public.profiles (id) on delete cascade,
  child_name   text not null,
  birth_year   integer check (birth_year is null or birth_year between 1900 and 2100),
  relation_key text not null,
  side         text not null default '',
  created_at   timestamptz not null default now()
);
create index if not exists guardian_wards_guardian_idx
  on public.guardian_wards (guardian_id);

-- ------------------------------------------------------------
-- 2. The table's rules: a guardian — and only the guardian —
--    can see, add, change and remove their own ward rows.
-- ------------------------------------------------------------
alter table public.guardian_wards enable row level security;

drop policy if exists "guardian_wards: read own" on public.guardian_wards;
create policy "guardian_wards: read own"
  on public.guardian_wards for select
  using (guardian_id = auth.uid());

drop policy if exists "guardian_wards: add own" on public.guardian_wards;
create policy "guardian_wards: add own"
  on public.guardian_wards for insert
  with check (guardian_id = auth.uid());

drop policy if exists "guardian_wards: change own" on public.guardian_wards;
create policy "guardian_wards: change own"
  on public.guardian_wards for update
  using (guardian_id = auth.uid())
  with check (guardian_id = auth.uid());

drop policy if exists "guardian_wards: remove own" on public.guardian_wards;
create policy "guardian_wards: remove own"
  on public.guardian_wards for delete
  using (guardian_id = auth.uid());

-- ------------------------------------------------------------
-- 3. my_family_wards(): the wards a signed-in person may see
--    on their Family Story Tree — their own wards, and the
--    wards of any relative they are linked to in family_links
--    (is_family() is the helper family-stories-policy added).
--    Runs with the database's own permission so the tree can
--    draw a relative's ward even though the table rules above
--    only ever hand a guardian their own rows directly.
--    It returns nothing for anyone not signed in.
-- ------------------------------------------------------------
create or replace function public.my_family_wards()
returns table (
  ward_id      uuid,
  guardian_id  uuid,
  child_name   text,
  birth_year   integer,
  relation_key text,
  side         text,
  created_at   timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select
    w.id,
    w.guardian_id,
    w.child_name,
    w.birth_year,
    w.relation_key,
    w.side,
    w.created_at
  from public.guardian_wards w
  where auth.uid() is not null
    and (
      w.guardian_id = auth.uid()
      or public.is_family(auth.uid(), w.guardian_id)
    );
$$;

-- Done. After running this, a guardian can sign a child up
-- from the 家人故事 page, the child appears on the Family
-- Story Tree under the guardian with the 监护人代管 mark,
-- and linked relatives see the child on their trees too.
