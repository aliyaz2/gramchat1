-- FIX USERNAME RPC - jalankan HANYA setelah tabel public.profiles tersedia.
do $$
begin
  if to_regclass('public.profiles') is null then
    raise exception 'Tabel public.profiles belum ada. Jalankan supabase/INSTALL_DATABASE.sql terlebih dahulu.';
  end if;
end $$;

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
notify pgrst, 'reload schema';

-- Tes signature yang dipakai aplikasi:
select public.username_available('tesusername123'::text) as username_available;
