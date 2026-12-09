create table if not exists public.profiles(user_id uuid primary key references auth.users(id) on delete cascade, role text not null check (role in ('owner','kitchen')));
alter table public.profiles enable row level security;
alter table public.orders add column if not exists ip text;
alter table public.orders enable row level security;
alter table public.config enable row level security;
do $$ declare p record; begin
 for p in select policyname,tablename,schemaname from pg_policies where (schemaname='public' and tablename in ('orders','config','profiles')) or (schemaname='storage' and tablename='objects') loop
  execute format('drop policy %I on %I.%I',p.policyname,p.schemaname,p.tablename);
 end loop; end $$;
create or replace function public.my_role() returns text language sql security definer stable set search_path=public as $$ select role from public.profiles where user_id=auth.uid() $$;
revoke all on function public.my_role() from public; grant execute on function public.my_role() to authenticated;
create policy prof_self on public.profiles for select to authenticated using (user_id=auth.uid());
create policy orders_staff_read on public.orders for select to authenticated using (public.my_role() in ('owner','kitchen'));
create policy orders_staff_upd on public.orders for update to authenticated using (public.my_role() in ('owner','kitchen')) with check (public.my_role() in ('owner','kitchen'));
create policy orders_owner_del on public.orders for delete to authenticated using (public.my_role()='owner');
create policy config_public_read on public.config for select to anon, authenticated using (true);
create policy config_owner_ins on public.config for insert to authenticated with check (public.my_role()='owner');
create policy config_owner_upd on public.config for update to authenticated using (public.my_role()='owner') with check (public.my_role()='owner');
create or replace function public.orders_guard() returns trigger language plpgsql as $$ begin
 if auth.role()='authenticated' then
  if new.status not in ('new','preparing','ready','done') then raise exception 'bad status'; end if;
  if (new.id,new.table_no,new.items,new.total,new.notes,new.created_at) is distinct from (old.id,old.table_no,old.items,old.total,old.notes,old.created_at) then raise exception 'only status can change'; end if;
 end if; return new; end $$;
drop trigger if exists orders_guard on public.orders;
create trigger orders_guard before update on public.orders for each row execute function public.orders_guard();
create or replace function public.place_order(p_table text, p_items jsonb, p_notes text) returns uuid language plpgsql security definer set search_path=public as $$
declare menu jsonb; it jsonb; m jsonb; q int; tot numeric:=0; out jsonb:='[]'; ipx text; oid uuid; n int;
begin
 p_table:=coalesce(trim(p_table),''); p_notes:=left(coalesce(p_notes,''),300);
 if p_table<>'' and p_table !~ '^[0-9]{1,3}$' then raise exception 'bad table'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items) not between 1 and 30 then raise exception 'bad items'; end if;
 begin ipx:=split_part((current_setting('request.headers',true)::jsonb)->>'x-forwarded-for',',',1); exception when others then ipx:=null; end;
 select count(*) into n from orders where created_at>(extract(epoch from now())*1000)::bigint-60000 and ((p_table<>'' and table_no=p_table) or (ipx is not null and ip=ipx));
 if n>=12 then raise exception 'rate limit'; end if;
 select count(*) into n from orders where created_at>(extract(epoch from now())*1000)::bigint-60000;
 if n>=120 then raise exception 'rate limit'; end if;
 select data into menu from config where key='menu';
 if menu is null then raise exception 'no menu'; end if;
 for it in select * from jsonb_array_elements(p_items) loop
  q:=coalesce((it->>'qty')::int,0); if q<1 or q>20 then raise exception 'bad qty'; end if;
  select x into m from jsonb_array_elements(menu->'items') x where x->>'id'=it->>'id' and coalesce((x->>'available')::boolean,true) limit 1;
  if m is null then raise exception 'unknown item'; end if;
  tot:=tot+q*(m->>'price')::numeric;
  out:=out||jsonb_build_array(jsonb_build_object('id',m->>'id','name_ar',m->>'name_ar','name_en',m->>'name_en','price',(m->>'price')::numeric,'qty',q));
 end loop;
 insert into orders(table_no,items,total,notes,status,ip) values(p_table,out,tot,p_notes,'new',ipx) returning id into oid;
 return oid;
