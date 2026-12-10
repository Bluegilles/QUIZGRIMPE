-- Le Quiz de la Grimpe : les badges (10/12).
-- À coller une fois dans Supabase : SQL Editor → New query → Run.
-- Sans effet visible tant que le site n'est pas mis à jour.
--
-- badges_obtenus : un badge gagné reste gagné, même si un score est exclu ou si quelqu'un joue en retard ensuite.
-- calcul_badges() : recalcule les badges de tout le monde à partir des scores.
-- mes_badges(moi) : ajoute les nouveaux badges, puis renvoie ceux du joueur, avec « nouveau » et la rareté.
--
-- Les classements (jour, semaine, depuis le début) comptent à partir du lancement, le 07/12/2026.
-- Les badges de journée et de semaine ne sont donnés qu'une fois la journée ou la semaine terminée (heure de Paris).

create table if not exists public.badges_obtenus (
  device    uuid not null,
  badge     text not null,
  le        date not null,
  vu        boolean not null default false,
  ajoute_le timestamptz not null default now(),
  primary key (device, badge)
);
alter table public.badges_obtenus enable row level security;
revoke all on public.badges_obtenus from anon, authenticated;

-- Badges donnés à la main (Co-auteur…) : une ligne par pseudo, à remplir dans Table Editor.
create table if not exists public.badges_a_la_main (
  pseudo  text not null,
  badge   text not null,
  le      date not null default (now() at time zone 'Europe/Paris')::date,
  primary key (pseudo, badge)
);
alter table public.badges_a_la_main enable row level security;
revoke all on public.badges_a_la_main from anon, authenticated;
insert into public.badges_a_la_main (pseudo, badge) values
  ('Machagland', 'co_auteur'), ('arqueur vaillant', 'co_auteur'), ('El Grande', 'co_auteur'), ('Michel du 38', 'co_auteur'),
  ('Parmigianodel6c', 'prophete')
on conflict do nothing;

create or replace function public.calcul_badges()
returns table (device uuid, badge text, le date)
language sql stable security definer set search_path = public as $$
with
auj as (select (now() at time zone 'Europe/Paris')::date as d),
lanc as (select date '2026-12-07' as d),
s as (
  select s.id, s.device, s.quiz, s.jour, s.score, s.duree, s.detail, s.created_at, s.origine, s.defi,
         (s.created_at at time zone 'Europe/Paris') as loc,
         (s.jour is null or s.jour = s.quiz
           or (extract(isodow from s.quiz) = 5 and s.jour - s.quiz between 0 and 2)) as a_temps,
         ((s.quiz - date '2024-01-01') / 7) * 5 + extract(isodow from s.quiz)::int - 1 as qi
  from public.scores s
  where not s.exclu
),
-- Un total par appareil et par quiz (comme le classement).
sd as (
  select device, quiz, sum(score)::int as score, min(created_at) as premier,
         quiz - (extract(isodow from quiz)::int - 1) as lundi
  from s group by device, quiz
),

-- SÉRIE : quiz du lundi au vendredi joués à temps, sans trou (les rattrapages ne comptent pas).
t as (select distinct device, quiz, qi from s where a_temps and extract(isodow from quiz) between 1 and 5),
il as (select device, quiz, qi - row_number() over (partition by device order by qi) as g from t),
ser as (select device, quiz, row_number() over (partition by device, g order by quiz) as n from il),
b_serie as (
  select ser.device, 'serie_' || p as badge, min(ser.quiz) as le
  from ser join unnest(array[5,10,20,30,50,100,200,300]) p on ser.n = p
  group by ser.device, p),

-- CLASSEMENT DU JOUR (depuis le lancement)
jr as (
  select device, quiz, score, lundi,
         rank() over (partition by quiz order by score desc) as haut,
         rank() over (partition by quiz order by score asc)  as bas,
         count(*) over (partition by quiz)                   as nb
  from sd where quiz >= (select d from lanc)),
b_jour as (
  select device, 'mvp', min(quiz) from jr where haut = 1 and quiz < (select d from auj) group by device
  union all
  select device, 'rupture', min(quiz) from jr where bas = 1 and nb >= 20 and quiz < (select d from auj) group by device
  union all
  -- Twins : même score qu'une autre personne sur le même quiz, joué à temps (le jour même, ou le week-end pour le vendredi). À partir du 11/12.
  select device, 'twins', min(quiz) from (
    select device, quiz, count(*) over (partition by quiz, score) as memes
    from s where a_temps and quiz >= date '2026-12-11') tw
  where memes > 1 group by device),

