# Classement : badge le plus rare limité aux 58 badges du site en ligne (16/12/2026)

Appliqué dans Supabase le 16/12/2026 avec l'accord de Gilles, en attendant la mise en ligne de la refonte.

Le site en ligne (main) ne connaît que 58 badges sur 80. Quand le badge le plus rare d'un joueur
était un des 22 nouveaux, le classement n'affichait rien à côté de son pseudo (ex. BLUE_ESC et Phénix).

La fonction `public.classement` exclut donc temporairement ces 22 badges dans la CTE `rare` :
abonne, bonne_resolution, bougie, collectionneur, contemplatif, cyrano, david, habitue, highlander,
indeboulonnable, introuvable, jackpot, jour_sans, meuble, monte_cristo, pere_noel, phenix, photo_finish,
pilier, sociable, valeur_sure, vitrine_pleine.

**À la mise en ligne de la refonte** : retirer la ligne `and b.badge not in (...)` de `public.classement`
(le reste de la fonction ne change pas).

**Mise à jour du 19/12/2026** : 24 badges de plus (n° 81 à 104, voir `16_badges_noel_progres.sql`) sont ajoutés
à la même ligne d'exclusion, et à la liste des badges que l'ancien site ne marque pas « vus » dans `mes_badges`.
À la mise en ligne de la refonte, retirer la ligne entière (les 46 badges).
