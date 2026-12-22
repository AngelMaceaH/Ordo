-- Months by salary: fixed salary, month closes and challenges. Everything
-- rolls back.
-- Run: Get-Content supabase/tests/salary_months_test.sql |
--        docker exec -i supabase_db_Ordo psql -U postgres -v ON_ERROR_STOP=1 -q
begin;

insert into auth.users (id, email, created_at)
select ('00000000-0000-0000-0000-0000000000e' || n)::uuid, 'months-' || n || '@example.test', now() - interval '6 months'
from generate_series(1, 5) n;

create function pg_temp.uid(n integer) returns uuid language sql as
$$ select ('00000000-0000-0000-0000-0000000000e' || n)::uuid $$;

create function pg_temp.add(
  p_user integer, p_day date, p_name text default 'Salario', p_amount bigint default 3400000,
  p_direction text default 'income', p_status text default 'confirmed', p_category uuid default null
) returns uuid language sql as $$
  insert into public.transactions (user_id, direction, amount_minor, currency, merchant, occurred_at, source, status, category_id)
  values (pg_temp.uid(p_user), p_direction::public.transaction_direction, p_amount, 'HNL', p_name,
    (p_day + time '12:00') at time zone 'America/Tegucigalpa', 'manual', p_status::public.transaction_status, p_category)
  returning id
$$;

create function pg_temp.month(p_user integer, p_month date, p_today date) returns text language sql as
$$ select starts || ' ' || ends from public.money_month(pg_temp.uid(p_user), p_month, p_today) $$;

-- The same cases as money_month_test.dart.
do $$
begin
  assert public.is_salary_name('Salario MindsetGX') and public.is_salary_name('PLANILLA DIC') and public.is_salary_name('Nómina');
  assert not public.is_salary_name('Asalariados') and not public.is_salary_name(null);
  assert not public.is_salary_name('Décimo tercer salario') and not public.is_salary_name('Aguinaldo'), 'an extra, not the month''s';

  assert pg_temp.month(1, '2026-12-01', '2026-12-22') = '2026-12-01 2027-01-01', 'the calendar without salaries';
  perform pg_temp.add(1, '2026-11-30');
  assert pg_temp.month(1, '2026-12-01', '2026-12-22') = '2026-11-30 2027-01-01';
  assert pg_temp.month(1, '2026-11-01', '2026-12-22') = '2026-11-01 2026-11-30';
  assert pg_temp.month(1, '2026-12-01', '2027-01-04') = '2026-11-30 2027-01-05', 'waits for a late salary';
  assert pg_temp.month(1, '2026-12-01', '2027-01-16') = '2026-11-30 2027-01-01', 'until the 15th';
  perform pg_temp.add(1, '2026-12-18', 'Décimo tercer salario');
  perform pg_temp.add(1, '2026-12-21', p_status => 'pending_review');
  assert pg_temp.month(1, '2026-12-01', '2026-12-22') = '2026-11-30 2027-01-01', 'neither starts a month';
  perform pg_temp.add(1, '2026-12-30');
  assert pg_temp.month(1, '2026-12-01', '2026-12-29') = '2026-11-30 2027-01-01', 'not here yet';
  assert pg_temp.month(1, '2026-12-01', '2026-12-30') = '2026-11-30 2026-12-30';
  assert pg_temp.month(1, '2027-01-01', '2026-12-30') = '2026-12-30 2027-02-01';
  perform pg_temp.add(1, '2027-01-01');
  assert pg_temp.month(1, '2027-01-01', '2027-01-02') = '2026-12-30 2027-02-01', 'repeated';
end $$;

-- The fixed salary.
do $$
declare
  v_early uuid;
begin
  insert into public.recurring_payments (user_id, name, direction, amount_minor, currency, day_of_month, created_at)
  select pg_temp.uid(n), 'Salario', 'income', 3400000, 'HNL', 1, '2026-11-15' from generate_series(2, 4) n;
  insert into public.recurring_payments (user_id, name, direction, amount_minor, currency, day_of_month, created_at) values
    (pg_temp.uid(2), 'Internet', 'expense', 90000, 'HNL', 1, '2026-11-15'),
    (pg_temp.uid(4), 'Salario quincena', 'income', 1700000, 'HNL', 15, '2026-11-15');
  -- 2: came early. 3: December's, and a December extra. 4: fortnightly.
  v_early := pg_temp.add(2, '2026-12-30');
  perform pg_temp.add(3, '2026-11-30');
  perform pg_temp.add(3, '2026-12-18', 'Décimo tercer salario');
  perform pg_temp.add(4, '2026-12-30');

  perform public.create_recurring_payments('2027-01-01 18:00+00');
  assert (select array_agg(merchant) from public.transactions where user_id = pg_temp.uid(2) and source = 'scheduled')
    = array['Internet'], 'no second salary, the rest as always';
  assert (select count(*) from public.transactions where user_id = pg_temp.uid(3) and source = 'scheduled') = 1,
    'January''s has not come';
  assert (select count(*) from public.transactions where user_id = pg_temp.uid(4) and source = 'scheduled') = 1,
    'one fortnight doesn''t stand for the other';

  update public.transactions set status = 'pending_review' where id = v_early;
  perform public.create_recurring_payments('2027-01-01 19:00+00');
  assert (select count(*) from public.transactions where user_id = pg_temp.uid(2) and source = 'scheduled') = 1,
    'nor while it waits for review';
  update public.transactions set deleted_at = now() where id = v_early;
  perform public.create_recurring_payments('2027-01-01 20:00+00');
  perform public.create_recurring_payments('2027-01-01 21:00+00');
  assert (select count(*) from public.transactions where user_id = pg_temp.uid(2) and source = 'scheduled') = 2,
    'deleted: the fixed one comes, once';
  perform public.create_recurring_payments('2027-02-01 18:00+00');
  assert (select count(*) from public.transactions where user_id = pg_temp.uid(2) and source = 'scheduled'
    and merchant = 'Salario') = 2, 'the next month as always';
