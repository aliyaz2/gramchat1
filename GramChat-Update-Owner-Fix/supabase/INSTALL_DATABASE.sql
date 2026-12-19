-- GRAMCHAT MESSENGER v1.2.5
-- DATABASE INSTALLER (Supabase / PostgreSQL)
-- Dibuat ulang dari skema dan fitur database GramChat yang diberikan.
--
-- Jalankan seluruh file ini di Supabase Dashboard > SQL Editor.
-- Gunakan project Supabase yang sama dengan URL di index.html GramChat.
-- Script ini tidak menghapus tabel, akun, pesan, atau file yang sudah ada.
-- Pembuatan policy dan pendaftaran tabel Realtime dibuat aman untuk dijalankan ulang.
--
-- CATATAN:
-- 1) Ini hanya installer DATABASE; bukan file website/HTML.
-- 2) Autentikasi username tanpa email tetap perlu frontend/Edge Function
--    yang memetakan username ke identitas Auth yang sesuai.
-- 3) Jangan pernah menaruh service_role key di frontend.
--
-- GRAMCHAT v1.2.5 - INSTALL DATABASE
-- Jalankan SELURUH file ini satu kali di Supabase SQL Editor.
-- Urutan: schema dasar -> upgrade -> fitur v1.2.5.
-- File 4 (OWNERS) sengaja TIDAK digabung karena mereset sandi awal akun Owner.
-- Jika database sudah berisi data, jangan reset/drop database.



-- GRAMCHAT - skema Supabase. Jalankan seluruh file di SQL Editor Supabase.
create extension if not exists pgcrypto;

create sequence if not exists user_code_seq start 81000;   -- ID pengguna 6 digit; lewat 999999 otomatis jadi 7 digit (ekstensi), tidak pernah dipakai ulang
create sequence if not exists group_seq start 2;           -- GRP000001 dipakai grup Global

-- ================= TABEL =================
create table if not exists profiles(
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique not null check (username ~ '^[a-z0-9_.]{3,20}$'),
  user_code text unique not null default lpad(nextval('user_code_seq')::text,6,'0'),
  bio text default '', avatar_url text,
  country text default 'ID', verified boolean default false,
  online boolean default false, last_seen timestamptz default now(),
  privacy jsonb default '{}'::jsonb,
  created_at timestamptz default now());

create table if not exists wa_numbers(user_id uuid primary key references profiles(id) on delete cascade, number text not null check (number ~ '^[0-9]{8,15}$'), public boolean default false);
create table if not exists contacts(owner uuid references profiles(id) on delete cascade, contact_id uuid references profiles(id) on delete cascade, alias text, primary key(owner,contact_id));
create table if not exists blocks(blocker uuid references profiles(id) on delete cascade, blocked uuid references profiles(id) on delete cascade, primary key(blocker,blocked));

create table if not exists groups(
  id text primary key default ('GRP'||lpad(nextval('group_seq')::text,6,'0')),
  name text not null, description text default '', avatar_url text,
  owner_id uuid references profiles(id), is_global boolean default false,
  send_perm text default 'all' check (send_perm in ('all','admins')),
  edit_perm text default 'admins' check (edit_perm in ('all','admins')),
  add_perm text default 'admins' check (add_perm in ('all','admins')),
  approval boolean default false, created_at timestamptz default now());

create table if not exists group_members(group_id text references groups(id) on delete cascade, user_id uuid references profiles(id) on delete cascade, role text default 'member' check (role in ('owner','admin','member','pending')), joined_at timestamptz default now(), primary key(group_id,user_id));
create table if not exists group_invites(code text primary key, group_id text references groups(id) on delete cascade, active boolean default true, created_by uuid, created_at timestamptz default now());

create table if not exists messages(
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references profiles(id) on delete cascade,
  recipient_id uuid references profiles(id) on delete cascade,
  group_id text references groups(id) on delete cascade,
  body text default '', kind text default 'text' check (kind in ('text','image','video','file','sticker','gif','contact','voice')),
  media_url text, media_name text, reply_to uuid, status text default 'sent', deleted boolean default false,
  created_at timestamptz default now(), expires_at timestamptz, edited boolean default false,
  check ((recipient_id is null) <> (group_id is null)));
create index if not exists msg_g on messages(group_id,created_at);
create index if not exists msg_r on messages(recipient_id,created_at);
create index if not exists msg_s on messages(sender_id,created_at);

create table if not exists reactions(message_id uuid references messages(id) on delete cascade, user_id uuid references profiles(id) on delete cascade, emoji text, primary key(message_id,user_id,emoji));
create table if not exists hidden_chats(user_id uuid references profiles(id) on delete cascade, chat_key text, hidden_at timestamptz default now(), primary key(user_id,chat_key));

create table if not exists statuses(id uuid primary key default gen_random_uuid(), user_id uuid references profiles(id) on delete cascade, kind text default 'text', body text, bg text, media_url text, created_at timestamptz default now(), expires_at timestamptz default now()+interval '24 hours');
create table if not exists status_views(status_id uuid references statuses(id) on delete cascade, viewer_id uuid references profiles(id) on delete cascade, viewed_at timestamptz default now(), primary key(status_id,viewer_id));
create table if not exists calls(id uuid primary key default gen_random_uuid(), caller uuid references profiles(id) on delete cascade, callee uuid references profiles(id) on delete cascade, kind text default 'voice', status text default 'calling', duration int default 0, created_at timestamptz default now());
create table if not exists notifications(id uuid primary key default gen_random_uuid(), user_id uuid references profiles(id) on delete cascade, kind text, body text, read boolean default false, created_at timestamptz default now());

-- ================= FUNGSI BANTU =================
create or replace function is_member(g text) returns boolean language sql security definer stable set search_path=public as $$
  select exists(select 1 from group_members where group_id=g and user_id=auth.uid() and role in ('owner','admin','member')) $$;
create or replace function is_admin(g text) returns boolean language sql security definer stable set search_path=public as $$
  select exists(select 1 from group_members where group_id=g and user_id=auth.uid() and role in ('owner','admin')) $$;
create or replace function can_send(g text) returns boolean language sql security definer stable set search_path=public as $$
  select is_member(g) and exists(select 1 from groups where id=g and (send_perm='all' or is_admin(g))) $$;
create or replace function can_dm(r uuid) returns boolean language sql security definer stable set search_path=public as $$
  select auth.uid()<>r
   and not exists(select 1 from blocks where (blocker=r and blocked=auth.uid()) or (blocker=auth.uid() and blocked=r))
   and (coalesce((select privacy->>'msg' from profiles where id=r),'everyone')<>'contacts'
        or exists(select 1 from contacts where owner=r and contact_id=auth.uid())) $$;
create or replace function can_see_status(owner uuid) returns boolean language sql security definer stable set search_path=public as $$
  select owner=auth.uid() or (
    not exists(select 1 from blocks where blocker=owner and blocked=auth.uid())
    and (coalesce((select privacy->>'status' from profiles where id=owner),'everyone')='everyone'
         or (coalesce((select privacy->>'status' from profiles where id=owner),'everyone')='contacts'
             and exists(select 1 from contacts where owner=can_see_status.owner and contact_id=auth.uid())))) $$;
create or replace function notify(u uuid,k text,b text) returns void language sql security definer set search_path=public as $$
  insert into notifications(user_id,kind,body) values(u,k,b) $$;

-- ================= PROFIL BARU + GRUP GLOBAL =================
insert into groups(id,name,description,is_global,send_perm,edit_perm,add_perm) values('GRP000001','Global','Grup bawaan seluruh pengguna GRAMCHAT',true,'all','admins','admins') on conflict do nothing;

create or replace function handle_new_user() returns trigger language plpgsql security definer set search_path=public as $$
declare u text:=lower(trim(both '@' from coalesce(new.raw_user_meta_data->>'username','')));
        c text:=upper(left(coalesce(new.raw_user_meta_data->>'country','ID'),2));
begin
  -- Semua pendaftaran biasa menjadi user. Akun Owner dibuat terpisah melalui script OWNER_SETUP.
  -- Username publik tidak pernah otomatis memperoleh hak Owner/Admin.
  insert into profiles(id,username,country)
    values(new.id,u,c);
  insert into group_members(group_id,user_id,role) values('GRP000001',new.id,'member') on conflict do nothing;
  return new;
end $$;
create or replace function profiles_guard() returns trigger language plpgsql as $$
begin
  if auth.uid() is not null and (new.user_code is distinct from old.user_code or new.verified is distinct from old.verified or new.country is distinct from old.country) then
    raise exception 'ID, negara, dan centang biru tidak dapat diubah';
  end if;
  return new;
end $$;
drop trigger if exists profiles_guard_t on profiles;
create trigger profiles_guard_t before update on profiles for each row execute function profiles_guard();
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute function handle_new_user();

-- ================= RPC =================
create or replace function public.username_available(u text)
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select
    coalesce(trim(both '@' from btrim(coalesce(u, ''))), '') ~ '^[a-z0-9_.]{3,20}$'
    and not exists (
      select 1 from public.profiles
      where lower(username) = lower(trim(both '@' from btrim(coalesce(u, ''))))
    );
$$;
grant usage on schema public to anon, authenticated;
grant execute on function public.username_available(text) to anon, authenticated;

create or replace function group_create(p_name text,p_desc text,p_members uuid[]) returns text language plpgsql security definer set search_path=public as $$
declare gid text; m uuid;
begin
  if auth.uid() is null then raise exception 'Belum login'; end if;
  if length(trim(p_name))<1 then raise exception 'Nama grup wajib diisi'; end if;
  insert into groups(name,description,owner_id) values(trim(p_name),coalesce(p_desc,''),auth.uid()) returning id into gid;
  insert into group_members(group_id,user_id,role) values(gid,auth.uid(),'owner');
  foreach m in array coalesce(p_members,'{}') loop
    if m<>auth.uid() then insert into group_members(group_id,user_id) values(gid,m) on conflict do nothing; perform notify(m,'group_invite','Kamu ditambahkan ke grup '||p_name); end if;
  end loop;
  insert into group_invites(code,group_id,created_by) values(translate(substr(encode(gen_random_bytes(9),'base64'),1,8),'+/=','xyz'),gid,auth.uid());
  return gid;
end $$;

create or replace function group_preview(q text) returns table(id text,name text,description text,avatar_url text,members int,approval boolean,my_role text) language sql security definer stable set search_path=public as $$
  select g.id,g.name,g.description,g.avatar_url,(select count(*)::int from group_members x where x.group_id=g.id and x.role<>'pending'),g.approval,
         (select role from group_members x where x.group_id=g.id and x.user_id=auth.uid())
  from groups g where g.id=upper(trim(q)) or g.id=(select group_id from group_invites i where i.code=trim(q) and i.active) $$;