end $$;
create or replace function public.order_status(p_id uuid) returns text language sql security definer stable set search_path=public as $$ select status from orders where id=p_id $$;
revoke all on function public.place_order(text,jsonb,text), public.order_status(uuid) from public;
grant execute on function public.place_order(text,jsonb,text), public.order_status(uuid) to anon, authenticated;
-- storage
create policy img_public_read on storage.objects for select to anon, authenticated using (bucket_id='menu-images');
create policy img_owner_ins on storage.objects for insert to authenticated with check (bucket_id='menu-images' and public.my_role()='owner');
create policy img_owner_upd on storage.objects for update to authenticated using (bucket_id='menu-images' and public.my_role()='owner');
create policy img_owner_del on storage.objects for delete to authenticated using (bucket_id='menu-images' and public.my_role()='owner');
revoke all on public.orders, public.config, public.profiles from anon;
grant select on public.config to anon;

-- daily history (pg_cron close_days)
alter table public.orders drop constraint if exists orders_status_check;
create or replace function public.orders_guard() returns trigger language plpgsql as $$ begin
 if auth.role()='authenticated' then
  if new.status not in ('new','preparing','ready','done','cancelled') then raise exception 'bad status'; end if;
  if (new.id,new.table_no,new.items,new.total,new.notes,new.created_at) is distinct from (old.id,old.table_no,old.items,old.total,old.notes,old.created_at) then raise exception 'only status can change'; end if;
 end if; return new; end $$;
create table if not exists public.daily_history(day date primary key, orders int not null, sales numeric not null, cancelled int not null default 0, closed_at timestamptz not null default now());
alter table public.daily_history enable row level security;
revoke all on public.daily_history from anon;
drop policy if exists hist_owner_read on public.daily_history;
create policy hist_owner_read on public.daily_history for select to authenticated using (public.my_role()='owner');
create or replace function public.close_days(p_back int default 3) returns void language sql security definer set search_path=public as $$
 insert into daily_history(day,orders,sales,cancelled)
 select d, count(*) filter (where status<>'cancelled'), coalesce(sum(total) filter (where status<>'cancelled'),0), count(*) filter (where status='cancelled')
 from (select (to_timestamp(created_at/1000.0) at time zone 'Asia/Gaza')::date d, status, total from orders) x
 where d < (now() at time zone 'Asia/Gaza')::date and d >= (now() at time zone 'Asia/Gaza')::date - p_back
 group by d
 on conflict (day) do update set orders=excluded.orders, sales=excluded.sales, cancelled=excluded.cancelled, closed_at=now();
$$;
revoke all on function public.close_days(int) from public, anon, authenticated;
create extension if not exists pg_cron;
select cron.unschedule('close-days') where exists (select 1 from cron.job where jobname='close-days');
select cron.schedule('close-days','*/10 * * * *','select public.close_days()');
insert into public.orders(table_no,items,total,notes,status,created_at) values
('1','[]',100,'zz-test','done',((extract(epoch from (timestamp '2026-12-07 13:00' at time zone 'Asia/Gaza')))*1000)::bigint),
('2','[]',150,'zz-test','done',((extract(epoch from (timestamp '2026-12-07 23:50' at time zone 'Asia/Gaza')))*1000)::bigint),
('3','[]',999,'zz-test','cancelled',((extract(epoch from (timestamp '2026-12-07 15:00' at time zone 'Asia/Gaza')))*1000)::bigint),
('4','[]',80,'zz-test','done',((extract(epoch from (timestamp '2026-12-08 00:05' at time zone 'Asia/Gaza')))*1000)::bigint);
select public.close_days(3650);
select day,orders,sales,cancelled from public.daily_history order by day;

-- staff
create table if not exists public.staff(id uuid primary key default gen_random_uuid(), name text not null check (length(name) between 1 and 80), phone text not null default '' check (length(phone)<=30), role text not null check (length(role) between 1 and 60), pay numeric not null check (pay>=0), period text not null default 'monthly' check (period in ('monthly','weekly')), note text not null default '' check (length(note)<=200), active boolean not null default true, created_at timestamptz not null default now());
alter table public.staff enable row level security;
revoke all on public.staff from anon;
drop policy if exists staff_owner_all on public.staff;
create policy staff_owner_all on public.staff for all to authenticated using (public.my_role()='owner') with check (public.my_role()='owner');
select 'ok' r;

-- expenses
create table if not exists public.expenses(id uuid primary key default gen_random_uuid(), day date not null, category text not null check (category in ('ingredients','rent','utilities','salaries','maintenance','other')), amount numeric not null check (amount>=0), note text not null default '' check (length(note)<=200), created_at timestamptz not null default now());
alter table public.expenses enable row level security;
revoke all on public.expenses from anon;
drop policy if exists exp_owner_all on public.expenses;
create policy exp_owner_all on public.expenses for all to authenticated using (public.my_role()='owner') with check (public.my_role()='owner');
select 'ok' r;
