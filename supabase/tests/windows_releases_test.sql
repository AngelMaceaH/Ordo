-- Who can read and write the Windows releases. Everything rolls back.
-- Run: Get-Content supabase/tests/windows_releases_test.sql |
--        docker exec -i supabase_db_Ordo psql -U postgres -v ON_ERROR_STOP=1 -q
begin;

insert into public.windows_releases (version_code, version_name, path, size_bytes, sha256)
values (900001, '0.1.900001', 'windows/ordo-900001.zip', 10, repeat('a', 64));

do $$ begin
  assert not has_table_privilege('anon', 'public.windows_releases', 'select');
  assert not has_table_privilege('authenticated', 'public.windows_releases', 'insert');
  assert not has_table_privilege('authenticated', 'public.windows_releases', 'update');
  assert not has_table_privilege('authenticated', 'public.windows_releases', 'delete');
  begin
    insert into public.windows_releases (version_code, version_name, path, size_bytes, sha256)
    values (900002, '0.1.900002', 'android/ordo-900002.apk', 10, repeat('a', 64));
    raise exception 'took a file for Android';
  exception when check_violation then null;
  end;
end $$;

set local role authenticated;
do $$ begin
  assert (select count(*) from public.windows_releases where version_code = 900001) = 1, 'reads releases';
  assert (select count(*) from public.app_releases where version_code = 900001) = 0, 'phones do not see it';
end $$;
reset role;

rollback;
\echo 'windows releases: ok'
