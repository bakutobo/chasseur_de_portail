# data/ : l'univers de Plein Axe

Tout est inventé. La base est fabriquée au démarrage avec une graine fixe (même monde à chaque fois), en 0,3 s environ.

## Fichiers

| Fichier | Contenu |
|---|---|
| `db.gd` | autoload `Db` : l'API des contrats |
| `club_defs.gd` | 4 divisions, 64 clubs, 11 rivalités, 24 nations (écrits à la main) |
| `names.gd` | 13 cultures de noms |
| `generator.gd` | effectifs, notes, apparence, argent, maillots de gardien, sélections |
| `ratings.gd` | pondérations par poste et malus hors poste |
| `lineup.gd` | 11, banc (9 au plus), tireurs, capitaine |
| `kits.gd` | contraste des maillots |

## À savoir pour les autres parties

- Identifiants : clubs 1 à 64, sélections 101 à 124. `league_id` : `val1`, `val2` (Valdorie, niveaux 1 et 2), `kel1`, `sol1`. Celui d'une sélection est vide.
- `leagues()` ajoute `country_code` à `country` (nom affichable). `color` est un `Color`, `trophy` le nom du trophée.
- Les tableaux renvoyés par `clubs()`, `nations()`, `free_agents()` sont ceux de la base : la carrière les modifie directement. `team_of` suit les transferts, `reset()` refait tout (les anciens objets ne sont plus ceux de la base).
- Une sélection contient des **copies** des joueurs de club (identifiants et numéros propres). `source_id` donne l'original ; reporter blessures et statistiques est à la charge des compétitions. Si `source_id` vaut -1, le joueur n'a pas de club.
- Agents libres : numéro 0, contrat 0, `team_of` renvoie `null`. Le recruteur attribue le numéro.
- `kits_for(home, away)` renvoie des noms de propriétés : `home.get(k[0])`, `away.get(k[1])`, avec `"kit_home"` ou `"kit_away"`.
- `rival_of(team_id)` : le rival, ou `null`.
- Écusson : `shape` parmi shield, round, diamond, hexagon, banner ; `symbol` parmi anchor, arrow, barrel, bear, bell, bird, bolt, book, castle, crown, eagle, fish, flame, flower, fox, gear, globe, hammer, lamp, leaf, lion, mill, moon, mountain, palm, rail, star, sun, torch, tower, tree, vase, wave, wind, wolf.
- `tactics` contient aussi `style` : possession, pressing, counter, direct, wings, defensive.
- Archétype du joueur : `archetype`.

## Test

```
Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/data_test.gd
```
