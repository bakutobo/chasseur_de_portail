# Sons à brancher après l'étape 2 (« course des ennemis »)

La branche `claude/course-ennemis` (étape 2) change `scenes/ennemis/boss.gd`,
`scenes/ennemis/creature.gd` et les scènes du Colosse, du Mage et de l'Ombre.
Pour ne pas créer de conflits, la branche des bruitages n'y touche pas. Une fois
l'étape 2 fusionnée dans `main`, il restera à faire :

1. **Les pas des créatures.** Les nouveaux gestes de marche, trot et course
   (`scripts/animation/deplacement_anime.gd`) savent quand un pied se pose :
   y jouer `Sons.jouer("pas", global_position, -8.0)` (et `boss_pas` pour le
   boss). Aujourd'hui seuls le héros et le boss ont des pas.
2. **Les pas du boss.** `scenes/zones/chateau/bruits_du_boss.gd` les cale sur
   les gestes `marche`, `marche_lente` et `charge` (deux pas par cycle). Si
   l'étape 2 renomme ces gestes ou en ajoute (trot, course), mettre les
   nouveaux noms dans `GESTES_DE_MARCHE`, ou mieux : appeler `boss_pas` depuis
   le moment exact où le pied se pose.
3. **La lame du boss qui racle** (`boss_epee_racle`) : aujourd'hui sur le geste
   `charge_prep`. À ajouter aussi quand il traîne l'épée en marchant, si
   l'étape 2 fait un tel geste.
4. **Le cri d'attaque des créatures** (`creature_attaque`) : vérifier qu'il
   tombe toujours au début de l'attaque avec les nouveaux gestes.