create or replace function group_join(q text) returns text language plpgsql security definer set search_path=public as $$
declare g groups; cur text;
begin
  select * into g from groups where id=upper(trim(q)) or id=(select group_id from group_invites i where i.code=trim(q) and i.active);
  if g.id is null then raise exception 'Grup tidak ditemukan atau link tidak aktif'; end if;
  select role into cur from group_members where group_id=g.id and user_id=auth.uid();
  if cur in ('owner','admin','member') then return 'already:'||g.id; end if;
  if cur='pending' then return 'pending:'||g.id; end if;
  if g.approval then
    insert into group_members(group_id,user_id,role) values(g.id,auth.uid(),'pending');
    perform notify(user_id,'join_request','Ada permintaan bergabung di '||g.name) from group_members where group_id=g.id and role in ('owner','admin');
    return 'pending:'||g.id;
  end if;
  insert into group_members(group_id,user_id) values(g.id,auth.uid());
  perform notify(user_id,'member_joined','Anggota baru di '||g.name) from group_members where group_id=g.id and role in ('owner','admin') and user_id<>auth.uid();
  return 'joined:'||g.id;
end $$;

create or replace function group_approve(g text,u uuid,ok boolean) returns void language plpgsql security definer set search_path=public as $$
begin
  if not is_admin(g) then raise exception 'Hanya admin'; end if;
  if ok then update group_members set role='member' where group_id=g and user_id=u and role='pending'; perform notify(u,'approved','Permintaan bergabung disetujui');
  else delete from group_members where group_id=g and user_id=u and role='pending'; end if;
end $$;

create or replace function group_set_role(g text,u uuid,r text) returns void language plpgsql security definer set search_path=public as $$
declare tr text; mr text;
begin
  if not is_admin(g) then raise exception 'Hanya admin'; end if;
  if r not in ('admin','member') then raise exception 'Peran tidak valid'; end if;
  select role into tr from group_members where group_id=g and user_id=u;
  select role into mr from group_members where group_id=g and user_id=auth.uid();
  if tr is null or tr in ('owner','pending') then raise exception 'Target tidak valid'; end if;
  if r='member' and tr='admin' and mr<>'owner' then raise exception 'Hanya admin utama yang dapat mencabut admin'; end if;
  update group_members set role=r where group_id=g and user_id=u;
  perform notify(u,'role',case when r='admin' then 'Kamu diangkat menjadi admin' else 'Status admin dicabut' end);
end $$;

create or replace function group_kick(g text,u uuid) returns void language plpgsql security definer set search_path=public as $$
declare tr text; mr text;
begin
  if not is_admin(g) then raise exception 'Hanya admin'; end if;
  select role into tr from group_members where group_id=g and user_id=u;
  select role into mr from group_members where group_id=g and user_id=auth.uid();
  if tr is null or tr='owner' then raise exception 'Tidak dapat mengeluarkan admin utama'; end if;
  if tr='admin' and mr<>'owner' then raise exception 'Hanya admin utama yang dapat mengeluarkan admin'; end if;
  delete from group_members where group_id=g and user_id=u;
  perform notify(u,'kicked','Kamu dikeluarkan dari sebuah grup');
end $$;

create or replace function group_add(g text,u uuid) returns void language plpgsql security definer set search_path=public as $$
begin
  if not (is_admin(g) or (is_member(g) and exists(select 1 from groups where id=g and add_perm='all'))) then raise exception 'Tidak diizinkan menambah anggota'; end if;
  if exists(select 1 from blocks where blocker=u and blocked=auth.uid()) then raise exception 'Pengguna tidak dapat ditambahkan'; end if;
  insert into group_members(group_id,user_id) values(g,u) on conflict do nothing;
  perform notify(u,'group_invite','Kamu ditambahkan ke grup');
end $$;

create or replace function group_update_info(g text,p_name text,p_desc text,p_avatar text) returns void language plpgsql security definer set search_path=public as $$
begin
  if not (is_admin(g) or (is_member(g) and exists(select 1 from groups where id=g and edit_perm='all'))) then raise exception 'Tidak diizinkan mengubah info grup'; end if;
  update groups set name=coalesce(nullif(trim(p_name),''),name),description=coalesce(p_desc,description),avatar_url=coalesce(p_avatar,avatar_url) where id=g;
end $$;

create or replace function group_update_settings(g text,p_send text,p_edit text,p_add text,p_approval boolean) returns void language plpgsql security definer set search_path=public as $$
begin
  if not is_admin(g) then raise exception 'Hanya admin'; end if;
  update groups set send_perm=p_send,edit_perm=p_edit,add_perm=p_add,approval=p_approval where id=g;
end $$;

create or replace function group_leave(g text) returns void language plpgsql security definer set search_path=public as $$
declare mr text;
begin
  if g='GRP000001' then raise exception 'Grup Global tidak dapat ditinggalkan'; end if;
  select role into mr from group_members where group_id=g and user_id=auth.uid();
  if mr='owner' and exists(select 1 from group_members where group_id=g and user_id<>auth.uid() and role<>'pending') then raise exception 'Alihkan kepemilikan terlebih dahulu'; end if;
  delete from group_members where group_id=g and user_id=auth.uid();
  if not exists(select 1 from group_members where group_id=g) then delete from groups where id=g and not is_global; end if;
end $$;

create or replace function group_transfer(g text,u uuid) returns void language plpgsql security definer set search_path=public as $$
begin
  if not exists(select 1 from group_members where group_id=g and user_id=auth.uid() and role='owner') then raise exception 'Hanya admin utama'; end if;
  if not exists(select 1 from group_members where group_id=g and user_id=u and role in ('admin','member')) then raise exception 'Target bukan anggota'; end if;
  update group_members set role='admin' where group_id=g and user_id=auth.uid();
  update group_members set role='owner' where group_id=g and user_id=u;
  update groups set owner_id=u where id=g;
  perform notify(u,'role','Kamu menjadi admin utama grup');
end $$;

create or replace function group_delete(g text) returns void language plpgsql security definer set search_path=public as $$
begin
  if not exists(select 1 from group_members where group_id=g and user_id=auth.uid() and role='owner') then raise exception 'Hanya admin utama'; end if;
  if exists(select 1 from groups where id=g and is_global) then raise exception 'Grup Global tidak dapat dihapus'; end if;
  delete from groups where id=g;
end $$;

create or replace function group_invite_new(g text) returns text language plpgsql security definer set search_path=public as $$
declare c text:=translate(substr(encode(gen_random_bytes(9),'base64'),1,8),'+/=','xyz');
begin
  if not is_admin(g) then raise exception 'Hanya admin'; end if;
  update group_invites set active=false where group_id=g and active;
  insert into group_invites(code,group_id,created_by) values(c,g,auth.uid());
  return c;
end $$;
create or replace function group_invite_revoke(g text) returns void language plpgsql security definer set search_path=public as $$
begin
  if not is_admin(g) then raise exception 'Hanya admin'; end if;
  update group_invites set active=false where group_id=g;
end $$;

create or replace function mark_delivered() returns void language sql security definer set search_path=public as $$
  update messages set status='delivered' where recipient_id=auth.uid() and status='sent' $$;
create or replace function mark_read(other uuid) returns void language sql security definer set search_path=public as $$
  update messages set status='read' where recipient_id=auth.uid() and sender_id=other and status<>'read' $$;
create or replace function delete_message(mid uuid) returns void language sql security definer set search_path=public as $$
  update messages set deleted=true,body='',media_url=null where id=mid and (sender_id=auth.uid() or (group_id is not null and is_admin(group_id))) $$;

-- ================= RLS =================
alter table wa_numbers enable row level security; alter table profiles enable row level security; alter table contacts enable row level security; alter table blocks enable row level security;
alter table groups enable row level security; alter table group_members enable row level security; alter table group_invites enable row level security;
alter table messages enable row level security; alter table reactions enable row level security; alter table hidden_chats enable row level security;
alter table statuses enable row level security; alter table status_views enable row level security; alter table calls enable row level security; alter table notifications enable row level security;

drop policy if exists p_sel on profiles;

create policy p_sel on profiles for select to authenticated using (true);
drop policy if exists p_upd on profiles;
create policy p_upd on profiles for update to authenticated using (id=auth.uid()) with check (id=auth.uid() and username ~ '^[a-z0-9_.]{3,20}$');

drop policy if exists wa_sel on wa_numbers;

create policy wa_sel on wa_numbers for select to authenticated using (user_id=auth.uid() or public);
drop policy if exists wa_ins on wa_numbers;
create policy wa_ins on wa_numbers for insert to authenticated with check (user_id=auth.uid());
drop policy if exists wa_upd on wa_numbers;
create policy wa_upd on wa_numbers for update to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());
drop policy if exists wa_del on wa_numbers;
create policy wa_del on wa_numbers for delete to authenticated using (user_id=auth.uid());
drop policy if exists c_all on contacts;
create policy c_all on contacts for all to authenticated using (owner=auth.uid()) with check (owner=auth.uid());
drop policy if exists b_all on blocks;
create policy b_all on blocks for all to authenticated using (blocker=auth.uid()) with check (blocker=auth.uid());
drop policy if exists h_all on hidden_chats;
create policy h_all on hidden_chats for all to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());

drop policy if exists g_sel on groups;

create policy g_sel on groups for select to authenticated using (is_member(id));
drop policy if exists gm_sel on group_members;
create policy gm_sel on group_members for select to authenticated using (user_id=auth.uid() or is_member(group_id) or is_admin(group_id));
drop policy if exists gi_sel on group_invites;
create policy gi_sel on group_invites for select to authenticated using (is_admin(group_id));

drop policy if exists m_sel on messages;

create policy m_sel on messages for select to authenticated using (sender_id=auth.uid() or recipient_id=auth.uid() or (group_id is not null and is_member(group_id)));
drop policy if exists m_ins on messages;
create policy m_ins on messages for insert to authenticated with check (sender_id=auth.uid() and ((group_id is null and recipient_id is not null and can_dm(recipient_id)) or (group_id is not null and recipient_id is null and can_send(group_id))));

drop policy if exists r_sel on reactions;

create policy r_sel on reactions for select to authenticated using (exists(select 1 from messages m where m.id=message_id));
drop policy if exists r_ins on reactions;
create policy r_ins on reactions for insert to authenticated with check (user_id=auth.uid() and exists(select 1 from messages m where m.id=message_id));
drop policy if exists r_del on reactions;
create policy r_del on reactions for delete to authenticated using (user_id=auth.uid());

drop policy if exists s_sel on statuses;

