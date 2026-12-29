# competitions/ : compétitions, carrière et sauvegarde

Logique seule, sans interface. Tout l'état d'une partie est en données simples (`mode.state`), sauvegardable tel quel.

| Fichier | Rôle |
|---|---|
| `mode.gd` | socle commun aux quatre modes |
| `season_mode.gd`, `cup_mode.gd`, `tournament_mode.gd` | championnat, coupe, tournoi des nations (24) |
| `career.gd`, `market.gd`, `people.gd` | carrière, transferts, vie des joueurs |
| `comps.gd`, `cal.gd` | classements, tableaux, tirages, dates |
| `quick_sim.gd`, `squad.gd` | match simulé, compositions |
| `save_game.gd` | autoload `SaveGame` |
| `db_link.gd` | accès à `Db`, photo de l'état modifié |

## Créer une partie

```gdscript
const Season := preload("res://competitions/season_mode.gd")
const Cup := preload("res://competitions/cup_mode.gd")
const Tournament := preload("res://competitions/tournament_mode.gd")
const Career := preload("res://competitions/career.gd")

var mode = Season.create("val1", team_id)            # graine et année facultatives
var mode = Cup.create(team_ids, user_team_id, "Coupe de l'Axe")
var mode = Tournament.create(nation_team_id)
var mode = Career.create(team_id, "Nom du manager")
```

**`create` et `load_game` appellent `Db.reset()`** : ne gardez pas d'anciens `TeamData` / `PlayerData`, redemandez-les.

## Jouer

```gdscript
var config: MatchConfig = mode.next_match_config()   # avance le temps jusqu'au jour du match ; null s'il n'y en a plus
Game.start_match(config, scene_de_retour)
# au retour :
var fiches: Array = mode.apply_result(Game.last_result)   # simule le reste du jour, passe au lendemain, sauvegarde auto
# ou bien, sans jouer :
var result: MatchResult = mode.sim_next_match()
```

