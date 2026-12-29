extends Node
## Autoload Game : passe d'un ecran a l'autre et lance les matchs.

signal match_finished(result: MatchResult)

const MATCH_SCENE := "res://match/match.tscn"
const MENU_SCENE := "res://ui/main_menu.tscn"

var pending: MatchConfig            ## lu par match.tscn a son demarrage
var last_result: MatchResult
var return_scene: String = MENU_SCENE  ## ecran ou revenir apres le match
var mode: RefCounted                 ## competition ou carriere en cours (competitions/README.md)


## Lance un match ; a la fin, revient sur `back` (l'ecran relit last_result s'il en a besoin).
func start_match(config: MatchConfig, back := MENU_SCENE) -> void:
	pending = config
	return_scene = back
	last_result = null
	goto(MATCH_SCENE)


## Appele par la scene de match quand tout est fini.
func finish_match(result: MatchResult) -> void:
	last_result = result
	match_finished.emit(result)
	goto(return_scene)


func goto(scene: String) -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred(scene)


## Match par defaut, pour les essais.
func quick_config() -> MatchConfig:
	var c := MatchConfig.new()
	var teams: Array = Db.clubs()
	c.home = teams[0]
	c.away = teams[1]
	c.stadium_id = c.home.stadium_id
	c.half_minutes = float(Settings.get_v("half_minutes"))
	c.difficulty = int(Settings.get_v("difficulty")) as MT.Difficulty
	return c