create policy s_sel on statuses for select to authenticated using (expires_at>now() and can_see_status(user_id));
drop policy if exists s_ins on statuses;
create policy s_ins on statuses for insert to authenticated with check (user_id=auth.uid());
drop policy if exists s_del on statuses;
create policy s_del on statuses for delete to authenticated using (user_id=auth.uid());
drop policy if exists sv_sel on status_views;
create policy sv_sel on status_views for select to authenticated using (viewer_id=auth.uid() or exists(select 1 from statuses s where s.id=status_id and s.user_id=auth.uid()));
drop policy if exists sv_ins on status_views;
create policy sv_ins on status_views for insert to authenticated with check (viewer_id=auth.uid());

drop policy if exists call_sel on calls;

create policy call_sel on calls for select to authenticated using (caller=auth.uid() or callee=auth.uid());
drop policy if exists call_ins on calls;
create policy call_ins on calls for insert to authenticated with check (caller=auth.uid() and can_dm(callee));
drop policy if exists call_upd on calls;
create policy call_upd on calls for update to authenticated using (caller=auth.uid() or callee=auth.uid());
drop policy if exists n_sel on notifications;
create policy n_sel on notifications for select to authenticated using (user_id=auth.uid());
drop policy if exists n_upd on notifications;
create policy n_upd on notifications for update to authenticated using (user_id=auth.uid());

-- ================= REALTIME =================
do $gramchat_realtime$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if to_regclass('public.wa_numbers') is not null and not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'wa_numbers'
    ) then
      alter publication supabase_realtime add table public.wa_numbers;
    end if;
    if to_regclass('public.messages') is not null and not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'messages'
    ) then
      alter publication supabase_realtime add table public.messages;
    end if;
    if to_regclass('public.reactions') is not null and not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'reactions'
    ) then
      alter publication supabase_realtime add table public.reactions;
    end if;
    if to_regclass('public.group_members') is not null and not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'group_members'
    ) then
      alter publication supabase_realtime add table public.group_members;
    end if;
    if to_regclass('public.groups') is not null and not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'groups'
    ) then
      alter publication supabase_realtime add table public.groups;
    end if;
    if to_regclass('public.statuses') is not null and not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'statuses'
    ) then
      alter publication supabase_realtime add table public.statuses;
    end if;
    if to_regclass('public.calls') is not null and not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'calls'
    ) then
      alter publication supabase_realtime add table public.calls;
    end if;
    if to_regclass('public.notifications') is not null and not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'notifications'
    ) then
      alter publication supabase_realtime add table public.notifications;
    end if;
    if to_regclass('public.profiles') is not null and not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'profiles'
    ) then
      alter publication supabase_realtime add table public.profiles;
    end if;
    if to_regclass('public.contacts') is not null and not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'contacts'
    ) then
      alter publication supabase_realtime add table public.contacts;
    end if;
  end if;
end
$gramchat_realtime$;

-- ================= STORAGE =================
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('media','media',true,20971520,
  array['image/jpeg','image/png','image/webp','image/gif','video/mp4','video/webm','audio/webm','audio/ogg','audio/mp4','application/pdf','text/plain','application/zip','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.ms-excel','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'])
on conflict(id) do nothing;
drop policy if exists media_read on storage.objects;
create policy media_read on storage.objects for select using (bucket_id='media');
drop policy if exists media_ins on storage.objects;
create policy media_ins on storage.objects for insert to authenticated with check (bucket_id='media' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists media_del on storage.objects;
create policy media_del on storage.objects for delete to authenticated using (bucket_id='media' and (storage.foldername(name))[1]=auth.uid()::text);

-- ================= v1.1: pengaturan chat, info dibaca, pesan terjadwal =================
create or replace function can_chat(cid text) returns boolean language sql stable security definer set search_path=public as $$
  select case when cid like 'g:%' then is_member(substr(cid,3))
    when cid like 'd:%' then auth.uid()::text in (split_part(substr(cid,3),'_',1),split_part(substr(cid,3),'_',2))
    else false end $$;
create table if not exists chat_settings(chat_id text primary key, theme text, disappear int, pinned uuid, updated_by uuid, updated_at timestamptz default now());
create table if not exists message_reads(message_id uuid references messages(id) on delete cascade, user_id uuid references profiles(id) on delete cascade, read_at timestamptz default now(), primary key(message_id,user_id));
create table if not exists hidden_msgs(user_id uuid references profiles(id) on delete cascade, message_id uuid references messages(id) on delete cascade, primary key(user_id,message_id));
create table if not exists scheduled(id uuid primary key default gen_random_uuid(), user_id uuid not null references profiles(id) on delete cascade, chat_id text not null, payload jsonb not null, send_at timestamptz not null, created_at timestamptz default now());
alter table chat_settings enable row level security; alter table message_reads enable row level security; alter table hidden_msgs enable row level security; alter table scheduled enable row level security;
drop policy if exists cs_sel on chat_settings;
create policy cs_sel on chat_settings for select to authenticated using (can_chat(chat_id));
drop policy if exists cs_ins on chat_settings;
create policy cs_ins on chat_settings for insert to authenticated with check (can_chat(chat_id) and updated_by=auth.uid());
drop policy if exists cs_upd on chat_settings;
create policy cs_upd on chat_settings for update to authenticated using (can_chat(chat_id)) with check (can_chat(chat_id) and updated_by=auth.uid());
drop policy if exists mr_sel on message_reads;
create policy mr_sel on message_reads for select to authenticated using (user_id=auth.uid() or exists(select 1 from messages m where m.id=message_id and m.sender_id=auth.uid()));
drop policy if exists mr_ins on message_reads;
create policy mr_ins on message_reads for insert to authenticated with check (user_id=auth.uid() and exists(select 1 from messages m where m.id=message_id));
drop policy if exists hm_all on hidden_msgs;
create policy hm_all on hidden_msgs for all to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());
drop policy if exists sc_all on scheduled;
create policy sc_all on scheduled for all to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());
create or replace function edit_message(mid uuid, newbody text) returns void language sql security definer set search_path=public as $$
  update messages set body=newbody,edited=true where id=mid and sender_id=auth.uid() and kind='text' and not deleted and length(newbody)<=4000 $$;
create or replace function purge_expired() returns void language sql security definer set search_path=public as $$
  delete from messages where expires_at is not null and expires_at<now() and (sender_id=auth.uid() or recipient_id=auth.uid() or (group_id is not null and is_member(group_id))) $$;
drop policy if exists m_sel on messages;
drop policy if exists m_sel on messages;
create policy m_sel on messages for select to authenticated using ((expires_at is null or expires_at>now()) and (sender_id=auth.uid() or recipient_id=auth.uid() or (group_id is not null and is_member(group_id))));
do $gramchat_realtime$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if to_regclass('public.chat_settings') is not null and not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'chat_settings'
    ) then
      alter publication supabase_realtime add table public.chat_settings;
    end if;
    if to_regclass('public.message_reads') is not null and not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'message_reads'
    ) then
      alter publication supabase_realtime add table public.message_reads;
    end if;
  end if;
end
$gramchat_realtime$;

-- v1.1.1: sematan pesan hanya untuk pesan sendiri; di grup admin boleh menyematkan pesan siapa pun
create or replace function chat_settings_pin_guard() returns trigger language plpgsql security definer set search_path=public as $$
declare m messages%rowtype;
begin
  if new.pinned is null or (tg_op='UPDATE' and old.pinned is not distinct from new.pinned) then return new; end if;
  select * into m from messages where id=new.pinned;
  if not found then raise exception 'Pesan tidak ditemukan'; end if;
  if (case when m.group_id is not null then 'g:'||m.group_id else 'd:'||least(m.sender_id::text,m.recipient_id::text)||'_'||greatest(m.sender_id::text,m.recipient_id::text) end) <> new.chat_id then
    raise exception 'Pesan bukan bagian dari chat ini'; end if;
  if m.sender_id<>auth.uid() and not (m.group_id is not null and is_admin(m.group_id)) then
    raise exception 'Hanya pesan sendiri yang bisa disematkan (admin grup boleh menyematkan pesan lain)'; end if;
  return new;
end $$;
drop trigger if exists chat_settings_pin on chat_settings;
create trigger chat_settings_pin before insert or update on chat_settings for each row execute function chat_settings_pin_guard();



-- GRAMCHAT MESSENGER v1.2.5 — UPGRADE DATABASE EXISTING
-- Jalankan pada project Supabase lama yang sudah memiliki schema.sql dasar.
-- Tidak menghapus tabel atau data pengguna.

-- GramChat Messenger v1.2.5 additive migration. Safe to run after the existing schema.sql.
-- Does not drop or rename existing tables, policies, or data.
alter table public.profiles add column if not exists app_role text not null default 'user' check (app_role in ('owner','admin','user'));
alter table public.profiles add column if not exists verification_color text not null default 'none' check (verification_color in ('red','green','blue','yellow','purple','black','none'));
alter table public.profiles add column if not exists must_change_password boolean not null default false;

create or replace function public.gramchat_is_staff() returns boolean
language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.profiles p where p.id=auth.uid() and p.app_role in ('owner','admin'))
$$;
create or replace function public.gramchat_is_owner() returns boolean
language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.profiles p where p.id=auth.uid() and p.app_role='owner')
$$;

create or replace function public.gramchat_profiles_guard() returns trigger
language plpgsql security definer set search_path=public as $$
begin
 if auth.uid() is not null and auth.uid()=old.id then
   if new.app_role is distinct from old.app_role or new.verification_color is distinct from old.verification_color or new.verified is distinct from old.verified then
     raise exception 'Role dan verifikasi hanya dapat diubah oleh Owner/Admin melalui backend';
   end if;
 end if;
 if auth.uid() is not null and not public.gramchat_is_owner() and old.app_role='owner' then
   raise exception 'Hanya Owner yang dapat mengubah akun Owner';
 end if;
 return new;
end $$;
drop trigger if exists gramchat_profiles_guard_t on public.profiles;
create trigger gramchat_profiles_guard_t before update on public.profiles for each row execute function public.gramchat_profiles_guard();

create table if not exists public.gramchat_admin_permissions(
 admin_id uuid not null references public.profiles(id) on delete cascade,
 permission text not null, granted_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), primary key(admin_id,permission));
alter table public.gramchat_admin_permissions enable row level security;
drop policy if exists gramchat_admin_permissions_read on public.gramchat_admin_permissions;
drop policy if exists gramchat_admin_permissions_read on public.gramchat_admin_permissions;
create policy gramchat_admin_permissions_read on public.gramchat_admin_permissions for select to authenticated using (public.gramchat_is_owner() or admin_id=auth.uid());
drop policy if exists gramchat_admin_permissions_owner_write on public.gramchat_admin_permissions;
drop policy if exists gramchat_admin_permissions_owner_write on public.gramchat_admin_permissions;
create policy gramchat_admin_permissions_owner_write on public.gramchat_admin_permissions for all to authenticated using (public.gramchat_is_owner()) with check (public.gramchat_is_owner());

