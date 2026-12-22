-- Pairing of email and notification captures. Everything rolls back.
-- Run: Get-Content supabase/tests/notification_capture_test.sql |
--        docker exec -i supabase_db_Ordo psql -U postgres -v ON_ERROR_STOP=1 -q
begin;

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000c1', 'capture-test@example.test'),
  ('00000000-0000-0000-0000-0000000000c2', 'capture-other@example.test');

create function pg_temp.cap(
  p_src text, p_id text, p_at text, p_merchant text default 'PULPERIA X',
  p_amount bigint default 5000, p_extra jsonb default '{}'
) returns table (transaction_id uuid, merged boolean) language sql as $$
  select * from public.record_captured_transaction(jsonb_build_object(
    'user_id', '00000000-0000-0000-0000-0000000000c1', 'source', p_src,
    'provider_message_id', 'test:' || p_id, 'received_at', p_at, 'status', 'parsed',
    'direction', 'expense', 'amount_minor', p_amount, 'currency', 'HNL',
    'occurred_at', p_at, 'merchant', p_merchant, 'institution', 'BAC') || p_extra)
$$;
create function pg_temp.reset() returns void language sql as $$
  delete from public.raw_captures where provider_message_id like 'test:%';
  delete from public.transactions where external_ref like 'test:%';
$$;
create function pg_temp.n() returns bigint language sql as $$
  select count(*) from public.transactions where external_ref like 'test:%'
$$;

do $$
declare a record; b record;
begin
  -- Both orders give one transaction; the email's merchant and time win.
  select * into a from pg_temp.cap('notification', 'n1', '2026-12-22T18:31:00Z', 'PULP X');
  select * into b from pg_temp.cap('email', 'e1', '2026-12-22T18:30:00Z');
  assert b.merged and a.transaction_id = b.transaction_id and pg_temp.n() = 1, 'notification then email';
  assert exists (select 1 from public.transactions where id = a.transaction_id
    and merchant = 'PULPERIA X' and occurred_at = '2026-12-22T18:30:00Z'), 'email enriches';
  -- Redelivery of either changes nothing.
  select * into b from pg_temp.cap('email', 'e1', '2026-12-22T18:30:00Z');
  assert not b.merged and a.transaction_id = b.transaction_id and pg_temp.n() = 1, 'redelivery';
  perform pg_temp.reset();
  select * into a from pg_temp.cap('email', 'e1', '2026-12-22T18:30:00Z');
  select * into b from pg_temp.cap('notification', 'n1', '2026-12-22T18:31:00Z', null);
  assert b.merged and a.transaction_id = b.transaction_id, 'email then notification';
  perform pg_temp.reset();

  -- Two genuine equal purchases minutes apart stay two, in any interleaving.
  perform pg_temp.cap('email', 'e1', '2026-12-22T18:30:00Z');
  perform pg_temp.cap('email', 'e2', '2026-12-22T18:33:00Z');
  perform pg_temp.cap('notification', 'n2', '2026-12-22T18:33:05Z');
  perform pg_temp.cap('notification', 'n1', '2026-12-22T18:30:05Z');
  assert pg_temp.n() = 2, 'E E N N';
  perform pg_temp.reset();
  perform pg_temp.cap('email', 'e1', '2026-12-22T18:30:00Z');
  perform pg_temp.cap('notification', 'n2', '2026-12-22T18:33:05Z');
  perform pg_temp.cap('email', 'e2', '2026-12-22T18:33:00Z');
  perform pg_temp.cap('notification', 'n1', '2026-12-22T18:30:05Z');
  assert pg_temp.n() = 2, 'E N E N crossed';
  perform pg_temp.reset();
  perform pg_temp.cap('notification', 'n1', '2026-12-22T18:30:00Z');
  perform pg_temp.cap('notification', 'n2', '2026-12-22T18:30:40Z');
  assert pg_temp.n() = 2, 'two notifications never merge';
  perform pg_temp.reset();

  -- A late notification pairs only with the same merchant.
  perform pg_temp.cap('email', 'e1', '2026-12-22T14:00:00Z');
  assert (select merged from pg_temp.cap('notification', 'n1', '2026-12-22T19:00:00Z', 'Pulpería X, S.A.')), 'late';
  perform pg_temp.reset();
  perform pg_temp.cap('email', 'e1', '2026-12-22T14:00:00Z');
  assert not (select merged from pg_temp.cap('notification', 'n1', '2026-12-22T19:00:00Z', 'GASOLINERA')), 'late, other merchant';
  perform pg_temp.reset();

  -- Another amount, bank, direction or card is another movement.
  perform pg_temp.cap('email', 'e1', '2026-12-22T18:30:00Z', p_extra => '{"card_last4":"1111"}');
  perform pg_temp.cap('notification', 'n1', '2026-12-22T18:30:00Z', p_amount => 5001);
  perform pg_temp.cap('notification', 'n2', '2026-12-22T18:30:00Z', p_extra => '{"institution":"ELGA"}');
  perform pg_temp.cap('notification', 'n3', '2026-12-22T18:30:00Z', p_extra => '{"direction":"income"}');
  perform pg_temp.cap('notification', 'n4', '2026-12-22T18:30:00Z', p_extra => '{"card_last4":"2222"}');
  perform pg_temp.cap('notification', 'n5', '2026-12-22T18:30:00Z',
    p_extra => '{"user_id":"00000000-0000-0000-0000-0000000000c2"}');
  assert pg_temp.n() = 6, 'different movements';
  perform pg_temp.reset();

  -- What the user did with the movement is respected.
  select * into a from pg_temp.cap('notification', 'n1', '2026-12-22T18:30:00Z');
  update public.transactions set deleted_at = now() where id = a.transaction_id;
  assert (select merged from pg_temp.cap('email', 'e1', '2026-12-22T18:30:00Z')), 'discarded stays discarded';
  perform pg_temp.reset();
  select * into a from pg_temp.cap('notification', 'n1', '2026-12-22T18:31:00Z');
  update public.transactions set status = 'confirmed', amount_minor = 4000, merchant = 'Mio' where id = a.transaction_id;
  assert (select merged from pg_temp.cap('email', 'e1', '2026-12-22T18:30:00Z')), 'edited still pairs';
  assert (select merchant = 'Mio' and amount_minor = 4000 from public.transactions where id = a.transaction_id), 'edits kept';
  assert (select count(*) from public.xp_events where ref_id = a.transaction_id) <= 1, 'XP once';
end $$;

-- Only the backend may call it.
do $$ begin
  assert not has_function_privilege('authenticated', 'public.record_captured_transaction(jsonb)', 'execute');
  assert has_function_privilege('service_role', 'public.record_captured_transaction(jsonb)', 'execute');
end $$;

rollback;
\echo 'notification capture: ok'
