-- The user's month runs from one salary to the next, on the server too: no
-- second salary when it came early, month closes shared by every device, and
-- monthly challenges counted on that month.

-- ---------------------------------------------------------------------------
-- The month, as `MoneyMonths` tells it in the app.
-- ---------------------------------------------------------------------------

-- Whether income with this name is the user's salary. The two extra ones of
-- the year (aguinaldo and catorceavo) are not.
create function public.is_salary_name(p_name text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(
    p_name ~* '\m(salario|sueldo|planilla|n[oó]mina)\M'
      and p_name !~* '(aguinaldo|d[eé]cimo|treceav|catorceav)',
    false
  )
$$;
revoke all on function public.is_salary_name(text) from public, anon, authenticated;

-- Days `[starts, ends)` of the month named after the calendar month of
-- p_month. A salary from the 16th on is for the next month; one less than 20
-- days after another belongs to the same. Without a salary the month waits
-- for it until the 15th of the next one, and then follows the calendar. It is
-- over when `ends` is not after p_today.
create function public.money_month(p_user uuid, p_month date, p_today date)
returns table (starts date, ends date)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_month date := date_trunc('month', p_month)::date;
  v_next date := (date_trunc('month', p_month) + interval '1 month')::date;
  v_day date;
  v_named date;
  v_months date[] := '{}';
  v_from date[] := '{}';
  n integer := 0;
  i integer;
begin
  for v_day in
    select distinct (t.occurred_at at time zone coalesce(p.timezone, 'UTC'))::date as d
    from public.transactions t
    join public.profiles p on p.id = t.user_id
    where t.user_id = p_user
      and t.status = 'confirmed'
      and t.deleted_at is null
      and t.direction::text = 'income'
      and t.loan is null
      and public.is_salary_name(t.merchant)
      and (t.occurred_at at time zone coalesce(p.timezone, 'UTC'))::date <= p_today
    order by d
  loop
    v_named := date_trunc('month', v_day)::date;
    if extract(day from v_day) >= 16 then
      v_named := (v_named + interval '1 month')::date;
    end if;
    if n > 0 and v_named <= v_months[n] then
      if v_named < v_months[n] or v_day - v_from[n] < 20 then
        continue;
      end if;
      v_named := (v_named + interval '1 month')::date;
    end if;
    n := n + 1;
    v_months[n] := v_named;
    v_from[n] := v_day;
  end loop;

  starts := v_month;
  ends := v_next;
  -- The last salary at or before this month.
  i := (select count(*) from unnest(v_months) m where m <= v_month);
  if i > 0 and v_months[i] = v_month then
    starts := v_from[i];
  end if;
  if i < n then
    if v_months[i + 1] = v_next then
      ends := v_from[i + 1];
    end if;
  elsif n > 0 and p_today < v_next + 15 then
    ends := greatest(v_next, p_today + 1);
  end if;
  return next;
end;
$$;
revoke all on function public.money_month(uuid, date, date) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Recurring payments: a salary that already came is not created again.
-- ---------------------------------------------------------------------------

-- As before, but the user's only fixed salary is skipped when that month's is
-- already there, confirmed or waiting for review. With several (fortnightly
-- pay) one doesn't stand for the other. If it is deleted, the next run
-- creates the fixed one.
create or replace function public.create_recurring_payments(p_now timestamptz default now())
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer;
begin
  with due as (
    select r.*, p.timezone,
           (p_now at time zone p.timezone)::date as local_day,
           (r.created_at at time zone p.timezone)::date as created_day,
           r.direction::text = 'income' and public.is_salary_name(r.name) as is_salary
    from public.recurring_payments r
    join public.profiles p on p.id = r.user_id
    where r.active and r.deleted_at is null
  ),
  dated as (
    select d.*,
           'recurring:' || d.id || ':' || to_char(d.local_day, 'YYYY-MM') as ref,
           count(*) filter (where d.is_salary) over (partition by d.user_id) as salaries,
           (date_trunc('month', d.local_day)::date
             + least(
                 d.day_of_month,
                 extract(day from (date_trunc('month', d.local_day) + interval '1 month - 1 day'))::int
               ) - 1) as due_date
    from due d
  ),
  named as (
    -- The month this payment is for, if it is the salary.
    select d.*,
           (date_trunc('month', d.due_date)
             + case when extract(day from d.due_date) >= 16 then interval '1 month' else interval '0' end
           )::date as salary_month
    from dated d
  ),
  inserted as (
    insert into public.transactions (
      user_id, account_id, category_id, direction, amount_minor, currency,
      merchant, occurred_at, source, status, external_ref
    )
    select d.user_id, d.account_id, d.category_id, d.direction, d.amount_minor,
           d.currency, d.name, p_now, 'scheduled', 'pending_review', d.ref
    from named d
    where d.local_day >= d.due_date and d.created_day <= d.due_date
      and not (d.is_salary and d.salaries = 1 and exists (
        select 1 from public.transactions t
        where t.user_id = d.user_id
          and t.direction::text = 'income'
          and t.loan is null
          and t.deleted_at is null
          and public.is_salary_name(t.merchant)
          and (t.occurred_at at time zone d.timezone)::date
              >= (d.salary_month - interval '1 month')::date + 15
          and (t.occurred_at at time zone d.timezone)::date < d.salary_month + 15
      ))
    on conflict (user_id, source, external_ref) do nothing
    returning 1
  )
  select count(*) into v_count from inserted;
  return v_count;
end;
$$;

-- ---------------------------------------------------------------------------
-- Month closes: the budgets each month closed with, so its rating is the same
-- on every device and doesn't change with later budgets.
-- ---------------------------------------------------------------------------
create table public.month_closes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  -- Day 1 of the calendar month it is named after.
  month date not null check (extract(day from month) = 1),
  -- Day the next salary came.
  closed_on date not null check (closed_on between month - 62 and month + 62),
  -- HNL minor units by category id.
  limits jsonb not null check (jsonb_typeof(limits) = 'object'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, month)
);

