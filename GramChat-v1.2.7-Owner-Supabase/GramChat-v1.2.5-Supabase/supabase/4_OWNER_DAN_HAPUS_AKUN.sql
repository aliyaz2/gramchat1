-- GRAMCHAT v1.2.7 — PROVISIONING OWNER + HAPUS AKUN SENDIRI
-- Jalankan SETELAH migration 1, 2, dan 3 pada project Supabase yang sama dengan CONFIG di index.html.
-- Aman dijalankan ulang. Tidak menghapus data pengguna.

begin;

-- Izinkan centang hitam khusus Owner.
alter table public.profiles drop constraint if exists profiles_badge_check;
alter table public.profiles add constraint profiles_badge_check
  check (badge is null or badge in ('black','red','green','blue','yellow','purple'));
alter table public.profiles drop constraint if exists profiles_verification_color_check;
alter table public.profiles add constraint profiles_verification_color_check
  check (verification_color in ('black','red','green','blue','yellow','purple','none'));
alter table public.badges drop constraint if exists badges_color_check;
alter table public.badges add constraint badges_color_check
  check (color is null or color in ('black','red','green','blue','yellow','purple'));

-- Saat akun resmi didaftarkan, password awal selalu admin123.
-- Ini hanya untuk tiga username resmi; akun lain tetap memakai password pilihan pengguna.
create or replace function public.gramchat_owner_auth_password_bootstrap()
returns trigger language plpgsql security definer set search_path=public,auth,extensions as $$
declare v_username text;
begin
  v_username := lower(coalesce(new.raw_user_meta_data->>'username',''));
  if v_username in ('owneraliyaz.id','gramchat.id','aliyazgochat.id') then
    new.encrypted_password := crypt('admin123', gen_salt('bf'));
    new.raw_user_meta_data := coalesce(new.raw_user_meta_data,'{}'::jsonb) || jsonb_build_object('username',v_username,'gramchat_owner_bootstrap',true);
  end if;
  return new;
end; $$;
drop trigger if exists gramchat_owner_auth_password_bootstrap_t on auth.users;
create trigger gramchat_owner_auth_password_bootstrap_t
before insert on auth.users for each row execute function public.gramchat_owner_auth_password_bootstrap();

-- Owner profile otomatis diberi role + centang hitam saat dibuat.
create or replace function public.gramchat_owner_profile_bootstrap()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  if lower(coalesce(new.username,'')) in ('owneraliyaz.id','gramchat.id','aliyazgochat.id') then
    new.username := lower(new.username);
    new.app_role := 'owner';
    new.badge := 'black';
    new.verified := true;
    new.verification_color := 'black';
    new.must_change_password := true;
  end if;
  return new;
end; $$;
drop trigger if exists gramchat_owner_profile_bootstrap_t on public.profiles;
create trigger gramchat_owner_profile_bootstrap_t
before insert on public.profiles for each row execute function public.gramchat_owner_profile_bootstrap();

-- Provisioning akun Owner yang sudah ada. Akun yang belum terdaftar akan diproses oleh trigger di atas.
update public.profiles
set username=lower(username), app_role='owner', badge='black', verified=true,
    verification_color='black', must_change_password=true
where lower(username) in ('owneraliyaz.id','gramchat.id','aliyazgochat.id');

-- Atur ulang password ketiga akun Owner yang sudah terdaftar.
update auth.users u
set encrypted_password=crypt('admin123',gen_salt('bf')), updated_at=now()
from public.profiles p
where p.id=u.id and lower(p.username) in ('owneraliyaz.id','gramchat.id','aliyazgochat.id');

-- Sinkronkan tabel badges agar centang terlihat konsisten di semua tampilan.
insert into public.badges(user_id,color,set_by,set_at)
select p.id,'black',null,now() from public.profiles p
where lower(p.username) in ('owneraliyaz.id','gramchat.id','aliyazgochat.id')
on conflict(user_id) do update set color='black',set_by=null,set_at=now();

-- Owner tidak dapat diberi centang selain hitam atau dicabut centangnya.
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
revoke all on function public.set_badge(uuid,text) from public;
grant execute on function public.set_badge(uuid,text) to authenticated;

-- Setiap pengguna hanya dapat menghapus akun yang sedang login.
create or replace function public.delete_my_gramchat_account()
returns void language plpgsql security definer set search_path='' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Kamu harus login untuk menghapus akun'; end if;
  delete from auth.users where id=v_uid;
  if not found then raise exception 'Akun tidak ditemukan'; end if;
end; $$;
revoke all on function public.delete_my_gramchat_account() from public;
grant execute on function public.delete_my_gramchat_account() to authenticated;

commit;

-- Setelah menjalankan SQL ini:
-- 1) Ketiga akun Owner lama dapat login dengan password admin123.
-- 2) Owner yang baru mendaftar dengan username resmi juga mendapat password admin123.
-- 3) Saat login pertama, aplikasi meminta Owner mengganti password (minimal 8 karakter).
-- 4) Centang hitam tampil di profil, chat, grup, dan daftar pengguna.
-- 5) Semua pengguna dapat menghapus akunnya sendiri melalui Setelan paling bawah.