Le mode vit dans votre écran : gardez-le dans un endroit qui survit au changement de scène (ou rechargez l'emplacement `auto`, mais un mode gardé en mémoire est préférable). `config.human_teams` vaut `[0]` ou `[1]` ; à deux joueurs, l'écran le complète. Un résultat `abandoned` est ignoré : le match reste à jouer.

## Commun aux quatre modes

| Méthode | Rend |
|---|---|
| `kind()` | `"season"`, `"cup"`, `"tournament"`, `"career"` |
| `today()`, `today_text()` | numéro de jour, « samedi 14 août 2027 » |
| `user_team_id()`, `user_team()` | |
| `next_fixture(tid := -2)` | fiche + `comp_name`, `round_name`, ou `{}` (n'avance pas le temps) |
| `match_today()`, `advance_day()` | `advance_day` joue tout le jour (votre match compris, simulé) |
| `advance_to_next_match()` | `{ reason, day, fixture }` ; reason : `match`, `over`, et en carrière `offer`, `season_end`, `sacked` |
| `is_over()`, `simulate_to_end()` | |
| `competitions()`, `comp(id)`, `fixtures_of(tid)` | |
| `table(comp_id, groupe := -1)` | lignes `{ rank, team, played, won, drawn, lost, gf, ga, gd, pts, form }` |
| `scorers(comp_id, n)`, `assists`, `best_ratings` | `{ player_id, team_id, goals, assists, apps, yellow, red, rating }` |
| `clean_sheets(comp_id, n)` | `{ player_id, team_id, sheets, apps }` |
| `team_form(tid)` | 5 derniers : `"V"`, `"N"`, `"D"` |
| `set_lineup(lineup, bench)`, `use_auto_lineup()`, `prepare_lineup()` | voir ci-dessous |
| `summary()` | `{ kind, club, season, date }` |

Signaux : `day_played(day, fiches)`, `competition_event({ type: "draw"|"champion", comp, ... })`.

**Composition** : tant que le joueur n'a rien choisi, la meilleure équipe du jour est alignée. S'il modifie `TeamData.lineup` / `bench` (ou appelle `set_lineup`), elle devient sa composition préférée ; les absents sont remplacés le temps de leur absence. Un écran de composition appelle d'abord `mode.prepare_lineup()` pour afficher l'équipe du jour. Changer `formation` repasse en automatique.

### Structures

- **Compétition** : `{ id, type: "league"|"cup"|"groups", name, teams, rounds: [{ name, day, ko }], fixtures, champion, runner_up, groups, phase, alive }`.
  Identifiants : `league:val1`, `league:val2`, `league:kel1`, `league:sol1`, `cup:VAL`, `cup:KEL`, `cup:SOL`, `continental`, `cup`, `nations`.
- **Fiche de match** : `{ id, comp, round, day, home, away, played, score: [d, e], pens: [-1, -1], extra, neutral, ko, group }`.
- **Dates** : `preload("res://competitions/cal.gd")` : `text(day)`, `date_of(day)`, `window_at(day)` (`"été"`, `"hiver"`, `""`).

`tournament_mode.gd` : `tournament()`, `still_in()`, `champion()`, `group_name(i)`. `cup_mode.gd` : `cup()`, `still_in()`, `champion()`. `season_mode.gd` : `league()`, `champion()`.

## Carrière

Boucle conseillée :

```gdscript
var r = career.advance_to_next_match()
match r.reason:
	"match": pass          # écran d'avant-match, puis next_match_config()
	"offer": pass          # career.offers()
	"season_end": pass     # career.state.season_report
	"sacked": pass         # career.state.job_offers puis career.accept_job(id)
```

`next_match_config()` et `sim_next_match()` passent par-dessus `offer` et `season_end` (les courriers restent). `career.stop_on_offers = false` supprime l'arrêt sur offre.

**Lecture** : `squad()`, `youth_players()`, `free_agents()`, `finances()` (`balance, transfer_budget, wage_bill, wage_cap, season, history`), `board()` (`confidence` 0..100, `objectives: [{ type, text, met }]`), `inbox()`, `unread_count()`, `mark_read(id)`, `offers()`, `reports()`, `league_of(tid)`, `league_teams(lid)`, `user_league_comp()`, `strength_rank(tid)`, `on_loan(pid)`, `wage_bill()`, `scout_cost()`.
`state` : `history`, `trophies`, `season_report`, `job_offers`, `listed`, `training`, `missions`, `transfers` (`{ day, player, name, from, to, fee }`), `loans`, `league_info` (`name, country, tier, color, trophy`).

**Actions** (les réponses sont `{ ok, status?, message }`, message en français prêt à afficher) :

| Action | Détails |
|---|---|
| `search_players(filtres)` | `pos, line (0..3), name, min_rating, max_age, max_value, free_only, league_id, sort ("rating","value","age","wage"), limit` |
| `quote(pid)` | `{ asking, wage_demand, value, interested }` |
| `make_offer(pid, indemnité, salaire, années)` | `status` : `accepted`, `counter` (`counter_fee`, `wage_demand`), `rejected`, `refused`, `closed`, `funds` |
| `sign_free_agent(pid, salaire, années)` | possible toute l'année |
| `request_loan(pid)`, `loan_out(pid)` | jusqu'à la fin de la saison |
| `set_transfer_listed(pid, bool)` | attire des offres |
| `accept_offer(id)`, `reject_offer(id)`, `counter_offer(id, montant)` | offres `{ id, player, club, fee, expires }` |
| `renew_contract(pid, salaire, années)`, `release_player(pid)` | |
| `promote_youth(pid)`, `release_youth(pid)` | centre de formation |
| `send_scout(code_nation, poste)`, `sign_prospect(report_id, index)` | rapport 3 semaines après : `{ id, nation, pos, players: [{ name, age, pos, rating, potential_min, potential_max, fee, signed, data }] }` |
| `set_training(focus, intensité)` | `balanced, attacking, defending, physical, technical, tactical, youth, recovery` ; 0, 1, 2 |
| `accept_job(team_id)` | |

**Courriers** : `{ id, day, from, subject, body, read, action }`, `action` = `{}` ou `{ type: "offer", offer }`, `{ type: "job", team }`, `{ type: "player", player }`, `{ type: "report", report }`. Une action peut être périmée (offre expirée) : vérifier avant d'afficher le bouton.
Signaux : `mail_received(message)`, `season_ended(report)`.

**Lire les clubs** : `Db.team(id)`, `Db.leagues()` (tenu à jour après les montées). Les jeunes du centre ne sont dans aucune équipe : passer par `youth_players()`, pas par `Db.player`.

## Sauvegarde (autoload `SaveGame`)

```gdscript
SaveGame.save_game("carriere1", mode) -> bool      # sinon SaveGame.last_error
SaveGame.load_game("carriere1") -> RefCounted      # le mode restauré, ou null
SaveGame.list_saves()   # [{ slot, kind, club, season, date, saved_at }], la plus récente d'abord
SaveGame.has_save(slot), SaveGame.delete_save(slot)
SaveGame.autosave_on = false                       # emplacement "auto", écrit après chaque match du joueur
```

Écriture par fichier temporaire, relecture, puis renommage ; la précédente reste en `.bak` et sert si la principale est abîmée. Format : en-tête, résumé JSON, données `var_to_bytes` **sans objets**, compressées, avec empreinte SHA-256.

## Match simulé

```gdscript
QuickSim.simulate(home, away, { rng | seed, neutral, extra_time, shootout, injuries, form: [-1..1, -1..1], lineups: [bool, bool] }) -> MatchResult
```

## Essais

```
Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/comp_quicksim_test.gd
…comp_calendar_test.gd   …comp_save_test.gd
…comp_career_test.gd -- <saisons> <club 0..63> <graine>     (10 saisons par défaut)
```

## Limites connues

- La carrière ne contient pas de matchs internationaux (ni tournoi d'été entre deux saisons).
- Coupes à match unique, sans aller-retour. La Ligue des Sommets n'existe qu'en carrière.
- Montées et descentes : trois clubs entre les deux niveaux de Valdorie seulement (les autres pays n'ont qu'une division).
- Sur vingt saisons et plus, les valeurs et salaires moyens baissent lentement (environ 15 à 20 % en 25 saisons), le niveau reste stable.
