-- Habits with an amount (8 glasses, 20 minutes) and a daily note of sleep and
-- mood. Private like the rest; XP is for writing it down, not for the answer.

alter table public.habits
  -- How much makes a day count; 1 for the habits that are only marked.
  add column daily_amount integer not null default 1 check (daily_amount between 1 and 100000),
  add column unit text not null default '' check (char_length(unit) <= 20);

-- goal is the habit's daily_amount when it was written, so changing the habit
-- does not undo the days already done.
alter table public.habit_logs
  add column amount integer not null default 1 check (amount between 1 and 1000000),
  add column goal integer not null default 1 check (goal between 1 and 100000);

-- One per day, id `<user>:<day>`. The sleep is of the night before.
create table public.daily_checkins (
  id text primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  day date not null,
  sleep_minutes smallint check (sleep_minutes between 0 and 1440),
  -- 1 very bad to 5 very good.
  mood smallint check (mood between 1 and 5),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (sleep_minutes is not null or mood is not null)
);

create index daily_checkins_user_updated_idx on public.daily_checkins (user_id, updated_at);
create trigger daily_checkins_updated_at before update on public.daily_checkins
  for each row execute function public.set_updated_at();
create trigger daily_checkins_id before insert or update on public.daily_checkins
  for each row execute function public.weight_log_id();
alter table public.daily_checkins enable row level security;
revoke all on table public.daily_checkins from public, anon, authenticated;
grant select, insert, update on table public.daily_checkins to authenticated;
create policy "daily_checkins: read own" on public.daily_checkins
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "daily_checkins: insert own" on public.daily_checkins
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "daily_checkins: update own" on public.daily_checkins
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- As before, but a day counts only once its amount is reached.
create or replace function public.award_habit_xp()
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
  if new.deleted_at is not null or new.amount < new.goal
    or not public.day_earns_xp(new.user_id, new.day) then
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
    where l.habit_id = new.habit_id and l.deleted_at is null and l.amount >= l.goal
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

-- checkin_day: sleep or mood written down, once a day, 5 XP.
create function public.award_checkin_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.deleted_at is null and public.day_earns_xp(new.user_id, new.day) then
    insert into public.xp_events (user_id, kind, xp, ref_id)
    values (new.user_id, 'checkin_day', 5, md5(new.id || ':checkin')::uuid)
    on conflict (user_id, kind, ref_id) do nothing;
  end if;
  return new;
end;
$$;
create trigger daily_checkins_award_xp after insert or update on public.daily_checkins
  for each row execute function public.award_checkin_xp();
revoke all on function public.award_checkin_xp() from public, anon, authenticated;
