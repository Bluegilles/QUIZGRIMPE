-- Le Quiz de la Grimpe : le badge le plus rare de chaque joueur dans le classement (10/12).
-- À coller une fois dans Supabase : SQL Editor → New query → Run. À lancer après 10_badges.sql.
-- Le classement renvoie une colonne de plus (badge). L'ancien site l'ignore : rien ne casse.

-- 1. On range tout de suite les badges déjà mérités (le site le fera ensuite à chaque fin de quiz).
insert into public.badges_obtenus (device, badge, le)
  select c.device, c.badge, c.le from public.calcul_badges() c
  on conflict do nothing;

-- 2. Le classement, avec le badge le plus rare (celui que le moins de joueurs ont ; à égalité, le plus ancien).
drop function if exists public.classement(date, date, uuid);
create function public.classement(debut date, fin date, moi uuid default null)
returns table (rang bigint, pseudo text, points bigint, parties bigint, est_moi boolean, badge text)
language sql stable security definer set search_path = public as $$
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
    order by b.device, rar.n, b.le, b.badge)
  select c.rang, c.pseudo, c.points, c.parties, c.est_moi, rare.badge
  from c left join rare on rare.device = c.device
  order by c.points desc, c.premier;
$$;
revoke all on function public.classement(date, date, uuid) from public;
grant execute on function public.classement(date, date, uuid) to anon;

notify pgrst, 'reload schema';

-- Pour vérifier : le top 10 de la semaine avec leur badge le plus rare.
select rang, pseudo, points, badge from public.classement(date '2026-12-07', date '2026-12-13') limit 10;
