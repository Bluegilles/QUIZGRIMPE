-- Le Quiz de la Grimpe : Gilles (Bluegilles) ne figure jamais dans les classements (29/12).
-- Chaque partie de son téléphone est enregistrée déjà exclue (exclu = true).
-- Ses 108 badges lui ont été donnés à la main le 29/12 (badges_obtenus) ; ses parties exclues ne les lui retirent pas.

create or replace function public.hors_classement() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.device in ('9f0c34e9-b1ab-4b75-80a6-12efc252da8e') then
    new.exclu := true;
  end if;
  return new;
end $$;

drop trigger if exists hors_classement on public.scores;
create trigger hors_classement before insert on public.scores
  for each row execute function public.hors_classement();
