-- Life goals and their steps: valid and private. Everything rolls back.
-- Run: Get-Content supabase/tests/life_goals_test.sql |
--        docker exec -i supabase_db_Ordo psql -U postgres -v ON_ERROR_STOP=1 -q
begin;
insert into auth.users (id, email)
select ('00000000-0000-0000-0000-0000000000e' || n)::uuid, 'life-' || n || '@example.test'
from generate_series(1, 2) n;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated"}';
insert into public.life_goals (id, name) values ('10000000-0000-0000-0000-0000000000e1', 'Estudiar');
insert into public.life_goal_steps (goal_id, name, due_on)
values ('10000000-0000-0000-0000-0000000000e1', 'Comparar carreras', current_date);
do $$
begin
  begin
    insert into public.life_goals (name) values ('');
    assert false, 'without a name';
  exception when check_violation then null;
  end;
  begin
    delete from public.life_goals;
    assert false, 'deleted for good';
  exception when insufficient_privilege then null;
  end;
end $$;

set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated"}';
do $$
begin
  assert (select count(*) from public.life_goals) = 0, 'private goals';
  assert (select count(*) from public.life_goal_steps) = 0, 'private steps';
  update public.life_goal_steps set done_on = current_date;
  assert not found, 'nor writable';
  begin
    insert into public.life_goal_steps (goal_id, name)
    values ('10000000-0000-0000-0000-0000000000e1', 'Ajeno');
    assert false, 'not their goal';
  exception when foreign_key_violation then null;
  end;
end $$;
rollback;
