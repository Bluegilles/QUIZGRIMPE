-- Le Quiz de la Grimpe : un score exclu fait perdre les badges gagnés ce jour-là (Gilles, 28/12).
--
-- Quand la case « exclu » d'un score passe à vrai, on retire au joueur (même appareil) les badges
-- datés du jour du quiz ou du jour où il a joué (heure de Paris).
-- Les badges retirés sont gardés dans badges_retires_exclusion (pour pouvoir les remettre).
-- Un badge qu'il mérite autrement (avec ses autres scores) lui revient tout seul à sa prochaine visite,
-- car mes_badges() recalcule les badges sans les scores exclus.

create table if not exists public.badges_retires_exclusion (
  device     uuid not null,
  badge      text not null,
  le         date not null,
  vu         boolean not null,
  ajoute_le  timestamptz not null,
  score_id   bigint,
  retire_le  timestamptz not null default now()
);
alter table public.badges_retires_exclusion enable row level security;
revoke all on public.badges_retires_exclusion from anon, authenticated;

create or replace function public.retirer_badges_score_exclu() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  j date := (new.created_at at time zone 'Europe/Paris')::date;
begin
  with del as (
    delete from public.badges_obtenus b
    where b.device = new.device and b.le in (new.quiz, j)
    returning b.*)
  insert into public.badges_retires_exclusion (device, badge, le, vu, ajoute_le, score_id)
  select device, badge, le, vu, ajoute_le, new.id from del;
  return new;
end $$;
revoke all on function public.retirer_badges_score_exclu() from public, anon, authenticated;

drop trigger if exists exclu_retire_badges on public.scores;
create trigger exclu_retire_badges
  after update of exclu on public.scores
  for each row when (new.exclu and not old.exclu)
  execute function public.retirer_badges_score_exclu();

-- Pour vérifier : les badges retirés.
-- select * from public.badges_retires_exclusion order by retire_le desc;
