-- Categories for loans, fees and the unexpected, food split in three, and a
-- category for known merchants the user has not classified yet.

-- A category can be a part of another one. The whole only groups its parts:
-- movements and budgets go to the parts.
alter table public.categories
  add column parent_id uuid references public.categories (id) on delete set null,
  add constraint categories_not_own_parent check (parent_id <> id);

insert into public.categories (user_id, name, icon, direction) values
  (null, 'Préstamos', 'loan', 'expense'),
  (null, 'Comisiones', 'percent', 'expense'),
  (null, 'Imprevistos', 'emergency', 'expense');

-- "Supermercado" becomes the part for the home, so what is in it stays there.
update public.categories set
  name = 'Comida para el hogar',
  parent_id = (select id from public.categories where user_id is null and name = 'Comida')
where user_id is null and name = 'Supermercado';

insert into public.categories (user_id, name, icon, direction, parent_id)
select null, v.name, v.icon, 'expense', c.id
from (values ('Comida para mí', 'fastfood'), ('Comida fuera de casa', 'dining')) v (name, icon)
cross join public.categories c
where c.user_id is null and c.name = 'Comida';

-- Category names that fit a merchant by its name, best first; null when the
-- name says nothing. Whole words only: "uno" is not part of "desayuno".
-- At a corner shop, from L200 on it is shopping for the home.
create function public.merchant_category_names(p_merchant text, p_amount bigint)
returns text[]
language sql
immutable
set search_path = ''
as $$
  select case
    when m.name ~ '\m(comision|comisiones)\M' then array['Comisiones']
    when m.name ~ '\m(netflix|spotify|disney|hbo|crunchyroll|youtube|icloud|google one|prime video|apple com bill|chatgpt|openai|anthropic|claude ai|canva|github|adobe)\M'
      then array['Suscripciones']
    when m.name ~ '\m(pollo chuco|hot ?dogs?|pronto|golosinas)\M' then array['Comida para mí']
    when m.name ~ '\m(uber eats|pedidosya|hugo|restaurante?|pizza|pizzeria|little caesars|burger|mcdonalds?|mc donalds?|wendys|kfc|popeyes|ketchup|pollo|pollos|campero|church s|churchs|subway|dunkin|starbucks|espresso americano|cafe|cafeteria|baleadas?|comedor|merendero)\M'
      then array['Comida fuera de casa']
    when m.name ~ '\m(pulperia|mini ?super|panaderia|reposteria|abarroteria)\M'
      then array[case when p_amount >= 20000 then 'Comida para el hogar' else 'Comida para mí' end]
    when m.name ~ '^uno\M' or m.name ~ '\m(puma|texaco|shell|gasolinera|uber|indrive|taxi|parqueo|estacionamiento|peaje)\M'
      then array['Transporte']
    when m.name ~ '\m(supermercados?|super|walmart|la colonia|despensa|paiz|pricesmart|mercado)\M'
      then array['Comida para el hogar']
    when m.name ~ '\m(farmacias?|kielsa|hospital|clinicas?|laboratorios?|dental|optica)\M'
      then array['Salud']
    when m.name ~ '\m(claro|tigo|hondutel|enee|eeh|sanaa|cable color|energia|recargas?)\M'
      then array['Servicios']
    when m.name ~ '\m(cine|cinemark|cinepolis|steam|steamgames|playstation|xbox|nintendo)\M'
      then array['Entretenimiento']
    when m.name ~ '\m(universidad|unah|unitec|ceutec|colegio|escuela|udemy|coursera|platzi|libreria)\M'
      then array['Educación']
    when m.name ~ '\m(ferreteria|larach|alquiler|muebleria|diunsa)\M' then array['Hogar']
    when m.name ~ '\m(zapateria|zara|boutique|adoc|payless|shein)\M' then array['Ropa']
    when m.name ~ '\m(floristeria|regalos)\M' then array['Regalos']
  end
  from (
    select btrim(regexp_replace(
      translate(lower(coalesce(p_merchant, '')), 'áéíóúüñ', 'aeiouun'),
      '[^a-z0-9]+', ' ', 'g')) as name
  ) m
$$;
revoke all on function public.merchant_category_names(text, bigint) from public, anon, authenticated;
grant execute on function public.merchant_category_names(text, bigint) to service_role;

-- The user's category with the first of those names they have (their own
-- before the built-in one).
create function public.category_named(p_user uuid, p_names text[])
returns uuid
language sql
stable
set search_path = ''
as $$
  select c.id
  from public.categories c
  where c.name = any (p_names)
    and c.direction = 'expense'
    and c.deleted_at is null
    and (c.user_id is null or c.user_id = p_user)
  order by array_position(p_names, c.name), c.user_id nulls last
  limit 1
$$;
revoke all on function public.category_named(uuid, text[]) from public, anon, authenticated;
grant execute on function public.category_named(uuid, text[]) to service_role;

