# Les modèles 3D

Ici se trouvent le héros et ses 4 armes. Ils ne sont pas modelés à la souris : ce sont des **scripts Python** qui les fabriquent dans Blender. On change un chiffre, on relance, le modèle est refait.

## Ce qu'il y a dans ce dossier

```
assets/modeles/
├── heros/
│   └── heros.glb         Le héros en un seul objet, pour Godot
├── armes/
│   ├── gantelets.glb     L'arme « Poings » : un gantelet par main
│   ├── dague.glb
│   ├── katana.glb
│   └── lance.glb
├── sources_blender/      Les .blend : les mêmes modèles en pièces détachées
├── apercus/              Les images pour voir le résultat
└── scripts_blender/      Les scripts qui fabriquent tout
```

`sources_blender/` et `apercus/` contiennent un fichier vide nommé `.gdignore` : il dit à Godot de ne pas regarder dedans. Sans lui, Godot essaierait d'importer les .blend et les images en double.

Deux formats pour chaque modèle, et ce n'est pas un doublon :

- le **.blend** est le fichier de travail. Chaque pièce (une botte, une mèche, la garde du katana) y est un objet séparé, encore modifiable.
- le **.glb** est le fichier livré au jeu. Tout y est soudé en un seul objet, plus léger à afficher. C'est celui que Godot lit.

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
- **Le héros n'a pas encore de squelette.** Il est en pose « bras en A », prêt pour la tâche suivante (Rigify ou Mixamo).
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
