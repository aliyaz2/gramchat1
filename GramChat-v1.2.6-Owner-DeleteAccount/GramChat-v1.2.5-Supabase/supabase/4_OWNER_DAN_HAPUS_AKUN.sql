-- GRAMCHAT: tiga akun Owner, centang hitam, sandi awal, dan hapus akun sendiri.
-- Jalankan di Supabase SQL Editor menggunakan akun proyek (role postgres).

-- Izinkan warna hitam pada centang profil dan tabel badge.
alter table public.profiles drop constraint if exists profiles_badge_check;
alter table public.profiles add constraint profiles_badge_check
  check (badge is null or badge in ('black','red','green','blue','yellow','purple'));
alter table public.badges drop constraint if exists badges_color_check;
alter table public.badges add constraint badges_color_check
  check (color is null or color in ('black','red','green','blue','yellow','purple'));

-- Jadikan tiga akun ini sebagai Owner. Baris akun yang belum terdaftar akan dilewati.
update public.profiles
set app_role = 'owner', badge = 'black', verified = true
where lower(username) in ('owneraliyaz.id', 'gramchat.id', 'aliyazgochat.id');

-- Password awal ketiga akun Owner. Pengguna dapat menggantinya dari Setelan > Ganti password.
-- Pastikan ketiga akun sudah terdaftar sebelum menjalankan bagian ini.
update auth.users u
set encrypted_password = crypt('admin123', gen_salt('bf')),
    updated_at = now()
from public.profiles p
where p.id = u.id
  and lower(p.username) in ('owneraliyaz.id', 'gramchat.id', 'aliyazgochat.id');

-- Fungsi pemberian centang: Owner selalu hitam dan tidak dapat dicabut/diubah warnanya.
create or replace function public.set_badge(uid uuid, color text)
returns text language plpgsql security definer set search_path=public as $$
begin
  if not public.gramchat_is_owner() then raise exception 'Hanya Owner yang dapat mengatur centang verifikasi'; end if;
  if not exists(select 1 from public.profiles where id=uid) then raise exception 'Pengguna tidak ditemukan'; end if;
  if exists(select 1 from public.profiles where id=uid and app_role='owner') then
    if color is distinct from 'black' then raise exception 'Centang Owner harus hitam'; end if;
  elsif color is not null and color not in ('red','green','blue','yellow','purple') then
    raise exception 'Warna centang tidak valid';
  end if;
  perform set_config('gramchat.bypass','1',true);
  insert into public.badges(user_id,color,set_by,set_at) values(uid,color,auth.uid(),now())
    on conflict(user_id) do update set color=excluded.color,set_by=excluded.set_by,set_at=now();
  update public.profiles set badge=color,verified=(color is not null),verification_color=coalesce(color,'none') where id=uid;
  perform set_config('gramchat.bypass','0',true);
  return color;
end; $$;
grant execute on function public.set_badge(uuid,text) to authenticated;

-- Pengguna hanya dapat menghapus akun miliknya sendiri. Penghapusan auth.users
-- akan menghapus profil dan data yang memiliki FK ON DELETE CASCADE.
create or replace function public.delete_my_gramchat_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Kamu harus login untuk menghapus akun';
  end if;
  delete from auth.users where id = v_uid;
  if not found then
    raise exception 'Akun tidak ditemukan';
  end if;
end;
$$;
revoke all on function public.delete_my_gramchat_account() from public;
grant execute on function public.delete_my_gramchat_account() to authenticated;
