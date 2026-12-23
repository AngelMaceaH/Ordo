-- Who can read and write the app's releases. Everything rolls back.
-- Run: Get-Content supabase/tests/app_releases_test.sql |
--        docker exec -i supabase_db_Ordo psql -U postgres -v ON_ERROR_STOP=1 -q
begin;

insert into public.app_releases (version_code, version_name, path, size_bytes, sha256)
values (900001, '0.1.900001', 'android/ordo-900001.apk', 10, repeat('a', 64));
insert into storage.objects (bucket_id, name)
values ('app-releases', 'android/ordo-900001.apk');

do $$ begin
  assert (select not public from storage.buckets where id = 'app-releases'), 'private';
  assert not has_table_privilege('anon', 'public.app_releases', 'select');
  assert not has_table_privilege('authenticated', 'public.app_releases', 'insert');
  assert not has_table_privilege('authenticated', 'public.app_releases', 'update');
  assert not has_table_privilege('authenticated', 'public.app_releases', 'delete');
end $$;

set local role authenticated;
do $$ begin
  assert (select count(*) from public.app_releases where version_code = 900001) = 1, 'reads releases';
  assert (select count(*) from storage.objects where bucket_id = 'app-releases') >= 1, 'downloads';
  begin
    insert into storage.objects (bucket_id, name) values ('app-releases', 'android/evil.apk');
    raise exception 'a user uploaded a release';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

set local role anon;
do $$ begin
  assert (select count(*) from storage.objects where bucket_id = 'app-releases') = 0, 'signed out: nothing';
end $$;
reset role;

rollback;
\echo 'app releases: ok'
