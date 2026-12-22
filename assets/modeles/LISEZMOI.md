# Les modèles 3D

Ici se trouvent le héros, ses 4 armes et les 4 créatures de base. Ils ne sont pas modelés à la souris : ce sont des **scripts Python** qui les fabriquent dans Blender. On change un chiffre, on relance, le modèle est refait.

## Ce qu'il y a dans ce dossier

```
assets/modeles/
├── heros/
│   └── heros.glb         Le héros, son squelette et ses 23 animations, pour Godot
├── armes/
│   ├── gantelet_gauche.glb   L'arme « Poings » : un gantelet par main,
│   ├── gantelet_droit.glb    chacun s'accroche à l'os de sa main
│   ├── dague.glb
│   ├── katana.glb
│   └── lance.glb
├── monstres/             Les 4 créatures (rodeur, ombre_rapide, colosse, mage_neant),
│                         chacune avec son squelette et ses 8 animations,
│                         et le boss chevalier_neant (15 animations)
├── sources_blender/      Les .blend : les mêmes modèles en pièces détachées
├── apercus/              Les images pour voir le résultat
└── scripts_blender/      Les scripts qui fabriquent tout
```

`sources_blender/` et `apercus/` contiennent un fichier vide nommé `.gdignore` : il dit à Godot de ne pas regarder dedans. Sans lui, Godot essaierait d'importer les .blend et les images en double.

Deux formats pour chaque modèle, et ce n'est pas un doublon :

- le **.blend** est le fichier de travail. Chaque pièce (une botte, une mèche, la garde du katana) y est un objet séparé, encore modifiable.
- le **.glb** est le fichier livré au jeu. Tout y est soudé en un seul objet, plus léger à afficher. C'est celui que Godot lit.

## Les personnages détaillés

Les créatures et les habitants ont été refaits en détail le 22 décembre 2026. Leur modèle vient d'une version de plusieurs millions de facettes, dont le relief et les couleurs ont été copiés dans des images. Les scripts qui les fabriquent ne sont pas dans le dépôt (trop lourds) : ils sont dans les fichiers du projet, dossier `test-opus-5-6/scripts/`. **Ne pas relancer `generer_monstres.py` ni `villageois.py`** : ils remettraient les anciens modèles.

- Les images sont à côté du `.glb` et il va les chercher là : `garde_maudite_principal_couleur.jpg`, `_normale` (le relief), `_orm` (ombres, rugosité, métal), `_lueur` (ce qui brille). Celles qui commencent par `commun_` servent à plusieurs personnages (la maille, les poils).
- Dans Godot, elles sont réglées sur « VRAM Compressed » : la carte graphique les lit sans les décompresser. Le relief est en plus déclaré « Normal Map ».
- La maille « Franges » (créatures) contient les poils et les tissus déchirés. `creature.gd` ne la blanchit pas quand la créature prend un coup, sinon on verrait les bords carrés des mèches.
- Après un changement de modèle, relancer `scenes/outils/allures/allures.tscn` : il mesure à nouveau le corps et l'arme (`scripts/combat/corps/`, `scripts/animation/allures/`).

## Tout refabriquer

Dans un terminal ouvert à la racine du projet :

```
"C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --python assets/modeles/scripts_blender/generer.py
```

`-b` veut dire « sans ouvrir la fenêtre de Blender ». Compter une minute. Ajouter `-- --sans-images` à la fin pour sauter les images d'aperçu.

Attention : relancer **écrase** les .blend et les .glb. Une retouche faite à la main dans un .blend est donc perdue. Deux façons de travailler :

1. retoucher dans le script (un chiffre, une couleur), puis relancer ;
2. retoucher à la main : faire « Enregistrer sous » avec un autre nom, par exemple `heros_retouche.blend`, et travailler dans cette copie.

## Comment un script dessine une forme

Tout repose sur une idée, le **loft** : on décrit une forme par une suite de tranches, comme des rondelles, et Blender tend une peau entre elles.

