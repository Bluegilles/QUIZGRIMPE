-- 15/12/2026 (accord de Gilles) : langue du site pendant la partie, pour les statistiques par langue
alter table public.scores add column if not exists langue text check (langue in ('fr','en','de','es'));
comment on column public.scores.langue is 'Langue du site pendant la partie (15/12/2026).';
grant insert (langue) on public.scores to anon;
