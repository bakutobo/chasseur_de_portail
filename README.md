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
| `scenes/` | Les scènes Godot (`.tscn`) : le héros, les ennemis, les niveaux |
| `scripts/` | Le code en GDScript (`.gd`) |
| `ui/` | Les menus, la barre de vie, l'interface |
| `assets/modeles/` | Les modèles 3D (`.blend` et `.glb` exportés de Blender) |
| `assets/textures/` | Les images et textures (`.png`, `.kra` de Krita) |
| `assets/sons/` | Les bruitages |
| `assets/musique/` | Les musiques |
| `ancienne-version/` | La V33 en HTML, pour s'en inspirer (Godot l'ignore) |

## Règles de nommage

- Noms de fichiers et dossiers en minuscules, avec des `_` à la place des espaces : `heros.tscn`, `boss_golem.gd`.
- Pas d'accents dans les noms de fichiers.
