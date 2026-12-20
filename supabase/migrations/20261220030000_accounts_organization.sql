-- Accounts organization: institution, more kinds, several last-4 identifiers
-- per account (account number and card), loan installments.

alter type public.account_kind add value if not exists 'contribution'; -- aportaciones: deposit-only
alter type public.account_kind add value if not exists 'loan';
alter type public.transaction_source add value if not exists 'scheduled';

-- True when every element is exactly 4 digits (empty array is valid).
create or replace function public.all_last4(p text[])
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(bool_and(x ~ '^[0-9]{4}$'), true) from unnest(p) as x;
$$;

alter table public.accounts
  add column institution text
    check (institution is null or char_length(institution) between 1 and 40),
  add column match_last4 text[] not null default '{}'
    check (cardinality(match_last4) <= 6 and public.all_last4(match_last4)),
  add column loan_installment_minor bigint
    check (loan_installment_minor is null or loan_installment_minor > 0),
  add column payment_day smallint
    check (payment_day is null or payment_day between 1 and 31),
  -- Account the installment is paid from (e.g. the debit account).
  add column pay_from_account_id uuid references public.accounts (id) on delete set null,
  add constraint accounts_loan_fields_together
    check ((loan_installment_minor is null) = (payment_day is null));

update public.accounts
set match_last4 = array[card_last4::text]
where card_last4 is not null;

alter table public.accounts drop column card_last4;

create index accounts_match_last4_idx on public.accounts using gin (match_last4);

-- The payer account must belong to the same user.
create or replace function public.check_pay_from_account()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.pay_from_account_id is not null and not exists (
    select 1 from public.accounts a
    where a.id = new.pay_from_account_id and a.user_id = new.user_id and a.id <> new.id
  ) then
    raise exception 'Invalid pay_from_account_id' using errcode = '23503';
  end if;
  return new;
end;
$$;

create trigger accounts_pay_from_check before insert or update on public.accounts
  for each row execute function public.check_pay_from_account();

-- ---------------------------------------------------------------------------
-- Loan installments: on each loan's payment day (in the owner's time zone)
-- create a pending_review expense, once per month. Months shorter than the
-- payment day use their last day.
-- ---------------------------------------------------------------------------
create or replace function public.create_loan_installments(p_now timestamptz default now())
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer;
begin
  with due as (
    select a.id, a.user_id, a.name, a.currency, a.loan_installment_minor,
           coalesce(a.pay_from_account_id, a.id) as account_id,
           (p_now at time zone p.timezone)::date as local_day
    from public.accounts a
    join public.profiles p on p.id = a.user_id
    where a.kind::text = 'loan'
      and a.archived_at is null
      and a.loan_installment_minor is not null
  ),
  today as (
    select d.*,
           least(
             (select payment_day from public.accounts where id = d.id),
             extract(day from (date_trunc('month', d.local_day) + interval '1 month - 1 day'))::int
           ) as due_day
    from due d
  ),
  inserted as (
    insert into public.transactions (
      user_id, account_id, direction, amount_minor, currency, merchant,
      occurred_at, source, status, external_ref
    )
    select t.user_id, t.account_id, 'expense', t.loan_installment_minor, t.currency,
           'Cuota ' || t.name, p_now, 'scheduled', 'pending_review',
           'loan:' || t.id || ':' || to_char(t.local_day, 'YYYY-MM')
    from today t
    where extract(day from t.local_day)::int = t.due_day
    on conflict (user_id, source, external_ref) do nothing
    returning 1
  )
  select count(*) into v_count from inserted;
  return v_count;
end;
$$;

revoke all on function public.create_loan_installments(timestamptz) from public, anon, authenticated;

create extension if not exists pg_cron;

-- Hourly, so each user's local payment day is caught whatever their time zone;
-- the monthly external_ref keeps it to one installment per month.
select cron.schedule(
  'ordo-loan-installments',
  '5 * * * *',
  $$select public.create_loan_installments()$$
);
