-- Daily limit of questions to the purchase advisor. Only a count is kept,
-- never the questions.
create table public.advisor_usage (
  user_id uuid not null references auth.users (id) on delete cascade,
  day date not null,
  questions integer not null check (questions > 0),
  primary key (user_id, day)
);

alter table public.advisor_usage enable row level security;
revoke all on table public.advisor_usage from public, anon, authenticated;
grant select, insert, update, delete on table public.advisor_usage to service_role;

-- Counts one question for today (Honduras) and returns true, or returns false
-- when the user has none left. One statement, so parallel calls cannot pass
-- the limit.
create function public.use_advisor_question(p_user uuid, p_limit integer)
returns boolean
language plpgsql
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'America/Tegucigalpa')::date;
begin
  if p_limit < 1 then
    return false;
  end if;
  delete from public.advisor_usage where user_id = p_user and day < v_today;
  insert into public.advisor_usage as u (user_id, day, questions)
  values (p_user, v_today, 1)
  on conflict (user_id, day) do update set questions = u.questions + 1
    where u.questions < p_limit;
  return found;
end;
$$;
revoke all on function public.use_advisor_question(uuid, integer)
  from public, anon, authenticated;
grant execute on function public.use_advisor_question(uuid, integer) to service_role;
