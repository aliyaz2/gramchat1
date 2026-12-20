-- =====================================================================
-- GramChat v1.2.5 - FILE 4: akun Owner, centang hitam, ganti sandi wajib, hapus akun sendiri
-- Jalankan SETELAH file 1, 2, dan 3. Aman dijalankan ulang.
-- PERHATIAN: file ini hanya membuat / mereset satu akun Owner, yaitu owneraliyaz.id, dengan sandi awal admin123. Sandi itu lemah dan tertulis di file ini,
-- jadi segera masuk dan ganti. Sampai sandi diganti, kuasa Owner dikunci oleh server.
-- =====================================================================
begin;

-- ---------- 1. centang HITAM ----------
do $$ declare c record; begin
 for c in select conrelid::regclass as t, conname from pg_constraint
   where contype='c' and conrelid in ('public.profiles'::regclass,'public.badges'::regclass)
     and (pg_get_constraintdef(oid) ilike '%verification_color%' or pg_get_constraintdef(oid) ilike '%badge%' or pg_get_constraintdef(oid) ilike '%color%') loop
   execute format('alter table %s drop constraint %I',c.t,c.conname);
 end loop; end $$;
alter table public.profiles add constraint profiles_verification_color_check check ((verification_color in ('red','green','blue','yellow','purple','black','none') or verification_color ~ '^#[0-9A-Fa-f]{6}$'));
alter table public.profiles add constraint profiles_badge_check check (badge is null or badge in ('red','green','blue','yellow','purple','black') or badge ~ '^#[0-9A-Fa-f]{6}$');
alter table public.badges add constraint badges_color_check check (color is null or color in ('red','green','blue','yellow','purple','black') or color ~ '^#[0-9A-Fa-f]{6}$');

-- ---------- 2. wajib ganti sandi ----------
alter table public.profiles add column if not exists must_change_password boolean not null default false;
create or replace function public.gc_must_change() returns boolean language sql stable security definer set search_path=public as $$
  select coalesce((select must_change_password from profiles where id=auth.uid()),false) $$;

-- flag hanya turun ketika sandi di auth.users benar-benar berubah
create or replace function public.gc_pw_changed() returns trigger language plpgsql security definer set search_path=public as $$
begin
 if new.encrypted_password is distinct from old.encrypted_password then
   perform set_config('gramchat.bypass','1',true);
   update profiles set must_change_password=false where id=new.id;
   perform set_config('gramchat.bypass','0',true);
 end if;
 return new;
end $$;
drop trigger if exists gc_pw_changed_t on auth.users;
create trigger gc_pw_changed_t after update of encrypted_password on auth.users for each row execute function public.gc_pw_changed();

-- guard profil (superset): peran, centang, ID, negara, flag sandi hanya lewat backend tepercaya
create or replace function public.gramchat_profiles_guard() returns trigger language plpgsql security definer set search_path=public as $$
begin
 if coalesce(current_setting('gramchat.bypass',true),'')='1' then return new; end if;
 if auth.uid() is not null then
   if new.app_role is distinct from old.app_role or new.verification_color is distinct from old.verification_color
      or new.verified is distinct from old.verified or new.badge is distinct from old.badge
      or new.user_code is distinct from old.user_code or new.country is distinct from old.country
      or new.must_change_password is distinct from old.must_change_password then
     raise exception 'Peran, centang, ID, negara, dan status sandi hanya dapat diubah oleh backend';
   end if;
   if not public.gramchat_is_owner() and old.app_role='owner' then raise exception 'Hanya Owner yang dapat mengubah akun Owner'; end if;
 end if;
 return new;
end $$;

-- selama wajib ganti sandi: tidak boleh membuat konten baru
do $$ declare t text; begin
 foreach t in array array['messages','statuses','calls','communities','community_posts','channels','channel_posts'] loop
  execute format('drop policy if exists gramchat_pw_gate on public.%I',t);
  execute format('create policy gramchat_pw_gate on public.%I as restrictive for insert to authenticated with check (not public.gc_must_change())',t);
 end loop; end $$;

-- ---------- 3. set_badge: hanya Owner (yang sudah ganti sandi), termasuk hitam ----------
create or replace function public.set_badge(uid uuid, color text) returns text language plpgsql security definer set search_path=public as $$
#variable_conflict use_variable
begin
 if not public.gramchat_is_owner() then raise exception 'Hanya Owner yang dapat mengatur centang verifikasi'; end if;
 if public.gc_must_change() then raise exception 'Ganti sandi dulu sebelum memakai fitur Owner'; end if;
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

