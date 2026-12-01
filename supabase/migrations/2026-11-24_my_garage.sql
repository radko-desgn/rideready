-- ════════════════════════════════════════════════════════════════════════════
-- My Garage: bikes, saves.bike_id, tyre_saves, per-user caps
-- ════════════════════════════════════════════════════════════════════════════
--
-- RUN THIS IN THE SUPABASE SQL EDITOR BEFORE DEPLOYING THE feat/improvements
-- BRANCH. The app writes saves.bike_id and reads/writes public.tyre_saves; a
-- signed-in user's saves will fail until this has run.
--
-- Safe to re-run: tables/columns/indexes use IF NOT EXISTS, functions use
-- CREATE OR REPLACE, triggers and policies are dropped and recreated, and the
-- composite foreign key is added only when missing.
--
-- Written for PostgreSQL 13+ (no CREATE OR REPLACE TRIGGER, no
-- ON DELETE SET NULL (col)). Check your version first if unsure:
--
-- select version();
--
-- Caps (all per user, enforced here and pre-checked in the client):
--   bikes        5  → raises 'garage_full'
--   saves        5  → raises 'saves_full'
--   tyre_saves   5  → raises 'tyre_saves_full'
--
-- Deleting a bike deletes every save and tyre save linked to it
-- (composite FK (bike_id, user_id) → bikes(id, user_id) ON DELETE CASCADE).
-- The composite key also guarantees a save can only link to its owner's bike.
-- ════════════════════════════════════════════════════════════════════════════

begin;

-- ── Shared trigger functions ────────────────────────────────────────────────

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- Generic per-user row cap. Usage:
--   execute function public.enforce_user_row_cap('<limit>', '<error message>')
-- The advisory lock serialises concurrent inserts by the same user so two
-- parallel requests can't both slip under the cap.
create or replace function public.enforce_user_row_cap()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  cap   integer := tg_argv[0]::integer;
  msg   text    := tg_argv[1];
  n     integer;
begin
  if new.user_id is null then
    return new;  -- NOT NULL / RLS will reject it; nothing to count
  end if;
  perform pg_advisory_xact_lock(hashtext(new.user_id::text));
  execute format('select count(*) from %I.%I where user_id = $1', tg_table_schema, tg_table_name)
    into n
    using new.user_id;
  if n >= cap then
    raise exception '%', msg using errcode = 'P0001';
  end if;
  return new;
end;
$$;


-- ── bikes ───────────────────────────────────────────────────────────────────

create table if not exists public.bikes (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name            text not null check (char_length(btrim(name)) >= 1 and char_length(name) <= 60),
  brand           text check (brand is null or char_length(brand) <= 60),
  model           text check (model is null or char_length(model) <= 60),
  year            smallint check (year is null or year between 1990 and 2100),
  category        text not null check (category in ('xc', 'trail', 'all_mountain', 'enduro', 'dh')),
  is_ebike        boolean not null default false,
  bike_weight_kg  numeric(5,2) check (bike_weight_kg is null or bike_weight_kg between 5 and 60),
  rider_weight_kg numeric(5,2) check (rider_weight_kg is null or rider_weight_kg between 20 and 200),
  suspension      jsonb not null default '{}'::jsonb check (jsonb_typeof(suspension) = 'object'),
  tyres           jsonb not null default '{}'::jsonb check (jsonb_typeof(tyres) = 'object'),
  schema_version  smallint not null default 1,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  constraint bikes_id_user_id_key unique (id, user_id)
);

create index if not exists bikes_user_created_idx on public.bikes (user_id, created_at);

drop trigger if exists bikes_touch_updated_at on public.bikes;
create trigger bikes_touch_updated_at
  before update on public.bikes
  for each row execute function public.touch_updated_at();

drop trigger if exists bikes_enforce_cap on public.bikes;
create trigger bikes_enforce_cap
  before insert on public.bikes
  for each row execute function public.enforce_user_row_cap('5', 'garage_full');

alter table public.bikes enable row level security;

drop policy if exists bikes_select_own on public.bikes;
create policy bikes_select_own on public.bikes
  for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists bikes_insert_own on public.bikes;
create policy bikes_insert_own on public.bikes
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists bikes_update_own on public.bikes;
create policy bikes_update_own on public.bikes
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists bikes_delete_own on public.bikes;
create policy bikes_delete_own on public.bikes
  for delete to authenticated
  using ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.bikes to authenticated;


-- ── saves: link to a bike + cap ─────────────────────────────────────────────

alter table public.saves add column if not exists bike_id uuid;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'saves_bike_fk' and conrelid = 'public.saves'::regclass
  ) then
    alter table public.saves
      add constraint saves_bike_fk
      foreign key (bike_id, user_id) references public.bikes (id, user_id)
      on delete cascade;
  end if;
end;
$$;

create index if not exists saves_bike_id_idx on public.saves (bike_id) where bike_id is not null;

drop trigger if exists saves_enforce_cap on public.saves;
create trigger saves_enforce_cap
  before insert on public.saves
  for each row execute function public.enforce_user_row_cap('5', 'saves_full');


-- ── tyre_saves (moved from localStorage) ────────────────────────────────────
-- data holds the tyre calc payload (see TyreSave in index.html):
--   { v, wheelSize, terrain, rideStyle,
--     front: { brand, model, widthIn, tubeless, insert, psi } | null,
--     rear:  { ... } | null }

create table if not exists public.tyre_saves (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  bike_id     uuid,
  name        text not null check (char_length(btrim(name)) >= 1 and char_length(name) <= 60),
  weight_kg   numeric(5,2) check (weight_kg is null or weight_kg between 20 and 200),
  data        jsonb not null check (jsonb_typeof(data) = 'object'),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint tyre_saves_bike_fk
    foreign key (bike_id, user_id) references public.bikes (id, user_id)
    on delete cascade
);

create index if not exists tyre_saves_user_created_idx on public.tyre_saves (user_id, created_at);
create index if not exists tyre_saves_bike_id_idx on public.tyre_saves (bike_id) where bike_id is not null;

drop trigger if exists tyre_saves_touch_updated_at on public.tyre_saves;
create trigger tyre_saves_touch_updated_at
  before update on public.tyre_saves
  for each row execute function public.touch_updated_at();

drop trigger if exists tyre_saves_enforce_cap on public.tyre_saves;
create trigger tyre_saves_enforce_cap
  before insert on public.tyre_saves
  for each row execute function public.enforce_user_row_cap('5', 'tyre_saves_full');

alter table public.tyre_saves enable row level security;

drop policy if exists tyre_saves_select_own on public.tyre_saves;
create policy tyre_saves_select_own on public.tyre_saves
  for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists tyre_saves_insert_own on public.tyre_saves;
create policy tyre_saves_insert_own on public.tyre_saves
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists tyre_saves_update_own on public.tyre_saves;
create policy tyre_saves_update_own on public.tyre_saves
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists tyre_saves_delete_own on public.tyre_saves;
create policy tyre_saves_delete_own on public.tyre_saves
  for delete to authenticated
  using ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.tyre_saves to authenticated;

commit;