create table if not exists public.gramchat_invites(
 id uuid primary key default gen_random_uuid(), token_hash text unique not null, invite_type text not null check(invite_type in ('contact','group','community','channel','channel_admin','app_admin')), target_id text, created_by uuid not null references public.profiles(id), expires_at timestamptz, max_uses integer not null default 1, uses integer not null default 0, revoked_at timestamptz, created_at timestamptz not null default now());
alter table public.gramchat_invites enable row level security;
drop policy if exists gramchat_invites_owner_read on public.gramchat_invites;
drop policy if exists gramchat_invites_owner_read on public.gramchat_invites;
create policy gramchat_invites_owner_read on public.gramchat_invites for select to authenticated using (public.gramchat_is_owner() or created_by=auth.uid());
drop policy if exists gramchat_invites_owner_write on public.gramchat_invites;
drop policy if exists gramchat_invites_owner_write on public.gramchat_invites;
create policy gramchat_invites_owner_write on public.gramchat_invites for all to authenticated using (public.gramchat_is_owner()) with check (public.gramchat_is_owner());

create table if not exists public.gramchat_message_receipts(
 message_id uuid not null references public.messages(id) on delete cascade, user_id uuid not null references public.profiles(id) on delete cascade,
 local_saved_at timestamptz, backup_saved_at timestamptz, primary key(message_id,user_id));
alter table public.gramchat_message_receipts enable row level security;
drop policy if exists gramchat_receipts_self on public.gramchat_message_receipts;
drop policy if exists gramchat_receipts_self on public.gramchat_message_receipts;
create policy gramchat_receipts_self on public.gramchat_message_receipts for all to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());

-- IMPORTANT: Do not schedule deletion until every required recipient has a local_saved_at
-- or backup_saved_at receipt. This migration intentionally does not enable deletion jobs.

-- Profile layout support
alter table public.profiles add column if not exists display_name text not null default '';

-- GramChat Account Ban System: server time is authoritative; temporary bans expire automatically.
create table if not exists public.gramchat_account_bans (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete cascade,
 reason text not null default '',
 started_at timestamptz not null default now(),
 ends_at timestamptz,
 permanent boolean not null default false,
 issued_by uuid not null references public.profiles(id),
 revoked_at timestamptz,
 revoked_by uuid references public.profiles(id),
 created_at timestamptz not null default now()
);
create index if not exists gramchat_account_bans_active_idx on public.gramchat_account_bans(user_id, ends_at) where revoked_at is null;
alter table public.gramchat_account_bans enable row level security;
drop policy if exists gramchat_bans_staff_read on public.gramchat_account_bans;
drop policy if exists gramchat_bans_staff_read on public.gramchat_account_bans;
create policy gramchat_bans_staff_read on public.gramchat_account_bans for select to authenticated using (public.gramchat_is_staff());

create or replace function public.gramchat_my_ban()
returns jsonb language sql stable security definer set search_path=public as $$
 select coalesce((select jsonb_build_object('active',true,'reason',b.reason,'started_at',b.started_at,'ends_at',b.ends_at,'permanent',b.permanent)
 from public.gramchat_account_bans b where b.user_id=auth.uid() and b.revoked_at is null
 and (b.permanent or b.ends_at is null or b.ends_at>now()) order by b.created_at desc limit 1),
 jsonb_build_object('active',false))
$$;
revoke all on function public.gramchat_my_ban() from public;
grant execute on function public.gramchat_my_ban() to authenticated;

create or replace function public.gramchat_set_ban(p_user uuid, p_hours integer, p_reason text default '')
returns uuid language plpgsql security definer set search_path=public as $$
declare v_role text; v_id uuid;
begin
 select app_role into v_role from public.profiles where id=auth.uid();
 if v_role not in ('owner','admin') then raise exception 'Tidak memiliki izin administrasi'; end if;
 if v_role='admin' and not exists(select 1 from public.gramchat_admin_permissions where admin_id=auth.uid() and permission='ban_users') then raise exception 'Izin ban_users belum diberikan Owner'; end if;
 if p_user is null or p_user=auth.uid() then raise exception 'Target tidak valid'; end if;
 if exists(select 1 from public.profiles where id=p_user and app_role='owner') then raise exception 'Akun Owner tidak dapat diblokir'; end if;
 if p_hours is not null and (p_hours<1 or p_hours>8760) then raise exception 'Durasi harus 1 sampai 8760 jam, atau NULL untuk permanen'; end if;
 insert into public.gramchat_account_bans(user_id,reason,ends_at,permanent,issued_by)
 values(p_user,coalesce(p_reason,''),case when p_hours is null then null else now()+make_interval(hours=>p_hours) end,p_hours is null,auth.uid()) returning id into v_id;
 return v_id;
end $$;
revoke all on function public.gramchat_set_ban(uuid,integer,text) from public;
grant execute on function public.gramchat_set_ban(uuid,integer,text) to authenticated;

create or replace function public.gramchat_revoke_ban(p_ban uuid)
returns boolean language plpgsql security definer set search_path=public as $$
declare v_role text;
begin
 select app_role into v_role from public.profiles where id=auth.uid();
 if v_role not in ('owner','admin') then raise exception 'Tidak memiliki izin administrasi'; end if;
 if v_role='admin' and not exists(select 1 from public.gramchat_admin_permissions where admin_id=auth.uid() and permission='ban_users') then raise exception 'Izin ban_users belum diberikan Owner'; end if;
 update public.gramchat_account_bans set revoked_at=now(),revoked_by=auth.uid() where id=p_ban and revoked_at is null;
 return found;
end $$;
revoke all on function public.gramchat_revoke_ban(uuid) from public;
grant execute on function public.gramchat_revoke_ban(uuid) to authenticated;

create or replace function public.gramchat_account_active()
returns boolean language sql stable security definer set search_path=public as $$
 select not exists(select 1 from public.gramchat_account_bans b where b.user_id=auth.uid() and b.revoked_at is null and (b.permanent or b.ends_at is null or b.ends_at>now()))
$$;
revoke all on function public.gramchat_account_active() from public;
grant execute on function public.gramchat_account_active() to authenticated;

-- Restrictive RLS policies make active bans deny normal table access even with an existing session.
-- Policies are additive and do not replace the project's existing row-ownership policies.
do $$ declare t text; begin
 foreach t in array array['profiles','wa_numbers','contacts','blocks','groups','group_members','messages','reactions','hidden_chats','statuses','status_views','calls','notifications','message_reads','hidden_msgs','scheduled'] loop
   if to_regclass('public.'||t) is not null then
     execute format('drop policy if exists gramchat_ban_gate on public.%I',t);
     execute format('create policy gramchat_ban_gate on public.%I as restrictive for all to authenticated using (public.gramchat_account_active()) with check (public.gramchat_account_active())',t);
   end if;
 end loop;
end $$;

drop policy if exists gramchat_calls_delete_self on public.calls;
drop policy if exists gramchat_calls_delete_self on public.calls;
create policy gramchat_calls_delete_self on public.calls for delete to authenticated using (caller=auth.uid() or callee=auth.uid());

-- USERNAME NORMALIZATION
-- GramChat username normalization and legacy alias migration.
-- Safe/additive: does not delete accounts or chat data. Run in Supabase SQL Editor.
begin;
-- Tidak ada lagi migrasi otomatis yang mengganti aliyazgochat.id menjadi gramchat.id.
update public.profiles set username=lower(trim(both '@' from username)) where username<>lower(trim(both '@' from username));
create or replace function public.gramchat_normalize_username() returns trigger language plpgsql set search_path=public as $$
begin new.username:=lower(trim(both '@' from btrim(coalesce(new.username,'')))); if new.username !~ '^[a-z0-9_.]{3,20}$' then raise exception 'Username harus 3-20 karakter: huruf kecil, angka, titik, atau garis bawah.'; end if; return new; end $$;
drop trigger if exists gramchat_normalize_username_t on public.profiles;
create trigger gramchat_normalize_username_t before insert or update of username on public.profiles for each row execute function public.gramchat_normalize_username();
create or replace function public.username_available(u text) returns boolean language sql security definer stable set search_path=public as $$
 select lower(trim(both '@' from btrim(coalesce(u,'')))) ~ '^[a-z0-9_.]{3,20}$' and not exists(select 1 from public.profiles where lower(username)=lower(trim(both '@' from btrim(coalesce(u,'')))))
$$;
revoke all on function public.username_available(text) from public;
grant execute on function public.username_available(text) to anon, authenticated;
commit;

-- PER-USER CALL HISTORY
-- Hapus riwayat panggilan per pengguna (tidak menghapus rekaman bersama).
begin;
create table if not exists public.gramchat_hidden_call_history (
 user_id uuid not null references auth.users(id) on delete cascade,
 call_id uuid not null references public.calls(id) on delete cascade,
 hidden_at timestamptz not null default now(),
 primary key(user_id,call_id)
);
alter table public.gramchat_hidden_call_history enable row level security;
drop policy if exists gramchat_hidden_calls_select_self on public.gramchat_hidden_call_history;
drop policy if exists gramchat_hidden_calls_select_self on public.gramchat_hidden_call_history;
create policy gramchat_hidden_calls_select_self on public.gramchat_hidden_call_history for select to authenticated using (user_id=auth.uid());
drop policy if exists gramchat_hidden_calls_insert_self on public.gramchat_hidden_call_history;
drop policy if exists gramchat_hidden_calls_insert_self on public.gramchat_hidden_call_history;
create policy gramchat_hidden_calls_insert_self on public.gramchat_hidden_call_history for insert to authenticated with check (user_id=auth.uid());
drop policy if exists gramchat_hidden_calls_delete_self on public.gramchat_hidden_call_history;
drop policy if exists gramchat_hidden_calls_delete_self on public.gramchat_hidden_call_history;
create policy gramchat_hidden_calls_delete_self on public.gramchat_hidden_call_history for delete to authenticated using (user_id=auth.uid());
commit;


-- Refresh PostgREST schema cache after installing the username RPC.

-- =====================================================================
-- GramChat Messenger v1.2.5 - UPGRADE Supabase (tambahan, aman dijalankan ulang)
-- Jalankan SETELAH schema.sql dasar + SUPABASE_UPGRADE_EXISTING.sql dari paket produksi.
-- Isi: centang (badges), permintaan kontak, komunitas, saluran, riwayat panggilan
-- per pengguna, penerimaan lokal (receipts) + pembersihan pesan di server.
-- BACKUP DATABASE DULU. File ini TIDAK menghapus tabel atau data yang ada.
-- =====================================================================
begin;

