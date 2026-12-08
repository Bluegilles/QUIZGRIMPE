-- Le Quiz de la Grimpe : « Mes défis » dans Mes scores (08/12). À lancer après 08_origine_defi.sql.
-- Un duel = un quiz joué par deux personnes, dont l'une a relevé le défi de l'autre.
-- releves : nombre de personnes différentes qui ont relevé tes défis.
-- gagnes / perdus / egalites : tous tes duels, ceux que tu as lancés et ceux que tu as relevés.
create or replace function public.mes_defis(moi uuid)
returns table (releves bigint, gagnes bigint, perdus bigint, egalites bigint)
language sql stable security definer set search_path = public as $$
  with moi_p as (select cle from public.joueurs where device = moi),
  lances as (   -- d'autres ont relevé mes défis
    select s.device, s.score as leur, m.score as mien
    from public.scores s
    join public.scores m on m.device = moi and m.quiz = s.quiz and not m.exclu
    where lower(trim(s.defi)) = (select cle from moi_p) and s.device <> moi and not s.exclu),
  releves as (  -- j'ai relevé le défi de quelqu'un
    select s.score as mien, c.score as leur
    from public.scores s
    join public.joueurs j on j.cle = lower(trim(s.defi))
    join public.scores c on c.device = j.device and c.quiz = s.quiz and not c.exclu
    where s.device = moi and s.defi is not null and not s.exclu and j.device <> moi),
  duels as (select mien, leur from lances union all select mien, leur from releves)
  select (select count(distinct device) from lances),
         count(*) filter (where mien > leur),
         count(*) filter (where mien < leur),
         count(*) filter (where mien = leur)
  from duels;
$$;
revoke all on function public.mes_defis(uuid) from public;
grant execute on function public.mes_defis(uuid) to anon;
