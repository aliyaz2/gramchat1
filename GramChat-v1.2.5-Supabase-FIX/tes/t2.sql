\set ON_ERROR_STOP 0
grant all on all tables in schema public to authenticated; grant execute on all functions in schema public to authenticated;
insert into auth.users(id,raw_user_meta_data) values
 ('00000000-0000-0000-0000-00000000000a','{"username":"owneraliyaz.id"}'),
 ('00000000-0000-0000-0000-00000000000b','{"username":"budi"}'),
 ('00000000-0000-0000-0000-00000000000c','{"username":"cici"}'),
 ('00000000-0000-0000-0000-00000000000d','{"username":"dedi"}');
select set_config('gramchat.bypass','1',false);
update profiles set app_role='owner',user_code='ALIYAZGRP' where username='owneraliyaz.id';
select set_config('gramchat.bypass','0',false);
update profiles set user_code='B0001' where username='budi';
update profiles set user_code='C0001' where username='cici';
update profiles set user_code='D0001' where username='dedi';
\echo == badge: non-owner ditolak, owner ok
set role authenticated; set request.uid='00000000-0000-0000-0000-00000000000b';
select set_badge('00000000-0000-0000-0000-00000000000c','red');
update profiles set badge='red' where username='budi';
set request.uid='00000000-0000-0000-0000-00000000000a';
select set_badge('00000000-0000-0000-0000-00000000000c','red') as owner_set, (select badge from profiles where username='cici') as cici_badge;
select set_badge('00000000-0000-0000-0000-00000000000c',null) as revoke, (select badge from profiles where username='cici') as cici_badge2;
select set_badge('00000000-0000-0000-0000-00000000000c','red');
\echo == kontak
set request.uid='00000000-0000-0000-0000-00000000000b';
select id,username,badge from find_user('c0001');
select contact_request('00000000-0000-0000-0000-00000000000c') as sent;
select contact_request('00000000-0000-0000-0000-00000000000c') as dup;
set request.uid='00000000-0000-0000-0000-00000000000c';
select count(*) as incoming from contact_requests where to_id=auth.uid() and status='pending';
select respond_contact((select id from contact_requests where status='pending'),true);
select (select count(*) from contacts) as contacts_visible_to_cici;
\echo == komunitas
set request.uid='00000000-0000-0000-0000-00000000000b';
select community_create('Komunitas A','deskripsi','aturan') as cid \gset
select count(*) as members_seen_by_owner from community_members;
select code as invite from community_invites \gset
set request.uid='00000000-0000-0000-0000-00000000000c';
select community_join(:'invite');
select community_post(:'cid','text','halo') ;
set request.uid='00000000-0000-0000-0000-00000000000b';
select community_post(:'cid','text','pengumuman 1') is not null as ok;
select community_create_group(:'cid','Grup 1','d') as gid \gset
set request.uid='00000000-0000-0000-0000-00000000000d';
select community_join(:'invite');
select count(*) as dedi_sees_members from community_members;
set request.uid='00000000-0000-0000-0000-00000000000c';
select count(*) as cici_sees_members_mutual_only from community_members;
select community_join_group(:'cid',:'gid');
select community_view(:'cid');
set request.uid='00000000-0000-0000-0000-00000000000d';
select community_kick(:'cid','00000000-0000-0000-0000-00000000000b');
select count(*) as dedi_posts from community_posts;
\echo == saluran
set request.uid='00000000-0000-0000-0000-00000000000b';
select channel_create('Saluran Budi','x') as chid \gset
select code as chcode from channels \gset
set request.uid='00000000-0000-0000-0000-00000000000c';
select channel_follow(:'chcode');
set request.uid='00000000-0000-0000-0000-00000000000b';
select count(*) as owner_sees_followers from channel_followers;
select channel_post(:'chid','text','post1') is not null as posted;
select channel_admin_link_new(:'chid') as lk \gset
set request.uid='00000000-0000-0000-0000-00000000000d';
select channel_follow(:'chcode');
select count(*) as dedi_old_posts_visible from channel_posts;
select channel_admin_link_use(:'lk') is not null as dedi_admin;
select channel_admin_link_use(:'lk');
set request.uid='00000000-0000-0000-0000-00000000000c';
select count(*) as cici_posts from channel_posts;
select channel_friends(:'chid');
set request.uid='00000000-0000-0000-0000-00000000000d';
select channel_delete(:'chid');
select channel_admin_remove(:'chid','00000000-0000-0000-0000-00000000000d');
\echo == pesan lokal + purge
set request.uid='00000000-0000-0000-0000-00000000000b';
insert into messages(sender_id,recipient_id,body) values('00000000-0000-0000-0000-00000000000b','00000000-0000-0000-0000-00000000000c','hai') returning id \gset m_
select :'m_id' as mid;
select gramchat_ack_local(array[:'m_id'::uuid]) as sender_ack;
set request.uid='00000000-0000-0000-0000-00000000000c';
select gramchat_ack_local(array[:'m_id'::uuid]) as recv_ack_unread;
select mark_read('00000000-0000-0000-0000-00000000000b');
select gramchat_ack_local(array[:'m_id'::uuid]) as recv_ack_read;
select count(*) as msgs_left from messages;
\echo == riwayat panggilan
set request.uid='00000000-0000-0000-0000-00000000000b';
insert into calls(caller,callee) values('00000000-0000-0000-0000-00000000000b','00000000-0000-0000-0000-00000000000c') returning id \gset c_
insert into gramchat_hidden_call_history(user_id,call_id) values('00000000-0000-0000-0000-00000000000b',:'c_id');
set request.uid='00000000-0000-0000-0000-00000000000c';
insert into gramchat_hidden_call_history(user_id,call_id) values('00000000-0000-0000-0000-00000000000b',:'c_id');
select (select count(*) from calls) as calls_cici_still_sees, (select count(*) from gramchat_hidden_call_history) as hidden_cici_sees;
set request.uid='00000000-0000-0000-0000-00000000000b';
select (select count(*) from gramchat_hidden_call_history) as hidden_budi;
delete from gramchat_hidden_call_history;
select (select count(*) from gramchat_hidden_call_history) as after_restore;
