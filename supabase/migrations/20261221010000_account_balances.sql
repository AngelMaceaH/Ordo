-- Account balances: the user states the balance (signed: debts negative) at
-- a moment; the app adds confirmed movements after that moment.

alter table public.accounts
  add column balance_minor bigint
    check (balance_minor is null or abs(balance_minor) <= 100000000000),
  add column balance_at timestamptz,
  add constraint accounts_balance_fields_together
    check ((balance_minor is null) = (balance_at is null));

-- balance_at is set by the server whenever the stated balance changes, so a
-- client clock can never shift which movements count.
create function public.stamp_account_balance()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.balance_minor is null then
    new.balance_at := null;
  elsif tg_op = 'INSERT' or new.balance_minor is distinct from old.balance_minor then
    new.balance_at := now();
  else
    new.balance_at := old.balance_at;
  end if;
  return new;
end;
$$;

create trigger accounts_stamp_balance before insert or update on public.accounts
  for each row execute function public.stamp_account_balance();