end $$;

-- Challenges and closes, on a month that started before the calendar's: from
-- the 28th two months ago to the 1st of this one.
do $$
declare
  v_this date := date_trunc('month', now() at time zone 'America/Tegucigalpa')::date;
  v_month date := (v_this - interval '1 month')::date;
  v_first date := (v_this - interval '2 months')::date + 27;
  v_food uuid;
  v_part uuid;
  v_row public.month_closes;
  v_saving uuid;
begin
  select id into v_food from public.categories where user_id is null and name = 'Comida';
  select id into v_part from public.categories where parent_id = v_food limit 1;
  perform pg_temp.add(5, v_first, p_amount => 100000);
  perform pg_temp.add(5, v_first, 'Compra', 50000, 'expense', p_category => v_part);
  perform pg_temp.add(5, v_this, p_amount => 100000);
  insert into public.budgets (user_id, category_id, currency, amount_minor, created_at)
  values (pg_temp.uid(5), v_food, 'HNL', 60000, now() - interval '5 months');
  insert into public.accounts (user_id, name, kind, currency) values (pg_temp.uid(5), 'Ahorro', 'savings', 'HNL')
  returning id into v_saving;
  insert into public.transactions (user_id, account_id, direction, amount_minor, currency, merchant, occurred_at, source, status)
  select pg_temp.uid(5), v_saving, 'income', 100, 'HNL', 'Depósito', (v_first + time '13:00') at time zone 'America/Tegucigalpa', 'manual', 'confirmed'
  from generate_series(1, 4);

  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.uid(5), 'role', 'authenticated')::text, true);
  assert public.claim_challenge('save_10', v_month), 'the salary and the spending of the 28th count';
  assert public.claim_challenge('savings_4', v_month);
  assert public.claim_challenge('under_budget', v_month);
  assert public.claim_challenge('save_10', v_month);
  assert (select sum(xp) from public.xp_events where user_id = pg_temp.uid(5) and kind like 'challenge_%') = 400, 'once each';
  assert not public.claim_challenge('save_10', v_this), 'still running';
  assert not public.claim_challenge('save_10', (v_this - interval '2 months')::date), 'nothing left for the month before';

  -- The parts count in the limit of the whole.
  update public.budgets set amount_minor = 40000 where user_id = pg_temp.uid(5);
  assert not public.claim_challenge('under_budget', v_month);

  -- The first device to close wins, until the salary moves.
  v_row := public.record_month_close(v_month, v_this, jsonb_build_object(v_food, 70000));
  v_row := public.record_month_close(v_month, v_this, jsonb_build_object(v_food, 1));
  assert v_row.limits = jsonb_build_object(v_food, 70000) and v_row.user_id = pg_temp.uid(5);
  assert public.claim_challenge('under_budget', v_month), 'with the budgets it closed with';
  v_row := public.record_month_close(v_month, v_this + 1, jsonb_build_object(v_food, 1));
  assert v_row.limits = jsonb_build_object(v_food, 1);
  assert (select count(*) from public.month_closes where user_id = pg_temp.uid(5)) = 1;

  begin
    perform public.record_month_close(v_month, v_this, '{"x": 1}');
    assert false, 'invalid category';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.record_month_close(v_month, v_this, jsonb_build_object(v_food, -1));
    assert false, 'invalid amount';
  exception when invalid_parameter_value then null;
  end;
end $$;

-- Each user reads only their own, and writes only through the function.
set local role authenticated;
do $$
begin
  assert (select count(*) from public.month_closes) = 1;
  begin
    insert into public.month_closes (user_id, month, closed_on, limits) values (pg_temp.uid(5), '2026-01-01', '2026-02-01', '{}');
    assert false, 'direct write';
  exception when insufficient_privilege then null;
  end;
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.uid(1), 'role', 'authenticated')::text, true);
  assert (select count(*) from public.month_closes) = 0, 'another user''s';
end $$;
reset role;
do $$ begin
  assert not has_function_privilege('anon', 'public.record_month_close(date, date, jsonb)', 'execute');
  assert not has_function_privilege('authenticated', 'public.money_month(uuid, date, date)', 'execute');
  assert not has_function_privilege('authenticated', 'public.month_flows(uuid, date, date, date)', 'execute');
  assert not has_function_privilege('authenticated', 'public.create_recurring_payments(timestamptz)', 'execute');
end $$;

rollback;
\echo 'salary months: ok'