```python
loft("Jambe", [
    S((x, 0, 0.10), 0.048),   # la cheville : une petite rondelle
    S((x, 0, 0.30), 0.064),   # le mollet : plus large
    S((x, 0, 0.56), 0.065),   # le genou
    S((x, 0, 0.98), 0.092),   # le haut de la cuisse
], M["pantalon"])
```

`S(centre, rayon)` est une tranche. Un bras, une lame, une mèche de cheveux : tout se décrit ainsi. Les outils sont dans `outils_modele.py`, et chaque fonction y est expliquée.

Les fichiers :

| Fichier | Rôle |
| --- | --- |
| `outils_modele.py` | La boîte à outils : loft, sphère, boîte, export |
| `heros.py` | Le héros, pièce par pièce. Les couleurs sont dans `palette()` |
| `armes.py` | Les 4 armes |
| `rendu.py` | Le style dessin animé des images d'aperçu |
| `generer.py` | Le chef d'orchestre : il lance tout |

Premiers réglages à essayer dans `heros.py` : `ECHELLE_TETE` (1.10 = tête un peu grosse, style animé), `ANGLE_BRAS` (40 = bras en A, 0 = bras en T), et les couleurs de `palette()`.

## Mesures et sens, côté Godot

- **1 unité = 1 mètre.** Le héros mesure 2,04 m avec les cheveux, pieds posés à la hauteur 0.
- **Le héros regarde vers +Z dans le .glb.** C'est la convention du format glTF, et celle qu'attendent Blender, Rigify et Mixamo pour poser un squelette. `ARCHITECTURE.md` demande qu'un personnage regarde vers −Z : dans `heros.tscn`, on tourne donc le nœud du modèle de 180° autour de Y. Une seule ligne, et le squelette reste standard.
- **Le héros a un squelette et des animations** (voir la section suivante). Le squelette est au repos en pose « bras en A ».
- **Dague, katana, lance :** l'origine est là où la main tient l'arme, la pointe vers +Y, le tranchant du katana vers +Z. On accroche l'arme à la main sans calcul.
- **Gantelets :** le fichier contient `GanteletGauche` et `GanteletDroit`. L'origine de chacun est au poignet, et ils sont déjà placés sur les poignets du héros en pose de repos.

| Modèle | Taille | Triangles |
| --- | --- | --- |
| Héros | 2,04 m | 42 550 |
| Gantelets (les deux) | 34 cm chacun | 2 640 |
| Dague | 43 cm | 2 256 |
| Katana | 1,12 m | 2 384 |
| Lance | 2,79 m | 3 292 |

## Ce que les images montrent, et ce qu'elles ne montrent pas

Les images de `apercus/` ont des aplats de couleur et des contours noirs. Ce style est fabriqué dans Blender, juste pour l'image. Les .glb, eux, ne contiennent que des couleurs simples et des parties lumineuses.

`dans_godot_sans_shader.png` montre les mêmes modèles ouverts dans Godot 4.8 tels quels : les formes et les couleurs sont là, mais sans aplats ni contours, et le métal est sombre. Le style dessin animé arrivera dans Godot avec un shader, à une étape suivante du plan.

## Ce qui reste à faire à la main

- Le visage est fait de formes plates collées sur la tête (yeux, sourcils, bouche). C'est le premier endroit à retoucher pour donner du caractère.
- Les doigts sont droits et simples.
- Le bas du manteau est fendu devant et derrière, pour que chaque pan suive sa jambe une fois le squelette posé.
- L'univers n'est pas encore choisi : ce héros est un chasseur original, sans rapport avec un personnage existant.


## Le squelette et les animations

Comme le modèle, tout est fabriqué par des scripts : pas de squelette posé à la souris, pas de Rigify ni de Mixamo. Le squelette est petit (20 os) et se règle par les chiffres du script.

