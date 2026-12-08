-- Le Quiz de la Grimpe : d'où viennent les joueurs, et qui relève quel défi (08/12).
-- origine : la première étiquette de lien vue sur ce téléphone (« partage:Pseudo » ou « defi:Pseudo »).
-- defi    : le pseudo de la personne qui a lancé le défi, quand la partie a été jouée en réponse à son défi.
alter table public.scores add column if not exists origine text check (char_length(origine) <= 60);
alter table public.scores add column if not exists defi    text check (char_length(defi) <= 30);
grant insert (origine, defi) on public.scores to anon;
