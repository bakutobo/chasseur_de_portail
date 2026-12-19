extends AnimationTree
class_name AnimationHeros
## AnimationHeros : choisit quelle animation joue sur le héros.
##
## Les animations elles-mêmes viennent de `heros.glb` (fabriquées dans Blender,
## voir `assets/modeles/LISEZMOI.md`). Ce script ne dessine rien : il regarde ce
## que fait le héros et dit à l'arbre d'animation quel geste jouer.
##
## L'arbre (`arbre_animation.tres`, à ouvrir dans le panneau Animation) est une
## machine à états : une case par geste, avec des flèches pour les retours
## automatiques.
##
##   sol ─────── repos / marche / course, mélangés selon la vitesse
##   saut → chute → atterrissage → sol
##   poings_1 ... lance_3 → sol      (les 12 coups : arme + numéro du coup)
##   esquive, touche, relever → sol
##   garde (reste tant que la garde est levée), ko (reste couché)
##
## Le héros appelle ce nœud : « on appelle vers le bas » (ARCHITECTURE.md, section 4).
## Les gestes qui ont une durée fixe (un coup, l'esquive) durent exactement autant
## que dans `armes.gd` et `heros.gd` : le coup touche pile quand le bras est tendu.

## Sous cette vitesse, le héros est « à l'arrêt » (en mètres par seconde).
const VITESSE_MINIMALE: float = 0.3
## Vitesse de changement du mélange repos / marche / course (plus grand = plus sec).
const VITESSE_MELANGE: float = 14.0
## Un vol plus court que ça (en secondes) ne fait pas d'atterrissage appuyé.
const DUREE_MINIMALE_EN_L_AIR: float = 0.12
## En dessous de cette vitesse verticale, le héros est considéré comme en train de tomber.
const VITESSE_CHUTE: float = -1.0

## Les cases de l'arbre qui laissent la place au sol et au saut.
const ETATS_DEPLACEMENT: Array[StringName] = [&"sol", &"saut", &"chute", &"atterrissage"]

var _vitesse_melangee: float = 0.0
var _duree_du_vol: float = 0.0
var _etait_en_l_air: bool = false
## La commande de la machine à états : c'est elle qui sait changer de case.
var _machine: AnimationNodeStateMachinePlayback


func _ready() -> void:
	active = true
	_machine = get(&"parameters/playback")
	_machine.start(&"sol")


## Appelé à chaque image par le héros.
## `vitesse_sol` : vitesse horizontale. `est_au_sol` : les pieds touchent le sol.
## `vitesse_haut` : vitesse verticale (positive = il monte).
func mettre_a_jour(vitesse_sol: float, est_au_sol: bool, vitesse_haut: float,
		est_en_garde: bool) -> void:
	var etat: StringName = _machine.get_current_node()
	if etat == &"ko":
		return

	# La garde : elle commence et finit avec la touche.
	if est_en_garde and etat != &"garde":
		_machine.start(&"garde")
		return
	if not est_en_garde and etat == &"garde":
		_machine.start(&"sol")
		return

	# Combien de temps le héros est resté en l'air, et vient-il d'atterrir ?
	var delta: float = get_physics_process_delta_time()
	var vient_d_atterrir: bool = est_au_sol and _etait_en_l_air
	var duree_du_vol: float = _duree_du_vol
	_duree_du_vol = 0.0 if est_au_sol else _duree_du_vol + delta
	_etait_en_l_air = not est_au_sol

	if not ETATS_DEPLACEMENT.has(etat):
		return  # Un coup, une esquive... : on laisse le geste finir.

	if vient_d_atterrir:
		# Un vrai saut finit par un atterrissage, une petite marche non.
		_machine.start(&"atterrissage" if duree_du_vol > DUREE_MINIMALE_EN_L_AIR else &"sol")
	elif not est_au_sol and (etat == &"sol" or etat == &"atterrissage"):
		# Il décolle (saut) ou tombe d'un bord (chute).
		_machine.start(&"saut" if vitesse_haut > VITESSE_CHUTE else &"chute")

	# Le mélange repos / marche / course suit la vitesse (sans à-coup).
	var cible: float = vitesse_sol if vitesse_sol > VITESSE_MINIMALE else 0.0
	_vitesse_melangee = move_toward(_vitesse_melangee, cible, VITESSE_MELANGE * delta)
	set(&"parameters/sol/blend_position", _vitesse_melangee)


## Un coup commence : `nom_arme` est le nom de l'arme (« Katana »), `numero` le coup du combo (1 à 3).
## Depuis la garde ou depuis le coup précédent du combo, on fond doucement vers le
## nouveau coup ; dans tous les autres cas (après une esquive...), on coupe net.
func jouer_attaque(nom_arme: String, numero: int) -> void:
	var coup: StringName = StringName("%s_%d" % [nom_arme.to_lower(), numero])
	var precedent: StringName = StringName("%s_%d" % [nom_arme.to_lower(), (numero + 1) % 3 + 1])
	var etat: StringName = _machine.get_current_node()
	if etat == &"sol" or etat == precedent:
		_machine.travel(coup)
	else:
		_machine.start(coup)


func jouer_esquive() -> void:
	_machine.start(&"esquive")


func jouer_touche() -> void:
	_machine.start(&"touche")


func jouer_ko() -> void:
	_machine.start(&"ko")


func jouer_releve() -> void:
	_machine.start(&"releve")


## Retour au repos (changement de zone, par exemple).
func jouer_repos() -> void:
	if _machine != null:
		_machine.start(&"sol")
