-- GramChat: perbaikan Owner global, reset sandi gramchat.id, dan akses administrasi.
-- Jalankan SETELAH DATABASE_INSTALLER.sql. Aman dijalankan ulang; sandi Owner tidak diubah.
begin;

-- Pastikan akun owneraliyaz.id adalah Owner, centang hitam, dan pemilik grup Global.
do $$ declare oid uuid; begin
 select id into oid from auth.users where lower(email)='owneraliyaz.id@gramchat.vercel.app';
 if oid is null then raise exception 'Akun owneraliyaz.id belum ada. Jalankan setup Owner terlebih dahulu.'; end if;
 perform set_config('gramchat.bypass','1',true);
 update public.profiles set app_role='owner',badge='black',verified=true,verification_color='black' where id=oid;
 insert into public.badges(user_id,color,set_by,set_at) values(oid,'black',oid,now())
   on conflict(user_id) do update set color='black',set_by=oid,set_at=now();
 insert into public.group_members(group_id,user_id,role) values('GRP000001',oid,'owner')
   on conflict(group_id,user_id) do update set role='owner';
 update public.groups set owner_id=oid where id='GRP000001' and is_global=true;
 perform set_config('gramchat.bypass','0',true);
end $$;

-- Reset sandi akun gramchat.id menjadi admin123 (akun biasa, bukan Owner).
-- Setelah login, pengguna wajib mengganti sandi sementara tersebut.
do $$ declare gid uuid; em text:='gramchat.id@gramchat.vercel.app'; begin
 select id into gid from auth.users where lower(email)=em;
 if gid is not null then
   update auth.users set encrypted_password=crypt('admin123',gen_salt('bf')),
     email_confirmed_at=coalesce(email_confirmed_at,now()),updated_at=now() where id=gid;
   update public.profiles set must_change_password=true where id=gid;
 end if;
end $$;

notify pgrst, 'reload schema';
commit;
