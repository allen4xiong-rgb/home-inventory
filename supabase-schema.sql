-- Household inventory sharing: authenticated family spaces with invite codes.
create table if not exists public.households (
  id uuid primary key default gen_random_uuid(),
  name text not null default '温暖小家',
  invite_code text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.household_members (
  household_id uuid not null references public.households(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (household_id, user_id)
);

create table if not exists public.inventory_items (
  id uuid primary key,
  household_id uuid not null references public.households(id) on delete cascade,
  name text not null,
  cat text not null,
  qty double precision not null default 0,
  unit text not null default '件',
  min double precision not null default 1,
  art text,
  good_price numeric(10,2),
  normal_price numeric(10,2),
  notes text,
  time bigint not null default 0,
  updated_at timestamptz not null default now()
);

alter table public.inventory_items add column if not exists good_price numeric(10,2);
alter table public.inventory_items add column if not exists normal_price numeric(10,2);

alter table public.inventory_items add column if not exists notes text;

create table if not exists public.movements (
  id uuid primary key,
  household_id uuid not null references public.households(id) on delete cascade,
  name text not null,
  unit text not null,
  delta double precision not null,
  at timestamptz not null default now()
);

create table if not exists public.replacement_reminders (
  id uuid primary key,
  household_id uuid not null references public.households(id) on delete cascade,
  name text not null,
  changed date not null,
  next_date date,
  months integer not null check (months > 0),
  good_price numeric(10,2),
  normal_price numeric(10,2),
  notes text
);

create table if not exists public.household_activity_logs (
  id uuid primary key,
  household_id uuid not null references public.households(id) on delete cascade,
  actor_id uuid not null references auth.users(id) on delete cascade,
  actor_name text not null,
  action text not null check (action in ('reminder_added', 'reminder_deleted')),
  reminder_name text not null,
  created_at timestamptz not null default now()
);

create index if not exists household_activity_logs_recent
  on public.household_activity_logs(household_id, created_at desc);

alter table public.replacement_reminders add column if not exists next_date date;
alter table public.replacement_reminders add column if not exists good_price numeric(10,2);
alter table public.replacement_reminders add column if not exists normal_price numeric(10,2);
alter table public.replacement_reminders add column if not exists notes text;

alter table public.household_activity_logs enable row level security;

create or replace function public.is_household_member(p_household_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.household_members m
    where m.household_id = p_household_id and m.user_id = (select auth.uid())
  );
$$;

create or replace function public.create_household(p_name text default '温暖小家')
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_house public.households%rowtype;
begin
  if v_user is null then raise exception '请先登录'; end if;
  insert into public.households(name, invite_code)
  values (coalesce(nullif(trim(p_name), ''), '温暖小家'), replace(gen_random_uuid()::text, '-', ''))
  returning * into v_house;
  insert into public.household_members(household_id, user_id) values (v_house.id, v_user);
  return jsonb_build_object('id', v_house.id, 'name', v_house.name, 'invite_code', v_house.invite_code);
end;
$$;

create or replace function public.join_household(p_invite_code text)
returns uuid
language plpgsql security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_house_id uuid;
begin
  if v_user is null then raise exception '请先登录'; end if;
  select h.id into v_house_id from public.households h
  where h.invite_code = lower(trim(p_invite_code));
  if v_house_id is null then raise exception '邀请码无效，请检查后重试'; end if;
  insert into public.household_members(household_id, user_id)
  values (v_house_id, v_user) on conflict do nothing;
  return v_house_id;
end;
$$;

alter table public.households enable row level security;
alter table public.household_members enable row level security;
alter table public.inventory_items enable row level security;
alter table public.movements enable row level security;
alter table public.replacement_reminders enable row level security;

drop policy if exists households_read_member on public.households;
create policy households_read_member on public.households for select to authenticated
using (public.is_household_member(id));

drop policy if exists household_members_read_member on public.household_members;
create policy household_members_read_member on public.household_members for select to authenticated
using (public.is_household_member(household_id));

drop policy if exists inventory_member_access on public.inventory_items;
create policy inventory_member_access on public.inventory_items for all to authenticated
using (public.is_household_member(household_id))
with check (public.is_household_member(household_id));

drop policy if exists movements_member_read on public.movements;
create policy movements_member_read on public.movements for select to authenticated
using (public.is_household_member(household_id));
drop policy if exists movements_member_insert on public.movements;
create policy movements_member_insert on public.movements for insert to authenticated
with check (public.is_household_member(household_id));

drop policy if exists reminders_member_access on public.replacement_reminders;
create policy reminders_member_access on public.replacement_reminders for all to authenticated
using (public.is_household_member(household_id))
with check (public.is_household_member(household_id));

drop policy if exists activity_logs_member_read on public.household_activity_logs;
create policy activity_logs_member_read on public.household_activity_logs for select to authenticated
using (public.is_household_member(household_id));
drop policy if exists activity_logs_member_insert on public.household_activity_logs;
create policy activity_logs_member_insert on public.household_activity_logs for insert to authenticated
with check (public.is_household_member(household_id) and actor_id = (select auth.uid()));

revoke all on function public.is_household_member(uuid) from public;
revoke all on function public.create_household(text) from public;
revoke all on function public.join_household(text) from public;
grant execute on function public.is_household_member(uuid) to authenticated;
grant execute on function public.create_household(text) to authenticated;
grant execute on function public.join_household(text) to authenticated;
grant select on public.households, public.household_members to authenticated;
grant select, insert, update, delete on public.inventory_items, public.replacement_reminders to authenticated;
grant select, insert on public.movements to authenticated;
grant select, insert on public.household_activity_logs to authenticated;

