# Les bruitages ElevenLabs

Les vrais bruitages du jeu : 116 sons ponctuels (en mono : ils sont joués en 3D)
et 8 ambiances en boucle (en stéréo). Ils ont été générés avec ElevenLabs
(effets sonores), sur l'offre payante du compte du Patron, le 20 décembre 2026,
puis nettoyés (attaque coupée net, crête à −1 dB, ambiances à −20 LUFS).

Ils arrivaient en deux longs fichiers (un son après l'autre, avec 1 s de
silence entre chaque). `decoupage/decouper.py` les découpe, avec la liste des
débuts et des longueurs (`decoupage/decoupe_pack.json`) :

    python assets/sons/elevenlabs/decoupage/decouper.py assets/sons/elevenlabs

(il attend `pack.mp3` et `pack_boucles.mp3` à côté de lui ; ils ne sont pas
dans le dépôt).

Les 17 sons de l'arc (21 décembre 2026) sont dans un troisième fichier,
`pack_arc.mp3`, découpé de la même façon :

    python assets/sons/elevenlabs/decoupage/decouper.py assets/sons/elevenlabs pack_arc

Les 18 sons des Fruits de Braise et du Serment (`braise_*`, `serment_*`,
`fruit_apparait`) sont venus après, le 21 décembre 2026, un par un : ils ne sont
pas dans `decoupe_pack.json`.

Les 3 sons de la fonderie (`eboulement_1`, `eboulement_2` quand un pilier casse,
`coulee_metal` quand le métal déborde) datent du 22 décembre 2026, un par un aussi.
Les 2 sons du Contremaître (`chaine_lancee_1`, `contremaitre_rugit_1`) datent du 23 décembre 2026.
Les 2 sons de la défaite (`defaite_1`, `defaite_2`, un tambour grave et une cloche au loin)
datent du 24 décembre 2026.
Les 8 sons du Fruit de Givre (`givre_*`) aussi, un par un ; leur queue a été remontée
(ils commencent par un choc très fort).
Les 4 sons du bras fatigué (`bouclier_fatigue_1` et `_2`, un choc sourd ; `bouclier_cede_1`
et `_2`, la garde qui s'ouvre) datent du 25 décembre 2026.
Les 7 sons du Fruit de Ronce (`ronce_*`) datent du 25 décembre 2026 ; `ronce_branche`,
`ronce_foret` et `ronce_etreinte` mélangent deux à cinq prises (terre, bois, feuilles).
Les 4 sons du bras fatigué (`bouclier_fatigue_1` et `_2`, un choc sourd ; `bouclier_cede_1`
et `_2`, la garde qui s'ouvre) datent du 25 décembre 2026.
Les 9 sons de la Roncière (`souche_eveil_*`, `semeur_lance_*`, `ronces_jaillissent_*`,
`jardinier_rugit_*`, `jardinier_boit`) datent du 25 décembre 2026, un par un.

Les sons à variantes s'appellent `nom_1`, `nom_2`... `Sons` (autoload/sons.gd)
les range par nom et tire une variante au hasard. Un son qui existe ici
remplace l'ancien son fabriqué par le calcul (dans `assets/sons/`).

Les boucles (`*_boucle.ogg`) ont la case « loop » cochée à l'import.

Avant de vendre le jeu : vérifier que l'offre ElevenLabs utilisée permet un
usage commercial des sons.
