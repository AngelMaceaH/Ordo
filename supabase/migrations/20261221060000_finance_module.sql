-- Finance module completion: credit card dates, categories and budgets,
-- recurring payments, savings goals and challenges (with server-verified XP).

-- ---------------------------------------------------------------------------
-- Credit cards: statement (corte) and payment days.
-- payment_day now also serves credit cards (due date of the statement).
-- ---------------------------------------------------------------------------
alter table public.accounts
  drop constraint accounts_loan_fields_together;

alter table public.accounts
  add column statement_day smallint
    check (statement_day is null or statement_day between 1 and 31),
  add constraint accounts_loan_fields_together
    check (loan_installment_minor is null or payment_day is not null),
  add constraint accounts_payment_day_kind
    check (payment_day is null or kind::text in ('loan', 'credit')),
  add constraint accounts_statement_day_kind
    check (statement_day is null or kind::text = 'credit');

-- ---------------------------------------------------------------------------
-- Categories: soft delete (so sync sees removals) and built-in defaults.
-- ---------------------------------------------------------------------------
alter table public.categories
  add column deleted_at timestamptz;

create index categories_updated_idx on public.categories (updated_at);

insert into public.categories (user_id, name, icon, direction) values
  (null, 'Comida', 'restaurant', 'expense'),
  (null, 'Supermercado', 'shopping_cart', 'expense'),
  (null, 'Transporte', 'directions_car', 'expense'),
  (null, 'Salud', 'medical', 'expense'),
  (null, 'Hogar', 'home', 'expense'),
  (null, 'Servicios', 'bolt', 'expense'),
  (null, 'Suscripciones', 'subscriptions', 'expense'),
  (null, 'Entretenimiento', 'movie', 'expense'),
  (null, 'Ropa', 'checkroom', 'expense'),
  (null, 'Educación', 'school', 'expense'),
  (null, 'Regalos', 'redeem', 'expense'),
  (null, 'Otros', 'tag', 'expense');

-- ---------------------------------------------------------------------------
-- Monthly budget per category and currency.
-- ---------------------------------------------------------------------------
create table public.budgets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  category_id uuid not null references public.categories (id) on delete cascade,
  amount_minor bigint not null check (amount_minor > 0),
  currency char(3) not null check (currency ~ '^[A-Z]{3}$'),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, category_id, currency)
);

create index budgets_user_updated_idx on public.budgets (user_id, updated_at);

create trigger budgets_updated_at before update on public.budgets
  for each row execute function public.set_updated_at();

alter table public.budgets enable row level security;

create policy "budgets: read own" on public.budgets
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "budgets: insert own" on public.budgets
  for insert to authenticated with check (
    (select auth.uid()) = user_id
    and exists (
      select 1 from public.categories c
      where c.id = category_id
        and (c.user_id is null or c.user_id = (select auth.uid()))
    )
  );
create policy "budgets: update own" on public.budgets
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- ---------------------------------------------------------------------------
-- Recurring payments: on their day each month the server creates a
-- pending_review movement for the user to confirm.
-- ---------------------------------------------------------------------------
create table public.recurring_payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  direction public.transaction_direction not null default 'expense'
    check (direction::text in ('expense', 'income')),
  amount_minor bigint not null check (amount_minor > 0),
  currency char(3) not null check (currency ~ '^[A-Z]{3}$'),
  account_id uuid,
  category_id uuid references public.categories (id) on delete set null,
  day_of_month smallint not null check (day_of_month between 1 and 31),
  active boolean not null default true,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (account_id, user_id) references public.accounts (id, user_id)
);

create index recurring_payments_user_updated_idx
  on public.recurring_payments (user_id, updated_at);

create trigger recurring_payments_updated_at before update on public.recurring_payments
  for each row execute function public.set_updated_at();

alter table public.recurring_payments enable row level security;

