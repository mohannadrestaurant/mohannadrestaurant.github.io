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


-- staff
create table if not exists public.staff(id uuid primary key default gen_random_uuid(), name text not null check (length(name) between 1 and 80), phone text not null default '' check (length(phone)<=30), role text not null check (length(role) between 1 and 60), pay numeric not null check (pay>=0), period text not null default 'monthly' check (period in ('monthly','weekly')), note text not null default '' check (length(note)<=200), active boolean not null default true, created_at timestamptz not null default now());
alter table public.staff enable row level security;
revoke all on public.staff from anon;
drop policy if exists staff_owner_all on public.staff;
create policy staff_owner_all on public.staff for all to authenticated using (public.my_role()='owner') with check (public.my_role()='owner');


-- expenses
create table if not exists public.expenses(id uuid primary key default gen_random_uuid(), day date not null, category text not null check (category in ('ingredients','rent','utilities','salaries','maintenance','other')), amount numeric not null check (amount>=0), note text not null default '' check (length(note)<=200), created_at timestamptz not null default now());
alter table public.expenses enable row level security;
revoke all on public.expenses from anon;
drop policy if exists exp_owner_all on public.expenses;
create policy exp_owner_all on public.expenses for all to authenticated using (public.my_role()='owner') with check (public.my_role()='owner');


-- roles (owner/manager/kitchen), accounts, settings policies
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check check (role in ('owner','manager','kitchen'));
drop policy if exists orders_staff_read on public.orders;
drop policy if exists orders_staff_upd on public.orders;
create policy orders_staff_read on public.orders for select to authenticated using (public.my_role() in ('owner','manager','kitchen'));
create policy orders_staff_upd on public.orders for update to authenticated using (public.my_role() in ('owner','manager','kitchen')) with check (public.my_role() in ('owner','manager','kitchen'));
drop policy if exists config_owner_ins on public.config;
drop policy if exists config_owner_upd on public.config;
create policy config_staff_ins on public.config for insert to authenticated with check (public.my_role()='owner' or (public.my_role()='manager' and key='menu'));
create policy config_staff_upd on public.config for update to authenticated using (public.my_role()='owner' or (public.my_role()='manager' and key='menu')) with check (public.my_role()='owner' or (public.my_role()='manager' and key='menu'));
drop policy if exists hist_owner_read on public.daily_history;
create policy hist_owner_read on public.daily_history for select to authenticated using (public.my_role() in ('owner','manager'));
drop policy if exists staff_owner_all on public.staff;
create policy staff_owner_all on public.staff for all to authenticated using (public.my_role() in ('owner','manager')) with check (public.my_role() in ('owner','manager'));
drop policy if exists exp_owner_all on public.expenses;
create policy exp_owner_all on public.expenses for all to authenticated using (public.my_role() in ('owner','manager')) with check (public.my_role() in ('owner','manager'));
drop policy if exists prof_owner_read on public.profiles;
create policy prof_owner_read on public.profiles for select to authenticated using (public.my_role()='owner');
drop policy if exists img_owner_ins on storage.objects;
drop policy if exists img_owner_upd on storage.objects;
drop policy if exists img_owner_del on storage.objects;
create policy img_owner_ins on storage.objects for insert to authenticated with check (bucket_id='menu-images' and public.my_role() in ('owner','manager'));
create policy img_owner_upd on storage.objects for update to authenticated using (bucket_id='menu-images' and public.my_role() in ('owner','manager'));
create policy img_owner_del on storage.objects for delete to authenticated using (bucket_id='menu-images' and public.my_role() in ('owner','manager'));
create or replace function public.list_accounts() returns table(user_id uuid,email text,role text) language sql security definer stable set search_path=public,auth as $$
 select p.user_id,u.email::text,p.role from public.profiles p join auth.users u on u.id=p.user_id where public.my_role()='owner' order by p.role,u.email $$;
create or replace function public.create_account(p_email text,p_password text,p_role text) returns uuid language plpgsql security definer set search_path=public,auth,extensions as $$
declare uid uuid:=gen_random_uuid(); e text:=lower(trim(p_email));
begin
 if public.my_role() is distinct from 'owner' then raise exception 'not allowed'; end if;
 if p_role not in ('manager','kitchen') then raise exception 'bad role'; end if;
 if e !~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$' then raise exception 'bad email'; end if;
 if length(p_password)<8 or length(p_password)>72 then raise exception 'bad password'; end if;
 if exists(select 1 from auth.users where email=e) then raise exception 'exists'; end if;
 insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,confirmation_token,recovery_token,email_change_token_new,email_change,email_change_token_current,reauthentication_token,phone_change,phone_change_token)
 values('00000000-0000-0000-0000-000000000000',uid,'authenticated','authenticated',e,crypt(p_password,gen_salt('bf')),now(),'{"provider":"email","providers":["email"]}','{}',now(),now(),'','','','','','','','');
 insert into auth.identities(id,user_id,provider_id,identity_data,provider,last_sign_in_at,created_at,updated_at)
 values(gen_random_uuid(),uid,uid::text,jsonb_build_object('sub',uid::text,'email',e,'email_verified',true),'email',now(),now(),now());
 insert into public.profiles(user_id,role) values(uid,p_role);
 return uid;
end $$;
create or replace function public.delete_account(p_uid uuid) returns void language plpgsql security definer set search_path=public,auth as $$
begin
 if public.my_role() is distinct from 'owner' then raise exception 'not allowed'; end if;
 if p_uid=auth.uid() then raise exception 'cannot delete yourself'; end if;
 if (select role from public.profiles where user_id=p_uid) is distinct from 'manager' and (select role from public.profiles where user_id=p_uid) is distinct from 'kitchen' then raise exception 'not allowed'; end if;
 delete from auth.users where id=p_uid;
end $$;
create or replace function public.set_account_password(p_uid uuid,p_password text) returns void language plpgsql security definer set search_path=public,auth,extensions as $$
begin
 if public.my_role() is distinct from 'owner' then raise exception 'not allowed'; end if;
 if length(p_password)<8 or length(p_password)>72 then raise exception 'bad password'; end if;
 if (select role from public.profiles where user_id=p_uid) not in ('manager','kitchen') then raise exception 'not allowed'; end if;
 update auth.users set encrypted_password=crypt(p_password,gen_salt('bf')),updated_at=now() where id=p_uid;
end $$;
revoke all on function public.list_accounts(), public.create_account(text,text,text), public.delete_account(uuid), public.set_account_password(uuid,text) from public, anon;
grant execute on function public.list_accounts(), public.create_account(text,text,text), public.delete_account(uuid), public.set_account_password(uuid,text) to authenticated;

