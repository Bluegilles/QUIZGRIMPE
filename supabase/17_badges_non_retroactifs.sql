do $do$ declare f text := pg_get_functiondef('public.calcul_badges_suite'::regproc); g text; begin
  g := replace(f, $q$lanc as (select date '2026-12-07' as d),$q$, $q$lanc as (select date '2026-12-07' as d),
cree as (select date '2026-12-19' as d), -- 20/12 (Gilles) : exploits ponctuels non rétroactifs, comptés à partir de la création du badge$q$); if g = f then raise exception 'etape 1'; end if; f := g;
  g := replace(f, $q$'centurion', min(quiz) from jr where r <= 100 group$q$, $q$'centurion', min(quiz) from jr where r <= 100 and quiz >= (select d from cree) group$q$); if g = f then raise exception 'etape 2'; end if; f := g;
  g := replace(f, $q$'three_peat', min(lundi) + 6 from vicn where n = 3 group$q$, $q$'three_peat', min(lundi) + 6 from vicn where n = 3 and lundi + 6 >= (select d from cree) group$q$); if g = f then raise exception 'etape 3'; end if; f := g;
  g := replace(f, $q$'regne', min(lundi) + 6 from vicn where n = 4 group$q$, $q$'regne', min(lundi) + 6 from vicn where n = 4 and lundi + 6 >= (select d from cree) group$q$); if g = f then raise exception 'etape 4'; end if; f := g;
  g := replace(f, $q$'dynastie', min(lundi) + 6 from vicn where n = 5 group$q$, $q$'dynastie', min(lundi) + 6 from vicn where n = 5 and lundi + 6 >= (select d from cree) group$q$); if g = f then raise exception 'etape 5'; end if; f := g;
  g := replace(f, $q$'dans_le_wagon', min(lundi) + 6 from sem where r <= 100 group$q$, $q$'dans_le_wagon', min(lundi) + 6 from sem where r <= 100 and lundi + 6 >= (select d from cree) group$q$); if g = f then raise exception 'etape 6'; end if; f := g;
  g := replace(f, $q$'bonne_moitie', min(lundi) + 6 from sem where r * 2 <= nb group$q$, $q$'bonne_moitie', min(lundi) + 6 from sem where r * 2 <= nb and lundi + 6 >= (select d from cree) group$q$); if g = f then raise exception 'etape 7'; end if; f := g;
  g := replace(f, $q$'en_progres', min(lundi) + 6 from semp where pts > pts_avant group$q$, $q$'en_progres', min(lundi) + 6 from semp where pts > pts_avant and lundi + 6 >= (select d from cree) group$q$); if g = f then raise exception 'etape 8'; end if; f := g;
  g := replace(f, $q$'crescendo', min(lundi) + 6 from ppn where n = 3 group$q$, $q$'crescendo', min(lundi) + 6 from ppn where n = 3 and lundi + 6 >= (select d from cree) group$q$); if g = f then raise exception 'etape 9'; end if; f := g;
  g := replace(f, $q$'courbe_ascendante', min(lundi) + 6 from prn where n = 3 group$q$, $q$'courbe_ascendante', min(lundi) + 6 from prn where n = 3 and lundi + 6 >= (select d from cree) group$q$); if g = f then raise exception 'etape 10'; end if; f := g;
  g := replace(f, $q$where nb_avant >= 2 and pts > record_avant group$q$, $q$where nb_avant >= 2 and pts > record_avant and lundi + 6 >= (select d from cree) group$q$); if g = f then raise exception 'etape 11'; end if; f := g;
  g := replace(f, $q$where sem.r <= jl.rang_lundi - 50 group$q$, $q$where sem.r <= jl.rang_lundi - 50 and sem.lundi + 6 >= (select d from cree) group$q$); if g = f then raise exception 'etape 12'; end if; f := g;
  g := replace(f, $q$   where sem.r <= 100),$q$, $q$   where sem.r <= 100 and sem.lundi + 6 >= (select d from cree)),$q$); if g = f then raise exception 'etape 13'; end if; f := g;
  g := replace(f, $q$'demi_boss', min(quiz) from sd where score > 500 group$q$, $q$'demi_boss', min(quiz) from sd where score > 500 and quiz >= (select d from cree) group$q$); if g = f then raise exception 'etape 14'; end if; f := g;
  if (length(f)-length(replace(f,$q$w >= date '2026-12-13'$q$,'')))/length($q$w >= date '2026-12-13'$q$) <> 3 then raise exception 'etape ligues'; end if;
  f := replace(f, $q$w >= date '2026-12-13'$q$, $q$w >= (select d from cree)$q$);
  execute f;
end $do$;

-- Badges d'exploit donnés rétroactivement le 19/12 et pas encore vus : sauvegardés puis retirés (les déjà vus restent, choix de Gilles)
create table if not exists public.badges_retro_retires_20_12 as select * from public.badges_obtenus where false;
alter table public.badges_retro_retires_20_12 enable row level security;
insert into public.badges_retro_retires_20_12
  select * from public.badges_obtenus
  where not vu and le < date '2026-12-19'
    and badge in ('centurion','demi_boss','bonne_moitie','dans_le_wagon','europa_league','conference_league','centre_formation',
                  'espoir','remontada','ascenseur','record_perso','en_progres','crescendo','courbe_ascendante','three_peat','regne','dynastie');
delete from public.badges_obtenus b using public.badges_retro_retires_20_12 r
  where b.device = r.device and b.badge = r.badge;
