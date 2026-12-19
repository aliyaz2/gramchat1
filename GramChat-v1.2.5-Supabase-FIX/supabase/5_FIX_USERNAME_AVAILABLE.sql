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