-- CLASSEMENT DE LA SEMAINE (semaine finie le dimanche soir)
sem as (
  select device, lundi, rank() over (partition by lundi order by sum(score) desc) as r
  from sd where quiz >= (select d from lanc)
  group by device, lundi
  having lundi + 6 < (select d from auj)),
-- Toutes les semaines, tests compris (pour Master of the week et Podium, rétroactifs).
semt as (
  select device, lundi, rank() over (partition by lundi order by sum(score) desc) as r
  from sd
  group by device, lundi
  having lundi + 6 < (select d from auj)),
jg as (select device, lundi, bool_or(haut = 1) as jour_gagne from jr group by device, lundi),
jl as (select device, quiz as lundi, haut from jr where extract(isodow from quiz) = 1),
semx as (
  select sem.device, sem.lundi, sem.r,
         coalesce(jg.jour_gagne, false) as jour_gagne,
         coalesce(jl.haut, 999) as rang_lundi,
         coalesce(lag(sem.r) over w = 1 and lag(sem.lundi) over w = sem.lundi - 7, false) as gagne_avant
  from sem
  left join jg on jg.device = sem.device and jg.lundi = sem.lundi
  left join jl on jl.device = sem.device and jl.lundi = sem.lundi
  window w as (partition by sem.device order by sem.lundi)),
b_sem as (
  select device, 'master_week', min(lundi) + 6 from semt where r = 1 group by device
  union all
  select device, 'podium', min(lundi) + 6 from semt where r <= 3 group by device
  union all
  select device, 'chocolat', min(lundi) + 6 from semx where r = 4 group by device
  union all
  select device, 'double_impact', min(lundi) + 6 from semx where r = 1 and jour_gagne group by device
  union all
  select device, 'tortue', min(lundi) + 6 from semx where r = 1 and not jour_gagne group by device
  union all
  select device, 'kylian', min(lundi) + 6 from semx where r <= 3 and rang_lundi > 10 group by device
  union all
  select device, 'back_to_back', min(lundi) + 6 from semx where r = 1 and gagne_avant group by device
  union all
  select device, 'gros_client', (array_agg(lundi order by lundi))[2] + 6 from semx where r = 1 group by device having count(*) >= 2
  union all
  select device, 'poulidor', (array_agg(lundi order by lundi))[2] + 6 from semx where r = 2 group by device having count(*) >= 2),

-- CLASSEMENT DEPUIS LE DÉBUT, chaque dimanche soir
-- Chaque dimanche soir : Prophète à partir du 08/12, Champions League et Titulaire à partir du lancement.
dim as (select generate_series(date '2026-11-01', (select d from auj) - 1, interval '7 day')::date as w),
cum as (
  select w, device, rank() over (partition by w order by sum(score) desc) as r
  from dim join sd on sd.quiz <= dim.w
  group by w, device),
b_cum as (
  select device, 'prophete', min(w) from cum where r = 1 and w >= date '2026-12-08' group by device
  union all
  select device, 'champions_league', min(w) from cum where r <= 10 and w >= date '2026-12-13' group by device
  union all
  select device, 'titulaire', min(w) from cum where r <= 20 and w >= date '2026-12-13' group by device),

-- SCORE
ord as (
  select s.*,
         max(score) over (partition by device order by created_at rows between unbounded preceding and 1 preceding) as record_avant
  from s),
suite as (
  select device, quiz, score, qi,
         lag(score) over (partition by device order by qi) as score_avant,
         lag(qi)    over (partition by device order by qi) as qi_avant
  from (select sd.*, ((quiz - date '2024-01-01') / 7) * 5 + extract(isodow from quiz)::int - 1 as qi from sd) x),
