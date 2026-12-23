-- Versions of the Android app, offered by the app itself as an update.
-- Only the publishing script writes here (docs/android-updates.md).
create table public.app_releases (
  version_code integer primary key check (version_code > 0),
  version_name text not null check (char_length(version_name) between 1 and 40),
  -- File in the `app-releases` bucket.
  path text not null unique check (path ~ '^android/[A-Za-z0-9._-]+\.apk$'),
  size_bytes integer not null check (size_bytes between 1 and 52428800),
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  notes text not null default '' check (char_length(notes) <= 1000),
  published_at timestamptz not null default now()
);

alter table public.app_releases enable row level security;
revoke all on table public.app_releases from public, anon, authenticated;
grant select on table public.app_releases to authenticated;
grant select, insert, update, delete on table public.app_releases to service_role;

create policy "signed-in users read releases" on public.app_releases
  for select to authenticated using (true);

-- Private: downloads need a session. 50 MB is the most the free plan takes.
insert into storage.buckets (id, name, public, file_size_limit)
values ('app-releases', 'app-releases', false, 52428800);

create policy "signed-in users download releases" on storage.objects
  for select to authenticated using (bucket_id = 'app-releases');
