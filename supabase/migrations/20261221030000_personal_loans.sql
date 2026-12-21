-- Money the user lends to someone (an expense marked 'lent') and gets back
-- (an income marked 'repaid'). Neither is spending nor earning: the app
-- leaves them out of the month's totals and tracks what each person owes.

alter table public.transactions
  add column loan text check (loan in ('lent', 'repaid')),
  -- Who the money was lent to, or who paid it back.
  add column counterparty text check (char_length(counterparty) <= 80),
  add constraint transactions_loan_direction check (
    loan is null
    or (loan = 'lent' and direction::text = 'expense')
    or (loan = 'repaid' and direction::text = 'income')
  ),
  add constraint transactions_loan_counterparty check (
    (loan is null) = (counterparty is null)
  );

-- Getting a loan back is not income: no income XP for it.
create or replace function public.award_transaction_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_target uuid;
  v_target_kind text;
  v_kind text;
  v_xp integer;
begin
  if new.status <> 'confirmed' or new.deleted_at is not null then
    return new;
  end if;

  -- Where the money arrives. Expenses earn nothing.
  case new.direction::text
    when 'income' then v_target := new.account_id;
    when 'transfer' then v_target := new.to_account_id;
    else return new;
  end case;

  select a.kind::text into v_target_kind
  from public.accounts a
  where a.id = v_target and a.user_id = new.user_id;

  if v_target_kind = 'contribution' then
    v_kind := 'contribution_deposit';
    v_xp := 200;
  elsif v_target_kind = 'savings' then
    v_kind := 'savings_deposit';
    v_xp := 20;
  elsif new.direction::text = 'transfer' or new.loan = 'repaid' then
    -- Moving money between everyday accounts, out of savings, or a loan
    -- coming back.
    return new;
  elsif new.source = 'manual' then
    v_kind := 'income_logged';
    v_xp := 10;
  else
    v_kind := 'income_confirmed';
    v_xp := 10;
  end if;

  -- Idempotent per kind and row, so edits never award twice.
  insert into public.xp_events (user_id, kind, xp, ref_id)
  values (new.user_id, v_kind, v_xp, new.id)
  on conflict (user_id, kind, ref_id) do nothing;
  return new;
end;
$$;
