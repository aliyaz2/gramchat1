-- GramChat username normalization and legacy alias migration.
-- Safe/additive: does not delete accounts or chat data. Run in Supabase SQL Editor.
begin;
do $$ begin
 if exists(select 1 from public.profiles where lower(username)='aliyazgochat.id') and exists(select 1 from public.profiles where lower(username)='gramchat.id') then
  raise exception 'Akun aliyazgochat.id dan gramchat.id sama-sama ada. Tidak ada data dihapus; tentukan akun yang dipertahankan.';
 end if;
end $$;
update public.profiles set username='gramchat.id' where lower(username)='aliyazgochat.id' and not exists(select 1 from public.profiles p2 where lower(p2.username)='gramchat.id' and p2.id<>profiles.id);
update auth.users u set email='gramchat.id@users.gramchat.id', raw_user_meta_data=coalesce(u.raw_user_meta_data,'{}'::jsonb)||jsonb_build_object('username','gramchat.id'), updated_at=now()
from public.profiles p where p.id=u.id and p.username='gramchat.id' and lower(u.email)='aliyazgochat.id@users.gramchat.id';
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
