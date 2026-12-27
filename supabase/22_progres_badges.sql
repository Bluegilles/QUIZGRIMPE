-- 27/12 (Gilles) : « Mes badges » montre, à la suite des badges gagnés, 5 badges gagnables bientôt.
-- Pour un appareil : nombre de quiz joués, quiz joués cette semaine (à temps), quiz des jours précédents joués.
-- Lecture seule ; ne renvoie rien sur les autres joueurs.
create or replace function public.mes_progres2(moi uuid)
returns table(parties int, semaine int, archives int)
language sql stable security definer
set search_path = public
as $$
  with s as (
    select quiz, jour,
           (jour is null or jour = quiz or (extract(isodow from quiz) = 5 and jour - quiz between 0 and 2)) as a_temps
    from scores where device = moi and not exclu),
  auj as (select (now() at time zone 'Europe/Paris')::date as d)
  select
    (select count(*)::int from s),
    (select count(distinct quiz)::int from s, auj
      where a_temps and date_trunc('week', quiz) = date_trunc('week', auj.d) and extract(isodow from quiz) between 1 and 5),
    (select count(*)::int from s where not a_temps);
$$;

revoke all on function public.mes_progres2(uuid) from public;
grant execute on function public.mes_progres2(uuid) to anon, authenticated;
