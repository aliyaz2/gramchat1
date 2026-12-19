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
alter table public.profiles add column if not exists badge text check (badge is null or badge in ('red','green','blue','yellow','purple'));
create table if not exists public.badges(
  user_id uuid primary key references public.profiles(id) on delete cascade,
  color text check (color is null or color in ('red','green','blue','yellow','purple')),
  set_by uuid references public.profiles(id), set_at timestamptz default now());
alter table public.badges enable row level security;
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
 if color is not null and color not in ('red','green','blue','yellow','purple') then raise exception 'Warna centang tidak valid'; end if;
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
create policy gramchat_hidden_calls_select_self on public.gramchat_hidden_call_history for select to authenticated using (user_id=auth.uid());
drop policy if exists gramchat_hidden_calls_insert_self on public.gramchat_hidden_call_history;
create policy gramchat_hidden_calls_insert_self on public.gramchat_hidden_call_history for insert to authenticated
  with check (user_id=auth.uid() and exists(select 1 from public.calls c where c.id=call_id and (c.caller=auth.uid() or c.callee=auth.uid())));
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
-- SETELAH DIJALANKAN: provisi akun resmi (manual, sekali saja)
-- 1. Daftar lewat aplikasi dengan username  owneraliyaz.id  dan  gramchat.id
--    (sandi dipilih sendiri di aplikasi; JANGAN ditulis di file/HTML).
-- 2. Lalu jalankan di SQL Editor:
--   select set_config('gramchat.bypass','1',false);
--   update profiles set app_role='owner', user_code='ALIYAZGRP', badge='red', verified=true where username='owneraliyaz.id';
--   update profiles set app_role='admin', user_code='GRAMCHAT',  badge='red', verified=true where username='gramchat.id';
--   insert into badges(user_id,color) select id,'red' from profiles where username in ('owneraliyaz.id','gramchat.id') on conflict(user_id) do update set color='red';
-- =====================================================================


-- PERBAIKAN: pemeriksaan ketersediaan username untuk pendaftaran GramChat
-- Jalankan sekali di Supabase Dashboard > SQL Editor > New query.

drop function if exists public.username_available(text);

create or replace function public.username_available(u text)
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select not exists (
    select 1
    from public.profiles
    where lower(username) = lower(trim(both '@' from coalesce(u, '')))
  );
$$;

grant execute on function public.username_available(text) to anon, authenticated;

-- Minta PostgREST/Supabase memuat ulang daftar fungsi RPC.
notify pgrst, 'reload schema';
