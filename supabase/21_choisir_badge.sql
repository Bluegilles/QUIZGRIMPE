-- 27/12 (Gilles) : chaque joueur choisit le badge affiché à côté de son pseudo dans les classements.
-- Sans choix, on garde l'automatique : son badge le plus rare.

create table if not exists public.badge_choisi (
  device uuid primary key,
  badge  text not null,
  le     timestamptz not null default now()
);
alter table public.badge_choisi enable row level security;
-- aucune règle d'accès : la table n'est lue et écrite que par les fonctions ci-dessous

-- Choisir (ou, avec b = null, revenir à l'automatique). Seulement un badge que l'appareil a vraiment gagné.
create or replace function public.choisir_badge(moi uuid, b text)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if moi is null then return null; end if;
  if b is null then
    delete from badge_choisi where device = moi;
    return null;
  end if;
  if not exists (select 1 from badges_obtenus o where o.device = moi and o.badge = b) then
    raise exception 'badge non obtenu';
  end if;
  insert into badge_choisi (device, badge, le) values (moi, b, now())
  on conflict (device) do update set badge = excluded.badge, le = now();
  return b;
end $$;

-- Le badge affiché pour moi, et s'il a été choisi
create or replace function public.mon_badge(moi uuid)
returns table(badge text, choisi boolean)
language sql stable security definer
set search_path = public
as $$
  with ch as (
    select c.badge from badge_choisi c
    where c.device = moi and exists (select 1 from badges_obtenus o where o.device = moi and o.badge = c.badge)),
  rar as (select o.badge, count(*) as n from badges_obtenus o group by o.badge),
  rare as (
    select o.badge from badges_obtenus o join rar on rar.badge = o.badge
    where o.device = moi order by rar.n, o.le, o.badge limit 1)
  select coalesce((select badge from ch), (select badge from rare)), exists (select 1 from ch);
$$;

-- Classement : le badge choisi passe avant le plus rare
create or replace function public.classement_v2(debut date, fin date, moi uuid default null::uuid, lim integer default 1000)
returns table(rang bigint, pseudo text, points bigint, parties bigint, est_moi boolean, badge text, total bigint)
language sql stable security definer
set search_path to 'public'
as $function$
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
  p as (select c.*, row_number() over (order by c.points desc, c.premier) as pos, count(*) over () as total from c),
  mp as (select pos from p where est_moi),
  sel as (select * from p where p.pos <= greatest(coalesce(lim, 1000), 3) or abs(p.pos - coalesce((select pos from mp), -9)) <= 1),
  rar as (select b.badge, count(*) as n from public.badges_obtenus b group by b.badge),
  rare as (
    select distinct on (b.device) b.device, b.badge
    from public.badges_obtenus b join rar on rar.badge = b.badge
    where b.device in (select device from sel)
    order by b.device, rar.n, b.le, b.badge),
  ch as (
    select c.device, c.badge from public.badge_choisi c
    where c.device in (select device from sel)
      and exists (select 1 from public.badges_obtenus o where o.device = c.device and o.badge = c.badge))
  select sel.rang, sel.pseudo, sel.points, sel.parties, sel.est_moi, coalesce(ch.badge, rare.badge), sel.total
  from sel left join rare on rare.device = sel.device left join ch on ch.device = sel.device
  order by sel.pos;
$function$;

-- Ancien classement (utilisé par les défis) : même règle
create or replace function public.classement(debut date, fin date, moi uuid default null::uuid)
returns table(rang bigint, pseudo text, points bigint, parties bigint, est_moi boolean, badge text)
language sql stable security definer
set search_path to 'public'
as $function$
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
    order by b.device, rar.n, b.le, b.badge),
  ch as (
    select c2.device, c2.badge from public.badge_choisi c2
    where exists (select 1 from public.badges_obtenus o where o.device = c2.device and o.badge = c2.badge))
  select c.rang, c.pseudo, c.points, c.parties, c.est_moi, coalesce(ch.badge, rare.badge)
  from c left join rare on rare.device = c.device left join ch on ch.device = c.device
  order by c.points desc, c.premier;
$function$;

revoke all on function public.choisir_badge(uuid, text) from public;
revoke all on function public.mon_badge(uuid) from public;
grant execute on function public.choisir_badge(uuid, text) to anon, authenticated;
grant execute on function public.mon_badge(uuid) to anon, authenticated;
