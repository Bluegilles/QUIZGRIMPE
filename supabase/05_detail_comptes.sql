-- Le Quiz de la Grimpe : détail des questions + comptes par e-mail (préparé le 04/12).
-- À coller une fois dans Supabase : SQL Editor → New query → Run. Sans effet visible tant que le site n'est pas mis à jour.

-- 1. Détail de chaque partie : une ligne par question {n: numéro, p: points 0-100, ok, t: secondes, h: indices}.
alter table public.scores add column if not exists detail jsonb
  check (detail is null or (jsonb_typeof(detail) = 'array' and jsonb_array_length(detail) <= 20));
grant insert (detail) on public.scores to anon;

-- 2. Comptes : une adresse e-mail (gérée par Supabase Auth) reliée à un appareil, donc à un pseudo et à son historique.
create table if not exists public.comptes (
  user_id       uuid primary key references auth.users(id) on delete cascade,
  device        uuid not null unique,
  newsletter    boolean not null default false,
  newsletter_le timestamptz,
  langue        text,
  cree_le       timestamptz not null default now()
);
alter table public.comptes enable row level security;
revoke all on public.comptes from anon, authenticated;

-- Après la saisie du code reçu par e-mail : relie l'appareil au compte (1re fois),
-- ou rend l'appareil du compte (connexion depuis un nouveau téléphone).
create or replace function public.lier_compte(moi uuid, nl boolean default false, lang text default null)
returns table (appareil uuid, pseudo text, nouveau boolean)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
declare u uuid := auth.uid(); d uuid;
begin
  if u is null then raise exception 'non_connecte'; end if;
  select c.device into d from public.comptes c where c.user_id = u;
  if d is null then
    if moi is null then raise exception 'appareil_inconnu'; end if;
    if exists (select 1 from public.comptes c where c.device = moi) then raise exception 'appareil_deja_lie'; end if;
    insert into public.comptes (user_id, device, newsletter, newsletter_le, langue)
      values (u, moi, coalesce(nl, false), case when nl then now() end, lang);
    return query select moi, (select j.pseudo from public.joueurs j where j.device = moi), true;
  else
    if nl then update public.comptes c set newsletter = true, newsletter_le = coalesce(c.newsletter_le, now()) where c.user_id = u; end if;
    return query select d, (select j.pseudo from public.joueurs j where j.device = d), false;
  end if;
end $$;
revoke all on function public.lier_compte(uuid, boolean, text) from public;
grant execute on function public.lier_compte(uuid, boolean, text) to authenticated;

-- Historique du compte, pour le reconstruire sur un nouveau téléphone (série, « Mes scores »).
create or replace function public.mon_historique()
returns table (quiz date, jour date, score int, detail jsonb)
language sql stable security definer set search_path = public as $$
  select s.quiz, s.jour, s.score, s.detail
  from public.scores s join public.comptes c on c.device = s.device
  where c.user_id = auth.uid() and not s.exclu
  order by s.created_at;
$$;
revoke all on function public.mon_historique() from public;
grant execute on function public.mon_historique() to authenticated;

-- Supprimer son compte (RGPD) : efface l'adresse e-mail ; le pseudo et les scores restent.
create or replace function public.supprimer_compte()
returns boolean language plpgsql security definer set search_path = public, auth as $$
begin
  if auth.uid() is null then return false; end if;
  delete from auth.users where id = auth.uid();
  return true;
end $$;
revoke all on function public.supprimer_compte() from public;
grant execute on function public.supprimer_compte() to authenticated;

notify pgrst, 'reload schema';

-- Pour suivre : les comptes, avec leur pseudo et l'accord newsletter.
select u.email, j.pseudo, c.newsletter, c.cree_le
from public.comptes c join auth.users u on u.id = c.user_id left join public.joueurs j on j.device = c.device
order by c.cree_le desc;
