-- GRAMCHAT MESSENGER v1.2.5 — UPGRADE DATABASE EXISTING
-- Jalankan pada project Supabase lama yang sudah memiliki schema.sql dasar.
-- Tidak menghapus tabel atau data pengguna.

-- GramChat Messenger v1.2.5 additive migration. Safe to run after the existing schema.sql.
-- Does not drop or rename existing tables, policies, or data.
alter table public.profiles add column if not exists app_role text not null default 'user' check (app_role in ('owner','admin','user'));
alter table public.profiles add column if not exists verification_color text not null default 'none' check (verification_color in ('red','green','blue','yellow','purple','none'));
alter table public.profiles add column if not exists must_change_password boolean not null default false;

create or replace function public.gramchat_is_staff() returns boolean
language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.profiles p where p.id=auth.uid() and p.app_role in ('owner','admin'))
$$;
create or replace function public.gramchat_is_owner() returns boolean
language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.profiles p where p.id=auth.uid() and p.app_role='owner')
$$;

create or replace function public.gramchat_profiles_guard() returns trigger
language plpgsql security definer set search_path=public as $$
begin
 if auth.uid() is not null and auth.uid()=old.id then
   if new.app_role is distinct from old.app_role or new.verification_color is distinct from old.verification_color or new.verified is distinct from old.verified then
     raise exception 'Role dan verifikasi hanya dapat diubah oleh Owner/Admin melalui backend';
   end if;
 end if;
 if auth.uid() is not null and not public.gramchat_is_owner() and old.app_role='owner' then
   raise exception 'Hanya Owner yang dapat mengubah akun Owner';
 end if;
 return new;
end $$;
drop trigger if exists gramchat_profiles_guard_t on public.profiles;
create trigger gramchat_profiles_guard_t before update on public.profiles for each row execute function public.gramchat_profiles_guard();

create table if not exists public.gramchat_admin_permissions(
 admin_id uuid not null references public.profiles(id) on delete cascade,
 permission text not null, granted_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), primary key(admin_id,permission));
alter table public.gramchat_admin_permissions enable row level security;
drop policy if exists gramchat_admin_permissions_read on public.gramchat_admin_permissions;
create policy gramchat_admin_permissions_read on public.gramchat_admin_permissions for select to authenticated using (public.gramchat_is_owner() or admin_id=auth.uid());
drop policy if exists gramchat_admin_permissions_owner_write on public.gramchat_admin_permissions;
create policy gramchat_admin_permissions_owner_write on public.gramchat_admin_permissions for all to authenticated using (public.gramchat_is_owner()) with check (public.gramchat_is_owner());

create table if not exists public.gramchat_invites(
 id uuid primary key default gen_random_uuid(), token_hash text unique not null, invite_type text not null check(invite_type in ('contact','group','community','channel','channel_admin','app_admin')), target_id text, created_by uuid not null references public.profiles(id), expires_at timestamptz, max_uses integer not null default 1, uses integer not null default 0, revoked_at timestamptz, created_at timestamptz not null default now());
alter table public.gramchat_invites enable row level security;
drop policy if exists gramchat_invites_owner_read on public.gramchat_invites;
create policy gramchat_invites_owner_read on public.gramchat_invites for select to authenticated using (public.gramchat_is_owner() or created_by=auth.uid());
drop policy if exists gramchat_invites_owner_write on public.gramchat_invites;
create policy gramchat_invites_owner_write on public.gramchat_invites for all to authenticated using (public.gramchat_is_owner()) with check (public.gramchat_is_owner());

create table if not exists public.gramchat_message_receipts(
 message_id uuid not null references public.messages(id) on delete cascade, user_id uuid not null references public.profiles(id) on delete cascade,
 local_saved_at timestamptz, backup_saved_at timestamptz, primary key(message_id,user_id));
alter table public.gramchat_message_receipts enable row level security;
drop policy if exists gramchat_receipts_self on public.gramchat_message_receipts;
create policy gramchat_receipts_self on public.gramchat_message_receipts for all to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());

-- IMPORTANT: Do not schedule deletion until every required recipient has a local_saved_at
-- or backup_saved_at receipt. This migration intentionally does not enable deletion jobs.

-- Profile layout support
alter table public.profiles add column if not exists display_name text not null default '';

-- GramChat Account Ban System: server time is authoritative; temporary bans expire automatically.
create table if not exists public.gramchat_account_bans (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete cascade,
 reason text not null default '',
 started_at timestamptz not null default now(),
 ends_at timestamptz,
 permanent boolean not null default false,
 issued_by uuid not null references public.profiles(id),
 revoked_at timestamptz,
 revoked_by uuid references public.profiles(id),
 created_at timestamptz not null default now()
);
create index if not exists gramchat_account_bans_active_idx on public.gramchat_account_bans(user_id, ends_at) where revoked_at is null;
alter table public.gramchat_account_bans enable row level security;
drop policy if exists gramchat_bans_staff_read on public.gramchat_account_bans;
create policy gramchat_bans_staff_read on public.gramchat_account_bans for select to authenticated using (public.gramchat_is_staff());

