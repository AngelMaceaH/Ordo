-- Upload keys and suggested categories. Everything rolls back.
-- Run: Get-Content supabase/tests/background_capture_test.sql |
--        docker exec -i supabase_db_Ordo psql -U postgres -v ON_ERROR_STOP=1 -q
begin;

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000c1', 'capture-test@example.test'),
  ('00000000-0000-0000-0000-0000000000c2', 'capture-other@example.test');

create function pg_temp.cap(p_id text, p_merchant text, p_user text default 'c1', p_src text default 'notification')
returns uuid language sql as $$
  select transaction_id from public.record_captured_transaction(jsonb_build_object(
    'user_id', '00000000-0000-0000-0000-0000000000' || p_user, 'source', p_src,
    'provider_message_id', 'test:' || p_id, 'received_at', now(), 'status', 'parsed',
    'direction', 'expense', 'amount_minor', 5000, 'currency', 'HNL',
    'occurred_at', now(), 'merchant', p_merchant, 'institution', 'BAC'))
$$;
create function pg_temp.category(p_id uuid) returns text language sql as $$
  select c.name from public.transactions t join public.categories c on c.id = t.category_id where t.id = p_id
$$;
create function pg_temp.past(p_merchant text, p_category text, p_days int) returns void language sql as $$
  insert into public.transactions (user_id, direction, amount_minor, currency, merchant, occurred_at, source, status, category_id)
  values ('00000000-0000-0000-0000-0000000000c1', 'expense', 100, 'HNL', p_merchant, now() - make_interval(days => p_days),
    'manual', 'confirmed', (select id from public.categories where user_id is null and name = p_category))
$$;

do $$
declare v uuid;
begin
  assert pg_temp.category(pg_temp.cap('a', 'FARMACIA SOL')) is null, 'nothing to go by';
  perform pg_temp.past('Farmacia Sol', 'Salud', 9);
  perform pg_temp.past('FARMACIA SOL', 'Salud', 8);
  perform pg_temp.past('FARMACIA SOL', 'Regalos', 2);
  assert pg_temp.category(pg_temp.cap('b', 'Farmacia Sol')) = 'Salud', 'most used wins over a one-off';
  assert pg_temp.category(pg_temp.cap('c', 'FARMACIA LUNA')) is null, 'another merchant';
  assert pg_temp.category(pg_temp.cap('d', 'FARMACIA SOL', 'c2')) is null, 'another user';

  -- The email names the merchant the notification did not.
  delete from public.raw_captures where provider_message_id like 'test:%';
  v := pg_temp.cap('e', null);
  assert pg_temp.category(v) is null;
  assert pg_temp.cap('f', 'FARMACIA SOL', 'c1', 'email') = v, 'paired';
  assert pg_temp.category(v) = 'Salud', 'suggested once the merchant is known';
end $$;

-- As the user: clearing the category is respected, and keys are created.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c1","role":"authenticated"}', true);
set local role authenticated;
do $$
declare v_first text; v_last text;
begin
  update public.transactions set category_id = null, merchant = 'Farmacia Sol' where merchant = 'FARMACIA SOL' and status = 'pending_review';
  assert not exists (select 1 from public.transactions where merchant = 'Farmacia Sol' and status = 'pending_review'
    and category_id is not null and external_ref in ('test:e')), 'user choice kept';
  v_first := public.create_capture_device();
  for i in 1..5 loop v_last := public.create_capture_device(); end loop;
  assert length(v_first) = 64 and v_first <> v_last;
  perform set_config('test.first', v_first, true), set_config('test.last', v_last, true);
end $$;
reset role;
do $$ begin
  assert (select count(*) from public.capture_devices) >= 5;
  assert not exists (select 1 from public.capture_devices where token_hash = encode(sha256(convert_to(current_setting('test.first'), 'UTF8')), 'hex')), 'oldest dropped';
  assert exists (select 1 from public.capture_devices where token_hash = encode(sha256(convert_to(current_setting('test.last'), 'UTF8')), 'hex')), 'newest kept';
  assert not has_table_privilege('authenticated', 'public.capture_devices', 'select');
  assert not has_function_privilege('anon', 'public.create_capture_device()', 'execute');
end $$;

rollback;
\echo 'background capture: ok'