b_score as (
  select device, 'boss', min(quiz) from s where score >= 750 group by device
  union all
  select device, 'premier_classe', min(quiz) from s
   where jsonb_typeof(detail) = 'array' and jsonb_array_length(detail) = 8
     and (select bool_and(coalesce((e->>'ok')::boolean, false)) from jsonb_array_elements(detail) e)
   group by device
  union all
  -- Quicksilver : quiz fini en moins de 2 minutes, à partir du 11/12.
  select device, 'quicksilver', min(quiz) from s where duree < 120 and quiz >= date '2026-12-11' group by device
  union all
  select device, 'tout_pile', min(quiz) from s where score in (100, 200, 300, 400, 500, 600, 700) group by device
  union all
  select device, 'record_battu', (array_agg(loc::date order by created_at))[3] from ord
   where record_avant is not null and score > record_avant group by device having count(*) >= 3
  union all
  -- Rebond : multiplier par 2 son score de la veille (jour de quiz précédent)
  select device, 'rebond', min(quiz) from suite where qi_avant = qi - 1 and score_avant > 0 and score >= 2 * score_avant group by device
  union all
  -- Sursaut d'orgueil : moins de 300 points, puis plus de 650 le lendemain
  select device, 'sursaut', min(quiz) from suite where qi_avant = qi - 1 and score_avant < 300 and score > 650 group by device
  union all
  select device, 'deja_vu', min(quiz) from suite where qi_avant = qi - 1 and score_avant = score group by device),

-- RÉGULARITÉ (heure de Paris)
jours as (select distinct device, loc::date as d from s),
jn as (select device, d, row_number() over (partition by device order by d) as n,
              d - lag(d) over (partition by device order by d) as ecart from jours),
prem as (
  select distinct on (quiz) device, quiz from s
  where quiz >= (select d from lanc) and loc::date = quiz order by quiz, created_at),
dern as (
  select distinct on (quiz) device, quiz from s
  where quiz >= (select d from lanc) and loc::date = quiz and quiz < (select d from auj) order by quiz, created_at desc),
b_reg as (
  select device, 'semaine_complete', min(lundi) + 4 from (
    select device, lundi from sd group by device, lundi having count(distinct quiz) = 5) x group by device
  union all
  select device, 'seth_gecko', min(loc::date) from s where loc::time >= time '04:30' and loc::time < time '06:30' group by device
  union all
  select device, 'dark_knight', min(loc::date) from s where extract(hour from loc) in (23, 0, 1) group by device
  union all
  select device, 'veilleur', min(loc::date) from s where extract(hour from loc) in (2, 3, 4) group by device
  union all
  select device, 'archeologue', (array_agg(loc::date order by created_at))[10] from s
   where not a_temps group by device having count(*) >= 10
  union all
  select device, 'retour_blessure', min(d) from jn where ecart >= 15 group by device
  union all
  select device, 'welcome_back', d from jn where n = 2
  union all
  select device, 'cocorico', min(quiz) from prem group by device
  union all
  select device, 'dernier', min(quiz) from dern group by device),

-- POINTS CUMULÉS (quiz du jour joués à temps)
cumul as (
  select device, quiz, sum(score) over (partition by device order by created_at, id) as total
  from s where a_temps),
b_pts as (
  select cumul.device, 'points_' || p, min(cumul.quiz)
  from cumul join unnest(array[5000,10000,25000,42195,100000,200000]) p on cumul.total >= p
  group by cumul.device, p),

-- COMMUNAUTÉ
b_com as (
  -- Avant-gardiste : a joué au moins une fois jusqu'au 30/11 inclus (les testeurs).
  select device, 'avant_gardiste', min(loc::date) from s where loc::date <= date '2026-11-30' group by device
  union all
  -- La personne venue par ton lien (partage ou défi) a joué au moins un quiz.
  select j.device, 'benda_bilili', min(x.d)
  from (select device, min(loc::date) as d,
               lower(trim(substr(min(origine), strpos(min(origine), ':') + 1))) as cle
        from s where origine like '%:%' group by device) x
  join public.joueurs j on j.cle = x.cle and j.device <> x.device
  group by j.device
  union all
  -- Ange gardien : toute personne qui a envoyé un signalement.
  select g.device::uuid, 'ange_gardien', min((g.cree_le at time zone 'Europe/Paris')::date)
  from public.signalements g where g.device is not null group by g.device
  union all
  -- À la main (Co-auteur…), par pseudo.
  select j.device, m.badge, m.le
  from public.badges_a_la_main m join public.joueurs j on j.cle = lower(trim(m.pseudo))),

-- FORMATS (le site enregistre le format de chaque question depuis le 10/12 : champ f du détail)
qd as (
  select s.device, s.quiz, s.created_at, e
  from s, jsonb_array_elements(case when jsonb_typeof(s.detail) = 'array' then s.detail else '[]'::jsonb end) e
  where e ? 'f'),
