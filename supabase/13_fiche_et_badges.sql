-- Le Quiz de la Grimpe : fiche joueur et 22 nouveaux badges (13/12).
-- 1. fiche_joueur(p) : la fiche d'un joueur du classement (sans jamais renvoyer son appareil).
-- 2. calcul_badges_plus() : les 22 nouveaux badges (n° 59 à 80 de la planche).
-- 3. mes_badges(moi) : ajoute aussi les nouveaux badges.

-- 1. FICHE JOUEUR
create or replace function public.fiche_joueur(p text)
returns jsonb
language sql stable security definer set search_path = public as $$
  with d as (
    select coalesce(
      (select j.device from public.joueurs j where j.cle = lower(trim(p))),
      (select s.device from public.scores s where lower(trim(s.pseudo)) = lower(trim(p)) and not s.exclu order by s.created_at desc limit 1)
    ) as device),
  sd as (
    select s.quiz, sum(s.score)::int as score
    from public.scores s, d where s.device = d.device and not s.exclu
    group by s.quiz),
  tot as (select count(distinct s.device) as n from public.scores s where not s.exclu),
  rar as (select b.badge, count(*) as n from public.badges_obtenus b group by b.badge),
  bd as (
    select b.badge, b.le, r.n from public.badges_obtenus b join rar r on r.badge = b.badge, d
    where b.device = d.device)
  select case when (select device from d) is null or not exists (select 1 from sd) then null else jsonb_build_object(
    'pseudo', coalesce((select j.pseudo from public.joueurs j, d where j.device = d.device),
                       (select s.pseudo from public.scores s, d where s.device = d.device order by s.created_at desc limit 1)),
    'joues', (select count(*) from sd),
    'moyenne', (select round(avg(score))::int from sd),
    'meilleur', (select max(score) from sd),
    'serie', (select m.serie from d, public.mes_progres(d.device) m),
    'joueurs', (select n from tot),
    'badges', coalesce((select jsonb_agg(jsonb_build_object('id', badge, 'le', le, 'n', n) order by n, le, badge) from bd), '[]'::jsonb),
    'derniers', coalesce((select jsonb_agg(jsonb_build_object('quiz', quiz, 'score', score) order by quiz)
                          from (select * from sd order by quiz desc limit 10) x), '[]'::jsonb)
  ) end;
$$;
revoke all on function public.fiche_joueur(text) from public;
grant execute on function public.fiche_joueur(text) to anon, authenticated;

-- 2. LES 22 NOUVEAUX BADGES
create or replace function public.calcul_badges_plus()
returns table (device uuid, badge text, le date)
language sql stable security definer set search_path = public as $$
with
auj as (select (now() at time zone 'Europe/Paris')::date as d),
lanc as (select date '2026-12-07' as d),
s as (
  select s.id, s.device, s.quiz, s.jour, s.score, s.duree, s.created_at, s.defi,
         (s.created_at at time zone 'Europe/Paris') as loc,
         (s.jour is null or s.jour = s.quiz
           or (extract(isodow from s.quiz) = 5 and s.jour - s.quiz between 0 and 2)) as a_temps
  from public.scores s where not s.exclu),
qi as (select q, ((q - date '2024-01-01') / 7) * 5 + extract(isodow from q)::int - 1 as i from (select distinct quiz as q from s) x),
sd as (
  select s.device, s.quiz, sum(s.score)::int as score, max(s.duree) as duree, min(s.created_at) as premier,
         s.quiz - (extract(isodow from s.quiz)::int - 1) as lundi, qi.i as qi
  from s join qi on qi.q = s.quiz group by s.device, s.quiz, qi.i),

-- CLASSEMENT DU JOUR : journées terminées, depuis le lancement
jr as (
  select device, quiz, qi, rank() over (partition by quiz order by score desc) as r
  from sd where quiz >= (select d from lanc) and quiz < (select d from auj)),
t10 as (select device, quiz, qi - row_number() over (partition by device order by qi) as g from jr where r <= 10),
t10n as (select device, quiz, row_number() over (partition by device, g order by quiz) as n from t10),
memes as (
  select a.device, a.quiz from jr a join jr b on b.device = a.device and b.qi = a.qi - 1 and b.r = a.r),
b_cl as (
  select device, 'valeur_sure', min(quiz) from t10n where n = 5 group by device
  union all
  select device, 'indeboulonnable', min(quiz) from t10n where n = 10 group by device
  union all
  select device, 'abonne', min(quiz) from memes group by device),

