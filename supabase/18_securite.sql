-- 26/12 (Gilles) : bilan de sécurité, corrections 1, 2 et 4. À coller dans Supabase > SQL Editor > New query, puis Run.

-- 1. Scores : refuser les faux scores bricolés (au-dessus de 800, sans le détail des 8 questions, ou dont le total ne correspond pas au détail)
create or replace function public.verifier_score() returns trigger
language plpgsql set search_path = public as $$
declare tot int; bad int;
begin
  if new.score > 800 then raise exception 'score invalide'; end if;
  if new.detail is null or jsonb_typeof(new.detail) <> 'array' or jsonb_array_length(new.detail) <> 8 then raise exception 'detail invalide'; end if;
  select coalesce(sum((e->>'p')::int),0), count(*) filter (where (e->>'p') is null or (e->>'p')::numeric < 0 or (e->>'p')::numeric > 100)
    into tot, bad from jsonb_array_elements(new.detail) e;
  if bad > 0 or tot <> new.score then raise exception 'detail incoherent'; end if;
  return new;
end $$;
drop trigger if exists verifier_score on public.scores;
create trigger verifier_score before insert on public.scores for each row execute function public.verifier_score();

-- 2. Anti-spam : 5 messages et 20 signalements par téléphone et par heure
create or replace function public.limiter_envois() returns trigger
language plpgsql set search_path = public as $$
declare n int; lim int := case when tg_table_name = 'messages' then 5 else 20 end;
begin
  if new.device is null or new.device = '' then
    execute format('select count(*) from public.%I where (device is null or device = '''') and cree_le > now() - interval ''1 hour''', tg_table_name) into n;
    lim := lim * 4;
  else
    execute format('select count(*) from public.%I where device = $1 and cree_le > now() - interval ''1 hour''', tg_table_name) into n using new.device;
  end if;
  if n >= lim then raise exception 'trop d''envois, reessaie plus tard'; end if;
  return new;
end $$;
drop trigger if exists limiter_envois on public.messages;
create trigger limiter_envois before insert on public.messages for each row execute function public.limiter_envois();
drop trigger if exists limiter_envois on public.signalements;
create trigger limiter_envois before insert on public.signalements for each row execute function public.limiter_envois();

-- 4. Réglage signalé par Supabase
alter function public.refuser_quiz_futur() set search_path = public;

-- Pour tout annuler :
-- drop trigger verifier_score on public.scores; drop trigger limiter_envois on public.messages; drop trigger limiter_envois on public.signalements;
