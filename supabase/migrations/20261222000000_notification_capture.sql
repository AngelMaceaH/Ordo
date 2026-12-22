-- Android notification capture. The same purchase usually arrives twice, by
-- email and by notification, in either order: both captures must end up
-- linked to one transaction, without merging two genuine equal purchases.

-- What each capture said, kept apart from the transaction (which the user may
-- edit, confirm or discard) so the second source can still find the first.
alter table public.raw_captures
  add column direction public.transaction_direction,
  add column amount_minor bigint check (amount_minor > 0),
  add column currency char(3) check (currency ~ '^[A-Z]{3}$'),
  add column occurred_at timestamptz,
  add column merchant text check (char_length(merchant) <= 120),
  add column card_last4 char(4) check (card_last4 ~ '^[0-9]{4}$'),
  add column institution text check (char_length(institution) <= 60),
  add column account_id uuid references public.accounts (id) on delete set null;

create index raw_captures_match_idx
  on public.raw_captures (user_id, amount_minor, occurred_at)
  where transaction_id is not null;
create index raw_captures_transaction_idx
  on public.raw_captures (transaction_id) where transaction_id is not null;

-- "Pulpería El Sol, S.A." and "PULPERIA EL SOL SA" -> "pulperiaelsolsa".
create function public.merchant_key(p text)
returns text
language sql
immutable
set search_path = ''
as $$
  select regexp_replace(
    translate(lower(coalesce(p, '')), 'áéíóúüñ', 'aeiouun'), '[^a-z0-9]', '', 'g')
$$;

-- Same merchant when one name contains the other: sources truncate names.
create function public.same_merchant(a text, b text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case
    when least(length(public.merchant_key(a)), length(public.merchant_key(b))) < 4 then false
    else position(public.merchant_key(a) in public.merchant_key(b)) > 0
      or position(public.merchant_key(b) in public.merchant_key(a)) > 0
  end
$$;

-- Records a parsed capture and its transaction atomically. If the other
-- source already reported the movement, links to that transaction instead of
-- creating another one.
--
-- Pairing is one to one: a transaction takes at most one capture per source.
-- Two equal purchases reported by both sources therefore stay two
-- transactions whatever the order of arrival. Candidates agree on amount,
-- currency, direction, bank and account, and are either within 15 minutes, or
-- within a day at the same merchant (a phone that was off gets its
-- notifications late). When in doubt it creates a second pending movement,
-- which the user can see and discard.
create function public.record_captured_transaction(p_capture jsonb)
returns table (transaction_id uuid, merged boolean)
language plpgsql
set search_path = ''
as $$
declare
  c public.raw_captures%rowtype;
  v_match record;
begin
  c := jsonb_populate_record(null::public.raw_captures, p_capture);
  if c.user_id is null or c.source is null or c.provider_message_id is null
     or c.amount_minor is null or c.currency is null or c.direction is null
     or c.occurred_at is null then
    raise exception 'Incomplete capture' using errcode = '22023';
  end if;

  -- Email and notification of one purchase can arrive at the same instant.
  perform pg_advisory_xact_lock(hashtextextended('capture:' || c.user_id, 0));

  select r.transaction_id into transaction_id
  from public.raw_captures r
  where r.source = c.source and r.provider_message_id = c.provider_message_id
    and r.user_id = c.user_id and r.transaction_id is not null;
  if found then
    merged := false;
    return next;
    return;
  end if;

  select r.transaction_id, r.occurred_at, r.merchant into v_match
  from public.raw_captures r
  where r.user_id = c.user_id
    and r.transaction_id is not null
    and r.source <> c.source
    and r.amount_minor = c.amount_minor
    and r.currency = c.currency
    and r.direction = c.direction
    and (r.institution is null or c.institution is null or r.institution = c.institution)
    and case
          when r.account_id is not null and c.account_id is not null
            then r.account_id = c.account_id
          when r.card_last4 is not null and c.card_last4 is not null
            then r.card_last4 = c.card_last4
          else true
        end
    and (
      r.occurred_at between c.occurred_at - interval '15 minutes'
                        and c.occurred_at + interval '15 minutes'
      or (r.occurred_at between c.occurred_at - interval '1 day'
                            and c.occurred_at + interval '1 day'
          and public.same_merchant(r.merchant, c.merchant))
    )
    and not exists (
      select 1 from public.raw_captures o
      where o.transaction_id = r.transaction_id and o.source = c.source
    )
  order by public.same_merchant(r.merchant, c.merchant) desc,
           abs(extract(epoch from r.occurred_at - c.occurred_at))
  limit 1;
  merged := found;

  if merged then
    transaction_id := v_match.transaction_id;
    -- Fill what the first source did not know. The email carries the bank's
    -- own time and merchant, so it replaces the notification's, unless the
    -- user already changed them.
    update public.transactions t set
      account_id = coalesce(t.account_id, c.account_id),
      merchant = case
        when t.merchant is null then c.merchant
        when c.source = 'email' and c.merchant is not null
             and t.merchant is not distinct from v_match.merchant then c.merchant
        else t.merchant end,
      occurred_at = case
        when c.source = 'email' and t.occurred_at = v_match.occurred_at then c.occurred_at
        else t.occurred_at end
    where t.id = v_match.transaction_id
      and t.status = 'pending_review' and t.deleted_at is null;
  else
    insert into public.transactions as t (
      user_id, account_id, direction, amount_minor, currency, merchant,
      occurred_at, source, status, external_ref
    ) values (
      c.user_id, c.account_id, c.direction, c.amount_minor, c.currency, c.merchant,
      c.occurred_at, c.source, 'pending_review', c.provider_message_id
    )
    -- Captured before raw_captures linked it: reuse the row, changing nothing.
    on conflict (user_id, source, external_ref)
      do update set external_ref = excluded.external_ref
    returning t.id into transaction_id;
  end if;

  insert into public.raw_captures as r (
    user_id, source, provider_message_id, recipient, sender, subject,
    received_at, body_text, status, parser, transaction_id, direction,
    amount_minor, currency, occurred_at, merchant, card_last4, institution, account_id
  ) values (
    c.user_id, c.source, c.provider_message_id, c.recipient, c.sender, c.subject,
    c.received_at, c.body_text, 'parsed', c.parser, record_captured_transaction.transaction_id,
    c.direction, c.amount_minor, c.currency, c.occurred_at, c.merchant, c.card_last4,
    c.institution, c.account_id
  )
  on conflict (source, provider_message_id) do update set
    status = excluded.status, parser = excluded.parser, error = null,
    transaction_id = excluded.transaction_id, direction = excluded.direction,
    amount_minor = excluded.amount_minor, currency = excluded.currency,
    occurred_at = excluded.occurred_at, merchant = excluded.merchant,
    card_last4 = excluded.card_last4, institution = excluded.institution,
    account_id = excluded.account_id;

  return next;
end;
$$;

-- Backend only (service role).
revoke all on function public.record_captured_transaction(jsonb) from public, anon, authenticated;
grant execute on function public.record_captured_transaction(jsonb) to service_role;
