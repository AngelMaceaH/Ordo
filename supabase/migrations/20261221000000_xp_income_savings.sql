-- XP rewards good habits only: income and money put into savings. Expenses
-- no longer earn XP (they mostly arrive by email and are not an achievement).
-- XP already awarded stays: the ledger is append-only.

create or replace function public.award_transaction_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_savings boolean;
  v_kind text;
  v_xp integer;
begin
  if new.status <> 'confirmed'
     or new.deleted_at is not null
     or new.direction <> 'income' then
    return new;
  end if;

  select a.kind in ('savings', 'contribution') into v_savings
  from public.accounts a
  where a.id = new.account_id and a.user_id = new.user_id;

  if coalesce(v_savings, false) then
    v_kind := 'savings_deposit';
    v_xp := 20;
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

-- Also re-check when an edit turns an expense into income or moves it to a
-- savings account.
drop trigger transactions_award_xp on public.transactions;
create trigger transactions_award_xp
  after insert or update of status, direction, account_id, deleted_at
  on public.transactions
  for each row execute function public.award_transaction_xp();
