-- Goals that are neither money nor health, and the small steps to each one.
-- They pay no XP.
create table public.life_goals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  icon text not null default 'tag' check (char_length(icon) between 1 and 40),
  -- Why it matters, in the user's words.
  why text not null default '' check (char_length(why) <= 200),
  target_on date,
  done_on date,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id)
);

create table public.life_goal_steps (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  goal_id uuid not null,
  name text not null check (char_length(name) between 1 and 80),
  position integer not null default 0 check (position >= 0),
  due_on date,
  done_on date,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (goal_id, user_id) references public.life_goals (id, user_id) on delete cascade
);

create index life_goals_user_updated_idx on public.life_goals (user_id, updated_at);
create index life_goal_steps_user_updated_idx on public.life_goal_steps (user_id, updated_at);
create index life_goal_steps_goal_idx on public.life_goal_steps (goal_id, user_id);

create trigger life_goals_updated_at before update on public.life_goals
  for each row execute function public.set_updated_at();
create trigger life_goal_steps_updated_at before update on public.life_goal_steps
  for each row execute function public.set_updated_at();

alter table public.life_goals enable row level security;
alter table public.life_goal_steps enable row level security;
revoke all on table public.life_goals, public.life_goal_steps from public, anon, authenticated;
grant select, insert, update on table public.life_goals, public.life_goal_steps to authenticated;

create policy "life_goals: read own" on public.life_goals
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "life_goals: insert own" on public.life_goals
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "life_goals: update own" on public.life_goals
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "life_goal_steps: read own" on public.life_goal_steps
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "life_goal_steps: insert own" on public.life_goal_steps
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "life_goal_steps: update own" on public.life_goal_steps
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
