-- GRAMCHAT v1.2.6 — AUTOMATIC 24-HOUR SERVER CLEANUP
-- Additive migration only. Does not delete accounts, profiles, contacts, groups or existing user data.
-- Run this file in Supabase SQL Editor after the existing GramChat schema/upgrades.

begin;

-- Every new message gets a server-side expiry of 24 hours unless a shorter
-- disappearing-message expiry was explicitly supplied by the application.
alter table public.messages add column if not exists expires_at timestamptz;
update public.messages
set expires_at = coalesce(expires_at, created_at + interval '24 hours')
where expires_at is null;

create or replace function public.gramchat_set_message_expiry()
returns trigger language plpgsql set search_path=public as $$
begin
  if new.expires_at is null then
    new.expires_at := coalesce(new.created_at, now()) + interval '24 hours';
  end if;
  return new;
end $$;
drop trigger if exists gramchat_message_expiry_t on public.messages;
create trigger gramchat_message_expiry_t
before insert on public.messages
for each row execute function public.gramchat_set_message_expiry();

-- Message receipt: the client writes this only after the message and its media
-- have been saved to that user's IndexedDB.
create table if not exists public.gramchat_message_receipts(
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  local_saved_at timestamptz,
  backup_saved_at timestamptz,
  primary key(message_id,user_id)
);
alter table public.gramchat_message_receipts enable row level security;
drop policy if exists gramchat_receipts_self on public.gramchat_message_receipts;
create policy gramchat_receipts_self on public.gramchat_message_receipts
for all to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());

-- Call history receipt: each participant confirms local persistence before the
-- shared server row is eligible for deletion.
create table if not exists public.gramchat_call_receipts(
  call_id uuid not null references public.calls(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  local_saved_at timestamptz not null default now(),
  primary key(call_id,user_id)
);
alter table public.gramchat_call_receipts enable row level security;
drop policy if exists gramchat_call_receipts_self on public.gramchat_call_receipts;
create policy gramchat_call_receipts_self on public.gramchat_call_receipts
for all to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());

-- Keep user-scoped call-history deletion markers. These prevent a deleted item
-- from reappearing after a later sync, without deleting the other participant's history.
create table if not exists public.gramchat_hidden_call_history(
  user_id uuid not null references public.profiles(id) on delete cascade,
  call_id uuid not null references public.calls(id) on delete cascade,
  hidden_at timestamptz not null default now(),
  primary key(user_id,call_id)
);
alter table public.gramchat_hidden_call_history enable row level security;
drop policy if exists gramchat_hidden_calls_select_self on public.gramchat_hidden_call_history;
create policy gramchat_hidden_calls_select_self on public.gramchat_hidden_call_history for select to authenticated using(user_id=auth.uid());
drop policy if exists gramchat_hidden_calls_insert_self on public.gramchat_hidden_call_history;
create policy gramchat_hidden_calls_insert_self on public.gramchat_hidden_call_history for insert to authenticated with check(user_id=auth.uid());
drop policy if exists gramchat_hidden_calls_delete_self on public.gramchat_hidden_call_history;
create policy gramchat_hidden_calls_delete_self on public.gramchat_hidden_call_history for delete to authenticated using(user_id=auth.uid());

create index if not exists gramchat_messages_expiry_idx on public.messages(expires_at);
create index if not exists gramchat_calls_created_idx on public.calls(created_at);
create index if not exists gramchat_statuses_expiry_idx on public.statuses(expires_at);

commit;

-- IMPORTANT:
-- Deploy supabase/functions/gramchat-purge-expired and configure the Cron job
-- using the exact instructions in README_AUTOMATIC_CLEANUP.md.
-- The Edge Function deletes Storage objects through the Storage API (not by
-- directly deleting storage.objects rows). It waits for local-save receipts
-- before removing messages/media and calls.
