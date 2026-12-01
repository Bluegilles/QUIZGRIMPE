-- Le Quiz de la Grimpe : anti-triche (01/12).
-- À coller une fois dans Supabase : SQL Editor → New query → Run.
-- 1. Case « exclu » : cochée dans Table Editor, le score sort des classements (on garde la trace).
-- 2. Durée de la partie, en secondes.
-- 3. Un seul score par pseudo et par quiz : seule la première partie compte.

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
