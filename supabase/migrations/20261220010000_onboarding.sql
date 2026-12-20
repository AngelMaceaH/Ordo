-- Onboarding: track completion and finish it atomically (profile + first account).

alter table public.profiles add column onboarded_at timestamptz;

create function public.complete_onboarding(
  p_display_name text,
  p_currency text,
  p_account_name text,
  p_account_kind public.account_kind
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_name text := btrim(p_display_name);
  v_account text := btrim(p_account_name);
  v_currency text := upper(btrim(p_currency));
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;
  if char_length(v_name) not between 1 and 80 then
    raise exception 'Invalid display name' using errcode = '22023';
  end if;
  if char_length(v_account) not between 1 and 60 then
    raise exception 'Invalid account name' using errcode = '22023';
  end if;

  -- RLS still applies (security invoker): users can only touch their own rows.
  update public.profiles
  set display_name = v_name,
      default_currency = v_currency,
      onboarded_at = coalesce(onboarded_at, now())
  where id = v_uid;

  -- Idempotent: re-running onboarding never creates a second starter account.
  if not exists (select 1 from public.accounts where user_id = v_uid) then
    insert into public.accounts (user_id, name, kind, currency)
    values (v_uid, v_account, p_account_kind, v_currency);
  end if;
end;
$$;

revoke execute on function public.complete_onboarding(text, text, text, public.account_kind) from public, anon;
grant execute on function public.complete_onboarding(text, text, text, public.account_kind) to authenticated;