create index month_closes_user_updated_idx on public.month_closes (user_id, updated_at);

create trigger month_closes_updated_at before update on public.month_closes
  for each row execute function public.set_updated_at();

alter table public.month_closes enable row level security;

-- Written only through record_month_close.
create policy "month_closes: read own" on public.month_closes
  for select to authenticated using ((select auth.uid()) = user_id);

-- Records a close and returns the one that stays. The first device to close a
-- month wins; a salary moved to another day closes it again.
create function public.record_month_close(p_month date, p_closed_on date, p_limits jsonb)
returns public.month_closes
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_row public.month_closes;
begin
  if v_uid is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  if jsonb_typeof(p_limits) is distinct from 'object'
     or (select count(*) from jsonb_object_keys(p_limits)) > 500
     or exists (
       select 1 from jsonb_each_text(p_limits) l
       where l.key !~ '^[0-9a-f-]{36}$' or l.value is null or l.value !~ '^[0-9]{1,15}$'
     ) then
    raise exception 'Invalid limits' using errcode = '22023';
  end if;
  insert into public.month_closes as m (user_id, month, closed_on, limits)
  values (v_uid, p_month, p_closed_on, p_limits)
  on conflict (user_id, month) do update
    set closed_on = excluded.closed_on, limits = excluded.limits
    where m.closed_on <> excluded.closed_on;
  select * into v_row from public.month_closes m
  where m.user_id = v_uid and m.month = p_month;
  return v_row;
