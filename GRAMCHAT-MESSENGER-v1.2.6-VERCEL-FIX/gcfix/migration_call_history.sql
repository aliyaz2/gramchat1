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