-- DÉFIS : chaque duel vu des deux côtés (moi, l'autre, mon score, le sien)
dj as (
  select s.device as joueur, j.device as lanceur, s.quiz, s.score as son_score, s.created_at
  from s join public.joueurs j on j.cle = lower(trim(s.defi))
  where s.defi is not null and j.device <> s.device),
duel as (
  select dj.joueur as device, dj.lanceur as autre, dj.quiz, dj.created_at as t, dj.son_score as mien, l.score as leur
  from dj join sd l on l.device = dj.lanceur and l.quiz = dj.quiz
  union all
  select dj.lanceur, dj.joueur, dj.quiz, dj.created_at, l.score, dj.son_score
  from dj join sd l on l.device = dj.lanceur and l.quiz = dj.quiz),
dn as (
  select duel.*, row_number() over (partition by device order by t) as k,
         row_number() over (partition by device, mien > leur order by t) as kw
  from duel),
vic as (select device, quiz, k - kw as g from dn where mien > leur),
vicn as (select device, quiz, row_number() over (partition by device, g order by quiz) as n from vic),
semr as (
  select device, lundi, rank() over (partition by lundi order by sum(score) desc) as r
  from sd where quiz >= (select d from lanc) group by device, lundi),
b_defi as (
  select device, 'cyrano', (array_agg(quiz order by t))[10] from duel where mien > leur group by device having count(*) >= 10
  union all
  select device, 'highlander', min(quiz) from vicn where n = 5 group by device
  union all
  select device, 'photo_finish', min(quiz) from duel where mien = leur + 1 group by device
  union all
  select a.device, 'monte_cristo', min(a.quiz) from duel a
   where a.mien > a.leur and exists (select 1 from duel b where b.device = a.device and b.autre = a.autre and b.t < a.t and b.mien < b.leur)
   group by a.device
  union all
  select duel.device, 'david', min(duel.quiz) from duel
   join semr on semr.device = duel.autre and semr.lundi = duel.quiz - (extract(isodow from duel.quiz)::int - 1) and semr.r = 1
   where duel.mien > duel.leur and duel.device <> semr.device
   group by duel.device
  union all
  select device, 'sociable', (array_agg(quiz order by t))[5] from (
    select distinct on (device, autre) device, autre, quiz, t from duel order by device, autre, t) x
   group by device having count(*) >= 5),

-- COLLECTION (badges déjà rangés, sans compter ces deux-là)
bo as (
  select b.device, b.le, row_number() over (partition by b.device order by b.le, b.badge) as n
  from public.badges_obtenus b where b.badge not in ('collectionneur', 'vitrine_pleine')),
b_col as (
  select device, 'collectionneur', le from bo where n = 10
  union all
  select device, 'vitrine_pleine', le from bo where n = 25),

-- CALENDRIER
an as (select extract(year from quiz) as y, min(quiz) as q from sd group by 1),
b_cal as (
  select device, 'pere_noel', min(quiz) from s where extract(month from quiz) = 12 and extract(day from quiz) = 25 and a_temps group by device
  union all
  select s.device, 'bonne_resolution', min(s.quiz) from s join an on an.q = s.quiz
   where s.a_temps and s.quiz >= date '2027-01-01' group by s.device
  union all
  select s.device, 'bougie', min(s.loc::date) from s
   join (select device, min(loc::date) as d0 from s group by device) f on f.device = s.device
   where s.loc::date >= f.d0 + 365 group by s.device),

-- SCORE ET RÉGULARITÉ
suite as (select device, quiz, score, lag(score) over (partition by device order by quiz) as avant from sd),
qn as (select device, quiz, row_number() over (partition by device order by quiz) as n from sd),
b_sc as (
  select device, 'introuvable', min(quiz) from sd where score = 404 group by device
  union all
  select device, 'jackpot', min(quiz) from sd where score = 777 group by device
  union all
  select device, 'contemplatif', min(quiz) from s where duree > 1200 group by device
  union all
  select device, 'jour_sans', min(quiz) from sd where score < 200 group by device
  union all
  select device, 'phenix', min(quiz) from suite where avant < 200 and score > 700 group by device
  union all
  select device, 'habitue', quiz from qn where n = 50
  union all
  select device, 'pilier', quiz from qn where n = 100
  union all
  select device, 'meuble', quiz from qn where n = 250)

select * from b_cl
union all select * from b_defi
union all select * from b_col
union all select * from b_cal
union all select * from b_sc
$$;
revoke all on function public.calcul_badges_plus() from public;

-- 3. MES BADGES : les anciens, puis les nouveaux (deux fois pour Collectionneur et Vitrine pleine).
-- L'ancien site appelle mes_badges(moi) : les 22 nouveaux badges ne sont pas marqués « vus » (il ne sait pas les montrer).
-- Le nouveau site appelle mes_badges(moi, tout => true) : tout est marqué « vu » après la fenêtre.
drop function if exists public.mes_badges(uuid);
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
      'abonne','habitue','pilier','meuble','jour_sans','phenix','sociable'));
end $function$;
revoke all on function public.mes_badges(uuid, boolean) from public;
grant execute on function public.mes_badges(uuid, boolean) to anon, authenticated;

notify pgrst, 'reload schema';