end;
$$;
revoke all on function public.record_month_close(date, date, jsonb) from public, anon;
grant execute on function public.record_month_close(date, date, jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- Challenges by the user's month.
-- ---------------------------------------------------------------------------

-- Income and spending that count in the month named p_month, which runs in
-- `[p_from, p_to)`, by category and currency, in the user's time zone:
-- confirmed, not transfers nor personal loans. A purchase in installments
-- counts one share per named month from the one after it (the first share
-- takes the remainder), like spreadInstallments in the app.
drop function public.month_flows(uuid, date);
create function public.month_flows(p_user uuid, p_month date, p_from date, p_to date)
returns table (category_id uuid, currency char(3), direction text, amount bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with base as (
    select t.category_id, t.currency, t.direction::text as direction,
           t.amount_minor, t.installments,
           (t.occurred_at at time zone coalesce(p.timezone, 'UTC'))::date as day
    from public.transactions t
    join public.profiles p on p.id = t.user_id
    where t.user_id = p_user
      and t.status = 'confirmed'
      and t.deleted_at is null
      and t.loan is null
      and t.direction::text in ('expense', 'income')
  ),
  shares as (
    select b.category_id, b.currency, b.direction,
           case
             when b.installments is null then b.amount_minor
             else b.amount_minor / b.installments
                  + case when idx.k = 1 then b.amount_minor % b.installments else 0 end
           end as amount
    from base b,
         lateral (
           select ((extract(year from p_month) - extract(year from b.day)) * 12
                   + extract(month from p_month) - extract(month from b.day))::int as k
         ) idx
    where (b.installments is null and b.day >= p_from and b.day < p_to)
       or (b.installments is not null and idx.k between 1 and b.installments)
  )
  select s.category_id, s.currency, s.direction, sum(s.amount)::bigint
  from shares s
  group by s.category_id, s.currency, s.direction;
$$;
revoke all on function public.month_flows(uuid, date, date, date) from public, anon, authenticated;

-- Checks a challenge for a finished period and awards its XP once.
-- Weekly challenges take the Monday of the week; monthly ones the 1st of the
-- calendar month the user's month is named after, and count from its salary
-- to the next one. Only the last two finished periods can be claimed.
--   no_card_week   no expense on a credit card all week            50 XP
--   no_spend_3     3+ days in the week without counted spending     40 XP
--   save_10        saved 10 %+ of the month's income (HNL)         150 XP
--   under_budget   every budget of the month respected            150 XP
--   savings_4      4+ deposits into savings/contributions          100 XP
-- Returns true when the challenge was met (whether or not newly awarded).
create or replace function public.claim_challenge(p_code text, p_period date)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_tz text;
  v_today date;
  v_joined date;
  v_start date;
  v_end date;
  v_met boolean;
  v_xp integer;
  v_weekly boolean := p_code in ('no_card_week', 'no_spend_3');
begin
  if v_uid is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  select coalesce(p.timezone, 'UTC'), (u.created_at at time zone coalesce(p.timezone, 'UTC'))::date
    into v_tz, v_joined
  from public.profiles p join auth.users u on u.id = p.id
  where p.id = v_uid;
  v_today := (now() at time zone v_tz)::date;

  if v_weekly then
    if extract(isodow from p_period) <> 1 then
      raise exception 'Weekly period must be a Monday' using errcode = '22023';
    end if;
    v_start := p_period;
    v_end := p_period + 7;
    if p_period < v_today - 21 then return false; end if;
  elsif p_code in ('save_10', 'under_budget', 'savings_4') then
    if extract(day from p_period) <> 1 then
      raise exception 'Monthly period must be the 1st' using errcode = '22023';
    end if;
    if p_period < (date_trunc('month', v_today) - interval '2 months')::date then
      return false;
    end if;
    select m.starts, m.ends into v_start, v_end
    from public.money_month(v_uid, p_period, v_today) m;
  else
    raise exception 'Unknown challenge' using errcode = '22023';
  end if;

  -- Only finished periods, that started after the user joined.
  if v_end > v_today or v_start < v_joined then
    return false;
  end if;

  case p_code
    when 'no_card_week' then
      v_xp := 50;
      v_met := not exists (
        select 1 from public.transactions t
        join public.accounts a on a.id = t.account_id
        where t.user_id = v_uid and a.kind::text = 'credit'
          and t.direction::text = 'expense' and t.status = 'confirmed'
          and t.deleted_at is null
          and (t.occurred_at at time zone v_tz)::date >= v_start
          and (t.occurred_at at time zone v_tz)::date < v_end
      );
    when 'no_spend_3' then
      v_xp := 40;
      v_met := 3 <= (
        select count(*) from generate_series(v_start, v_end - 1, interval '1 day') d
        where not exists (
          select 1 from public.transactions t
          where t.user_id = v_uid and t.direction::text = 'expense'
            and t.status = 'confirmed' and t.deleted_at is null
            and t.loan is null and t.installments is null
            and (t.occurred_at at time zone v_tz)::date = d::date
        )
      );
    when 'save_10' then
      v_xp := 150;
      select coalesce(sum(amount) filter (where direction = 'income'), 0) > 0
         and coalesce(sum(amount) filter (where direction = 'income'), 0) * 9
             >= coalesce(sum(amount) filter (where direction = 'expense'), 0) * 10
        into v_met
      from public.month_flows(v_uid, p_period, v_start, v_end)
      where currency = 'HNL';
    when 'under_budget' then
      v_xp := 150;
      -- With the budgets the month closed with, if they were recorded. One on
      -- a main category includes its subcategories.
      with closed as (
        select m.limits from public.month_closes m
        where m.user_id = v_uid and m.month = p_period and m.closed_on = v_end
      ),
      limits as (
        select c.id as category_id, 'HNL' as currency, l.value::bigint as amount
        from closed, lateral jsonb_each_text(closed.limits) l
        join public.categories c on c.id::text = l.key
        union all
        select b.category_id, b.currency::text, b.amount_minor
        from public.budgets b
        where b.user_id = v_uid and b.deleted_at is null
          and b.created_at < (v_end::timestamp at time zone v_tz)
          and not exists (select 1 from closed)
      ),
      spent as (
        select f.category_id, c.parent_id, f.currency::text as currency, f.amount
        from public.month_flows(v_uid, p_period, v_start, v_end) f
        join public.categories c on c.id = f.category_id
        where f.direction = 'expense'
      )
      select count(*) > 0 and bool_and(l.amount >= coalesce((
          select sum(s.amount) from spent s
          where s.currency = l.currency and l.category_id in (s.category_id, s.parent_id)
        ), 0))
        into v_met
      from limits l;
    when 'savings_4' then
      v_xp := 100;
      v_met := 4 <= (
        select count(*) from public.transactions t
        join public.accounts a
          on a.id = case when t.direction::text = 'transfer' then t.to_account_id
                         else t.account_id end
        where t.user_id = v_uid
          and t.direction::text in ('income', 'transfer')
          and t.loan is null
          and a.kind::text in ('savings', 'contribution')
          and t.status = 'confirmed' and t.deleted_at is null
          and (t.occurred_at at time zone v_tz)::date >= v_start
          and (t.occurred_at at time zone v_tz)::date < v_end
      );
  end case;

  if coalesce(v_met, false) then
    insert into public.xp_events (user_id, kind, xp, ref_id)
    values (v_uid, 'challenge_' || p_code, v_xp, md5(p_code || ':' || p_period)::uuid)
    on conflict (user_id, kind, ref_id) do nothing;
  end if;
  return coalesce(v_met, false);
end;
$$;
