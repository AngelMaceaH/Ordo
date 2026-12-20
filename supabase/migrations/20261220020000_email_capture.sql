-- Automatic capture of bank emails.
-- Emails forwarded to ordo+<alias>@<inbox> are stored in raw_captures and,
-- when parsed, become transactions with status 'pending_review'.
-- Only the backend (service role) writes here; users read their own rows.

-- One alias per user.
create unique index capture_aliases_one_per_user on public.capture_aliases (user_id);

create type public.capture_status as enum ('parsed', 'unparsed', 'ignored', 'failed');

create table public.raw_captures (
  id uuid primary key default gen_random_uuid(),
  -- Null when the recipient alias is unknown.
  user_id uuid references auth.users (id) on delete cascade,
  source public.transaction_source not null default 'email',
  -- Provider id (e.g. Gmail message id): idempotency key for ingestion.
  provider_message_id text not null check (char_length(provider_message_id) <= 200),
  recipient text check (char_length(recipient) <= 320),
  sender text check (char_length(sender) <= 320),
  subject text check (char_length(subject) <= 500),
  received_at timestamptz not null,
  -- Normalized plain text, truncated; kept to debug and re-run parsers.
  body_text text check (char_length(body_text) <= 20000),
  status public.capture_status not null,
  parser text check (char_length(parser) <= 50),
  error text check (char_length(error) <= 1000),
  transaction_id uuid references public.transactions (id) on delete set null,
  created_at timestamptz not null default now(),
  unique (source, provider_message_id)
);

create index raw_captures_user_created_idx on public.raw_captures (user_id, created_at desc);

alter table public.raw_captures enable row level security;

create policy "raw_captures: read own" on public.raw_captures
  for select to authenticated using ((select auth.uid()) = user_id);

-- Backend key/value state (e.g. last processed Gmail history id).
-- RLS on with no policies: only the service role can access it.
create table public.capture_state (
  key text primary key,
  value text not null,
  updated_at timestamptz not null default now()
);

alter table public.capture_state enable row level security;

-- Lets a user pick (or change) their capture alias.
create function public.claim_capture_alias(p_alias text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_alias text := lower(btrim(p_alias));
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;
  if v_alias !~ '^[a-z0-9][a-z0-9._-]{1,30}$' then
    raise exception 'Invalid alias' using errcode = '22023';
  end if;
  if exists (
    select 1 from public.capture_aliases
    where alias = v_alias and user_id <> v_uid
  ) then
    raise exception 'Alias taken' using errcode = '23505';
  end if;

  insert into public.capture_aliases (user_id, alias)
  values (v_uid, v_alias)
  on conflict (user_id) do update set alias = excluded.alias, active = true;

  return v_alias;
end;
$$;

revoke execute on function public.claim_capture_alias(text) from public, anon;
grant execute on function public.claim_capture_alias(text) to authenticated;