b_fmt as (
  -- Oeil de Faucon : 10 dézooms trouvés avant la moitié (75 points ou plus)
  select device, 'oeil_faucon', (array_agg(quiz order by created_at))[10] from qd
   where e->>'f' = 'zoom' and (e->>'ok')::boolean and (e->>'p')::numeric >= 75 group by device having count(*) >= 10
  union all
  -- Laurent Romejko : 10 questions de lettres réussies sans indice
  select device, 'romejko', (array_agg(quiz order by created_at))[10] from qd
   where e->>'f' = 'letters' and (e->>'ok')::boolean and not (e ? 'h') group by device having count(*) >= 10
  union all
  -- Christophe Colomb : 10 cartes à plus de 85 points
  select device, 'colomb', (array_agg(quiz order by created_at))[10] from qd
   where e->>'f' = 'map' and (e->>'p')::numeric > 85 group by device having count(*) >= 10
  union all
  -- Couteau suisse : au moins une bonne réponse dans 14 formats différents
  select device, 'couteau_suisse', max(premier) from (
    select device, e->>'f' as f, min(quiz) as premier from qd where (e->>'ok')::boolean group by device, e->>'f') x
   group by device having count(*) >= 14
  union all
  -- Prof d'histoire : curseur d'année placé pile sur la bonne valeur
  select device, 'prof_histoire', min(quiz) from qd
   where e->>'f' = 'slider' and e ? 'an' and e ? 'x' group by device),

-- DÉFIS : une partie jouée par le lien de défi de quelqu'un d'autre
dj as (
  select s.device as joueur, j.device as lanceur, s.quiz, s.score as son_score
  from s join public.joueurs j on j.cle = lower(trim(s.defi))
  where s.defi is not null and j.device <> s.device),
b_defi as (
  -- Duelist : quelqu'un a relevé ton défi
  select lanceur, 'duelist', min(quiz) from dj group by lanceur
  union all
  -- Challenger : tu as relevé le défi de quelqu'un
  select joueur, 'challenger', min(quiz) from dj group by joueur
  union all
  -- D'Artagnan : 3 défis gagnés (ceux que tu as lancés et ceux que tu as relevés)
  select device, 'dartagnan', (array_agg(quiz order by quiz))[3] from (
    select dj.lanceur as device, dj.quiz from dj join sd on sd.device = dj.lanceur and sd.quiz = dj.quiz where sd.score > dj.son_score
    union all
    select dj.joueur, dj.quiz from dj join sd on sd.device = dj.lanceur and sd.quiz = dj.quiz where dj.son_score > sd.score) g
  group by device having count(*) >= 3)

select * from b_serie
union all select * from b_defi
union all select * from b_fmt
union all select * from b_jour
union all select * from b_sem
union all select * from b_cum
union all select * from b_score
union all select * from b_reg
union all select * from b_pts
union all select * from b_com
$$;
revoke all on function public.calcul_badges() from public, anon, authenticated;

-- Appelée par le site en fin de quiz et sur la page Mes badges.
-- nouveau : badge pas encore montré au joueur. detenteurs / joueurs : pour la rareté.
create or replace function public.mes_badges(moi uuid)
returns table (badge text, le date, nouveau boolean, detenteurs bigint, joueurs bigint)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
begin
  if moi is null then return; end if;
  insert into public.badges_obtenus (device, badge, le)
    select c.device, c.badge, c.le from public.calcul_badges() c
    on conflict do nothing;
  return query
    with tot as (select count(distinct s.device) as n from public.scores s where not s.exclu),
    rar as (select b.badge, count(*) as n from public.badges_obtenus b group by b.badge)
    select b.badge, b.le, not b.vu, r.n, t.n
    from public.badges_obtenus b join rar r on r.badge = b.badge cross join tot t
    where b.device = moi
    order by b.le, b.badge;
  update public.badges_obtenus b set vu = true where b.device = moi and not b.vu;
end $$;
revoke all on function public.mes_badges(uuid) from public;
grant execute on function public.mes_badges(uuid) to anon, authenticated;

notify pgrst, 'reload schema';

-- Pour vérifier : combien de joueurs ont chaque badge (rien n'est modifié).
select badge, count(*) as joueurs from public.calcul_badges() group by badge order by joueurs desc;

-- Pour vérifier : les pseudos donnés à la main qui ne correspondent à aucun joueur (à corriger dans Table Editor).
select m.pseudo, m.badge from public.badges_a_la_main m
where not exists (select 1 from public.joueurs j where j.cle = lower(trim(m.pseudo)));