-- ---------- 0. pembantu umum ----------
create or replace function public.gc_code8() returns text language sql volatile as $$
  select substr(translate(encode(gen_random_bytes(9),'base64'),'+/=','xyz'),1,8) $$;
create or replace function public.gc_mutual(a uuid,b uuid) returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from contacts where owner=a and contact_id=b) and exists(select 1 from contacts where owner=b and contact_id=a) $$;

-- ---------- 1. centang (badge) ----------
alter table public.profiles add column if not exists badge text check (badge is null or badge in ('red','green','blue','yellow','purple','black') or badge ~ '^#[0-9A-Fa-f]{6}$');
create table if not exists public.badges(
  user_id uuid primary key references public.profiles(id) on delete cascade,
  color text check (color is null or color in ('red','green','blue','yellow','purple','black') or color ~ '^#[0-9A-Fa-f]{6}$'),
  set_by uuid references public.profiles(id), set_at timestamptz default now());
-- Pastikan database lama juga menerima centang hitam (pemilik).
alter table public.profiles drop constraint if exists profiles_badge_check;
alter table public.profiles add constraint profiles_badge_check check (badge is null or badge in ('red','green','blue','yellow','purple','black') or badge ~ '^#[0-9A-Fa-f]{6}$');
alter table public.profiles drop constraint if exists profiles_verification_color_check;
alter table public.profiles add constraint profiles_verification_color_check check (verification_color in ('red','green','blue','yellow','purple','black','none'));
alter table public.badges drop constraint if exists badges_color_check;
alter table public.badges add constraint badges_color_check check (color is null or color in ('red','green','blue','yellow','purple','black') or color ~ '^#[0-9A-Fa-f]{6}$');
alter table public.badges enable row level security;
drop policy if exists badges_read on public.badges;
drop policy if exists badges_read on public.badges;
create policy badges_read on public.badges for select to authenticated using (true);

-- guard profil: peran, centang, ID, negara hanya bisa diubah lewat backend tepercaya
create or replace function public.gramchat_profiles_guard() returns trigger language plpgsql security definer set search_path=public as $$
begin
 if coalesce(current_setting('gramchat.bypass',true),'')='1' then return new; end if;
 if auth.uid() is not null then
   if new.app_role is distinct from old.app_role or new.verification_color is distinct from old.verification_color
      or new.verified is distinct from old.verified or new.badge is distinct from old.badge
      or new.user_code is distinct from old.user_code or new.country is distinct from old.country then
     raise exception 'Peran, centang, ID, dan negara hanya dapat diubah oleh backend (Owner)';
   end if;
   if not public.gramchat_is_owner() and old.app_role='owner' then raise exception 'Hanya Owner yang dapat mengubah akun Owner'; end if;
 end if;
 return new;
end $$;
drop trigger if exists gramchat_profiles_guard_t on public.profiles;
create trigger gramchat_profiles_guard_t before update on public.profiles for each row execute function public.gramchat_profiles_guard();

-- guard lama (schema.sql) ikut menghormati bypass milik fungsi tepercaya (set_badge)
create or replace function public.profiles_guard() returns trigger language plpgsql as $$
begin
  if coalesce(current_setting('gramchat.bypass',true),'')='1' then return new; end if;
  if auth.uid() is not null and (new.user_code is distinct from old.user_code or new.verified is distinct from old.verified or new.country is distinct from old.country) then
    raise exception 'ID, negara, dan centang tidak dapat diubah';
  end if;
  return new;
end $$;

create or replace function public.set_badge(uid uuid, color text) returns text language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin
 if not public.gramchat_is_owner() then raise exception 'Hanya Owner yang dapat mengatur centang verifikasi'; end if;
 if color is not null and color not in ('red','green','blue','yellow','purple','black') and color !~ '^#[0-9A-Fa-f]{6}$' then raise exception 'Warna centang tidak valid'; end if;
 if not exists(select 1 from profiles p where p.id=uid) then raise exception 'Pengguna tidak ditemukan'; end if;
 perform set_config('gramchat.bypass','1',true);
 insert into badges(user_id,color,set_by,set_at) values(uid,color,auth.uid(),now())
   on conflict(user_id) do update set color=excluded.color,set_by=excluded.set_by,set_at=now();
 update profiles p set badge=color, verified=(color is not null), verification_color=coalesce(color,'none') where p.id=uid;
 perform set_config('gramchat.bypass','0',true);
 return color;
end $$;
grant execute on function public.set_badge(uuid,text) to authenticated;

-- ---------- 2. permintaan kontak ----------
create table if not exists public.contact_requests(
  id uuid primary key default gen_random_uuid(),
  from_id uuid not null references public.profiles(id) on delete cascade,
  to_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted','rejected')),
  created_at timestamptz default now(), responded_at timestamptz);
create index if not exists contact_requests_to_idx on public.contact_requests(to_id,status);
alter table public.contact_requests enable row level security;
drop policy if exists cr_sel on public.contact_requests;
drop policy if exists cr_sel on public.contact_requests;
create policy cr_sel on public.contact_requests for select to authenticated using (from_id=auth.uid() or to_id=auth.uid());

create or replace function public.find_user(code text) returns table(id uuid,username text,user_code text,avatar_url text,badge text,verified boolean,country text)
language sql stable security definer set search_path=public as $$
  select p.id,p.username,p.user_code,p.avatar_url,coalesce(b.color,p.badge),coalesce(b.color,p.badge) is not null,p.country
  from profiles p left join badges b on b.user_id=p.id
  where auth.uid() is not null and upper(p.user_code)=upper(trim(code)) and p.id<>auth.uid() and trim(code)<>'' $$;
grant execute on function public.find_user(text) to authenticated;

create or replace function public._gc_accept(rid uuid) returns void language plpgsql security definer set search_path=public as $$
declare r contact_requests%rowtype; un text;
begin
 select * into r from contact_requests where id=rid; if not found then return; end if;
 update contact_requests set status='accepted',responded_at=now() where id=rid;
 insert into contacts(owner,contact_id) values(r.from_id,r.to_id),(r.to_id,r.from_id) on conflict do nothing;
 select username into un from profiles where id=r.to_id;
 perform notify(r.from_id,'contact_accept','@'||coalesce(un,'pengguna')||' menerima permintaan pertemananmu');
end $$;
revoke all on function public._gc_accept(uuid) from public, anon, authenticated;

create or replace function public.contact_request("to" uuid) returns text language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare me uuid:=auth.uid(); inc uuid; un text; rid uuid;
begin
 if me is null then raise exception 'Belum login'; end if;
 if not exists(select 1 from profiles p where p.id="to") then raise exception 'Pengguna tidak ditemukan'; end if;
 if "to"=me then raise exception 'Tidak dapat menambahkan diri sendiri'; end if;
 if exists(select 1 from blocks b where (b.blocker="to" and b.blocked=me) or (b.blocker=me and b.blocked="to")) then raise exception 'Pengguna tidak dapat ditambahkan'; end if;
 if exists(select 1 from contact_requests r where r.status='accepted' and ((r.from_id=me and r.to_id="to") or (r.from_id="to" and r.to_id=me))) then raise exception 'Kalian sudah berteman'; end if;
 if exists(select 1 from contact_requests r where r.from_id=me and r.to_id="to" and r.status='pending') then raise exception 'Permintaan sudah terkirim'; end if;
 select r.id into inc from contact_requests r where r.from_id="to" and r.to_id=me and r.status='pending';
 if inc is not null then perform public._gc_accept(inc); return 'accepted'; end if;
 delete from contact_requests r where r.status='rejected' and ((r.from_id=me and r.to_id="to") or (r.from_id="to" and r.to_id=me));
 insert into contact_requests(from_id,to_id) values(me,"to");
 select username into un from profiles where id=me;
 perform notify("to",'contact_request','@'||un||' mengirim permintaan pertemanan');
 return 'sent';
end $$;
grant execute on function public.contact_request(uuid) to authenticated;

create or replace function public.respond_contact(id uuid, ok boolean) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin
 if not exists(select 1 from contact_requests r where r.id=id and r.to_id=auth.uid() and r.status='pending') then raise exception 'Permintaan tidak ditemukan'; end if;
 if ok then perform public._gc_accept(id);
 else update contact_requests r set status='rejected',responded_at=now() where r.id=id; end if;
end $$;
grant execute on function public.respond_contact(uuid,boolean) to authenticated;

create or replace function public.cancel_contact_request(id uuid) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin
 delete from contact_requests r where r.id=id and r.from_id=auth.uid() and r.status='pending';
 if not found then raise exception 'Permintaan tidak ditemukan'; end if;
end $$;
grant execute on function public.cancel_contact_request(uuid) to authenticated;

create or replace function public.remove_contact(other uuid) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin
 delete from contacts c where c.owner=auth.uid() and c.contact_id=other;
 delete from contact_requests r where r.status='accepted' and ((r.from_id=auth.uid() and r.to_id=other) or (r.to_id=auth.uid() and r.from_id=other));
end $$;
grant execute on function public.remove_contact(uuid) to authenticated;

-- ---------- 3. komunitas ----------
create table if not exists public.communities(
  id uuid primary key default gen_random_uuid(), name text not null check (char_length(name) between 1 and 60),
  description text default '', rules text default '', avatar_url text,
  owner_id uuid not null references public.profiles(id), created_at timestamptz default now());
create table if not exists public.community_members(
  community_id uuid references public.communities(id) on delete cascade, user_id uuid references public.profiles(id) on delete cascade,
  role text not null default 'member' check (role in ('owner','admin','member')), joined_at timestamptz default now(),
  primary key(community_id,user_id));
create table if not exists public.community_groups(
  community_id uuid references public.communities(id) on delete cascade, group_id text references public.groups(id) on delete cascade,
  added_by uuid, added_at timestamptz default now(), primary key(community_id,group_id), unique(group_id));
create table if not exists public.community_invites(
  code text primary key, community_id uuid not null references public.communities(id) on delete cascade,
  active boolean default true, created_by uuid, created_at timestamptz default now());
create table if not exists public.community_posts(
  id uuid primary key default gen_random_uuid(), community_id uuid not null references public.communities(id) on delete cascade,
  author_id uuid not null references public.profiles(id), kind text not null default 'text' check (kind in ('text','image','video','file','link')),
  body text default '', media_url text, media_name text, created_at timestamptz default now());
create index if not exists community_posts_idx on public.community_posts(community_id,created_at);

create or replace function public.gc_crole(c uuid) returns text language sql stable security definer set search_path=public as $$
  select role from community_members where community_id=c and user_id=auth.uid() $$;
create or replace function public.gc_cadm(c uuid) returns boolean language sql stable security definer set search_path=public as $$
  select coalesce(public.gc_crole(c) in ('owner','admin'),false) $$;

