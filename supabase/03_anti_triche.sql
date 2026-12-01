-- Le Quiz de la Grimpe : anti-triche (01/12).
-- À coller une fois dans Supabase : SQL Editor → New query → Run.
-- 1. Case « exclu » : cochée dans Table Editor, le score sort des classements (on garde la trace).
-- 2. Durée de la partie, en secondes.
-- 3. Un seul score par pseudo et par quiz : seule la première partie compte.
-- 4. Pseudos uniques : chaque pseudo appartient à un seul appareil (le premier arrivé).

alter table public.scores add column if not exists exclu boolean not null default false;
alter table public.scores add column if not exists duree int check (duree between 0 and 36000);

-- Les doublons déjà présents (même pseudo, même quiz) : on garde la première partie, on exclut les suivantes.
update public.scores s set exclu = true
where not s.exclu and exists (
  select 1 from public.scores t
  where lower(trim(t.pseudo)) = lower(trim(s.pseudo)) and t.quiz = s.quiz
    and not t.exclu and (t.created_at, t.id) < (s.created_at, s.id));

create unique index if not exists scores_pseudo_quiz
  on public.scores (lower(trim(pseudo)), quiz) where not exclu;

-- Les joueurs ne peuvent envoyer que ces colonnes (pas « exclu »).
revoke insert on public.scores from anon;
grant insert (device, pseudo, quiz, jour, score, duree) on public.scores to anon;

-- Pseudos réservés : un par appareil, jamais deux fois le même.
create table if not exists public.joueurs (
  device  uuid primary key,
  pseudo  text not null check (char_length(trim(pseudo)) between 1 and 30),
  cle     text generated always as (lower(trim(pseudo))) stored unique,
  cree_le timestamptz not null default now()
);
alter table public.joueurs enable row level security;
revoke all on public.joueurs from anon, authenticated;

-- On y met les joueurs existants. Si deux appareils avaient le même pseudo, le premier arrivé le garde
-- (l'autre devra en choisir un nouveau à sa prochaine visite).
with d as (
  select device, (array_agg(pseudo order by created_at desc))[1] as pseudo, min(created_at) as debut
  from public.scores group by device)
insert into public.joueurs (device, pseudo)
select distinct on (lower(trim(pseudo))) device, trim(pseudo) from d
order by lower(trim(pseudo)), debut
on conflict do nothing;

-- Le site demande un pseudo : oui s'il est libre (ou déjà à cet appareil), non s'il est pris.
create or replace function public.prendre_pseudo(p text, moi uuid)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if moi is null or p is null or char_length(trim(p)) not between 1 and 30 then return false; end if;
  if exists (select 1 from public.joueurs where cle = lower(trim(p)) and device <> moi) then return false; end if;
  insert into public.joueurs (device, pseudo) values (moi, trim(p))
    on conflict (device) do update set pseudo = excluded.pseudo;
  return true;
exception when unique_violation then return false;
end $$;
revoke all on function public.prendre_pseudo(text, uuid) from public;
grant execute on function public.prendre_pseudo(text, uuid) to anon;

-- Le classement ignore les scores exclus.
create or replace function public.classement(debut date, fin date, moi uuid default null)
returns table (rang bigint, pseudo text, points bigint, parties bigint, est_moi boolean)
language sql stable security definer set search_path = public as $$
  select rank() over (order by sum(s.score) desc)          as rang,
         (array_agg(s.pseudo order by s.created_at desc))[1] as pseudo,
         sum(s.score)::bigint                                as points,
         count(*)                                            as parties,
         coalesce(s.device = moi, false)                     as est_moi
  from public.scores s
  where s.quiz between debut and fin and not s.exclu
  group by s.device
  order by points desc, min(s.created_at);
$$;
revoke all on function public.classement(date, date, uuid) from public;
grant execute on function public.classement(date, date, uuid) to anon;

notify pgrst, 'reload schema';

-- Pour vérifier : les scores exclus.
select pseudo, quiz, score, duree, created_at from public.scores where exclu order by created_at desc;
