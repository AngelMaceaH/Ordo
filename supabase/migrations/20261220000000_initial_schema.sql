-- Ordo initial schema: profiles, finance core and gamification.
-- Money is stored as bigint minor units + ISO 4217 code. Never numeric/float.
-- Every user-owned table has RLS enabled and is scoped to auth.uid().

-- ---------------------------------------------------------------------------
-- Enums
-- ---------------------------------------------------------------------------
create type public.account_kind as enum ('cash', 'debit', 'credit', 'savings');
create type public.transaction_direction as enum ('expense', 'income');
create type public.transaction_source as enum ('manual', 'email', 'notification');
create type public.transaction_status as enum ('confirmed', 'pending_review');

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
create function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Profiles
-- ---------------------------------------------------------------------------
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null default '' check (char_length(display_name) <= 80),
  default_currency char(3) not null default 'HNL' check (default_currency ~ '^[A-Z]{3}$'),
  timezone text not null default 'America/Tegucigalpa',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger profiles_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();

alter table public.profiles enable row level security;

create policy "profiles: read own" on public.profiles
  for select to authenticated using ((select auth.uid()) = id);
create policy "profiles: update own" on public.profiles
  for update to authenticated
  using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

-- ---------------------------------------------------------------------------
-- Capture aliases: maps ordo+<alias>@ inbox addresses to a user.
-- Managed by the backend (service role); users can only see their own.
-- ---------------------------------------------------------------------------
create table public.capture_aliases (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  alias text not null unique check (alias ~ '^[a-z0-9][a-z0-9._-]{1,30}$'),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create index capture_aliases_user_idx on public.capture_aliases (user_id);

alter table public.capture_aliases enable row level security;

create policy "capture_aliases: read own" on public.capture_aliases
  for select to authenticated using ((select auth.uid()) = user_id);

-- ---------------------------------------------------------------------------
-- Accounts
-- ---------------------------------------------------------------------------
create table public.accounts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  kind public.account_kind not null,
  currency char(3) not null check (currency ~ '^[A-Z]{3}$'),
  -- Last 4 digits only, used to match bank emails to an account.
  card_last4 char(4) check (card_last4 ~ '^[0-9]{4}$'),
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id)
);

create index accounts_user_idx on public.accounts (user_id);

create trigger accounts_updated_at before update on public.accounts
  for each row execute function public.set_updated_at();

alter table public.accounts enable row level security;

create policy "accounts: all own" on public.accounts
  for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- ---------------------------------------------------------------------------
-- Categories: user_id null = built-in default, readable by everyone.
-- ---------------------------------------------------------------------------
create table public.categories (
  id uuid primary key default gen_random_uuid(),
  user_id uuid default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 40),
  icon text not null default 'tag',
  direction public.transaction_direction not null default 'expense',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index categories_user_idx on public.categories (user_id);

create trigger categories_updated_at before update on public.categories
  for each row execute function public.set_updated_at();

alter table public.categories enable row level security;

create policy "categories: read own and defaults" on public.categories
  for select to authenticated
  using (user_id is null or (select auth.uid()) = user_id);
create policy "categories: insert own" on public.categories
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "categories: update own" on public.categories
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "categories: delete own" on public.categories
  for delete to authenticated using ((select auth.uid()) = user_id);

-- ---------------------------------------------------------------------------
-- Transactions
-- ---------------------------------------------------------------------------
create table public.transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  account_id uuid,
  category_id uuid references public.categories (id) on delete set null,
  direction public.transaction_direction not null,
  amount_minor bigint not null check (amount_minor > 0),
  currency char(3) not null check (currency ~ '^[A-Z]{3}$'),
  merchant text check (char_length(merchant) <= 120),
  note text check (char_length(note) <= 500),
  occurred_at timestamptz not null,
  source public.transaction_source not null default 'manual',
  status public.transaction_status not null default 'confirmed',
  -- Stable id from the capture source (e.g. Gmail message id): idempotency key.
  external_ref text check (char_length(external_ref) <= 200),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- Soft delete so removals sync to offline clients.
  deleted_at timestamptz,
  -- Composite FK guarantees the account belongs to the same user.
  foreign key (account_id, user_id) references public.accounts (id, user_id),
  unique (user_id, source, external_ref)
);