alter table public.communities enable row level security; alter table public.community_members enable row level security;
alter table public.community_groups enable row level security; alter table public.community_invites enable row level security;
alter table public.community_posts enable row level security;
drop policy if exists com_sel on public.communities; create policy com_sel on public.communities for select to authenticated using (public.gc_crole(id) is not null);
-- anggota biasa hanya melihat barisnya sendiri + teman bersama; admin melihat semua
drop policy if exists cm_sel on public.community_members;
drop policy if exists cm_sel on public.community_members;
create policy cm_sel on public.community_members for select to authenticated using (
  user_id=auth.uid() or public.gc_cadm(community_id)
  or (public.gc_crole(community_id) is not null and public.gc_mutual(auth.uid(),user_id)));
drop policy if exists cg_sel on public.community_groups; create policy cg_sel on public.community_groups for select to authenticated using (public.gc_crole(community_id) is not null);
drop policy if exists ci_sel on public.community_invites; create policy ci_sel on public.community_invites for select to authenticated using (public.gc_cadm(community_id));
drop policy if exists cp_sel on public.community_posts; create policy cp_sel on public.community_posts for select to authenticated using (public.gc_crole(community_id) is not null);

create or replace function public.community_create(name text, "desc" text default '', rules text default '') returns uuid language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare id uuid;
begin
 if auth.uid() is null then raise exception 'Belum login'; end if;
 if coalesce(trim(name),'')='' then raise exception 'Nama komunitas wajib diisi'; end if;
 if char_length(trim(name))>60 then raise exception 'Nama maksimal 60 karakter'; end if;
 insert into communities(name,description,rules,owner_id) values(trim(name),left(coalesce("desc",''),500),left(coalesce(rules,''),1500),auth.uid()) returning communities.id into id;
 insert into community_members(community_id,user_id,role) values(id,auth.uid(),'owner');
 insert into community_invites(code,community_id,created_by) values('KM'||public.gc_code8(),id,auth.uid());
 return id;
end $$;
create or replace function public.community_update(c uuid, name text default null, "desc" text default null, rules text default null, avatar text default null) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin
 if not public.gc_cadm(c) then raise exception 'Hanya admin komunitas'; end if;
 update communities x set name=case when coalesce(trim(name),'')<>'' then left(trim(name),60) else x.name end,
   description=case when "desc" is not null then left("desc",500) else x.description end,
   rules=case when rules is not null then left(rules,1500) else x.rules end,
   avatar_url=coalesce(avatar,x.avatar_url) where x.id=c;
end $$;
create or replace function public.community_post(c uuid, kind text default 'text', body text default '', media_url text default null, media_name text default null) returns uuid language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare pid uuid; cn text; r record;
begin
 if not public.gc_cadm(c) then raise exception 'Hanya admin komunitas yang dapat membuat pengumuman'; end if;
 if kind not in ('text','image','video','file','link') then raise exception 'Jenis pengumuman tidak valid'; end if;
 if char_length(coalesce(body,''))>4000 then raise exception 'Teks terlalu panjang'; end if;
 if coalesce(trim(body),'')='' and media_url is null then raise exception 'Pengumuman kosong'; end if;
 insert into community_posts(community_id,author_id,kind,body,media_url,media_name) values(c,auth.uid(),kind,coalesce(body,''),media_url,media_name) returning id into pid;
 select name into cn from communities where id=c;
 for r in select user_id from community_members where community_id=c and user_id<>auth.uid() loop perform notify(r.user_id,'community_post','Pengumuman baru di '||cn); end loop;
 return pid;
end $$;
create or replace function public.community_post_delete(id uuid) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare cid uuid;
begin
 select p.community_id into cid from community_posts p where p.id=id; if cid is null then return; end if;
 if not public.gc_cadm(cid) then raise exception 'Tidak diizinkan'; end if;
 delete from community_posts p where p.id=id;
end $$;
create or replace function public.community_add_group(c uuid, g text) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin
 if not public.gc_cadm(c) then raise exception 'Hanya admin komunitas'; end if;
 if not public.is_admin(g) then raise exception 'Kamu harus admin grup tersebut'; end if;
 if exists(select 1 from groups x where x.id=g and x.is_global) then raise exception 'Grup Global tidak dapat ditambahkan'; end if;
 if exists(select 1 from community_groups x where x.group_id=g) then raise exception 'Grup sudah ada di sebuah komunitas'; end if;
 insert into community_groups(community_id,group_id,added_by) values(c,g,auth.uid());
end $$;
create or replace function public.community_remove_group(c uuid, g text) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin
 if not public.gc_cadm(c) then raise exception 'Hanya admin komunitas'; end if;
 delete from community_groups x where x.community_id=c and x.group_id=g;
end $$;
create or replace function public.community_create_group(c uuid, name text, "desc" text default '') returns text language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare gid text;
begin
 if not public.gc_cadm(c) then raise exception 'Hanya admin komunitas'; end if;
 gid:=public.group_create(name,coalesce("desc",''),'{}'::uuid[]);
 insert into community_groups(community_id,group_id,added_by) values(c,gid,auth.uid());
 return gid;
end $$;
create or replace function public.community_join_group(c uuid, g text) returns text language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin
 if public.gc_crole(c) is null then raise exception 'Kamu bukan anggota komunitas'; end if;
 if not exists(select 1 from community_groups x where x.community_id=c and x.group_id=g) then raise exception 'Grup bukan bagian komunitas'; end if;
 insert into group_members(group_id,user_id,role) values(g,auth.uid(),'member') on conflict do nothing;
 return g;
end $$;
create or replace function public.community_view(c uuid) returns jsonb language plpgsql stable security definer set search_path=public as $$
#variable_conflict use_variable
begin
 if public.gc_crole(c) is null then raise exception 'Kamu bukan anggota komunitas'; end if;
 return jsonb_build_object('members',(select count(*) from community_members m where m.community_id=c),
  'groups',coalesce((select jsonb_agg(jsonb_build_object('id',g.id,'name',g.name,'avatar_url',g.avatar_url,
      'members',(select count(*) from group_members gm where gm.group_id=g.id and gm.role<>'pending'),
      'joined',exists(select 1 from group_members gm where gm.group_id=g.id and gm.user_id=auth.uid() and gm.role<>'pending')))
    from community_groups cg join groups g on g.id=cg.group_id where cg.community_id=c),'[]'::jsonb));
end $$;
create or replace function public.community_invite_new(c uuid) returns text language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare k text:='KM'||public.gc_code8();
begin
 if not public.gc_cadm(c) then raise exception 'Hanya admin komunitas'; end if;
 update community_invites i set active=false where i.community_id=c;
 insert into community_invites(code,community_id,created_by) values(k,c,auth.uid()); return k;
end $$;
create or replace function public.community_invite_revoke(c uuid) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin
 if not public.gc_cadm(c) then raise exception 'Hanya admin komunitas'; end if;
 update community_invites i set active=false where i.community_id=c;
end $$;
create or replace function public.community_preview(q text) returns table(id uuid,name text,description text,avatar_url text,members bigint,my_role text)
language sql stable security definer set search_path=public as $$
  select c.id,c.name,c.description,c.avatar_url,(select count(*) from community_members m where m.community_id=c.id),public.gc_crole(c.id)
  from community_invites i join communities c on c.id=i.community_id where i.code=trim(q) and i.active and auth.uid() is not null $$;
create or replace function public.community_join(q text) returns text language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare cid uuid; cn text; own uuid;
begin
 if auth.uid() is null then raise exception 'Belum login'; end if;
 select i.community_id into cid from community_invites i where i.code=trim(q) and i.active;
 if cid is null then raise exception 'Tautan komunitas tidak ditemukan atau sudah tidak aktif'; end if;
 if public.gc_crole(cid) is not null then return 'already:'||cid; end if;
 insert into community_members(community_id,user_id,role) values(cid,auth.uid(),'member');
 select name,owner_id into cn,own from communities where id=cid;
 perform notify(own,'community_join','Anggota baru di '||cn);
 return 'joined:'||cid;
end $$;
create or replace function public.community_set_role(c uuid, u uuid, r text) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare tr text; mr text;
begin
 if not public.gc_cadm(c) then raise exception 'Hanya admin komunitas'; end if;
 select role into tr from community_members m where m.community_id=c and m.user_id=u; mr:=public.gc_crole(c);
 if tr is null or tr='owner' then raise exception 'Target tidak valid'; end if;
 if r not in ('admin','member') then raise exception 'Peran tidak valid'; end if;
 if r='member' and tr='admin' and mr<>'owner' then raise exception 'Hanya pemilik yang dapat mencabut admin'; end if;
 update community_members m set role=r where m.community_id=c and m.user_id=u;
 perform notify(u,'role',case when r='admin' then 'Kamu diangkat menjadi admin komunitas' else 'Status admin komunitas dicabut' end);
end $$;
create or replace function public.community_kick(c uuid, u uuid) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare tr text; mr text;
begin
 if not public.gc_cadm(c) then raise exception 'Hanya admin komunitas'; end if;
 select role into tr from community_members m where m.community_id=c and m.user_id=u; mr:=public.gc_crole(c);
 if tr is null or tr='owner' then raise exception 'Tidak dapat mengeluarkan pemilik'; end if;
 if tr='admin' and mr<>'owner' then raise exception 'Hanya pemilik yang dapat mengeluarkan admin'; end if;
 delete from community_members m where m.community_id=c and m.user_id=u;
 perform notify(u,'kicked','Kamu dikeluarkan dari sebuah komunitas');
end $$;
create or replace function public.community_transfer(c uuid, u uuid) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin
 if public.gc_crole(c) is distinct from 'owner' then raise exception 'Hanya pemilik komunitas'; end if;
 if u=auth.uid() or not exists(select 1 from community_members m where m.community_id=c and m.user_id=u) then raise exception 'Target bukan anggota'; end if;
 update community_members m set role='admin' where m.community_id=c and m.user_id=auth.uid();
 update community_members m set role='owner' where m.community_id=c and m.user_id=u;
 update communities x set owner_id=u where x.id=c;
 perform notify(u,'role','Kamu menjadi pemilik komunitas');
end $$;
create or replace function public.community_leave(c uuid) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare mr text:=public.gc_crole(c); others boolean;
begin
 if mr is null then return; end if;
 others:=exists(select 1 from community_members m where m.community_id=c and m.user_id<>auth.uid());
 if mr='owner' and others then raise exception 'Alihkan kepemilikan terlebih dahulu'; end if;
 delete from community_members m where m.community_id=c and m.user_id=auth.uid();
 if not others then delete from communities x where x.id=c; end if;
