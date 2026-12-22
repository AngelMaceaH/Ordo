-- Categories suggested from the merchant's name. Everything rolls back.
-- Run: Get-Content supabase/tests/auto_categories_test.sql |
--        docker exec -i supabase_db_Ordo psql -U postgres -v ON_ERROR_STOP=1 -q
begin;

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000d1', 'categories-test@example.test'),
  ('00000000-0000-0000-0000-0000000000d2', 'categories-other@example.test');
insert into public.categories (user_id, name, icon, direction) values
  ('00000000-0000-0000-0000-0000000000d2', 'Transporte', 'tag', 'expense');

create function pg_temp.add(
  p_merchant text, p_user text default 'd1', p_source text default 'notification',
  p_ref text default null, p_direction text default 'expense', p_amount bigint default 5000
) returns text language plpgsql as $$
declare v uuid;
begin
  insert into public.transactions (user_id, direction, amount_minor, currency, merchant, occurred_at, source, status, external_ref)
  values (('00000000-0000-0000-0000-0000000000' || p_user)::uuid, p_direction::public.transaction_direction, p_amount, 'HNL',
    p_merchant, now(), p_source::public.transaction_source, 'pending_review', p_ref)
  returning category_id into v;
  return (select name from public.categories where id = v);
end $$;

do $$
begin
  assert pg_temp.add('UNO EL PARQUE') = 'Transporte';
  assert pg_temp.add('Pronto La UNO') = 'Comida para mí';
  assert pg_temp.add('Pollo chuco') = 'Comida para mí';
  assert pg_temp.add('POPEYES CENTRO') = 'Comida fuera de casa';
  assert pg_temp.add('Baleada Express') = 'Comida fuera de casa';
  assert pg_temp.add('Supermercado Norte') = 'Comida para el hogar', 'whatever the amount';
  assert pg_temp.add('Mini Super Sur') = 'Comida para mí', 'a corner shop, not a supermarket';
  assert pg_temp.add('PULPERÍA LA ESQUINA') = 'Comida para mí', 'a snack';
  assert pg_temp.add('PULPERÍA LA ESQUINA', p_amount => 20000) = 'Comida para el hogar', 'from L200';
  assert pg_temp.add('Portal Mi Claro Expres') = 'Servicios';
  assert pg_temp.add('Comisión transferencia') = 'Comisiones';
  assert pg_temp.add('UBER EATS') = 'Comida fuera de casa', 'food, not transport';
  assert (select c.user_id is not null from public.categories c
    where c.id = public.category_named('00000000-0000-0000-0000-0000000000d2', array['Transporte'])),
    'their own category first';
  assert pg_temp.add('Desayuno Tipico') is null, 'whole words only';
  assert pg_temp.add('Tienda Nueva') is null, 'a new merchant is left to the user';
  assert pg_temp.add('Claro', 'd1', 'notification', null, 'income') is null, 'only spending';
  assert pg_temp.add('Cuota Casa', 'd1', 'scheduled', 'loan:x:2026-12') = 'Préstamos';
  assert pg_temp.add('Farmacia Sol', 'd1', 'scheduled', 'recurring:x:2026-12') = 'Salud';
  assert pg_temp.add('Claro', 'd1', 'manual') is null, 'typed by the user: their choice';

  insert into public.transactions (user_id, direction, amount_minor, currency, merchant, occurred_at, source, status, category_id)
  values ('00000000-0000-0000-0000-0000000000d1', 'expense', 100, 'HNL', 'Pronto Centro', now(), 'manual', 'confirmed',
    (select id from public.categories where user_id is null and name = 'Transporte'));
  assert pg_temp.add('PRONTO CENTRO') = 'Transporte', 'what the user chose wins';

  insert into public.transactions (user_id, direction, amount_minor, currency, merchant, occurred_at, source, status, category_id)
  values ('00000000-0000-0000-0000-0000000000d1', 'expense', 30000, 'HNL', 'Pulperia Luz', now(), 'manual', 'confirmed',
    (select id from public.categories where user_id is null and name = 'Regalos'));
  assert pg_temp.add('PULPERIA LUZ', p_amount => 25000) = 'Regalos', 'same side of L200';
  assert pg_temp.add('PULPERIA LUZ', p_amount => 4000) = 'Comida para mí', 'the other side';
  assert not has_function_privilege('authenticated', 'public.category_named(uuid, text[])', 'execute');
end $$;

rollback;
\echo 'auto categories: ok'
