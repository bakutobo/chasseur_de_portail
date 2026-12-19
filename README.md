# Chasseur de Portails

C'est un jeu qui consiste à chasser des créatures dans des portails. Le but est de nettoyer les donjons.

Le jeu est refait dans **Godot 4.8**, avec des modèles 3D faits dans **Blender**.

## Ouvrir le projet

1. Lancer Godot 4.8.
2. Cliquer sur « Importer », choisir le fichier `project.godot` de ce dossier.
3. Cliquer sur « Importer et éditer ».

## Où ranger quoi

| Dossier | Ce qu'on y met |
| --- | --- |
| `autoload/` | Les scripts toujours chargés, appelables de partout (`Evenements`, `Partie`) |
| `scenes/` | Le héros, les ennemis, les zones : chaque scène (`.tscn`) avec son script (`.gd`) à côté |
| `ui/` | Les menus, la barre de vie, l'interface |
| `scripts/` | Les scripts qui n'appartiennent à aucune scène |
| `assets/modeles/` | Les modèles 3D (`.blend` et `.glb` exportés de Blender) |
| `assets/textures/` | Les images et textures (`.png`, `.kra` de Krita) |
| `assets/sons/` | Les bruitages |
| `assets/musique/` | Les musiques |
| `ancienne-version/` | La V33 en HTML, pour s'en inspirer (Godot l'ignore) |

## Règles du projet

Tout est expliqué dans [ARCHITECTURE.md](ARCHITECTURE.md) : le rangement, la scène principale, les autoloads et les règles de nommage. À lire avant d'ajouter un fichier.

En résumé :

- Noms de fichiers et dossiers en minuscules, avec des `_` à la place des espaces : `heros.tscn`, `boss_golem.gd`.
- Pas d'accents dans les noms de fichiers, de nœuds, de variables ou de fonctions.
- Un script se range à côté de sa scène.