end $$;
create or replace function public.community_delete(c uuid) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin
 if public.gc_crole(c) is distinct from 'owner' then raise exception 'Hanya pemilik komunitas'; end if;
 delete from communities x where x.id=c;
end $$;

-- ---------- 4. saluran ----------
create table if not exists public.channels(
  id uuid primary key default gen_random_uuid(), name text not null check (char_length(name) between 1 and 60),
  description text default '', avatar_url text, owner_id uuid not null references public.profiles(id),
  code text unique not null default ('SL'||public.gc_code8()), created_at timestamptz default now());
create table if not exists public.channel_admins(
  channel_id uuid references public.channels(id) on delete cascade, user_id uuid references public.profiles(id) on delete cascade,
  added_by uuid, added_at timestamptz default now(), primary key(channel_id,user_id));
create table if not exists public.channel_followers(
  channel_id uuid references public.channels(id) on delete cascade, user_id uuid references public.profiles(id) on delete cascade,
  followed_at timestamptz default now(), primary key(channel_id,user_id));
create table if not exists public.channel_posts(
  id uuid primary key default gen_random_uuid(), channel_id uuid not null references public.channels(id) on delete cascade,
  author_id uuid not null references public.profiles(id), kind text not null default 'text' check (kind in ('text','image','video','file','link')),
  body text default '', media_url text, media_name text, created_at timestamptz default now());
create index if not exists channel_posts_idx on public.channel_posts(channel_id,created_at);
create table if not exists public.channel_admin_links(
  code text primary key, channel_id uuid not null references public.channels(id) on delete cascade,
  created_by uuid, created_at timestamptz default now(), used_by uuid, used_at timestamptz, revoked boolean default false);

create or replace function public.gc_chrole(c uuid) returns text language sql stable security definer set search_path=public as $$
  select case when exists(select 1 from channels x where x.id=c and x.owner_id=auth.uid()) then 'owner'
    when exists(select 1 from channel_admins a where a.channel_id=c and a.user_id=auth.uid()) then 'admin'
    when exists(select 1 from channel_followers f where f.channel_id=c and f.user_id=auth.uid()) then 'follower' end $$;
create or replace function public.gc_chmgr(c uuid) returns boolean language sql stable security definer set search_path=public as $$
  select coalesce(public.gc_chrole(c) in ('owner','admin'),false) $$;
create or replace function public.gc_followed_at(c uuid) returns timestamptz language sql stable security definer set search_path=public as $$
  select followed_at from channel_followers where channel_id=c and user_id=auth.uid() $$;

alter table public.channels enable row level security; alter table public.channel_admins enable row level security;
alter table public.channel_followers enable row level security; alter table public.channel_posts enable row level security;
alter table public.channel_admin_links enable row level security;
drop policy if exists ch_sel on public.channels; create policy ch_sel on public.channels for select to authenticated using (public.gc_chrole(id) is not null);
drop policy if exists cha_sel on public.channel_admins; create policy cha_sel on public.channel_admins for select to authenticated using (public.gc_chmgr(channel_id));
-- daftar pengikut TIDAK terlihat oleh pemilik/admin: hanya baris milik sendiri
drop policy if exists chf_sel on public.channel_followers; create policy chf_sel on public.channel_followers for select to authenticated using (user_id=auth.uid());
drop policy if exists chp_sel on public.channel_posts;
drop policy if exists chp_sel on public.channel_posts;
create policy chp_sel on public.channel_posts for select to authenticated using (
  public.gc_chmgr(channel_id) or (public.gc_chrole(channel_id)='follower' and created_at>=public.gc_followed_at(channel_id)));
drop policy if exists chl_sel on public.channel_admin_links; create policy chl_sel on public.channel_admin_links for select to authenticated using (public.gc_chrole(channel_id)='owner');

create or replace function public.channel_create(name text, "desc" text default '') returns uuid language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare id uuid;
begin
 if auth.uid() is null then raise exception 'Belum login'; end if;
 if coalesce(trim(name),'')='' then raise exception 'Nama saluran wajib diisi'; end if;
 if char_length(trim(name))>60 then raise exception 'Nama maksimal 60 karakter'; end if;
 insert into channels(name,description,owner_id) values(trim(name),left(coalesce("desc",''),500),auth.uid()) returning channels.id into id; return id;
end $$;
create or replace function public.channel_update(c uuid, name text default null, "desc" text default null, avatar text default null) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin
 if not public.gc_chmgr(c) then raise exception 'Hanya pemilik atau admin saluran'; end if;
 update channels x set name=case when coalesce(trim(name),'')<>'' then left(trim(name),60) else x.name end,
  description=case when "desc" is not null then left("desc",500) else x.description end, avatar_url=coalesce(avatar,x.avatar_url) where x.id=c;
end $$;
create or replace function public.channel_preview(q text) returns table(id uuid,name text,description text,avatar_url text,followers bigint,role text)
language sql stable security definer set search_path=public as $$
  select c.id,c.name,c.description,c.avatar_url,(select count(*) from channel_followers f where f.channel_id=c.id),public.gc_chrole(c.id)
  from channels c where c.code=trim(q) and auth.uid() is not null $$;
create or replace function public.channel_follow(q text) returns text language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare cid uuid; ro text;
begin
 if auth.uid() is null then raise exception 'Belum login'; end if;
 select c.id into cid from channels c where c.code=trim(q); if cid is null then raise exception 'Saluran tidak ditemukan'; end if;
 ro:=public.gc_chrole(cid);
 if ro in ('owner','admin') then raise exception 'Kamu sudah mengelola saluran ini'; end if;
 if ro='follower' then return 'already:'||cid; end if;
 insert into channel_followers(channel_id,user_id) values(cid,auth.uid()); return 'followed:'||cid;
end $$;
create or replace function public.channel_unfollow(c uuid) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin delete from channel_followers f where f.channel_id=c and f.user_id=auth.uid(); end $$;
create or replace function public.channel_stats(c uuid) returns jsonb language plpgsql stable security definer set search_path=public as $$
#variable_conflict use_variable
declare ro text:=public.gc_chrole(c);
begin
 if ro is null then raise exception 'Kamu tidak punya akses ke saluran ini'; end if;
 return jsonb_build_object('followers',(select count(*) from channel_followers f where f.channel_id=c),'role',ro);
end $$;
create or replace function public.channel_friends(c uuid) returns table(id uuid,username text,avatar_url text,badge text,verified boolean)
language plpgsql stable security definer set search_path=public as $$
#variable_conflict use_variable
begin
 if public.gc_chrole(c) is distinct from 'follower' then raise exception 'Hanya pengikut yang dapat melihat teman yang ikut mengikuti'; end if;
 return query select p.id,p.username,p.avatar_url,coalesce(b.color,p.badge),coalesce(b.color,p.badge) is not null
   from channel_followers f join profiles p on p.id=f.user_id left join badges b on b.user_id=p.id
   where f.channel_id=c and f.user_id<>auth.uid() and public.gc_mutual(auth.uid(),f.user_id);
end $$;
create or replace function public.channel_post(c uuid, kind text default 'text', body text default '', media_url text default null, media_name text default null) returns uuid language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare pid uuid; cn text; r record;
begin
 if not public.gc_chmgr(c) then raise exception 'Hanya pemilik atau admin saluran yang dapat membuat postingan'; end if;
 if kind not in ('text','image','video','file','link') then raise exception 'Jenis postingan tidak valid'; end if;
 if char_length(coalesce(body,''))>4000 then raise exception 'Teks terlalu panjang'; end if;
 if coalesce(trim(body),'')='' and media_url is null then raise exception 'Postingan kosong'; end if;
 insert into channel_posts(channel_id,author_id,kind,body,media_url,media_name) values(c,auth.uid(),kind,coalesce(body,''),media_url,media_name) returning id into pid;
 select name into cn from channels where id=c;
 for r in select user_id from channel_followers where channel_id=c loop perform notify(r.user_id,'channel_post','Postingan baru di '||cn); end loop;
 return pid;
end $$;
create or replace function public.channel_post_delete(id uuid) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare cid uuid; au uuid; ro text;
begin
 select p.channel_id,p.author_id into cid,au from channel_posts p where p.id=id; if cid is null then return; end if;
 ro:=public.gc_chrole(cid);
 if not (ro='owner' or (ro='admin' and au=auth.uid())) then raise exception 'Tidak diizinkan menghapus postingan ini'; end if;
 delete from channel_posts p where p.id=id;
end $$;
create or replace function public.channel_admin_link_new(c uuid) returns text language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare k text:='AD'||public.gc_code8()||public.gc_code8();
begin
 if public.gc_chrole(c) is distinct from 'owner' then raise exception 'Hanya pemilik saluran yang dapat membuat tautan admin'; end if;
 insert into channel_admin_links(code,channel_id,created_by) values(k,c,auth.uid()); return k;
end $$;
create or replace function public.channel_admin_link_info(q text) returns jsonb language plpgsql stable security definer set search_path=public as $$
#variable_conflict use_variable
declare l channel_admin_links%rowtype; c channels%rowtype;
begin
 if auth.uid() is null then raise exception 'Belum login'; end if;
 select * into l from channel_admin_links x where x.code=trim(q);
 if not found or l.used_by is not null or l.revoked then return jsonb_build_object('valid',false); end if;
 select * into c from channels where id=l.channel_id; if not found then return jsonb_build_object('valid',false); end if;
 return jsonb_build_object('valid',true,'id',c.id,'name',c.name,'avatar_url',c.avatar_url,'role',public.gc_chrole(c.id));
end $$;
create or replace function public.channel_admin_link_use(q text) returns uuid language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare l channel_admin_links%rowtype; c channels%rowtype; ro text;
begin
 if auth.uid() is null then raise exception 'Silakan login terlebih dahulu'; end if;
 select * into l from channel_admin_links x where x.code=trim(q) for update;
 if not found or l.used_by is not null or l.revoked then raise exception 'Tautan admin tidak valid atau sudah dipakai'; end if;
 select * into c from channels where id=l.channel_id; if not found then raise exception 'Saluran tidak ditemukan'; end if;
 ro:=public.gc_chrole(c.id);
 if ro='owner' then raise exception 'Kamu adalah pemilik saluran ini'; end if;
 if ro='admin' then raise exception 'Kamu sudah menjadi admin saluran ini'; end if;
 update channel_admin_links x set used_by=auth.uid(),used_at=now() where x.code=l.code;
 delete from channel_followers f where f.channel_id=c.id and f.user_id=auth.uid();
 insert into channel_admins(channel_id,user_id,added_by) values(c.id,auth.uid(),l.created_by);
 perform notify(c.owner_id,'channel_admin','Admin baru di saluran '||c.name);
 return c.id;
