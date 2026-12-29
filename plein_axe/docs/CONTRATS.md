# Contrats entre les parties de Plein Axe

Lis ce fichier en entier avant d'écrire du code. Il dit qui fait quoi et comment les parties se parlent.

## Règles pour tous

- Godot 4.8 stable, GDScript typé, tabulations. Identifiants en anglais, commentaires et textes affichés en **français correct avec accents** (les textes à l'écran sont lus par le joueur). Commentaires courts : le pourquoi, pas l'évidence.
- Jeu **original** : aucun nom, logo, club, joueur, stade, sponsor, compétition ni élément d'interface réel ou copié d'un jeu existant (EA, FIFA, Konami…). Pas de nom de joueur réel connu.
- **Aucun téléchargement**, aucune ressource externe. Tout est fabriqué ici, sauf les animations Quaternius (CC0) déjà sur le disque (voir Animations).
- Tu écris uniquement dans les dossiers dont tu es propriétaire. `core/`, `project.godot` et `docs/CONTRATS.md` appartiennent au chef de projet : si un changement y est nécessaire, demande-le dans ton rapport final (ou contourne proprement). Rien hors de `plein_axe/` ne doit être modifié.
- **Aucune commande git** qui écrit (add, commit, checkout, stash…) : le chef de projet enregistre.
- `class_name` : réservé à `core/` et aux classes citées ici. Ailleurs, utilise `const X := preload("res://…")`. Cela évite les conflits de cache entre agents qui travaillent en même temps.
- La simulation (`sim/`, `ai/`, `rules/`) ne touche **jamais** aux nœuds, à l'affichage, à `Time` ni à `randf()` global : uniquement `state` et `state.rng`. Elle doit tourner sans écran, plus vite que le temps réel, et donner le même match pour la même graine.
- Budget : la simulation complète (22 joueurs, IA comprise) doit tenir sous **3 ms par pas** en moyenne. Réutilise les tableaux, évite les allocations dans les boucles.
- Teste ce que tu écris en le lançant, et **regarde** tes images si c'est visuel. Ne dis « vérifié » que si tu l'as exécuté.

## Outils sur ce PC

- Godot : `Godot_v4.8-stable_win64_console.exe` (dans le PATH). Toujours avec `--audio-driver Dummy` (l'utilisateur ne veut pas de sons pendant les tests).
- Sans écran : `Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/mon_test.gd` (script `extends SceneTree`). Attention : avec `-s`, les autoloads ne sont pas toujours prêts dans `_init` ; attends une frame (`await process_frame`).
- Après un nouveau `class_name` ou un nouveau fichier importable (.glb, .png, .wav, .ogg) : `… --headless --audio-driver Dummy --path . --import`. Plusieurs agents partagent le projet : si l'import échoue pour un fichier verrouillé, réessaie.
- Images : lance une scène en petite fenêtre `--windowed --resolution 1280x720 --position 40,40 -- --test`, enregistre `get_viewport().get_texture().get_image().save_png(...)` puis quitte. Range les images dans ton dossier temporaire, pas dans le projet. Ferme toujours tes processus Godot, et seulement les tiens.
- Blender 4.5 : `"C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --factory-startup --python script.py -- args`. Son Python contient numpy (celui du PC non).
- ffmpeg est installé.

## Repère

Mètres. Origine au centre. X = longueur, Z = largeur, Y = haut. L'équipe 0 attaque vers +X en première mi-temps (`TeamState.attack_dir`). Orientation `facing` : direction `(cos f, 0, sin f)`. Quand on attaque vers +X, la droite est +Z. Les vecteurs 2D des ordres sont `(x, z)`.

## Un pas de simulation (60 par seconde)

`sim/match_sim.gd` (`class_name MatchSim extends RefCounted`) :

```
var state: MatchState
func setup(config: MatchConfig) -> void
func step(pads: Array[HumanPad]) -> void     # un pas de 1/60 s ; vide state.events au début
func snapshot() -> MatchSnapshot
func result() -> MatchResult
func request_sub(team: int, out_id: int, incoming: PlayerData) -> bool
func set_tactics(team: int, formation: String, mentality: MT.Mentality) -> void
func skip_to_end() -> void                   # finit le match rapidement (IA contre IA)
```

Ordre dans `step` : 1. `HumanControl.apply(state, pads)` ; 2. `AiDirector.think(state)` (tous les joueurs sans humain) ; 3. déplacements ; 4. contrôle du ballon, frappes, tacles, duels ; 5. `BallPhysics.step(state)` ; 6. `Referee.step(state)` ; 7. statistiques.

| Fichier | Classe | Fonctions publiques |
|---|---|---|
| `sim/ball_physics.gd` | `BallPhysics` | `static step(state)`, `static predict(ball: BallState, seconds: float, step_dt: float, state: MatchState) -> PackedVector3Array` |
| `sim/kicks.gd` | `Kicks` | `static pass_velocity(from, to, kind: MT.Act, state) -> Vector3`, `static shot_velocity(...)`, `static choose_receiver(state, passer_id, aim: Vector2, kind, assist: float) -> int`, `static perform(state, player_id)` |
| `sim/locomotion.gd` | `Locomotion` | `static step(state)`, `static top_speed(p: PlayerState) -> float`, `static time_to_reach(p, target: Vector3) -> float` |
| `sim/ball_control.gd` | `BallControl` | `static step(state)` |
| `ai/ai_director.gd` | `AiDirector` | `func setup(state)`, `func think(state)` |
| `rules/referee.gd` | `Referee` | `func setup(state)`, `func step(state)` |
| `controls/human_control.gd` | `HumanControl` | `func setup(state)`, `func apply(state, pads)`, `func active_player(human: int) -> int`, `func charge(human: int) -> float` |
| `controls/human_pad.gd` | `HumanPad` | état brut d'une manette pour un pas |

`HumanPad` : `move: Vector2` (déjà dans le repère du terrain `(x, z)`, tourné selon la caméra), `right: Vector2`, `held: Dictionary` et `pressed: Dictionary` et `released: Dictionary` (clés String : `pass, through, lob, shot, sprint, finesse, shield, switch, skill, tackle, slide, press2, keeper_rush, tactic_up, tactic_down`).

## Contacts et gestes

- Une action acceptée fixe `move`, `move_time = 0`, `move_len`, `move_contact`, `move_dir`, `move_left`, `locked`. Le ballon part **au temps `move_contact`**. L'affichage cale l'animation dessus : à `move_contact`, le pied (ou la tête, la main) touche le ballon.
- Élan court pour rester réactif : passe 0,10 à 0,16 s, tir 0,16 à 0,24 s, tacle debout 0,12 s, glissé 0,15 s avant contact.
- Un ballon contrôlé (`ball.owner`) reste un vrai ballon : le porteur le pousse devant lui à chaque foulée, il n'est jamais collé. Plus le sprint est rapide et la note de conduite faible, plus la touche est longue.

## Phases et remises en jeu

`Referee` est seul à changer `state.phase`, le chrono, `restart`, les cartons et le score. Pendant une remise en jeu : `restart = { team, taker, pos, ready, indirect }`. Le moteur interdit de toucher le ballon sauf au `taker` ; quand `ready` est vrai, l'ordre `PASS/LOB/CROSS/SHOT…` du tireur (humain ou IA) joue le ballon, la phase redevient `PLAY` et un événement `BALL_KICK` part. Penalty et tirs au but : `SHOT` avec `aim` et `power` ; le gardien plonge avec `GK_DIVE`. L'arbitre replace les joueurs (marche ou course réelles, téléportation seulement pendant un écran masqué).

## Événements (`state.emit`)

`data` par type : `PASS {kind, to, dist}` ; `SHOT {xg, on_target, dist, speed, header}` ; `GOAL {scorer, assist, own_goal, penalty, minute}` (team = équipe qui marque) ; `SAVE {held, hard}` ; `FOUL {victim, severity 0..1, free_kick_dist}` ; `YELLOW/RED {second}` ; `SUBSTITUTION {out, in}` (PlayerData) ; `BALL_KICK {power 0..1, kind}` ; `BALL_BOUNCE {speed}` ; `POST {speed}` ; `WHISTLE {kind: "short","long","end"}` ; `ADDED_TIME {minutes}` ; `SHOOTOUT_KICK {scored}` ; `OFFSIDE {line_x}` ; `PERIOD_START {period}`.

Champ `team` : `SAVE` = équipe du gardien ; `YELLOW`, `RED`, `FOUL`, `OFFSIDE` = équipe fautive ; `CORNER`, `THROW_IN`, `GOAL_KICK`, `FREE_KICK`, `PENALTY_AWARDED` = équipe qui joue le ballon ; `GOAL` = équipe qui marque. Équipe 0 = équipe locale.

`TACKLE_MISSED` avec `data.contact = true` porte `{victim, severity 0..1, from_behind, ball_played}` : c'est la matière première de l'arbitre pour les fautes.

## Affichage

- `match/match.tscn` + `match/match.gd` : lit `Game.pending`, crée `MatchSim`, avance dans `_physics_process`, garde les deux dernières photos et un tampon de 12 s pour les ralentis ; en `_process`, demande à l'affichage de dessiner l'interpolation. À la fin : `Game.finish_match(sim.result())`.
- `view/match_view.gd` : `setup(state: MatchState, config)`, `render(a: MatchSnapshot, b: MatchSnapshot, t: float, delta: float)`, `on_event(ev)`. Ne lit que les photos.
- `view/player_view.gd` : un joueur (modèle, maillot, visage, animations).
- `view/camera_rig.gd`, `view/replay.gd`, `hud/`.
- `stadium/stadium.gd` : `build(stadium_id, time_of_day, weather, home: TeamData, away: TeamData, quality: String)`, `set_excitement(level 0..1, team)`, `goal(team)`, `net_hit(side: int, pos: Vector3, vel: Vector3)`. Fournit pelouse, lignes, buts et filets, tribunes, public, panneaux, ciel, lumières, météo. Identifiants : `arena` (grande arène moderne couverte), `bowl` (chaudron), `park` (petit stade de quartier), `coast` (stade ouvert en bord de mer), `training` (centre d'entraînement).
- `stadium/ball.tscn` : ballon (nœud racine Node3D, rayon 0,11 m).

## Joueurs 3D (`assets/players/`)

- `player.glb` : un footballeur, squelette aux noms d'os Quaternius UAL1 (`DEF-hips`, `DEF-thigh.L`…), regard du modèle vers **+Z** en repos, 1,80 m, origine entre les pieds. Matériaux séparés nommés : `skin`, `shirt`, `shorts`, `socks`, `boots`, `gloves`, `eyes`, `hair`. Maillages séparés pour les coiffures `Hair_00`…, barbes `Beard_00`…, gants `Gloves`, manches longues `Sleeves`. UV du maillot décrits dans `assets/players/README.md` (zone avant, dos pour numéro et nom, manches).
- `anims/player_anims.glb` (gestes de champ) et `anims/special_anims.glb` (gardien, célébrations, chutes, arbitre) : tous les gestes de `MT.Move`, nommés comme listés dans `assets/players/README.md`, avec le temps de contact de chacun (`assets/players/anims/anims.json` et `special_anims.json` : `{ "nom": { "length", "contact", "loop", "speed" } }`).
- `view/kit_painter.gd` fabrique la texture du maillot (motif, couleurs, numéro, nom).

## Données

Autoload `Db` (`data/db.gd`) :

```
func clubs() -> Array[TeamData]                # tous les clubs
func nations() -> Array[TeamData]              # sélections
func leagues() -> Array[Dictionary]            # { id, name, country, tier, team_ids, color, trophy }
func team(id: int) -> TeamData
func player(id: int) -> PlayerData
func team_of(player_id: int) -> TeamData
func overall(p: PlayerData, pos := -1) -> int  # note générale à un poste
func team_rating(t: TeamData) -> Dictionary    # { att, mid, def, overall }
func auto_lineup(t: TeamData) -> void          # remplit lineup et bench (blessés et suspendus exclus)
func pos_name(pos: int) -> String              # « BU », « MC »… en français
func nation_name(code: String) -> String
func reset() -> void                           # recharge la base d'origine
func free_agents() -> Array[PlayerData]
```

Autoload `SaveGame` (`competitions/save_game.gd`) et classes `competitions/` : calendrier, championnat, coupe, tournoi, carrière. API décrite par son auteur dans `competitions/README.md`.

Autoload `AudioHub` (`audio/audio_hub.gd`) :

```
func play_ui(name: String) -> void             # move, select, back, error, whoosh, coin
func play_music(mood: String) -> void          # menu, prematch, celebration, none
func start_match_ambience(home: TeamData, away: TeamData, size: float) -> void
func stop_match_ambience() -> void
func set_excitement(level: float, team: int) -> void
func on_event(ev: Dictionary, listener: Vector3) -> void   # sons du match depuis les événements
func footstep(pos: Vector3, speed: float) -> void
```

## Interface

Tous les écrans vont dans `ui/`, pilotables au clavier, à la souris et à la manette. `ui/boot.tscn` → `ui/main_menu.tscn`. Thème commun `ui/theme/`.

## Modules indépendants (chacun dans son dossier)

- `commentary/commentator.gd` (RefCounted) : `setup(config: MatchConfig)`, `on_event(ev: Dictionary, state: MatchState) -> Dictionary` qui rend `{}` ou `{ text: String, priority: int, duration: float, key: String }`. Texte écrit seulement ; `key` identifie la phrase pour une voix éventuelle plus tard. Ne touche ni aux nœuds ni au son.
- `trophies/` et `assets/trophies/` : `trophies/trophy.gd` avec `static func make(trophy_id: String, c1: Color, c2: Color) -> Node3D` (0,3 à 0,7 m de haut, origine au pied). Identifiants : `val1, val2, kel1, sol1, cup, continental, nations`.
- `training/` : ateliers d'entraînement (après la première version jouable).
- `cinematics/` : entrée des équipes, remise de la coupe (après les animations et les trophées).