create index transactions_user_occurred_idx on public.transactions (user_id, occurred_at desc);
-- Incremental sync pulls rows changed since the last checkpoint.
create index transactions_user_updated_idx on public.transactions (user_id, updated_at);

create trigger transactions_updated_at before update on public.transactions
  for each row execute function public.set_updated_at();

alter table public.transactions enable row level security;

create policy "transactions: all own" on public.transactions
  for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- ---------------------------------------------------------------------------
-- Gamification: append-only XP ledger + denormalized stats.
-- Clients can read but never write; XP is awarded server-side only.
-- ---------------------------------------------------------------------------
create table public.xp_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  kind text not null check (char_length(kind) <= 50),
  xp integer not null check (xp > 0),
  ref_id uuid,
  created_at timestamptz not null default now(),
  -- One award per action per source row.
  unique (user_id, kind, ref_id)
);

create index xp_events_user_created_idx on public.xp_events (user_id, created_at desc);

alter table public.xp_events enable row level security;

create policy "xp_events: read own" on public.xp_events
  for select to authenticated using ((select auth.uid()) = user_id);

create table public.user_stats (
  user_id uuid primary key references auth.users (id) on delete cascade,
  total_xp bigint not null default 0 check (total_xp >= 0),
  current_streak integer not null default 0 check (current_streak >= 0),
  longest_streak integer not null default 0 check (longest_streak >= 0),
  last_activity_date date,
  updated_at timestamptz not null default now()
);

alter table public.user_stats enable row level security;

create policy "user_stats: read own" on public.user_stats
  for select to authenticated using ((select auth.uid()) = user_id);

-- Applies an XP event to user_stats: total XP and daily streak in the user's
-- own timezone.
create function public.apply_xp_event()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tz text;
  v_today date;
begin
  select coalesce(p.timezone, 'UTC') into v_tz
  from public.profiles p where p.id = new.user_id;
  v_today := (new.created_at at time zone coalesce(v_tz, 'UTC'))::date;

  insert into public.user_stats as s (user_id, total_xp, current_streak, longest_streak, last_activity_date)
  values (new.user_id, new.xp, 1, 1, v_today)
  on conflict (user_id) do update set
    total_xp = s.total_xp + excluded.total_xp,
    current_streak = case
      when s.last_activity_date = v_today then s.current_streak
      when s.last_activity_date = v_today - 1 then s.current_streak + 1
      else 1
    end,
    longest_streak = greatest(
      s.longest_streak,
      case
        when s.last_activity_date = v_today then s.current_streak
        when s.last_activity_date = v_today - 1 then s.current_streak + 1
        else 1
      end
    ),
    last_activity_date = greatest(s.last_activity_date, v_today),
    updated_at = now();
  return new;
end;
$$;

create trigger xp_events_apply after insert on public.xp_events
  for each row execute function public.apply_xp_event();

-- Awards XP when a transaction is recorded manually or confirmed after
-- auto-capture. Idempotent through xp_events' unique key.
create function public.award_transaction_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status = 'confirmed'
     and new.deleted_at is null
     and (tg_op = 'INSERT' or old.status is distinct from 'confirmed') then
    insert into public.xp_events (user_id, kind, xp, ref_id)
    values (
      new.user_id,
      case when new.source = 'manual' then 'transaction_logged' else 'capture_confirmed' end,
      case when new.source = 'manual' then 10 else 5 end,
      new.id
    )
    on conflict (user_id, kind, ref_id) do nothing;
  end if;
  return new;
end;
$$;

create trigger transactions_award_xp after insert or update of status on public.transactions
  for each row execute function public.award_transaction_xp();

-- ---------------------------------------------------------------------------
-- New user bootstrap
-- ---------------------------------------------------------------------------
create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'display_name', ''));
  insert into public.user_stats (user_id) values (new.id);
  return new;
end;
$$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- Trigger functions must not be callable through the API.
revoke execute on function public.apply_xp_event() from public, anon, authenticated;
revoke execute on function public.award_transaction_xp() from public, anon, authenticated;
revoke execute on function public.handle_new_user() from public, anon, authenticated;