end $$;
create or replace function public.channel_admin_link_revoke(code text) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
declare cid uuid;
begin
 select l.channel_id into cid from channel_admin_links l where l.code=code;
 if cid is null or public.gc_chrole(cid) is distinct from 'owner' then raise exception 'Tidak diizinkan'; end if;
 update channel_admin_links l set revoked=true where l.code=code;
end $$;
create or replace function public.channel_admin_remove(c uuid, u uuid) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin
 if public.gc_chrole(c) is distinct from 'owner' then raise exception 'Hanya pemilik saluran'; end if;
 delete from channel_admins a where a.channel_id=c and a.user_id=u;
 perform notify(u,'role','Status admin saluran dicabut');
end $$;
create or replace function public.channel_admin_leave(c uuid) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin delete from channel_admins a where a.channel_id=c and a.user_id=auth.uid(); end $$;
create or replace function public.channel_delete(c uuid) returns void language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin
 if public.gc_chrole(c) is distinct from 'owner' then raise exception 'Hanya pemilik saluran'; end if;
 delete from channels x where x.id=c;
end $$;

-- hak eksekusi untuk semua fungsi RPC baru (tidak untuk anon)
do $$ declare f record; begin
 for f in select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid=p.pronamespace
   where n.nspname='public' and (p.proname like 'community\_%' or p.proname like 'channel\_%') loop
   execute format('revoke all on function %s from public, anon',f.sig);
   execute format('grant execute on function %s to authenticated',f.sig);
 end loop; end $$;

-- ---------- 5. riwayat panggilan: sembunyikan per pengguna ----------
create table if not exists public.gramchat_hidden_call_history(
  user_id uuid not null references auth.users(id) on delete cascade,
  call_id uuid not null references public.calls(id) on delete cascade,
  hidden_at timestamptz not null default now(), primary key(user_id,call_id));
alter table public.gramchat_hidden_call_history enable row level security;
drop policy if exists gramchat_hidden_calls_select_self on public.gramchat_hidden_call_history;
drop policy if exists gramchat_hidden_calls_select_self on public.gramchat_hidden_call_history;
create policy gramchat_hidden_calls_select_self on public.gramchat_hidden_call_history for select to authenticated using (user_id=auth.uid());
drop policy if exists gramchat_hidden_calls_insert_self on public.gramchat_hidden_call_history;
drop policy if exists gramchat_hidden_calls_insert_self on public.gramchat_hidden_call_history;
create policy gramchat_hidden_calls_insert_self on public.gramchat_hidden_call_history for insert to authenticated
  with check (user_id=auth.uid() and exists(select 1 from public.calls c where c.id=call_id and (c.caller=auth.uid() or c.callee=auth.uid())));
drop policy if exists gramchat_hidden_calls_delete_self on public.gramchat_hidden_call_history;
drop policy if exists gramchat_hidden_calls_delete_self on public.gramchat_hidden_call_history;
create policy gramchat_hidden_calls_delete_self on public.gramchat_hidden_call_history for delete to authenticated using (user_id=auth.uid());

-- ---------- 6. riwayat chat & media di perangkat; server hanya transit ----------
-- Setiap perangkat memanggil gramchat_ack_local setelah pesan (dan medianya) tersimpan di IndexedDB.
-- Pesan baru dihapus dari server bila: DM sudah 'read' dan pengirim + penerima sudah ack;
-- grup: semua anggota aktif sudah ack. Fungsi mengembalikan path media yang yatim agar klien menghapus filenya.
alter table public.gramchat_message_receipts add column if not exists local_saved_at timestamptz;
create or replace function public.gramchat_ack_local(ids uuid[]) returns text[] language plpgsql security definer set search_path=public as $$
declare paths text[]:='{}'; m record; ok boolean; p text;
begin
 if auth.uid() is null then raise exception 'Belum login'; end if;
 insert into gramchat_message_receipts(message_id,user_id,local_saved_at)
   select x.id,auth.uid(),now() from messages x where x.id=any(ids)
     and (x.sender_id=auth.uid() or x.recipient_id=auth.uid() or (x.group_id is not null and public.is_member(x.group_id)))
   on conflict(message_id,user_id) do update set local_saved_at=coalesce(gramchat_message_receipts.local_saved_at,now());
 for m in select * from messages x where x.id=any(ids) loop
   if m.recipient_id is not null then
     ok:=m.status='read' and exists(select 1 from gramchat_message_receipts r where r.message_id=m.id and r.user_id=m.sender_id and r.local_saved_at is not null)
         and exists(select 1 from gramchat_message_receipts r where r.message_id=m.id and r.user_id=m.recipient_id and r.local_saved_at is not null);
   else
     ok:=exists(select 1 from gramchat_message_receipts r where r.message_id=m.id and r.user_id=m.sender_id and r.local_saved_at is not null)
         and not exists(select 1 from group_members gm where gm.group_id=m.group_id and gm.role<>'pending'
               and not exists(select 1 from gramchat_message_receipts r where r.message_id=m.id and r.user_id=gm.user_id and r.local_saved_at is not null));
   end if;
   if ok then
     p:=substring(m.media_url from '/media/(.*)$');
     delete from messages x where x.id=m.id;
     if p is not null then paths:=paths||p; end if;
   end if;
 end loop;
 return paths;
end $$;
grant execute on function public.gramchat_ack_local(uuid[]) to authenticated;

-- file media yang sudah tidak dirujuk pesan/postingan/status boleh dihapus klien (setelah 1 menit)
drop policy if exists gramchat_media_del_orphan on storage.objects;
drop policy if exists gramchat_media_del_orphan on storage.objects;
create policy gramchat_media_del_orphan on storage.objects for delete to authenticated using (
  bucket_id='media' and created_at<now()-interval '1 minute'
  and not exists(select 1 from public.messages m where m.media_url like '%/media/'||storage.objects.name)
  and not exists(select 1 from public.statuses s where s.media_url like '%/media/'||storage.objects.name)
  and not exists(select 1 from public.community_posts p where p.media_url like '%/media/'||storage.objects.name)
  and not exists(select 1 from public.channel_posts p where p.media_url like '%/media/'||storage.objects.name));

-- ---------- 7. realtime ----------
do $$ declare t text; begin
 foreach t in array array['contact_requests','communities','community_members','community_groups','community_posts','channels','channel_admins','channel_followers','channel_posts','badges'] loop
  begin execute format('alter publication supabase_realtime add table public.%I',t); exception when duplicate_object then null; end;
 end loop; end $$;

-- ---------- 8. ban gate untuk tabel baru ----------
do $$ declare t text; begin
 foreach t in array array['contact_requests','communities','community_members','community_groups','community_posts','channels','channel_followers','channel_posts','gramchat_hidden_call_history'] loop
  execute format('drop policy if exists gramchat_ban_gate on public.%I',t);
  execute format('create policy gramchat_ban_gate on public.%I as restrictive for all to authenticated using (public.gramchat_account_active()) with check (public.gramchat_account_active())',t);
 end loop; end $$;

commit;

-- =====================================================================
-- Akun Owner tunggal: owneraliyaz.id.
-- Jalankan supabase/4_GRAMCHAT_V125_OWNERS.sql setelah installer ini.
-- Script Owner membuat/memulihkan akun owneraliyaz.id dengan sandi awal admin123;
-- segera login dan ganti sandi. Akun lain tidak otomatis diberi role Owner.
-- =====================================================================


-- Pastikan RPC pemeriksaan username tersedia dengan signature yang diminta frontend.
create or replace function public.username_available(u text)
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select
    coalesce(trim(both '@' from btrim(coalesce(u, ''))), '') ~ '^[a-z0-9_.]{3,20}$'
    and not exists (
      select 1 from public.profiles
      where lower(username) = lower(trim(both '@' from btrim(coalesce(u, ''))))
    );
$$;
grant usage on schema public to anon, authenticated;
grant execute on function public.username_available(text) to anon, authenticated;

-- Refresh schema cache agar RPC username_available(text) langsung dikenali PostgREST.
NOTIFY pgrst, 'reload schema';


-- Owner: hapus akun pengguna lain secara permanen (tidak boleh menghapus Owner).
create or replace function public.owner_delete_user(p_user uuid) returns void
language plpgsql security definer set search_path=public as $$
declare g record; c record; nxt uuid; r record;
begin
 if auth.uid() is null or not public.gramchat_is_owner() then raise exception 'Hanya Owner yang dapat menghapus akun pengguna'; end if;
 if public.gc_must_change() then raise exception 'Ganti sandi Owner terlebih dahulu'; end if;
 if p_user is null or p_user=auth.uid() then raise exception 'Target akun tidak valid'; end if;
 if exists(select 1 from public.profiles where id=p_user and app_role='owner') then raise exception 'Akun Owner tidak dapat dihapus'; end if;
 -- Alihkan kepemilikan grup biasa sebelum akun dihapus.
 for g in select id from public.groups where owner_id=p_user and not is_global loop
   select user_id into nxt from public.group_members where group_id=g.id and user_id<>p_user and role<>'pending' order by (role='admin') desc, joined_at limit 1;
   if nxt is null then delete from public.groups where id=g.id;
   else update public.groups set owner_id=nxt where id=g.id; update public.group_members set role='owner' where group_id=g.id and user_id=nxt; end if;
 end loop;
 for c in select id from public.communities where owner_id=p_user loop
   select user_id into nxt from public.community_members where community_id=c.id and user_id<>p_user order by (role='admin') desc, joined_at limit 1;
   if nxt is null then delete from public.communities where id=c.id;
   else update public.communities set owner_id=nxt where id=c.id; update public.community_members set role='owner' where community_id=c.id and user_id=nxt; end if;
 end loop;
 delete from public.channels where owner_id=p_user;
 delete from public.community_posts where author_id=p_user;
 delete from public.channel_posts where author_id=p_user;
 for r in select c2.conrelid::regclass as t, a.attname as col, a.attnotnull as nn
   from pg_constraint c2 join pg_attribute a on a.attrelid=c2.conrelid and a.attnum=c2.conkey[1]
   where c2.contype='f' and array_length(c2.conkey,1)=1 and c2.confdeltype in ('a','r')
     and c2.confrelid in ('public.profiles'::regclass,'auth.users'::regclass)
     and c2.conrelid::regclass::text not in ('public.profiles','auth.users') loop
   if r.nn then execute format('delete from %s where %I=$1',r.t,r.col) using p_user;
   else execute format('update %s set %I=null where %I=$1',r.t,r.col,r.col) using p_user; end if;
 end loop;
 delete from auth.users where id=p_user;
 if not found then raise exception 'Akun tidak ditemukan'; end if;
end $$;
revoke all on function public.owner_delete_user(uuid) from public, anon;
grant execute on function public.owner_delete_user(uuid) to authenticated;
notify pgrst, 'reload schema';
