-- Versions of the Windows app, like `app_releases` for Android. Apart from
-- it: the phones take the newest row of that table, whatever it is.
-- Only the publishing script writes here (docs/windows-updates.md).
create table public.windows_releases (
  version_code integer primary key check (version_code > 0),
  version_name text not null check (char_length(version_name) between 1 and 40),
  -- File in the `app-releases` bucket.
  path text not null unique check (path ~ '^windows/[A-Za-z0-9._-]+\.zip$'),
  size_bytes integer not null check (size_bytes between 1 and 52428800),
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  notes text not null default '' check (char_length(notes) <= 1000),
  published_at timestamptz not null default now()
);

alter table public.windows_releases enable row level security;
revoke all on table public.windows_releases from public, anon, authenticated;
grant select on table public.windows_releases to authenticated;
grant select, insert, update, delete on table public.windows_releases to service_role;

create policy "signed-in users read windows releases" on public.windows_releases
  for select to authenticated using (true);
