-- Sending bank notifications with the app closed, and suggested categories.

-- ---------------------------------------------------------------------------
-- Upload keys. The phone's background job cannot use the app's session: both
-- would compete to refresh it. Its own key can only add notifications for
-- its user. Only the hash is stored.
-- ---------------------------------------------------------------------------
create table public.capture_devices (
  token_hash text primary key check (token_hash ~ '^[0-9a-f]{64}$'),
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default clock_timestamp()
);
create index capture_devices_user_idx on public.capture_devices (user_id, created_at desc);

alter table public.capture_devices enable row level security;
revoke all on table public.capture_devices from public, anon, authenticated;
grant select, insert, update, delete on table public.capture_devices to service_role;

-- Returns a new key for the caller, shown only this once. Keeps the user's
-- five newest; older ones stop working.
create function public.create_capture_device()
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  if v_user is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  insert into public.capture_devices (token_hash, user_id)
  values (encode(sha256(convert_to(v_token, 'UTF8')), 'hex'), v_user);
  delete from public.capture_devices d
  where d.user_id = v_user and d.token_hash not in (
    select k.token_hash from public.capture_devices k
    where k.user_id = v_user order by k.created_at desc limit 5
  );
  return v_token;
end;
$$;
revoke all on function public.create_capture_device() from public, anon;
grant execute on function public.create_capture_device() to authenticated;

-- ---------------------------------------------------------------------------
-- Suggested category: the one the user gives most to their last movements at
-- that merchant. Null when there is nothing to go by.
-- ---------------------------------------------------------------------------
create function public.suggest_category(
  p_user uuid, p_merchant text, p_direction public.transaction_direction
)
returns uuid
language sql
stable
set search_path = ''
as $$
  select l.category_id
  from (
    select t.category_id, t.occurred_at
    from public.transactions t
    join public.categories c on c.id = t.category_id and c.deleted_at is null
    where t.user_id = p_user
      and t.direction = p_direction
      and t.status = 'confirmed'
      and t.deleted_at is null
      and length(public.merchant_key(p_merchant)) >= 3
      and public.merchant_key(t.merchant) = public.merchant_key(p_merchant)
    order by t.occurred_at desc
    limit 5
  ) l
  group by l.category_id
  order by count(*) desc, max(l.occurred_at) desc
  limit 1
$$;
revoke all on function public.suggest_category(uuid, text, public.transaction_direction)
  from public, anon, authenticated;
grant execute on function public.suggest_category(uuid, text, public.transaction_direction)
  to service_role;

-- Only for captured movements written by the backend: when the app writes, an
-- empty category is the user's choice.
create function public.fill_suggested_category()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if auth.uid() is null and new.category_id is null and new.merchant is not null
     and new.status = 'pending_review' and new.source in ('email', 'notification')
     and new.direction <> 'transfer' then
    new.category_id := public.suggest_category(new.user_id, new.merchant, new.direction);
  end if;
  return new;
end;
$$;
create trigger transactions_suggest_category
  before insert or update of merchant on public.transactions
  for each row execute function public.fill_suggested_category();
