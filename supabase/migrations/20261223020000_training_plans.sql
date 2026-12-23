-- The user's exercise routine: what it is for, which days and for how long.
-- The exercises of each day come from the app. A day is done when its habit is
-- marked, so it pays the XP of that habit and nothing more.
create table public.training_plans (
  -- One per user.
  id uuid primary key default auth.uid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  habit_id uuid not null,
  goal text not null check (goal in ('lose', 'strength', 'health')),
  place text not null check (place in ('home', 'dumbbells', 'gym')),
  level text not null check (level in ('beginner', 'intermediate')),
  -- One bit per day, Monday is 1; at least one day of rest.
  weekdays smallint not null check (weekdays between 1 and 126),
  minutes smallint not null check (minutes between 10 and 180),
  low_impact boolean not null default false,
  starts_on date not null,
  ends_on date not null,
  -- Exercises the user changed for others, by id.
  swaps jsonb not null default '{}' check (jsonb_typeof(swaps) = 'object' and length(swaps::text) <= 4000),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (id = user_id),
  check (ends_on > starts_on and ends_on <= starts_on + 731),
  foreign key (habit_id, user_id) references public.habits (id, user_id) on delete cascade
);

create index training_plans_user_updated_idx on public.training_plans (user_id, updated_at);
create trigger training_plans_updated_at before update on public.training_plans
  for each row execute function public.set_updated_at();
alter table public.training_plans enable row level security;
revoke all on table public.training_plans from public, anon, authenticated;
grant select, insert, update on table public.training_plans to authenticated;
create policy "training_plans: read own" on public.training_plans
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "training_plans: insert own" on public.training_plans
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "training_plans: update own" on public.training_plans
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
