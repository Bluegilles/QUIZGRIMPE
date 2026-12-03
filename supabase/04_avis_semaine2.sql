-- Questionnaire de la semaine de test n° 2 (03/12) : 3 nouvelles colonnes.
alter table public.avis_testeurs
  add column if not exists semaine int,
  add column if not exists jours_precedents text,
  add column if not exists email_ok text;
grant insert (semaine, jours_precedents, email_ok) on public.avis_testeurs to anon;
