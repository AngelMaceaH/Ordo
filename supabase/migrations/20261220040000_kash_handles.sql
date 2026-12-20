-- Kash users that belong to the account owner (e.g. "amacea2"). A Kash
-- transfer to one of them moves money between the owner's own accounts, so
-- capture ignores it instead of recording an expense.

create function public.all_kash_handles(handles text[])
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(bool_and(h ~ '^[a-z0-9._-]{2,40}$'), true) from unnest(handles) as h
$$;

alter table public.profiles
  add column kash_handles text[] not null default '{}'
  constraint profiles_kash_handles_check
    check (cardinality(kash_handles) <= 5 and public.all_kash_handles(kash_handles));
