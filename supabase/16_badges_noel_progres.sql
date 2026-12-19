-- Le Quiz de la Grimpe : 24 nouveaux badges (19/12/2026, validés par Gilles), n° 81 à 104 de la planche.
-- + Zorro (20 défis gagnés) et Maître d'armes (50), n° 105 et 106 (19/12, Gilles). Défis comptés comme Cyrano.
-- 1. calcul_badges_suite() : le calcul des 24 badges.
-- 2. mes_badges : les ajoute ; l'ancien site ne les marque pas « vus » (il ne sait pas les montrer).
-- 3. classement : les exclut du « badge le plus rare » tant que la refonte n'est pas en ligne (temporaire).
--
-- Comme pour les autres badges : classements à partir du lancement (07/12/2026),
-- badges de journée et de semaine donnés une fois la journée ou la semaine terminée (heure de Paris).

-- 1. LES 24 BADGES
create or replace function public.calcul_badges_suite()
returns table (device uuid, badge text, le date)
language sql stable security definer set search_path = public as $$
with
auj as (select (now() at time zone 'Europe/Paris')::date as d),
lanc as (select date '2026-12-07' as d),
s as (
  select s.device, s.quiz, s.score,
         (s.jour is null or s.jour = s.quiz
           or (extract(isodow from s.quiz) = 5 and s.jour - s.quiz between 0 and 2)) as a_temps
  from public.scores s where not s.exclu),
sd as (
  select device, quiz, sum(score)::int as score,
         quiz - (extract(isodow from quiz)::int - 1) as lundi
  from s group by device, quiz),

-- CLASSEMENT DU JOUR (journées terminées, depuis le lancement)
jr as (
  select device, quiz, score, lundi,
         rank() over (partition by quiz order by score desc) as r,
         avg(score) over (partition by quiz) as moy
  from sd where quiz >= (select d from lanc) and quiz < (select d from auj)),
b_jour as (
  -- Centurion : top 100 du jour
  select device, 'centurion', min(quiz) from jr where r <= 100 group by device
  union all
  -- Au-dessus du lot : plus que la moyenne du jour, 5 fois
  select device, 'au_dessus_du_lot', (array_agg(quiz order by quiz))[5] from jr where score > moy
   group by device having count(*) >= 5),

-- CLASSEMENT DE LA SEMAINE (semaines terminées, depuis le lancement)
sem as (
  select device, lundi, sum(score)::int as pts,
         rank() over (partition by lundi order by sum(score) desc) as r,
         count(*) over (partition by lundi) as nb
  from sd where quiz >= (select d from lanc)
  group by device, lundi
  having lundi + 6 < (select d from auj)),
jl as (select device, quiz as lundi, rank() over (partition by quiz order by score desc) as rang_lundi
       from sd where extract(isodow from quiz) = 1 and quiz >= (select d from lanc)),
-- semaine précédente jouée juste avant (sinon null)
semp as (
  select sem.*,
         case when lag(lundi) over w = lundi - 7 then lag(pts) over w end as pts_avant,
         case when lag(lundi) over w = lundi - 7 then lag(r) over w end   as r_avant,
         max(pts) over (partition by device order by lundi rows between unbounded preceding and 1 preceding) as record_avant,
         count(*) over (partition by device order by lundi rows between unbounded preceding and 1 preceding) as nb_avant
  from sem window w as (partition by device order by lundi)),
-- séries de semaines gagnées et de progrès (semaines consécutives)
vic as (select device, lundi, (lundi - date '2024-01-01') / 7 - row_number() over (partition by device order by lundi) as g from sem where r = 1),
vicn as (select device, lundi, row_number() over (partition by device, g order by lundi) as n from vic),
vtot as (select device, lundi, row_number() over (partition by device order by lundi) as n from sem where r = 1),
pp as (select device, lundi, (lundi - date '2024-01-01') / 7 - row_number() over (partition by device order by lundi) as g from semp where pts > pts_avant),
ppn as (select device, lundi, row_number() over (partition by device, g order by lundi) as n from pp),
pr as (select device, lundi, (lundi - date '2024-01-01') / 7 - row_number() over (partition by device order by lundi) as g from semp where r < r_avant),
prn as (select device, lundi, row_number() over (partition by device, g order by lundi) as n from pr),
prem as (select device, min(lundi) as lundi from sd group by device),
b_sem as (
  select device, 'three_peat', min(lundi) + 6 from vicn where n = 3 group by device
  union all
  select device, 'regne', min(lundi) + 6 from vicn where n = 4 group by device
  union all
  select device, 'dynastie', min(lundi) + 6 from vicn where n = 5 group by device
  union all
  select device, 'triple', lundi + 6 from vtot where n = 3
  union all
  select device, 'carre_as', lundi + 6 from vtot where n = 4
  union all
  select device, 'cinq_etoiles', lundi + 6 from vtot where n = 5
  union all
  select device, 'dans_le_wagon', min(lundi) + 6 from sem where r <= 100 group by device
  union all
  select device, 'bonne_moitie', min(lundi) + 6 from sem where r * 2 <= nb group by device
  union all
  select device, 'en_progres', min(lundi) + 6 from semp where pts > pts_avant group by device
  union all
  select device, 'crescendo', min(lundi) + 6 from ppn where n = 3 group by device
  union all
  select device, 'courbe_ascendante', min(lundi) + 6 from prn where n = 3 group by device
  union all
  select device, 'record_perso', min(lundi) + 6 from semp where nb_avant >= 2 and pts > record_avant group by device
  union all
  select sem.device, 'remontada', min(sem.lundi) + 6 from sem
   join jl on jl.device = sem.device and jl.lundi = sem.lundi
   where sem.r <= jl.rang_lundi - 50 group by sem.device
  union all
  select sem.device, 'espoir', sem.lundi + 6 from sem
   join prem on prem.device = sem.device and prem.lundi = sem.lundi
   where sem.r <= 100),

