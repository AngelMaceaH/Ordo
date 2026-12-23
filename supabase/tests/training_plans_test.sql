-- The exercise routine: one per user, valid and private. Everything rolls back.
-- Run: Get-Content supabase/tests/training_plans_test.sql |
--        docker exec -i supabase_db_Ordo psql -U postgres -v ON_ERROR_STOP=1 -q
begin;
insert into auth.users (id, email)
select ('00000000-0000-0000-0000-0000000000d' || n)::uuid, 'training-' || n || '@example.test'
from generate_series(1, 2) n;

create function pg_temp.plan(p_habit uuid, p_days integer, p_length integer) returns void language sql as $$
  insert into public.training_plans (habit_id, goal, place, level, weekdays, minutes, starts_on, ends_on)
  values (p_habit, 'lose', 'home', 'beginner', p_days, 30, current_date, current_date + p_length)
  on conflict (id) do update set weekdays = excluded.weekdays, ends_on = excluded.ends_on
$$;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000d1","role":"authenticated"}';
insert into public.habits (id, name, weekly_target) values ('10000000-0000-0000-0000-0000000000d1', 'Ejercicio', 3);
do $$
declare
  h uuid := '10000000-0000-0000-0000-0000000000d1';
begin
  perform pg_temp.plan(h, 21, 84);
  perform pg_temp.plan(h, 5, 84);
  assert (select weekdays from public.training_plans) = 5, 'one, replaced';
  begin
    perform pg_temp.plan(h, 127, 84);
    assert false, 'no day of rest';
  exception when check_violation then null;
  end;
  begin
    perform pg_temp.plan(h, 5, 0);
    assert false, 'ends before it starts';
  exception when check_violation then null;
  end;
end $$;

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000d2","role":"authenticated"}';
do $$
begin
  assert (select count(*) from public.training_plans) = 0, 'private';
  update public.training_plans set minutes = 60;
  assert not found, 'nor writable';
  begin
    perform pg_temp.plan('10000000-0000-0000-0000-0000000000d1', 5, 84);
    assert false, 'not their habit';
  exception when foreign_key_violation then null;
  end;
end $$;
rollback;
