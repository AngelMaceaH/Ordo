-- Habits with an amount, and sleep and mood. Everything rolls back.
-- Run: Get-Content supabase/tests/wellbeing_checkins_test.sql |
--        docker exec -i supabase_db_Ordo psql -U postgres -v ON_ERROR_STOP=1 -q
begin;

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-0000000000e' || n)::uuid, 'wellbeing-' || n || '@example.test'
from generate_series(1, 2) n;
update public.profiles set timezone = 'America/Tegucigalpa' where id::text like '00000000-0000-0000-0000-0000000000e%';

create function pg_temp.today() returns date language sql as
$$ select (now() at time zone 'America/Tegucigalpa')::date $$;
create function pg_temp.xp(p_kind text) returns bigint language sql as
$$ select coalesce(sum(xp), 0) from public.xp_events where user_id = auth.uid() and kind = p_kind $$;
create function pg_temp.drink(p_day date, p_amount integer, p_goal integer) returns void language sql as $$
  insert into public.habit_logs (id, habit_id, day, amount, goal)
  values ('x', '10000000-0000-0000-0000-0000000000e1', p_day, p_amount, p_goal)
  on conflict (id) do update set amount = excluded.amount, goal = excluded.goal
$$;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated"}';

do $$
declare
  d date := pg_temp.today();
begin
  insert into public.habits (id, name, weekly_target, daily_amount, unit)
  values ('10000000-0000-0000-0000-0000000000e1', 'Agua', 1, 8, 'vasos');
  insert into public.habit_logs (id, habit_id, day, amount, goal)
  values ('x', '10000000-0000-0000-0000-0000000000e1', d, 1, 8);
  perform pg_temp.drink(d, 7, 8);
  assert pg_temp.xp('habit_done') = 0 and pg_temp.xp('habit_week') = 0, 'not there yet';
  perform pg_temp.drink(d, 8, 8);
  assert pg_temp.xp('habit_done') = 5 and pg_temp.xp('habit_week') = 10, 'reached';
  perform pg_temp.drink(d, 7, 8);
  perform pg_temp.drink(d, 9, 8);
  assert pg_temp.xp('habit_done') = 5, 'once';

  insert into public.daily_checkins (id, day, mood) values ('x', d, 2);
  assert (select id from public.daily_checkins) = '00000000-0000-0000-0000-0000000000e1:' || to_char(d, 'YYYY-MM-DD');
  insert into public.daily_checkins (id, day, mood, sleep_minutes) values ('x', d, 5, 450)
    on conflict (id) do update set mood = excluded.mood, sleep_minutes = excluded.sleep_minutes;
  assert pg_temp.xp('checkin_day') = 5, 'once a day, whatever the answer';
  assert (select sleep_minutes from public.daily_checkins) = 450;
  insert into public.daily_checkins (id, day, mood) values ('x', d - 8, 3);
  assert pg_temp.xp('checkin_day') = 5, 'long ago does not pay';
  begin
    insert into public.daily_checkins (id, day) values ('x', d - 1);
    assert false, 'an empty one';
  exception when check_violation then null;
  end;
  begin
    insert into public.daily_checkins (id, day, mood) values ('x', d - 1, 6);
    assert false, 'no such mood';
  exception when check_violation then null;
  end;
end $$;

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated"}';
do $$
begin
  assert (select count(*) from public.daily_checkins) = 0, 'private';
  update public.daily_checkins set mood = 1;
  assert not found, 'nor writable';
  begin
    insert into public.daily_checkins (id, user_id, day, mood)
    values ('x', '00000000-0000-0000-0000-0000000000e1', pg_temp.today() - 2, 1);
    assert false, 'not theirs';
  exception when insufficient_privilege then null;
  end;
end $$;

set local role anon;
do $$
begin
  begin
    perform 1 from public.daily_checkins;
    assert false, 'signed in only';
  exception when insufficient_privilege then null;
  end;
end $$;
rollback;