create policy "recurring_payments: read own" on public.recurring_payments
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "recurring_payments: insert own" on public.recurring_payments
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "recurring_payments: update own" on public.recurring_payments
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- Creates this month's movement of every active recurring payment whose day
-- has arrived (in the owner's time zone). Days past the end of a short month
-- fall on its last day. A payment created after this month's day waits for
-- next month. The monthly external_ref keeps it to one movement per month,
-- and catches up if a run was missed.
create function public.create_recurring_payments(p_now timestamptz default now())
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer;
begin
  with due as (
    select r.*,
           (p_now at time zone p.timezone)::date as local_day,
           (r.created_at at time zone p.timezone)::date as created_day
    from public.recurring_payments r
    join public.profiles p on p.id = r.user_id
    where r.active and r.deleted_at is null
  ),
  dated as (
    select d.*,
           (date_trunc('month', d.local_day)::date
             + least(
                 d.day_of_month,
                 extract(day from (date_trunc('month', d.local_day) + interval '1 month - 1 day'))::int
               ) - 1) as due_date
    from due d
  ),
  inserted as (
    insert into public.transactions (
      user_id, account_id, category_id, direction, amount_minor, currency,
      merchant, occurred_at, source, status, external_ref
    )
    select d.user_id, d.account_id, d.category_id, d.direction, d.amount_minor,
           d.currency, d.name, p_now, 'scheduled', 'pending_review',
           'recurring:' || d.id || ':' || to_char(d.local_day, 'YYYY-MM')
    from dated d
    where d.local_day >= d.due_date and d.created_day <= d.due_date
    on conflict (user_id, source, external_ref) do nothing
    returning 1
  )
  select count(*) into v_count from inserted;
  return v_count;
end;
$$;

revoke all on function public.create_recurring_payments(timestamptz) from public, anon, authenticated;

select cron.schedule(
  'ordo-recurring-payments',
  '7 * * * *',
  $$select public.create_recurring_payments()$$
);

-- ---------------------------------------------------------------------------
-- Balances on the server, mirroring the app (computeBalances): the stated
-- balance plus confirmed movements after it, in the account's currency.
-- Not for loans (their balance follows installments).
-- ---------------------------------------------------------------------------
create function public.account_balance(p_account uuid)
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select
    case when a.balance_minor is not null and a.balance_at is not null
         then a.balance_minor else 0 end
    + coalesce((
        select sum(
          case
            when t.account_id = a.id and t.direction::text in ('expense', 'transfer')
              then -t.amount_minor
            when t.account_id = a.id and t.direction::text = 'income'
              then t.amount_minor
            when t.to_account_id = a.id and t.direction::text = 'transfer'
              then t.amount_minor
            else 0
          end)
        from public.transactions t
        where t.user_id = a.user_id
          and (t.account_id = a.id or t.to_account_id = a.id)
          and t.status = 'confirmed'
          and t.deleted_at is null
          and t.currency = a.currency
          and (a.balance_minor is null or a.balance_at is null
               or t.occurred_at > a.balance_at)
      ), 0)
  from public.accounts a
  where a.id = p_account;
$$;

revoke all on function public.account_balance(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Savings goals. Progress is the balance of the chosen account, or of all
-- savings accounts in the goal's currency. baseline_minor is that progress
-- when the goal was created (server-set): XP milestones count only what was
-- saved after it, so a goal cannot pay out for money already there.
-- ---------------------------------------------------------------------------
create table public.savings_goals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  icon text not null default 'savings' check (char_length(icon) <= 40),
  target_minor bigint not null check (target_minor > 0),
  currency char(3) not null check (currency ~ '^[A-Z]{3}$'),
  account_id uuid,
  target_date date,
  baseline_minor bigint not null default 0,
  reached_at timestamptz,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (account_id, user_id) references public.accounts (id, user_id)
);

create index savings_goals_user_updated_idx on public.savings_goals (user_id, updated_at);

create trigger savings_goals_updated_at before update on public.savings_goals
  for each row execute function public.set_updated_at();

alter table public.savings_goals enable row level security;

create policy "savings_goals: read own" on public.savings_goals
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "savings_goals: insert own" on public.savings_goals
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "savings_goals: update own" on public.savings_goals
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create function public.goal_progress(p_user uuid, p_account uuid, p_currency char(3))
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_account is not null then coalesce(public.account_balance(p_account), 0)
    else coalesce((
      select sum(public.account_balance(a.id))
      from public.accounts a
      where a.user_id = p_user
        and a.kind::text = 'savings'
        and a.currency = p_currency
        and a.archived_at is null
    ), 0)
  end;
$$;

revoke all on function public.goal_progress(uuid, uuid, char) from public, anon, authenticated;

-- Server owns baseline_minor and reached_at: set on insert, recomputed only
-- when what the goal measures changes.
create function public.savings_goal_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    new.reached_at := null;
    new.baseline_minor := public.goal_progress(new.user_id, new.account_id, new.currency);
  else
    if current_setting('ordo.goal_claim', true) is distinct from 'on' then
      new.reached_at := old.reached_at;
    end if;
    if new.account_id is distinct from old.account_id
       or new.currency is distinct from old.currency then
      new.baseline_minor := public.goal_progress(new.user_id, new.account_id, new.currency);
    else
      new.baseline_minor := old.baseline_minor;
    end if;
  end if;
  return new;
end;
$$;

create trigger savings_goals_guard before insert or update on public.savings_goals
  for each row execute function public.savings_goal_guard();

-- Awards the XP of every milestone the goal has reached (25/50/75/100 % of
-- what was left to save when it was created) and marks it reached.
-- Idempotent. Returns the share of the target held now, 0-100.
create function public.claim_goal_progress(p_goal uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  g public.savings_goals%rowtype;
  v_now bigint;
  v_gain_pct integer;
  m record;
begin
  select * into g from public.savings_goals
  where id = p_goal and user_id = v_uid and deleted_at is null;
  if not found then
    raise exception 'Goal not found' using errcode = 'P0002';
  end if;

  v_now := public.goal_progress(g.user_id, g.account_id, g.currency);

  if g.target_minor > g.baseline_minor then
    v_gain_pct := least(100, greatest(0,
      ((v_now - g.baseline_minor) * 100 / (g.target_minor - g.baseline_minor))::int));
    for m in select * from (values (25, 25), (50, 50), (75, 75), (100, 200)) as x(pct, xp) loop
      if v_gain_pct >= m.pct then
        insert into public.xp_events (user_id, kind, xp, ref_id)
        values (v_uid, 'goal_' || m.pct, m.xp, g.id)
        on conflict (user_id, kind, ref_id) do nothing;
      end if;
    end loop;
  end if;

  if v_now >= g.target_minor and g.reached_at is null then
    perform set_config('ordo.goal_claim', 'on', true);
    update public.savings_goals set reached_at = now() where id = g.id;
    perform set_config('ordo.goal_claim', 'off', true);
  end if;

  return least(100, greatest(0, (v_now * 100 / g.target_minor)::int));
end;
$$;

revoke all on function public.claim_goal_progress(uuid) from public, anon;
grant execute on function public.claim_goal_progress(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Challenges.
-- ---------------------------------------------------------------------------

-- Income and spending of a calendar month that count in the month's totals,
-- by category and currency, in the user's time zone: confirmed, not
-- transfers nor personal loans; a purchase in installments counts one share
-- per month from the month after it (the first share takes the remainder),
-- like spreadInstallments in the app.
create function public.month_flows(p_user uuid, p_month date)
returns table (category_id uuid, currency char(3), direction text, amount bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with tz as (
    select coalesce(p.timezone, 'UTC') as tz from public.profiles p where p.id = p_user
  ),
  base as (
    select t.category_id, t.currency, t.direction::text as direction,
           t.amount_minor, t.installments,
           date_trunc('month', t.occurred_at at time zone tz.tz)::date as month
    from public.transactions t, tz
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
                  + case when k = 1 then b.amount_minor % b.installments else 0 end
           end as amount
    from base b,
         lateral (
           select ((extract(year from p_month) - extract(year from b.month)) * 12
                   + extract(month from p_month) - extract(month from b.month))::int as k
         ) idx
    where (b.installments is null and b.month = date_trunc('month', p_month)::date)
       or (b.installments is not null and idx.k between 1 and b.installments)
  )
  select s.category_id, s.currency, s.direction, sum(s.amount)::bigint
  from shares s
  group by s.category_id, s.currency, s.direction;
$$;

revoke all on function public.month_flows(uuid, date) from public, anon, authenticated;

-- Checks a challenge for a finished period and awards its XP once.
-- Weekly challenges take the Monday of the week, monthly ones the 1st of the
-- month; only the last two finished periods can be claimed.
--   no_card_week   no expense on a credit card all week            50 XP
--   no_spend_3     3+ days in the week without counted spending     40 XP
--   save_10        saved 10 %+ of the month's income (HNL)         150 XP
--   under_budget   every budget of the month respected            150 XP
--   savings_4      4+ deposits into savings/contributions          100 XP
-- Returns true when the challenge was met (whether or not newly awarded).
create function public.claim_challenge(p_code text, p_period date)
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
    v_end := p_period + 7;
    if p_period < v_today - 21 then return false; end if;
  elsif p_code in ('save_10', 'under_budget', 'savings_4') then
    if extract(day from p_period) <> 1 then
      raise exception 'Monthly period must be the 1st' using errcode = '22023';
    end if;
    v_end := (p_period + interval '1 month')::date;
    if p_period < (date_trunc('month', v_today) - interval '2 months')::date then
      return false;
    end if;
  else
    raise exception 'Unknown challenge' using errcode = '22023';
  end if;

  -- Only finished periods, that started after the user joined.
  if v_end > v_today or p_period < v_joined then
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
          and (t.occurred_at at time zone v_tz)::date >= p_period
          and (t.occurred_at at time zone v_tz)::date < v_end
      );
    when 'no_spend_3' then
      v_xp := 40;
      v_met := 3 <= (
        select count(*) from generate_series(p_period, v_end - 1, interval '1 day') d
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
      from public.month_flows(v_uid, p_period)
      where currency = 'HNL';
    when 'under_budget' then
      v_xp := 150;
      select count(*) > 0
         and bool_and(coalesce(f.amount, 0) <= b.amount_minor)
        into v_met
      from public.budgets b
      left join (
        select category_id, currency, amount
        from public.month_flows(v_uid, p_period)
        where direction = 'expense'
      ) f on f.category_id = b.category_id and f.currency = b.currency
      where b.user_id = v_uid and b.deleted_at is null
        and b.created_at < (v_end::timestamp at time zone v_tz);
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
          and (t.occurred_at at time zone v_tz)::date >= p_period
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

revoke all on function public.claim_challenge(text, date) from public, anon;
grant execute on function public.claim_challenge(text, date) to authenticated;