create or replace function public.gramchat_my_ban()
returns jsonb language sql stable security definer set search_path=public as $$
 select coalesce((select jsonb_build_object('active',true,'reason',b.reason,'started_at',b.started_at,'ends_at',b.ends_at,'permanent',b.permanent)
 from public.gramchat_account_bans b where b.user_id=auth.uid() and b.revoked_at is null
 and (b.permanent or b.ends_at is null or b.ends_at>now()) order by b.created_at desc limit 1),
 jsonb_build_object('active',false))
$$;
revoke all on function public.gramchat_my_ban() from public;
grant execute on function public.gramchat_my_ban() to authenticated;

create or replace function public.gramchat_set_ban(p_user uuid, p_hours integer, p_reason text default '')
returns uuid language plpgsql security definer set search_path=public as $$
declare v_role text; v_id uuid;
begin
 select app_role into v_role from public.profiles where id=auth.uid();
 if v_role not in ('owner','admin') then raise exception 'Tidak memiliki izin administrasi'; end if;
 if v_role='admin' and not exists(select 1 from public.gramchat_admin_permissions where admin_id=auth.uid() and permission='ban_users') then raise exception 'Izin ban_users belum diberikan Owner'; end if;
 if p_user is null or p_user=auth.uid() then raise exception 'Target tidak valid'; end if;
 if exists(select 1 from public.profiles where id=p_user and app_role='owner') then raise exception 'Akun Owner tidak dapat diblokir'; end if;
 if p_hours is not null and (p_hours<1 or p_hours>8760) then raise exception 'Durasi harus 1 sampai 8760 jam, atau NULL untuk permanen'; end if;
 insert into public.gramchat_account_bans(user_id,reason,ends_at,permanent,issued_by)
 values(p_user,coalesce(p_reason,''),case when p_hours is null then null else now()+make_interval(hours=>p_hours) end,p_hours is null,auth.uid()) returning id into v_id;
 return v_id;
end $$;
revoke all on function public.gramchat_set_ban(uuid,integer,text) from public;
grant execute on function public.gramchat_set_ban(uuid,integer,text) to authenticated;

create or replace function public.gramchat_revoke_ban(p_ban uuid)
returns boolean language plpgsql security definer set search_path=public as $$
declare v_role text;
begin
 select app_role into v_role from public.profiles where id=auth.uid();
 if v_role not in ('owner','admin') then raise exception 'Tidak memiliki izin administrasi'; end if;
 if v_role='admin' and not exists(select 1 from public.gramchat_admin_permissions where admin_id=auth.uid() and permission='ban_users') then raise exception 'Izin ban_users belum diberikan Owner'; end if;
 update public.gramchat_account_bans set revoked_at=now(),revoked_by=auth.uid() where id=p_ban and revoked_at is null;
 return found;
end $$;
revoke all on function public.gramchat_revoke_ban(uuid) from public;
grant execute on function public.gramchat_revoke_ban(uuid) to authenticated;

create or replace function public.gramchat_account_active()
returns boolean language sql stable security definer set search_path=public as $$
 select not exists(select 1 from public.gramchat_account_bans b where b.user_id=auth.uid() and b.revoked_at is null and (b.permanent or b.ends_at is null or b.ends_at>now()))
$$;
revoke all on function public.gramchat_account_active() from public;
grant execute on function public.gramchat_account_active() to authenticated;

-- Restrictive RLS policies make active bans deny normal table access even with an existing session.
-- Policies are additive and do not replace the project's existing row-ownership policies.
do $$ declare t text; begin
 foreach t in array array['profiles','wa_numbers','contacts','blocks','groups','group_members','messages','reactions','hidden_chats','statuses','status_views','calls','notifications','message_reads','hidden_msgs','scheduled'] loop
   if to_regclass('public.'||t) is not null then
     execute format('drop policy if exists gramchat_ban_gate on public.%I',t);
     execute format('create policy gramchat_ban_gate on public.%I as restrictive for all to authenticated using (public.gramchat_account_active()) with check (public.gramchat_account_active())',t);
   end if;
 end loop;
end $$;

drop policy if exists gramchat_calls_delete_self on public.calls;
create policy gramchat_calls_delete_self on public.calls for delete to authenticated using (caller=auth.uid() or callee=auth.uid());

-- USERNAME NORMALIZATION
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

-- PER-USER CALL HISTORY
-- Hapus riwayat panggilan per pengguna (tidak menghapus rekaman bersama).
begin;
create table if not exists public.gramchat_hidden_call_history (
 user_id uuid not null references auth.users(id) on delete cascade,
 call_id uuid not null references public.calls(id) on delete cascade,
 hidden_at timestamptz not null default now(),
 primary key(user_id,call_id)
);
alter table public.gramchat_hidden_call_history enable row level security;
drop policy if exists gramchat_hidden_calls_select_self on public.gramchat_hidden_call_history;
create policy gramchat_hidden_calls_select_self on public.gramchat_hidden_call_history for select to authenticated using (user_id=auth.uid());
drop policy if exists gramchat_hidden_calls_insert_self on public.gramchat_hidden_call_history;
create policy gramchat_hidden_calls_insert_self on public.gramchat_hidden_call_history for insert to authenticated with check (user_id=auth.uid());
drop policy if exists gramchat_hidden_calls_delete_self on public.gramchat_hidden_call_history;
create policy gramchat_hidden_calls_delete_self on public.gramchat_hidden_call_history for delete to authenticated using (user_id=auth.uid());
commit;


-- Refresh PostgREST schema cache after installing the username RPC.
notify pgrst, 'reload schema';