-- CLASSEMENT DEPUIS LE DÉBUT, chaque dimanche soir (comme Champions League et Titulaire)
dim as (select generate_series(date '2026-11-01', (select d from auj) - 1, interval '7 day')::date as w),
cum as (
  select w, device, rank() over (partition by w order by sum(score) desc) as r
  from dim join sd on sd.quiz <= dim.w
  group by w, device),
b_cum as (
  select device, 'europa_league', min(w) from cum where r <= 50 and w >= date '2026-12-13' group by device
  union all
  select device, 'conference_league', min(w) from cum where r <= 100 and w >= date '2026-12-13' group by device
  union all
  select device, 'centre_formation', min(w) from cum where r <= 200 and w >= date '2026-12-13' group by device
  union all
  -- Ascenseur : gagner 100 places en une semaine (il faut être classé le dimanche d'avant)
  select a.device, 'ascenseur', min(a.w) from cum a join cum b on b.device = a.device and b.w = a.w - 7
   where a.w >= date '2026-12-20' and a.r <= b.r - 100 group by a.device),

-- SCORE ET HABITUDES
noel as (
  select y, n - greatest(extract(isodow from n)::int - 5, 0) as ref
  from (select y, make_date(y, 12, 25) as n from generate_series(2026, extract(year from (select d from auj))::int) y) x),
semn as (select y, ref - (extract(isodow from ref)::int - 1) as lundi from noel),
b_sc as (
  select device, 'premier_pas', min(quiz) from sd group by device
  union all
  select device, 'demi_boss', min(quiz) from sd where score > 500 group by device
  union all
  select device, 'metro_boulot_quiz', (array_agg(lundi order by lundi))[4] + 4 from (
    select device, lundi from sd where extract(isodow from quiz) between 1 and 5
    group by device, lundi having count(distinct quiz) = 5) x
   group by device having count(*) >= 4
  union all
  select s.device, 'calendrier_avent', min(semn.lundi) + 4 from s join semn on s.quiz between semn.lundi and semn.lundi + 4
   where s.a_temps group by s.device, semn.lundi having count(distinct s.quiz) = 5),

-- DÉFIS (même calcul que Cyrano dans calcul_badges_plus)
sx as (select s.device, s.quiz, s.score, s.created_at, s.defi from public.scores s where not s.exclu),
dj as (
  select s.device as joueur, j.device as lanceur, s.quiz, s.score as son_score, s.created_at
  from sx s join public.joueurs j on j.cle = lower(trim(s.defi))
  where s.defi is not null and j.device <> s.device),
duel as (
  select dj.joueur as device, dj.quiz, dj.created_at as t, dj.son_score as mien, l.score as leur
  from dj join sd l on l.device = dj.lanceur and l.quiz = dj.quiz
  union all
  select dj.lanceur, dj.quiz, dj.created_at, l.score, dj.son_score
  from dj join sd l on l.device = dj.lanceur and l.quiz = dj.quiz),
b_defi as (
  select device, 'zorro', (array_agg(quiz order by t))[20] from duel where mien > leur group by device having count(*) >= 20
  union all
  select device, 'maitre_armes', (array_agg(quiz order by t))[50] from duel where mien > leur group by device having count(*) >= 50)

select * from b_jour
union all select * from b_defi
union all select * from b_sem
union all select * from b_cum
union all select * from b_sc
$$;
revoke all on function public.calcul_badges_suite() from public;

-- 2. MES BADGES
create or replace function public.mes_badges(moi uuid, tout boolean default false)
returns table (badge text, le date, nouveau boolean, detenteurs bigint, joueurs bigint)
language plpgsql security definer set search_path = public as $function$
#variable_conflict use_column
begin
  if moi is null then return; end if;
  insert into public.badges_obtenus (device, badge, le)
    select c.device, c.badge, c.le from public.calcul_badges() c
    on conflict do nothing;
  insert into public.badges_obtenus (device, badge, le)
    select c.device, c.badge, c.le from public.calcul_badges_plus() c where c.device is not null
    on conflict do nothing;
  insert into public.badges_obtenus (device, badge, le)
    select c.device, c.badge, c.le from public.calcul_badges_suite() c where c.device is not null
    on conflict do nothing;
  insert into public.badges_obtenus (device, badge, le)
    select c.device, c.badge, c.le from public.calcul_badges_plus() c
    where c.device is not null and c.badge in ('collectionneur', 'vitrine_pleine')
    on conflict do nothing;
  return query
    with tot as (select count(distinct s.device) as n from public.scores s where not s.exclu),
    rar as (select b.badge, count(*) as n from public.badges_obtenus b group by b.badge)
    select b.badge, b.le, not b.vu, r.n, t.n
    from public.badges_obtenus b join rar r on r.badge = b.badge cross join tot t
    where b.device = moi
    order by b.le, b.badge;
  update public.badges_obtenus b set vu = true where b.device = moi and not b.vu
    and (tout or b.badge not in ('valeur_sure','indeboulonnable','cyrano','highlander','photo_finish','monte_cristo','david',
      'collectionneur','vitrine_pleine','pere_noel','bonne_resolution','bougie','introuvable','jackpot','contemplatif',
      'abonne','habitue','pilier','meuble','jour_sans','phenix','sociable',
      'calendrier_avent','three_peat','regne','dynastie','triple','carre_as','cinq_etoiles',
      'europa_league','conference_league','centre_formation','dans_le_wagon','bonne_moitie','au_dessus_du_lot','ascenseur',
      'en_progres','crescendo','courbe_ascendante','premier_pas','centurion','demi_boss','record_perso','remontada',
      'metro_boulot_quiz','espoir','zorro','maitre_armes'));
end $function$;
revoke all on function public.mes_badges(uuid, boolean) from public;
grant execute on function public.mes_badges(uuid, boolean) to anon, authenticated;

-- 3. CLASSEMENT (temporaire) : les 22 + 24 badges inconnus du site en ligne.
-- À la mise en ligne de la refonte : retirer la ligne « and b.badge not in (...) » (voir 15_...TEMPORAIRE.md).
create or replace function public.classement(debut date, fin date, moi uuid default null)
returns table (rang bigint, pseudo text, points bigint, parties bigint, est_moi boolean, badge text)
language sql stable security definer set search_path = public as $function$
  with c as (
    select s.device,
           rank() over (order by sum(s.score) desc)            as rang,
           (array_agg(s.pseudo order by s.created_at desc))[1] as pseudo,
           sum(s.score)::bigint                                as points,
           count(*)                                            as parties,
           coalesce(s.device = moi, false)                     as est_moi,
           min(s.created_at)                                   as premier
    from public.scores s
    where s.quiz between debut and fin and not s.exclu
    group by s.device),
  rar as (select b.badge, count(*) as n from public.badges_obtenus b group by b.badge),
  rare as (
    select distinct on (b.device) b.device, b.badge
    from public.badges_obtenus b join rar on rar.badge = b.badge
    where b.device in (select device from c)
      -- 16/12/2026 et 19/12/2026 (temporaire) : badges de la refonte, pas encore connus du site en ligne. A retirer a la mise en ligne de la refonte.
      and b.badge not in ('abonne','bonne_resolution','bougie','collectionneur','contemplatif','cyrano','david','habitue','highlander','indeboulonnable','introuvable','jackpot','jour_sans','meuble','monte_cristo','pere_noel','phenix','photo_finish','pilier','sociable','valeur_sure','vitrine_pleine',
        'calendrier_avent','three_peat','regne','dynastie','triple','carre_as','cinq_etoiles','europa_league','conference_league','centre_formation','dans_le_wagon','bonne_moitie','au_dessus_du_lot','ascenseur','en_progres','crescendo','courbe_ascendante','premier_pas','centurion','demi_boss','record_perso','remontada','metro_boulot_quiz','espoir','zorro','maitre_armes')
    order by b.device, rar.n, b.le, b.badge)
  select c.rang, c.pseudo, c.points, c.parties, c.est_moi, rare.badge
  from c left join rare on rare.device = c.device
  order by c.points desc, c.premier;
$function$;

notify pgrst, 'reload schema';
