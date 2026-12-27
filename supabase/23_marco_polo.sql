-- 27/12 (Gilles) : badge Marco Polo (argent) : entre 2 et 10 points sur une question de carte.
-- Non rétroactif : compté à partir du quiz du 28/12 (comme les autres exploits ponctuels depuis le 20/12).
do $do$ declare f text := pg_get_functiondef('public.calcul_badges'::regproc); g text; begin
  g := replace(f,
    $q$   where e->>'f' = 'slider' and e ? 'an' and e ? 'x' group by device),$q$,
    $q$   where e->>'f' = 'slider' and e ? 'an' and e ? 'x' group by device
  union all
  -- Marco Polo : entre 2 et 10 points sur une question de carte (27/12)
  select device, 'marco_polo', min(quiz) from qd
   where e->>'f' = 'map' and (e->>'p')::numeric between 2 and 10 and quiz >= date '2026-12-28' group by device),$q$);
  if g = f then raise exception 'Marco Polo : endroit introuvable dans calcul_badges'; end if;
  execute g;
end $do$;
-- Vérification : doit renvoyer 1
select (pg_get_functiondef('public.calcul_badges'::regproc) like '%marco_polo%')::int as marco_polo_installe;
