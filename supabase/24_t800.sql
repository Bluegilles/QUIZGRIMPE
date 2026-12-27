-- 27/12 (Gilles) : badge T-800 (platine) : 800 points sur un quiz (le score parfait).
-- Non rétroactif : compté à partir du quiz du 28/12 (comme les autres exploits ponctuels depuis le 20/12).
do $do$ declare f text := pg_get_functiondef('public.calcul_badges'::regproc); g text; begin
  g := replace(f,
    $q$  select device, 'boss', min(quiz) from s where score >= 750 group by device$q$,
    $q$  select device, 'boss', min(quiz) from s where score >= 750 group by device
  union all
  -- T-800 : le score parfait (27/12)
  select device, 't800', min(quiz) from s where score >= 800 and quiz >= date '2026-12-28' group by device$q$);
  if g = f then raise exception 'T-800 : endroit introuvable dans calcul_badges'; end if;
  execute g;
end $do$;
-- Vérification : doit renvoyer 1
select (pg_get_functiondef('public.calcul_badges'::regproc) like '%t800%')::int as t800_installe;
