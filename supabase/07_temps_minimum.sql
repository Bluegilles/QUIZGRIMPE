-- Le Quiz de la Grimpe : un quiz fini en moins de 50 secondes ne compte pas au classement (08/12).
-- La partie est gardée (exclu = true) pour pouvoir la regarder, mais elle n'apparaît dans aucun classement.
-- Pour changer le seuil, remplacer 50 par une autre valeur et relancer ce bloc.

create or replace function public.exclure_trop_rapide() returns trigger
language plpgsql as $$
begin
  if new.duree is not null and new.duree < 50 then
    new.exclu := true;
  end if;
  return new;
end $$;

drop trigger if exists trop_rapide on public.scores;
create trigger trop_rapide before insert on public.scores
  for each row execute function public.exclure_trop_rapide();

-- Pour voir les parties concernées depuis le début (rien n'est modifié) :
select pseudo, quiz, score, duree, created_at from scores where duree < 50 order by created_at desc;
