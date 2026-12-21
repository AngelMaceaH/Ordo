-- Transfers between the user's own accounts: neither income nor spending,
-- they move a balance from account_id to to_account_id.
-- XP rewards money going into savings (x10 into contributions, which can't be
-- withdrawn) and never money taken out of them.

alter type public.transaction_direction add value if not exists 'transfer';

alter table public.transactions
  add column to_account_id uuid,
  -- The destination belongs to the same user.
  add constraint transactions_to_account_fk
    foreign key (to_account_id, user_id) references public.accounts (id, user_id),
  -- ::text: a new enum value can't be used as a literal in the same
  -- transaction that adds it.
  add constraint transactions_transfer_target check (
    case
      when direction::text = 'transfer' then
        to_account_id is distinct from account_id
        -- A captured transfer may wait for its destination in review.
        and (status = 'pending_review'
             or (account_id is not null and to_account_id is not null))
      else to_account_id is null
    end
  );

create index transactions_to_account_idx
  on public.transactions (to_account_id) where to_account_id is not null;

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
  elsif new.direction::text = 'transfer' then
    -- Moving money between everyday accounts, or out of savings.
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

drop trigger transactions_award_xp on public.transactions;
create trigger transactions_award_xp
  after insert or update of status, direction, account_id, to_account_id,
    deleted_at
  on public.transactions
  for each row execute function public.award_transaction_xp();
