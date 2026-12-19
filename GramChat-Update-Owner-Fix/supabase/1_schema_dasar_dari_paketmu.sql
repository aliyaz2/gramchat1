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
        adm boolean:=(u='gramchat.id');
begin
  -- akun admin resmi: ID huruf GRAMCHAT, centang biru, pemilik grup Global. Yang pertama mendaftar dengan username ini mendapatkannya, jadi daftarkan sendiri segera.
  insert into profiles(id,username,country,verified,user_code)
    values(new.id,u,case when adm then 'ID' else c end,adm,case when adm then 'GRAMCHAT' else lpad(nextval('user_code_seq')::text,6,'0') end);
  insert into group_members(group_id,user_id,role) values('GRP000001',new.id,case when adm then 'owner' else 'member' end) on conflict do nothing;
  if adm then update groups set owner_id=new.id where id='GRP000001'; end if;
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

create policy p_sel on profiles for select to authenticated using (true);
create policy p_upd on profiles for update to authenticated using (id=auth.uid()) with check (id=auth.uid() and username ~ '^[a-z0-9_.]{3,20}$');

create policy wa_sel on wa_numbers for select to authenticated using (user_id=auth.uid() or public);
create policy wa_ins on wa_numbers for insert to authenticated with check (user_id=auth.uid());
create policy wa_upd on wa_numbers for update to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());
create policy wa_del on wa_numbers for delete to authenticated using (user_id=auth.uid());
create policy c_all on contacts for all to authenticated using (owner=auth.uid()) with check (owner=auth.uid());
create policy b_all on blocks for all to authenticated using (blocker=auth.uid()) with check (blocker=auth.uid());
create policy h_all on hidden_chats for all to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());

create policy g_sel on groups for select to authenticated using (is_member(id));
create policy gm_sel on group_members for select to authenticated using (user_id=auth.uid() or is_member(group_id) or is_admin(group_id));
create policy gi_sel on group_invites for select to authenticated using (is_admin(group_id));

create policy m_sel on messages for select to authenticated using (sender_id=auth.uid() or recipient_id=auth.uid() or (group_id is not null and is_member(group_id)));
create policy m_ins on messages for insert to authenticated with check (sender_id=auth.uid() and ((group_id is null and recipient_id is not null and can_dm(recipient_id)) or (group_id is not null and recipient_id is null and can_send(group_id))));

create policy r_sel on reactions for select to authenticated using (exists(select 1 from messages m where m.id=message_id));
create policy r_ins on reactions for insert to authenticated with check (user_id=auth.uid() and exists(select 1 from messages m where m.id=message_id));
create policy r_del on reactions for delete to authenticated using (user_id=auth.uid());

create policy s_sel on statuses for select to authenticated using (expires_at>now() and can_see_status(user_id));
create policy s_ins on statuses for insert to authenticated with check (user_id=auth.uid());
create policy s_del on statuses for delete to authenticated using (user_id=auth.uid());
create policy sv_sel on status_views for select to authenticated using (viewer_id=auth.uid() or exists(select 1 from statuses s where s.id=status_id and s.user_id=auth.uid()));
create policy sv_ins on status_views for insert to authenticated with check (viewer_id=auth.uid());

create policy call_sel on calls for select to authenticated using (caller=auth.uid() or callee=auth.uid());
create policy call_ins on calls for insert to authenticated with check (caller=auth.uid() and can_dm(callee));
create policy call_upd on calls for update to authenticated using (caller=auth.uid() or callee=auth.uid());
create policy n_sel on notifications for select to authenticated using (user_id=auth.uid());
create policy n_upd on notifications for update to authenticated using (user_id=auth.uid());

-- ================= REALTIME =================
alter publication supabase_realtime add table wa_numbers, messages, reactions, group_members, groups, statuses, calls, notifications, profiles, contacts;

-- ================= STORAGE =================
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('media','media',true,20971520,
  array['image/jpeg','image/png','image/webp','image/gif','video/mp4','video/webm','audio/webm','audio/ogg','audio/mp4','application/pdf','text/plain','application/zip','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.ms-excel','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'])
on conflict(id) do nothing;
create policy media_read on storage.objects for select using (bucket_id='media');
create policy media_ins on storage.objects for insert to authenticated with check (bucket_id='media' and (storage.foldername(name))[1]=auth.uid()::text);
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
create policy cs_sel on chat_settings for select to authenticated using (can_chat(chat_id));
create policy cs_ins on chat_settings for insert to authenticated with check (can_chat(chat_id) and updated_by=auth.uid());
create policy cs_upd on chat_settings for update to authenticated using (can_chat(chat_id)) with check (can_chat(chat_id) and updated_by=auth.uid());
create policy mr_sel on message_reads for select to authenticated using (user_id=auth.uid() or exists(select 1 from messages m where m.id=message_id and m.sender_id=auth.uid()));
create policy mr_ins on message_reads for insert to authenticated with check (user_id=auth.uid() and exists(select 1 from messages m where m.id=message_id));
create policy hm_all on hidden_msgs for all to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());
create policy sc_all on scheduled for all to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());
create or replace function edit_message(mid uuid, newbody text) returns void language sql security definer set search_path=public as $$
  update messages set body=newbody,edited=true where id=mid and sender_id=auth.uid() and kind='text' and not deleted and length(newbody)<=4000 $$;
create or replace function purge_expired() returns void language sql security definer set search_path=public as $$
  delete from messages where expires_at is not null and expires_at<now() and (sender_id=auth.uid() or recipient_id=auth.uid() or (group_id is not null and is_member(group_id))) $$;
drop policy if exists m_sel on messages;
create policy m_sel on messages for select to authenticated using ((expires_at is null or expires_at>now()) and (sender_id=auth.uid() or recipient_id=auth.uid() or (group_id is not null and is_member(group_id))));
alter publication supabase_realtime add table chat_settings, message_reads;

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
