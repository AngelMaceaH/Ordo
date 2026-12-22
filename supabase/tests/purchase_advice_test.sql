-- Daily limit of the purchase advisor. Everything rolls back.
-- Run: Get-Content supabase/tests/purchase_advice_test.sql |
--        docker exec -i supabase_db_Ordo psql -U postgres -v ON_ERROR_STOP=1 -q
begin;

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000d1', 'advisor-test@example.test'),
  ('00000000-0000-0000-0000-0000000000d2', 'advisor-other@example.test');

set local role service_role;
do $$
declare
  a uuid := '00000000-0000-0000-0000-0000000000d1';
  b uuid := '00000000-0000-0000-0000-0000000000d2';
begin
  assert public.use_advisor_question(a, 2), 'first';
  assert public.use_advisor_question(a, 2), 'second';
  assert not public.use_advisor_question(a, 2), 'over the limit';
  assert public.use_advisor_question(b, 2), 'another user has their own';
  update public.advisor_usage set day = day - 1 where user_id = a;
  assert public.use_advisor_question(a, 2), 'a new day starts over';
  assert (select count(*) from public.advisor_usage where user_id = a) = 1, 'old days dropped';
  assert not public.use_advisor_question(a, 0), 'no limit, no questions';
end $$;
reset role;
do $$ begin
  assert not has_table_privilege('authenticated', 'public.advisor_usage', 'select');
  assert not has_table_privilege('authenticated', 'public.advisor_usage', 'update');
  assert not has_function_privilege('authenticated', 'public.use_advisor_question(uuid, integer)', 'execute');
  assert not has_function_privilege('anon', 'public.use_advisor_question(uuid, integer)', 'execute');
end $$;

rollback;
\echo 'purchase advice: ok'
