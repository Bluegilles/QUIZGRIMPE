-- 13/12 : formulaire de contact du site. Les joueurs peuvent écrire, seul Gilles lit (Table Editor > messages).
create table if not exists public.messages (
  id bigint generated always as identity primary key,
  cree_le timestamptz not null default now(),
  device text,
  pseudo text,
  langue text,
  email text check (email is null or char_length(email) <= 200),
  message text not null check (char_length(message) between 1 and 2000)
);
alter table public.messages enable row level security;
revoke all on public.messages from anon, authenticated;
grant insert on public.messages to anon;
create policy "envoi d'un message" on public.messages for insert to anon with check (true);