| Fichier | Rôle |
| --- | --- |
| `squelette.py` | Les 20 os (bassin, colonne, bras, jambes, cape...) et **quelle pièce du héros suit quel os**. Les « poids » sont calculés : plus un point est près d'un os, plus il le suit. Aux coudes et aux genoux, il suit les deux : c'est ce qui évite un membre qui se casse net. |
| `animations.py` | **Toutes les animations**, écrites comme des suites de poses. Le début du fichier explique le langage (`E`, `Vd`, `Vise`). |
| `heros_anime.py` | Enchaîne : fabriquer le héros, le coller au squelette, enregistrer les animations. |
| `apercu_animations.py` | Prend des photos des poses d'une animation (dans `apercus/animations/`). |

Les 23 animations : `repos`, `marche`, `course` (en boucle), `saut`, `chute`, `atterrissage`, `esquive`, `touche`, `garde`, `ko`, `releve`, et les 12 coups `poings_1` à `lance_3` (arme + numéro du coup du combo).

**Les coups ont la durée exacte de `armes.gd`**, et le bras est tendu pile à l'instant `moment_touche`. Si on change ces chiffres dans `armes.gd`, il faut changer la même durée dans `animations.py` (les clés du coup) puis relancer.

### Voir une animation sans ouvrir Blender

```
"C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --python assets/modeles/scripts_blender/apercu_animations.py -- katana_1 marche-loop
```

Ça écrit `katana_1_profil.png` et `katana_1_face.png` dans `apercus/animations/` : une pose par image-clé, de gauche à droite. `-- tout` photographie les 23 animations.

### Retoucher un geste