-- What the user chose before at that merchant wins; then, for spending, what
-- its name says. Where the amount matters (corner shops), only purchases on
-- the same side of L200 count as "before".
drop function public.suggest_category(uuid, text, public.transaction_direction);
create function public.suggest_category(
  p_user uuid, p_merchant text, p_direction public.transaction_direction, p_amount bigint
)
returns uuid
language sql
stable
set search_path = ''
as $$
  select coalesce(
    (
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
          and (
            (t.amount_minor >= 20000) = (p_amount >= 20000)
            or public.merchant_category_names(p_merchant, 0)
               is not distinct from public.merchant_category_names(p_merchant, 20000)
          )
        order by t.occurred_at desc
        limit 5
      ) l
      group by l.category_id
      order by count(*) desc, max(l.occurred_at) desc
      limit 1
    ),
    case when p_direction = 'expense' then
      public.category_named(p_user, public.merchant_category_names(p_merchant, p_amount))
    end
  )
$$;
revoke all on function public.suggest_category(uuid, text, public.transaction_direction, bigint)
  from public, anon, authenticated;
grant execute on function public.suggest_category(uuid, text, public.transaction_direction, bigint)
  to service_role;

-- Also for the movements the server schedules: loan installments and fixed
-- payments without a category.
create or replace function public.fill_suggested_category()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if auth.uid() is null and new.category_id is null and new.merchant is not null
     and new.status = 'pending_review'
     and new.source in ('email', 'notification', 'scheduled')
     and new.direction <> 'transfer' then
    new.category_id := case
      when new.source = 'scheduled' and new.external_ref like 'loan:%'
        then public.category_named(new.user_id, array['Préstamos'])
      else public.suggest_category(new.user_id, new.merchant, new.direction, new.amount_minor)
    end;
  end if;
  return new;
end;
$$;

-- Food already there. A "Restaurantes" the user made is now the part for
-- eating out, with everything that pointed to it.
create temporary table food on commit drop as
select
  (select id from public.categories where user_id is null and name = 'Comida') as whole,
  (select id from public.categories where user_id is null and name = 'Comida para el hogar') as home,
  (select id from public.categories where user_id is null and name = 'Comida para mí') as me,
  (select id from public.categories where user_id is null and name = 'Comida fuera de casa') as away;

create temporary table merged on commit drop as
select c.id from public.categories c
where c.user_id is not null and c.name = 'Restaurantes' and c.deleted_at is null;

update public.transactions set category_id = (select away from food)
where category_id in (select id from merged);
update public.recurring_payments set category_id = (select away from food)
where category_id in (select id from merged);
update public.budgets set category_id = (select away from food)
where category_id in (select id from merged) and deleted_at is null;
update public.categories set deleted_at = now() where id in (select id from merged);

-- Each movement goes to the part its merchant says. Without a known merchant,
-- what was in "Comida" is split by its amount and the rest stays.
update public.transactions t
set category_id = n.category_id
from (
  select x.id, coalesce(
    (select c.id from public.categories c
     where c.user_id is null and c.parent_id = f.whole
       and c.name = any (public.merchant_category_names(x.merchant, x.amount_minor))),
    case when x.category_id <> f.whole then x.category_id
         when x.amount_minor >= 20000 then f.home else f.me end) as category_id
  from public.transactions x cross join food f
  where x.category_id in (f.whole, f.home, f.away) and x.deleted_at is null
) n
where n.id = t.id and t.category_id <> n.category_id;

update public.recurring_payments set category_id = (select home from food)
where category_id = (select whole from food);
-- A budget on the whole has no movements to count: it goes to the home part,
-- unless there is one already.
update public.budgets b set category_id = (select home from food)
where b.category_id = (select whole from food) and b.deleted_at is null
  and not exists (
    select 1 from public.budgets o
    where o.user_id = b.user_id and o.currency = b.currency
      and o.category_id = (select home from food));
update public.budgets set deleted_at = now()
where category_id = (select whole from food) and deleted_at is null;

drop table food, merged;

-- What is already there: installments and fees leave "Otros", and spending
-- without a category gets the suggested one.
update public.transactions t
set category_id = public.category_named(
  t.user_id,
  case when t.source = 'scheduled' and t.external_ref like 'loan:%'
    then array['Préstamos'] else array['Comisiones'] end)
where t.direction = 'expense'
  and t.deleted_at is null
  and t.loan is null -- money lent is not spending
  and (t.category_id is null or t.category_id in (
    select c.id from public.categories c where c.user_id is null and c.name = 'Otros'))
  and ((t.source = 'scheduled' and t.external_ref like 'loan:%')
    or public.merchant_category_names(t.merchant, t.amount_minor) = array['Comisiones']);

update public.transactions t
set category_id = s.category_id
from (
  select u.id, public.suggest_category(u.user_id, u.merchant, u.direction, u.amount_minor) as category_id
  from public.transactions u
  where u.category_id is null and u.direction = 'expense' and u.deleted_at is null
    and u.loan is null
) s
where s.id = t.id and s.category_id is not null;