-- ---------- 4. hapus akun sendiri ----------
create or replace function public.delete_my_account() returns void language plpgsql security definer set search_path=public as $$
declare me uuid:=auth.uid(); g record; c record; nxt uuid; others int; r record;
begin
 if me is null then raise exception 'Belum login'; end if;
 if exists(select 1 from profiles where id=me and app_role='owner') then
   select count(*) into others from profiles where app_role='owner' and id<>me;
   if others=0 then raise exception 'Kamu satu-satunya Owner. Angkat Owner lain dulu sebelum menghapus akun ini'; end if;
 end if;
 -- grup yang dimiliki: serahkan ke anggota lain, atau hapus bila kosong
 for g in select id,is_global from groups where owner_id=me loop
   if g.is_global then
     select id into nxt from profiles where app_role='owner' and id<>me order by id limit 1;
     update groups set owner_id=nxt where id=g.id;
     insert into group_members(group_id,user_id,role) values(g.id,nxt,'owner') on conflict(group_id,user_id) do update set role='owner';
   else
     select user_id into nxt from group_members where group_id=g.id and user_id<>me and role<>'pending' order by (role='admin') desc, joined_at limit 1;
     if nxt is null then delete from groups where id=g.id;
     else update groups set owner_id=nxt where id=g.id; update group_members set role='owner' where group_id=g.id and user_id=nxt; end if;
   end if;
 end loop;
 -- komunitas yang dimiliki
 for c in select id from communities where owner_id=me loop
   select user_id into nxt from community_members where community_id=c.id and user_id<>me order by (role='admin') desc, joined_at limit 1;
   if nxt is null then delete from communities where id=c.id;
   else update communities set owner_id=nxt where id=c.id; update community_members set role='owner' where community_id=c.id and user_id=nxt; end if;
 end loop;
 delete from channels where owner_id=me;                 -- saluran tidak bisa dialihkan: ikut terhapus
 delete from community_posts where author_id=me;
 delete from channel_posts where author_id=me;
 -- referensi lain ke akun ini yang tanpa ON DELETE CASCADE: kosongkan (kolom boleh null) atau hapus barisnya
 for r in select c2.conrelid::regclass as t, a.attname as col, a.attnotnull as nn
   from pg_constraint c2 join pg_attribute a on a.attrelid=c2.conrelid and a.attnum=c2.conkey[1]
   where c2.contype='f' and array_length(c2.conkey,1)=1 and c2.confdeltype in ('a','r')
     and c2.confrelid in ('public.profiles'::regclass,'auth.users'::regclass) and c2.conrelid::regclass::text not in ('public.profiles') loop
   if r.nn then execute format('delete from %s where %I=$1',r.t,r.col) using me;
   else execute format('update %s set %I=null where %I=$1',r.t,r.col,r.col) using me; end if;
 end loop;
 delete from auth.users where id=me;                      -- cascade: profil, pesan, kontak, status, dst.
end $$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

-- ---------- 5. satu-satunya akun Owner: owneraliyaz.id ----------
do $$ declare r record; uid uuid; em text; begin
 for r in select * from (values ('owneraliyaz.id','ALIYAZGRP')) v(u,c) loop
  em:=r.u||'@gramchat.vercel.app';
  select id into uid from auth.users where lower(email)=em;
  if uid is null then
    uid:=gen_random_uuid();
    insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,confirmation_token,recovery_token,email_change,email_change_token_new)
      values('00000000-0000-0000-0000-000000000000',uid,'authenticated','authenticated',em,crypt('admin123',gen_salt('bf')),now(),
             '{"provider":"email","providers":["email"]}'::jsonb,jsonb_build_object('username',r.u,'country','ID'),now(),now(),'','','','');
    insert into auth.identities(id,user_id,provider_id,identity_data,provider,last_sign_in_at,created_at,updated_at)
      values(gen_random_uuid(),uid,uid::text,jsonb_build_object('sub',uid::text,'email',em,'email_verified',true),'email',now(),now(),now());
  else
    update auth.users set encrypted_password=crypt('admin123',gen_salt('bf')),email_confirmed_at=coalesce(email_confirmed_at,now()),updated_at=now() where id=uid;
  end if;
  perform set_config('gramchat.bypass','1',true);
  insert into profiles(id,username) values(uid,r.u) on conflict(id) do nothing;
  update profiles set app_role='owner',user_code=r.c,country='ID',badge='black',verified=true,verification_color='black',must_change_password=true where id=uid;
  insert into badges(user_id,color) values(uid,'black') on conflict(user_id) do update set color='black';
  insert into group_members(group_id,user_id,role) values('GRP000001',uid,'owner') on conflict(group_id,user_id) do update set role='owner';
  update groups set owner_id=uid where id='GRP000001';
  perform set_config('gramchat.bypass','0',true);
 end loop;
end $$;

-- Reset sandi akun lama gramchat.id karena pemilik lupa sandi.
-- Sandi sementara: admin123. Akun ini BUKAN Owner; wajib mengganti sandi setelah login.
do $$ declare uid uuid; em text:='gramchat.id@gramchat.vercel.app'; begin
 select id into uid from auth.users where lower(email)=em;
 if uid is not null then
   update auth.users set encrypted_password=crypt('admin123',gen_salt('bf')),email_confirmed_at=coalesce(email_confirmed_at,now()),updated_at=now() where id=uid;
   update public.profiles set must_change_password=true where id=uid;
 end if;
end $$;

commit;

-- Catatan: script ini tidak menghapus akun aliyazgochat.id yang mungkin sudah ada.
-- Hapus akun yang tidak diperlukan secara terpisah melalui Authentication > Users.