Ouvrir `animations.py`, trouver l'animation (par exemple `_attaques_katana`), changer un chiffre dans une pose, relancer `generer.py` (voir plus haut), puis photographier pour vérifier. Un nom d'animation qui finit par `-loop` tourne en boucle dans Godot (le suffixe disparaît à l'import : `marche-loop` devient `marche`).

### Où sont accrochées les armes

Dans Godot, `heros.tscn` accroche les armes aux mains avec des `BoneAttachment3D` (`Armes/MainGauche` et `Armes/MainDroite`) : l'arme suit l'os de la main, donc le geste. La dague, le katana et la lance sont tenus par la main droite ; les poings sont un gantelet par main.

## Les créatures

Quatre créatures originales, fabriquées par les mêmes outils que le héros (lofts, squelette, poses).

| Créature | Idée | Taille | Triangles |
| --- | --- | --- | --- |
| Rôdeur | Voûté, longs bras, masque d'os, épines violettes | 1,7 m | 11 524 |
| Ombre rapide | Fine et noire, deux lames lumineuses à la place des mains | 1,85 m | 7 300 |
| Colosse | 3 mètres de roche, poings énormes, cœur et cristaux roses | 3,05 m | 12 702 |
| Mage du néant | Robe qui flotte, visage vide, halo et orbe | 2,5 m avec le halo | 6 308 |

Pour tout refabriquer (deux à trois minutes avec les images) :

```
"C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --python assets/modeles/scripts_blender/generer_monstres.py
```

Pour une seule créature, sans images : ajouter `-- colosse --sans-images` à la fin.

| Fichier | Rôle |
| --- | --- |
| `monstres.py` | Les pièces et les os de chaque créature. Les couleurs sont au début de chaque fonction `construire_...`. |
| `animations_monstres.py` | Les animations, avec le même langage de poses que le héros. |
| `generer_monstres.py` | Le chef d'orchestre : fabrique, exporte, prend les photos. |

Les quatre squelettes portent les mêmes noms d'os que le héros (`Bassin`, `Torse`, `BrasG`...). Le Mage n'a pas de jambes : il a deux os `Robe1` et `Robe2` à la place.

Chaque créature a les 8 mêmes animations, et le script Godot `scenes/ennemis/creature.gd` compte dessus :

| Animation | Quand |
| --- | --- |
| `repos` (boucle) | Elle attend |
| `marche` (boucle) | Elle avance |
| `preparation` | Elle arme son coup : c'est l'avertissement avant de frapper |
| `attaque` | Le coup part, il touche à 0,07 s |
| `touche` | Elle encaisse un coup |
| `etourdi` (boucle) | Elle est sonnée |
| `mort` | Elle tombe |
| `apparition` | Elle sort du portail |

Les images sont dans `apercus/monstres/` : `rodeur.png` montre la créature sous quatre angles, `rodeur_attaque.png` les poses d'une animation de gauche à droite.

Comme pour le héros, ces créatures sont un premier jet : les formes sont simples, et le style dessin animé des images n'existe pas encore dans Godot. Les premiers endroits à retoucher : la tête du Rôdeur, les mains du Mage, les articulations (des boules cachent les coudes et les genoux).

## Mains et coups de poing

- La main (`heros.py`, `_main`) a quatre doigts enroulés autour du manche, un pouce par-dessus et une manchette en cuir au poignet : elle est fermée dans toutes les animations.
- Les coups de poing (`animations.py`, `_attaques_poings`) forment un vrai enchaînement de boxe : garde de boxeur, direct du droit, crochet du gauche, uppercut du droit. Hanches et épaules tournent avec le coup (`lacet`) et le pied arrière pivote (`pivot`).
- Dans Godot, les coups d'un même combo se fondent l'un dans l'autre (voir `fabriquer_arbre_animation.gd`).

## Le décor : le kit de la Ville en ruine

`decor/ville/` contient 11 pièces de décor (dalle, mur, mur à fenêtre, pilier, pilier cassé, gravats, caisse, barrière de chantier, lampadaire, épave de voiture), **une pièce = un fichier .glb**. Elles sont fabriquées comme le reste, par script :

```
"C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --python assets/modeles/scripts_blender/generer_decor.py
```

- `decor.py` décrit chaque pièce (des boîtes et des cylindres) et leurs tailles de collision.
- `generer_decor.py` les range en ligne dans `sources_blender/decor_ville.blend` (collection `Pieces`), puis lance l'export.
- `exporter_lot.py` est l'**export en lot** : il lit tous les `sources_blender/decor_*.blend` et écrit un .glb par objet de la collection `Pieces`. On peut le relancer seul après avoir retouché un .blend à la main : `blender -b --python assets/modeles/scripts_blender/exporter_lot.py`. Il ne touche jamais au héros, aux armes ni aux monstres.
- La photo du kit est dans `apercus/decor_ville.png`.

Règles du kit : grille de 4 m, origine au sol au milieu de la pièce, murs le long de X avec la face « belle » vers +Z dans Godot. Les tailles de collision sont recopiées dans `scenes/zones/donjon_ville/kit_decor.gd`.

## Le boss : le Chevalier du Néant

Il se fabrique comme une créature, avec la même commande :

```
"C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --python assets/modeles/scripts_blender/generer_monstres.py -- chevalier_neant
```

| Fichier | Rôle |
| --- | --- |
| `boss.py` | Le modèle, pièce par pièce : armure, casque à cornes, cape, grande épée. 2,7 m, 16 000 triangles. |
| `animations_boss.py` | Ses 15 animations. Le début du fichier les liste. |

Trois différences avec une créature :

- **Son épée fait partie du modèle.** Elle suit l'os de la main droite. Dans une pose, on écrit seulement vers où regarde sa pointe : `epee(haut_bras, avant_bras, pointe)`.
- **Il a une cape** avec deux os (`Cape1`, `Cape2`). `traine=20` dans une pose la fait voler en arrière.
- **Pour le poser au sol, le script ne regarde que ses jambes** (`OS_DU_SOL`). Sinon la pointe de l'épée, quand elle descend, soulèverait tout le corps.

**Les horaires des coups sont écrits deux fois** : en haut de `animations_boss.py` (`TOUCHE_BALAYAGE`...) et en haut de `scenes/ennemis/chevalier_neant/chevalier_neant.gd`. Si on en change un, il faut changer l'autre et relancer Blender.

Les images sont dans `apercus/monstres/chevalier_neant*.png`.
