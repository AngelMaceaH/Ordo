-- Habits, weight and rewards: XP rules, privacy and spending. Everything
-- rolls back.
-- Run: Get-Content supabase/tests/fitness_and_rewards_test.sql |
--        docker exec -i supabase_db_Ordo psql -U postgres -v ON_ERROR_STOP=1 -q
begin;

insert into auth.users (id, email)
select ('00000000-0000-0000-0000-0000000000f' || n)::uuid, 'fitness-' || n || '@example.test'
from generate_series(1, 2) n;
update public.profiles set timezone = 'America/Tegucigalpa' where id::text like '00000000-0000-0000-0000-0000000000f%';

create function pg_temp.today() returns date language sql as
$$ select (now() at time zone 'America/Tegucigalpa')::date $$;
create function pg_temp.xp(p_kind text) returns bigint language sql as
$$ select coalesce(sum(xp), 0) from public.xp_events where user_id = auth.uid() and kind = p_kind $$;
create function pg_temp.mark(p_habit integer, p_day date, p_on boolean default true) returns void language sql as $$
  insert into public.habit_logs (id, user_id, habit_id, day, deleted_at)
  values ('x', auth.uid(), ('10000000-0000-0000-0000-00000000000' || p_habit)::uuid, p_day, case when p_on then null else now() end)
  on conflict (id) do update set deleted_at = excluded.deleted_at
$$;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000f1","role":"authenticated"}';

insert into public.habits (id, name, weekly_target)
select ('10000000-0000-0000-0000-00000000000' || n)::uuid, 'Hábito ' || n, case when n = 1 then 1 else 7 end
from generate_series(1, 5) n;

do $$
declare
  d date := pg_temp.today();
  monday date := date_trunc('week', pg_temp.today())::date;
begin
  perform pg_temp.mark(2, d);
  assert pg_temp.xp('habit_done') = 5, 'a mark';
  assert (select id from public.habit_logs) = '10000000-0000-0000-0000-000000000002:' || to_char(d, 'YYYY-MM-DD'), 'named by the server';
  perform pg_temp.mark(2, d, false);
  perform pg_temp.mark(2, d);
  assert pg_temp.xp('habit_done') = 5, 'marking again does not pay twice';
  assert (select count(*) from public.habit_logs) = 1, 'one row a day';

  perform pg_temp.mark(n, d) from generate_series(3, 5) n;
  assert pg_temp.xp('habit_done') = 15, 'three a day at most';
  assert pg_temp.xp('habit_week') = 0, 'no week done yet';
  perform pg_temp.mark(1, d);
  assert pg_temp.xp('habit_week') = 10, 'the week''s goal, also past the third mark';
  perform pg_temp.mark(1, d - 1);
  assert pg_temp.xp('habit_done') = 20, 'yesterday has its own three';

  perform pg_temp.mark(1, d - 8);
  perform pg_temp.mark(1, d + 1);
  assert pg_temp.xp('habit_done') = 20, 'neither long ago nor the future pays';

  -- Three completed weeks pay, the fourth does not.
  update public.habits set weekly_target = 1;
  perform pg_temp.mark(n, d) from generate_series(2, 5) n;
  assert (select count(*) from public.habits h join public.xp_events e
    on e.kind = 'habit_week' and e.ref_id = md5(h.id::text || ':week:' || to_char(monday, 'YYYY-MM-DD'))::uuid) = 3, 'three weeks at most';

  insert into public.weight_logs (id, day, grams) values ('x', d, 80000);
  assert pg_temp.xp('weight_week') = 10, 'the weight';
  insert into public.weight_logs (id, day, grams) values ('x', d, 79500)
    on conflict (id) do update set grams = excluded.grams;
  assert pg_temp.xp('weight_week') = 10 and (select grams from public.weight_logs) = 79500, 'corrected, paid once';

  begin
    insert into public.weight_logs (id, day, grams) values ('x', d - 2, 5);
    assert false, 'an impossible weight';
  exception when check_violation then null;
  end;
end $$;

-- Rewards.
do $$
declare
  v_total bigint;
  v_xp bigint;
begin
  select total_xp into v_total from public.user_stats;
  insert into public.rewards (id, name, cost_xp) values
    ('20000000-0000-0000-0000-000000000001', 'Café', 30),
    ('20000000-0000-0000-0000-000000000002', 'Viaje', 100000);
  perform public.redeem_reward('20000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001');
  perform public.redeem_reward('20000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001');
  assert (select spent_xp from public.user_stats) = 30, 'a retry charges once';
  assert (select total_xp from public.user_stats) = v_total, 'the level stays';
  begin
    perform public.redeem_reward('20000000-0000-0000-0000-000000000002', gen_random_uuid());
    assert false, 'cannot afford it';
  exception when raise_exception then null;
  end;
  assert (select count(*) from public.reward_redemptions) = 1;

  begin
    insert into public.reward_redemptions (id, user_id, name, icon, cost_xp)
    values (gen_random_uuid(), auth.uid(), 'x', 'x', 1);
    assert false, 'only through the function';
  exception when insufficient_privilege then null;
  end;
end $$;

-- Another user sees and touches nothing.
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000f2","role":"authenticated"}';
do $$
begin
  assert (select count(*) from public.habits) + (select count(*) from public.habit_logs)
    + (select count(*) from public.weight_logs) + (select count(*) from public.rewards)
    + (select count(*) from public.reward_redemptions) = 0, 'private';
  begin
    perform pg_temp.mark(2, pg_temp.today() - 3);
    assert false, 'not their habit';
  exception when foreign_key_violation then null;
  end;
  begin
    perform public.redeem_reward('20000000-0000-0000-0000-000000000001', gen_random_uuid());
    assert false, 'not their reward';
  exception when no_data_found then null;
  end;
  begin
    insert into public.weight_logs (id, user_id, day, grams)
    values ('x', '00000000-0000-0000-0000-0000000000f1', pg_temp.today() - 3, 80000);
    assert false, 'not their weight';
  exception when insufficient_privilege then null;
  end;
end $$;

rollback;
