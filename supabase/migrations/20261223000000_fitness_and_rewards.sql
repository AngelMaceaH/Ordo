-- Fitness (habits and weight) and rewards bought with XP. Private to each
-- user. XP is for logging and for keeping at it, never for what the scale says.

-- ---------------------------------------------------------------------------
-- Habits
-- ---------------------------------------------------------------------------
create table public.habits (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  icon text not null default 'fitness' check (char_length(icon) <= 40),
  -- Days of the week it is meant to be done.
  weekly_target smallint not null check (weekly_target between 1 and 7),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id)
);

-- One row per habit and day, unmarked with deleted_at. The id is
-- `<habit>:<day>`, so two devices marking the same day offline meet in one row.
create table public.habit_logs (
  id text primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  habit_id uuid not null,
  day date not null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (habit_id, user_id) references public.habits (id, user_id) on delete cascade
);

-- ---------------------------------------------------------------------------
-- Weight: one per day, id `<user>:<day>`. Grams, so no unit loses precision.
-- ---------------------------------------------------------------------------
create table public.weight_logs (
  id text primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  day date not null,
  grams integer not null check (grams between 20000 and 400000),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- One row per user; its id is the user's.
create table public.fitness_settings (
  id uuid primary key default auth.uid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  weight_unit text not null default 'lb' check (weight_unit in ('lb', 'kg')),
  target_grams integer check (target_grams between 20000 and 400000),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (id = user_id)
);

-- ---------------------------------------------------------------------------
-- Rewards the user sets for themselves, and the times they took one.
-- ---------------------------------------------------------------------------
create table public.rewards (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  icon text not null default 'redeem' check (char_length(icon) <= 40),
  cost_xp integer not null check (cost_xp between 1 and 1000000),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Keeps the name and the price it had. Only redeem_reward writes here.
create table public.reward_redemptions (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  reward_id uuid references public.rewards (id) on delete set null,
  name text not null,
  icon text not null,
  cost_xp integer not null check (cost_xp > 0),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Level and streak come from total_xp, which never goes down. What is left to
-- spend is total_xp - spent_xp.
alter table public.user_stats
  add column spent_xp bigint not null default 0,
  add constraint user_stats_spent_xp_check check (spent_xp between 0 and total_xp);

-- ---------------------------------------------------------------------------
-- Same rules for every table: own rows only, indexed for the sync.
-- ---------------------------------------------------------------------------
do $$
declare
  t text;
begin
  foreach t in array array['habits', 'habit_logs', 'weight_logs', 'fitness_settings', 'rewards', 'reward_redemptions'] loop
    execute format('create index %I on public.%I (user_id, updated_at)', t || '_user_updated_idx', t);
    execute format(
      'create trigger %I before update on public.%I for each row execute function public.set_updated_at()',
      t || '_updated_at', t);
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from public, anon, authenticated', t);
    execute format('grant select on table public.%I to authenticated', t);
    execute format(
      'create policy %I on public.%I for select to authenticated using ((select auth.uid()) = user_id)',
      t || ': read own', t);
    if t <> 'reward_redemptions' then
      execute format('grant insert, update on table public.%I to authenticated', t);
      execute format(
        'create policy %I on public.%I for insert to authenticated with check ((select auth.uid()) = user_id)',
        t || ': insert own', t);
      execute format(
        'create policy %I on public.%I for update to authenticated '
        'using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id)',
        t || ': update own', t);
    end if;
  end loop;
end $$;

-- The server names these rows, so nobody can take the id of another's.
create function public.habit_log_id()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.id := new.habit_id::text || ':' || to_char(new.day, 'YYYY-MM-DD');
  return new;
end;
$$;

create function public.weight_log_id()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.id := new.user_id::text || ':' || to_char(new.day, 'YYYY-MM-DD');
  return new;
end;
$$;

create trigger habit_logs_id before insert or update on public.habit_logs
  for each row execute function public.habit_log_id();
create trigger weight_logs_id before insert or update on public.weight_logs
  for each row execute function public.weight_log_id();

-- ---------------------------------------------------------------------------
-- XP
--   habit_done    a habit marked, up to 3 per day          5 XP
--   habit_week    a habit's week completed, up to 3        10 XP
--   weight_week   the weight written down, once a week     10 XP
-- Weeks start on Monday. A day still pays when it arrives up to a week late
-- (logged without a connection). Unmarking takes nothing away, and marking
-- again does not pay twice.
-- ---------------------------------------------------------------------------
create function public.day_earns_xp(p_user uuid, p_day date)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_day between d.today - 7 and d.today
  from (
    select (now() at time zone coalesce(
      (select p.timezone from public.profiles p where p.id = p_user), 'UTC'))::date as today
  ) d;
$$;

create function public.award_habit_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_week date := date_trunc('week', new.day)::date;
  v_target integer;
  v_paid integer;
begin
  if new.deleted_at is not null or not public.day_earns_xp(new.user_id, new.day) then
    return new;
  end if;
  -- One at a time per user, so two devices cannot both be the third.
  perform pg_advisory_xact_lock(hashtextextended('fitness_xp:' || new.user_id, 0));

  select count(*) into v_paid
  from public.habit_logs l
  join public.xp_events e
    on e.user_id = l.user_id and e.kind = 'habit_done' and e.ref_id = md5(l.id)::uuid
  where l.user_id = new.user_id and l.day = new.day;
  if v_paid < 3 then
    insert into public.xp_events (user_id, kind, xp, ref_id)
    values (new.user_id, 'habit_done', 5, md5(new.id)::uuid)
    on conflict (user_id, kind, ref_id) do nothing;
  end if;

  select h.weekly_target into v_target from public.habits h where h.id = new.habit_id;
  if (
    select count(*) from public.habit_logs l
    where l.habit_id = new.habit_id and l.deleted_at is null
      and l.day >= v_week and l.day < v_week + 7
  ) >= v_target then
    select count(*) into v_paid
    from public.habits h
    join public.xp_events e
      on e.user_id = h.user_id and e.kind = 'habit_week'
      and e.ref_id = md5(h.id::text || ':week:' || to_char(v_week, 'YYYY-MM-DD'))::uuid
    where h.user_id = new.user_id;
    if v_paid < 3 then
      insert into public.xp_events (user_id, kind, xp, ref_id)
      values (new.user_id, 'habit_week', 10,
        md5(new.habit_id::text || ':week:' || to_char(v_week, 'YYYY-MM-DD'))::uuid)
      on conflict (user_id, kind, ref_id) do nothing;
    end if;
  end if;
  return new;
end;
$$;

create function public.award_weight_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.deleted_at is null and public.day_earns_xp(new.user_id, new.day) then
    insert into public.xp_events (user_id, kind, xp, ref_id)
    values (new.user_id, 'weight_week', 10,
      md5(new.user_id::text || ':week:' || to_char(date_trunc('week', new.day), 'YYYY-MM-DD'))::uuid)
    on conflict (user_id, kind, ref_id) do nothing;
  end if;
  return new;
end;
$$;

create trigger habit_logs_award_xp after insert or update on public.habit_logs
  for each row execute function public.award_habit_xp();
create trigger weight_logs_award_xp after insert or update on public.weight_logs
  for each row execute function public.award_weight_xp();

-- Takes a reward for its price. p_id comes from the app, so a retry after a
-- lost answer charges once. Fails with P0001 when the XP is not enough.
create function public.redeem_reward(p_reward uuid, p_id uuid)
returns public.reward_redemptions
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_reward public.rewards%rowtype;
  v_row public.reward_redemptions%rowtype;
begin
  -- Locks the balance until the end.
  perform 1 from public.user_stats s where s.user_id = v_uid for update;

  select * into v_row from public.reward_redemptions r where r.id = p_id and r.user_id = v_uid;
  if found then
    return v_row;
  end if;

  select * into v_reward from public.rewards r
  where r.id = p_reward and r.user_id = v_uid and r.deleted_at is null;
  if not found then
    raise exception 'Reward not found' using errcode = 'P0002';
  end if;

  update public.user_stats s
  set spent_xp = s.spent_xp + v_reward.cost_xp, updated_at = now()
  where s.user_id = v_uid and s.total_xp - s.spent_xp >= v_reward.cost_xp;
  if not found then
    raise exception 'Not enough XP' using errcode = 'P0001';
  end if;

  insert into public.reward_redemptions (id, user_id, reward_id, name, icon, cost_xp)
  values (p_id, v_uid, v_reward.id, v_reward.name, v_reward.icon, v_reward.cost_xp)
  returning * into v_row;
  return v_row;
end;
$$;

revoke all on function public.habit_log_id() from public, anon, authenticated;
revoke all on function public.weight_log_id() from public, anon, authenticated;
revoke all on function public.day_earns_xp(uuid, date) from public, anon, authenticated;
revoke all on function public.award_habit_xp() from public, anon, authenticated;
revoke all on function public.award_weight_xp() from public, anon, authenticated;
revoke all on function public.redeem_reward(uuid, uuid) from public, anon;
grant execute on function public.redeem_reward(uuid, uuid) to authenticated;
