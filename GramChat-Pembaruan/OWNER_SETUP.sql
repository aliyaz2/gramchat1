-- Jalankan HANYA setelah akun owneraliyaz.id dibuat dan Anda sudah memastikan
-- akun tersebut benar-benar milik Anda. Jangan bagikan akses SQL Editor.
-- Script ini mempromosikan akun owneraliyaz.id menjadi Owner dan memberi centang hitam.

begin;
select set_config('gramchat.bypass','1',true);

update public.profiles
set app_role='owner',
    user_code='ALIYAZGRP',
    badge='black',
    verified=true,
    verification_color='black'
where username='owneraliyaz.id';

insert into public.badges(user_id,color,set_by,set_at)
select id,'black',id,now()
from public.profiles
where username='owneraliyaz.id'
on conflict(user_id) do update
set color='black',set_by=excluded.set_by,set_at=now();

select set_config('gramchat.bypass','0',true);
commit;

-- Verifikasi hasil:
select username,app_role,user_code,badge,verified
from public.profiles
where username='owneraliyaz.id';
