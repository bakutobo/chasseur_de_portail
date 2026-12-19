extends SceneTree
## Fabrique `arbre_animation.tres`, l'arbre d'animation du héros.
##
## Ce n'est pas un script du jeu : c'est un outil qu'on lance à la main quand on
## ajoute ou renomme une animation. Dans un terminal, à la racine du projet :
##
##   Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scenes/heros/fabriquer_arbre_animation.gd
##
## (Godot doit être fermé, ou recharger le projet ensuite.) On peut aussi ouvrir
## `arbre_animation.tres` dans l'éditeur et le retoucher à la souris : le résultat
## est le même, mais ce script le refait propre et complet.

const SORTIE: String = "res://scenes/heros/arbre_animation.tres"

## La vitesse (m/s) à laquelle chaque animation du sol est jouée à fond.
const VITESSE_MARCHE: float = 7.0
const VITESSE_COURSE: float = 12.0

## Les animations simples : une case chacune, avec ce qui se passe à la fin.
## nom -> case d'arrivée (« » = on y reste).
const ENCHAINEMENTS: Dictionary = {
	"saut": "chute",
	"chute": "",
	"atterrissage": "sol",
	"esquive": "sol",
	"touche": "sol",
	"garde": "",
	"ko": "",
	"releve": "sol",
	"poings_1": "sol", "poings_2": "sol", "poings_3": "sol",
	"dague_1": "sol", "dague_2": "sol", "dague_3": "sol",
	"katana_1": "sol", "katana_2": "sol", "katana_3": "sol",
	"lance_1": "sol", "lance_2": "sol", "lance_3": "sol",
}
## Le temps (secondes) pour fondre d'un geste dans le suivant.
const FONDU: Dictionary = {"atterrissage": 0.15, "touche": 0.1, "releve": 0.15}
const FONDU_PAR_DEFAUT: float = 0.12
## Le fondu entre deux coups (court : le coup doit rester sec).
const FONDU_COUP: float = 0.07
const ARMES: Array[String] = ["poings", "dague", "katana", "lance"]


func _init() -> void:
	var machine: AnimationNodeStateMachine = AnimationNodeStateMachine.new()

	# La case « sol » : trois animations mélangées selon la vitesse.
	var sol: AnimationNodeBlendSpace1D = AnimationNodeBlendSpace1D.new()
	sol.min_space = 0.0
	sol.max_space = VITESSE_COURSE
	sol.add_blend_point(_animation("repos"), 0.0)
	sol.add_blend_point(_animation("marche"), VITESSE_MARCHE)
	sol.add_blend_point(_animation("course"), VITESSE_COURSE)
	machine.add_node("sol", sol, Vector2(0, 0))

	var rang: int = 0
	for nom: String in ENCHAINEMENTS:
		machine.add_node(nom, _animation(nom), Vector2(300 + 260 * (rang / 6), 140 * (rang % 6) - 300))
		rang += 1
	machine.add_transition("Start", "sol", _transition(false, 0.0))

	for nom: String in ENCHAINEMENTS:
		var suite: String = ENCHAINEMENTS[nom]
		if suite != "":
			machine.add_transition(nom, suite, _transition(true, FONDU.get(nom, FONDU_PAR_DEFAUT)))

	# Les coups s'enchainent en douceur : de la garde (« sol ») vers un coup, et d'un
	# coup au suivant du combo (1 -> 2 -> 3 -> 1). Sans ces flèches, la pose sauterait.
	for arme: String in ARMES:
		for numero: int in range(1, 4):
			var suivant: String = "%s_%d" % [arme, numero % 3 + 1]
			machine.add_transition("sol", "%s_%d" % [arme, numero], _transition(false, FONDU_COUP, false))
			machine.add_transition("%s_%d" % [arme, numero], suivant, _transition(false, FONDU_COUP, false))

	var erreur: Error = ResourceSaver.save(machine, SORTIE)
	print("Arbre d'animation écrit dans ", SORTIE, " (code ", erreur, ")")
	quit()


func _animation(nom: String) -> AnimationNodeAnimation:
	var noeud: AnimationNodeAnimation = AnimationNodeAnimation.new()
	noeud.animation = nom
	return noeud


# Une flèche entre deux cases. `automatique` : elle se prend toute seule à la fin
# de l'animation. `fondu` : la durée du mélange entre les deux gestes.
func _transition(automatique: bool, fondu: float, auto_avance: bool = true) -> AnimationNodeStateMachineTransition:
	var transition: AnimationNodeStateMachineTransition = AnimationNodeStateMachineTransition.new()
	transition.xfade_time = fondu
	# Une flèche « manuelle » ne se prend que quand le script le demande (travel).
	if auto_avance:
		transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	else:
		transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
	if automatique:
		transition.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
	return transition
