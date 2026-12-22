extends Node
class_name BruitsDuBoss
## BruitsDuBoss : les bruits du corps du Chevalier du Néant.
##
## Posé comme enfant du boss (par `EntreeDuBoss`), il écoute le geste en cours
## et fait les bruits au bon moment, sans toucher au script du boss :
##   - ses pas lourds (`boss_pas`), deux par cycle de marche ou de course ;
##   - sa lame qui racle les dalles (`boss_epee_racle`) quand il se ramasse
##     pour charger.

## Les gestes de marche, et à quels moments du cycle (de 0 à 1) un pied se pose.
const GESTES_DE_MARCHE: Array[StringName] = [&"cinematique/marche_lente"]
## Ses allures de combat (voir `DeplacementAnime`) : le gauche se pose à 0, le droit à la moitié.
const DEBUT_DES_ALLURES: String = "deplacement/"
const POSES_DU_PIED: Array[float] = [0.05, 0.55]
## Les gestes où l'épée racle le sol.
const GESTES_QUI_RACLENT: Array[StringName] = [&"charge_prep"]
const VOLUME_DES_PAS: float = 2.0

var _joueur: AnimationPlayer = null
var _geste_precedent: StringName = &""
var _part_precedente: float = 0.0


func _ready() -> void:
	var boss: Node = get_parent()
	var joueurs: Array[Node] = boss.find_children("*", "AnimationPlayer", true, false)
	if not joueurs.is_empty():
		_joueur = joueurs[0] as AnimationPlayer


func _process(_delta: float) -> void:
	if _joueur == null or not _joueur.is_playing():
		return
	var geste: StringName = _joueur.current_animation
	var duree: float = maxf(0.01, _joueur.current_animation_length)
	var part: float = fposmod(_joueur.current_animation_position / duree, 1.0)
	var boss: Node3D = get_parent() as Node3D
	if geste != _geste_precedent:
		_geste_precedent = geste
		_part_precedente = part
		if geste in GESTES_QUI_RACLENT:
			Sons.jouer("boss_epee_racle", boss.global_position)
		return
	if geste in GESTES_DE_MARCHE or String(geste).begins_with(DEBUT_DES_ALLURES):
		for moment: float in POSES_DU_PIED:
			# Le pied se pose entre la dernière image et celle-ci (le cycle peut boucler).
			var passe: bool = (_part_precedente < moment and part >= moment) \
					or (part < _part_precedente and (moment > _part_precedente or moment <= part))
			if passe:
				Sons.jouer("boss_pas", boss.global_position, VOLUME_DES_PAS)
	_part_precedente = part
