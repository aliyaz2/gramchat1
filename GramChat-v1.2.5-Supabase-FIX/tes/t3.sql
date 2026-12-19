\set ON_ERROR_STOP 0
grant all on all tables in schema public to authenticated; grant execute on all functions in schema public to authenticated;
select id as o1 from profiles where username='owneraliyaz.id' \gset
select id as o2 from profiles where username='gramchat.id' \gset
select id as o3 from profiles where username='aliyazgochat.id' \gset
insert into auth.users(id,raw_user_meta_data) values('00000000-0000-0000-0000-00000000000b','{"username":"budi"}'),('00000000-0000-0000-0000-00000000000c','{"username":"cici"}');
\echo == owner terkunci sebelum ganti sandi
set role authenticated; set request.uid=:'o1';
select set_badge('00000000-0000-0000-0000-00000000000b','black');
insert into messages(sender_id,recipient_id,body) values(:'o1','00000000-0000-0000-0000-00000000000b','x');
update profiles set must_change_password=false where id=:'o1';
\echo == ganti sandi (simulasi: encrypted_password berubah) lalu flag turun
reset role;
update auth.users set encrypted_password=crypt('baru12345',gen_salt('bf')) where id=:'o1';
select must_change_password from profiles where id=:'o1';
set role authenticated; set request.uid=:'o1';
select set_badge('00000000-0000-0000-0000-00000000000b','black') as black_ok;
select set_badge('00000000-0000-0000-0000-00000000000c','blue') as blue_ok;
select username,badge,verified from profiles where id in ('00000000-0000-0000-0000-00000000000b','00000000-0000-0000-0000-00000000000c') order by 1;
set request.uid='00000000-0000-0000-0000-00000000000b';
select set_badge('00000000-0000-0000-0000-00000000000c','red');
update profiles set badge='black' where id='00000000-0000-0000-0000-00000000000b';
update profiles set must_change_password=true where id='00000000-0000-0000-0000-00000000000b';
\echo == hapus akun: budi punya grup+komunitas+saluran+pesan
set request.uid='00000000-0000-0000-0000-00000000000b';
select group_create('Grup B','d',array['00000000-0000-0000-0000-00000000000c']::uuid[]) as gid \gset
select community_create('Kom B','d','r') as cid \gset
select community_create_group(:'cid','GrupKom','d') as gid2 \gset
select channel_create('Saluran B','d') as chid \gset
insert into messages(sender_id,recipient_id,body) values('00000000-0000-0000-0000-00000000000b','00000000-0000-0000-0000-00000000000c','hai');
insert into contacts(owner,contact_id) values('00000000-0000-0000-0000-00000000000b','00000000-0000-0000-0000-00000000000c');
select delete_my_account();
reset role;
select (select count(*) from auth.users where id='00000000-0000-0000-0000-00000000000b') as budi_auth,(select count(*) from profiles where username='budi') as budi_profile,(select count(*) from messages) as msgs,(select count(*) from channels) as channels,(select owner_id::text from communities limit 1)='00000000-0000-0000-0000-00000000000c' as com_owner_cici,(select owner_id::text from groups where id=:'gid')='00000000-0000-0000-0000-00000000000c' as grp_owner_cici;
\echo == owner menghapus akun
set role authenticated; set request.uid=:'o3'; select delete_my_account();
set request.uid=:'o2'; select delete_my_account();
reset role; select count(*) as owners_left from profiles where app_role='owner';
select owner_id=:'o1' as global_owner_now_o1 from groups where id='GRP000001';
set role authenticated; set request.uid=:'o1'; select delete_my_account();
