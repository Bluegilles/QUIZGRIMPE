-- 26/12 : écran de fin simplifié. Pour la « stat au hasard » :
-- pour un quiz donné, combien de joueurs ont répondu à chaque question et combien l'ont trouvée.
-- Lecture seule ; ne renvoie aucun pseudo ni aucun appareil. Les scores exclus ne comptent pas.
create or replace function public.taux_questions(q date)
returns table(i int, joueurs int, ok int)
language sql stable security definer
set search_path = public
as $$
  select (e.ord - 1)::int as i,
         count(*)::int as joueurs,
         count(*) filter (where (e.v->>'ok')::boolean)::int as ok
  from scores s,
       jsonb_array_elements(s.detail) with ordinality e(v, ord)
  where s.quiz = q
    and not coalesce(s.exclu, false)
    and jsonb_typeof(s.detail) = 'array'
  group by e.ord
  order by e.ord;
$$;

revoke all on function public.taux_questions(date) from public;
grant execute on function public.taux_questions(date) to anon, authenticated;
