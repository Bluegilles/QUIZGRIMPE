-- Le Quiz de la Grimpe : refuser les scores d'un quiz qui n'a encore commencé nulle part sur Terre (07/12).
-- À coller une fois dans Supabase : SQL Editor → New query → Run.
-- Le premier endroit à passer minuit est Kiritimati (UTC+14) : 11 h à Paris la veille, en hiver.
-- Les joueurs du Japon ou d'Australie ne sont jamais bloqués ; seul un téléphone avancé de plus d'un jour l'est.

create or replace function public.refuser_quiz_futur() returns trigger
language plpgsql as $$
begin
  if new.quiz > (now() at time zone 'Pacific/Kiritimati')::date then
    raise exception 'quiz_pas_encore_ouvert';
  end if;
  return new;
end $$;

drop trigger if exists quiz_futur on public.scores;
create trigger quiz_futur before insert on public.scores
  for each row execute function public.refuser_quiz_futur();

-- Pour vérifier : le dernier quiz ouvert quelque part sur Terre.
select (now() at time zone 'Pacific/Kiritimati')::date as dernier_quiz_ouvert;
