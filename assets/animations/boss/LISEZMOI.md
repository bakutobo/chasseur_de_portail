# Les gestes du Chevalier du Néant

Ils sont écrits à la main, pose par pose, en Python (numpy seulement, pas
besoin de Blender). Ce dossier n'est pas lu par Godot (`.gdignore`).

| Fichier | Rôle |
|---|---|
| `gestes_boss.py` | les 29 gestes : les poses et leur moment. **C'est ici qu'on retouche un geste.** |
| `poses.py` | comment une pose se décrit (bassin, dos, mains, lame, pieds) |
| `moteurb.py` | le calcul : bras et jambes, main gauche sur le manche, lame hors du corps |
| `verifier_les_bras.py` | mesure si les bras restent humains (torsion, poignet, épaule, coude) |
| `livrer.py` | écrit les gestes dans `chevalier_neant.glb` et `chevalier_neant_cinematique.glb` |

Pour refaire les fichiers du jeu, depuis ce dossier : `python3 livrer.py`,
puis laisser Godot réimporter.

## À savoir

- Les coudes se placent tout seuls là où un homme les mettrait (`coudes_humains`
  dans `moteurb.py`) : `cD` et `cG` ne sont plus qu'une préférence. La main et
  la lame restent là où la pose les met. Si `verifier_les_bras.py` signale un
  geste, c'est la main ou la direction de la lame qu'il faut changer.
- **Comment il tient son épée** (choix de Patron, 2026-12-22) : posée sur
  l'épaule debout et en marche (`REPOS`, `allure_0` à `allure_3`), lame basse
  devant lui en course (`allure_4` et `allure_5`). Ne plus la faire pointer
  derrière lui, bras pendant : l'avant-bras se retourne à fond et le poignet casse.
- `touche` et `etourdi` restent ceux du modèle : `livrer.py` les garde.
- **Les horaires des coups sont dans le jeu** (`chevalier_neant.gd` : `TOUCHE_…`,
  `COMBO_…`). Si on déplace le moment où la lame passe, on change les deux.
- Quand il avance pendant un coup, c'est le jeu qui le pousse
  (`Boss._faire_un_pas`) ; le geste reste sur place et ses pieds reculent
  d'autant, pour qu'ils ne glissent pas.
- `se_lever` dure 2,33 s et il est debout à 1,33 s : ce sont `DUREE_SE_LEVER`
  et `MOMENT_DEBOUT` dans `entree_du_boss.gd`.
- `charge` dure 0,24 s, comme le bond dans le jeu (`CHARGE_DUREE` dans
  `chevalier_neant.gd`) : si on change l'un, changer l'autre.
- `allure_0` à `allure_5` : ses marches et sa course, de 0,85 à 3,3 m/s à la
  taille du modèle (`ALLURES_A_ELLES` dans `deplacement_anime.gd`). Dans le jeu il est 1,8 fois plus grand.
- Le corps en capsules (`CAPS` dans `moteurb.py`) est recopié de
  `scripts/combat/corps/chevalier_neant_50.corps`. Si le modèle change, refaire les deux.
- Pour vérifier : `scenes/outils/controle_traversees/` avec `--seulement=chevalier_neant`.
- Ne plus lancer `creatures.py`, `generer_monstres.py` ni `cinematique_boss.py`
  (dans `scripts_blender`) pour ce boss : ils remettraient l'ancien modèle ou les anciens gestes.
