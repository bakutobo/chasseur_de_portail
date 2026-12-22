extends RefCounted
class_name GestesDeLaCinematique
## GestesDeLaCinematique : les gestes du Chevalier du Néant pour son entrée,
## posés à la main par script (`assets/animations/boss/`, voir son LISEZMOI).
##
## Ils sont dans un fichier à part, `chevalier_neant_cinematique.glb` (le
## squelette du boss et ses gestes, sans le modèle) : le boss garde tous ses
## gestes de combat, on lui AJOUTE ceux de la cinématique, rangés sous le nom
## « cinematique » :
##     cinematique/assis          assis, les poings sur les genoux, l'épée dans le droit
##     cinematique/se_lever       il pousse sur ses genoux et se dresse, bien droit
##     cinematique/debout         debout, droit, l'épée basse à sa droite
##     cinematique/marche_lente   il marche, l'épée tenue comme dans « debout »

const FICHIER: PackedScene = preload("res://assets/modeles/monstres/chevalier_neant_cinematique.glb")
const BIBLIOTHEQUE: StringName = &"cinematique"

const ASSIS: StringName = &"cinematique/assis"
const SE_LEVER: StringName = &"cinematique/se_lever"
const DEBOUT: StringName = &"cinematique/debout"
const MARCHE_LENTE: StringName = &"cinematique/marche_lente"

# La bibliothèque, préparée une seule fois.
static var _bibliotheque: AnimationLibrary = null


## Ajoute les gestes de la cinématique au boss (une fois suffit).
static func ajouter(boss: Node) -> void:
	var lecteur: AnimationPlayer = boss.find_children("*", "AnimationPlayer", true, false)[0]
	if lecteur.has_animation_library(BIBLIOTHEQUE):
		return
	if _bibliotheque == null:
		_bibliotheque = _preparer(lecteur)
	lecteur.add_animation_library(BIBLIOTHEQUE, _bibliotheque)


# Les pistes du fichier disent « tel os de tel squelette ». Le chemin vers le
# squelette n'est pas forcément le même que dans le boss : on le recopie
# depuis un de ses gestes (comme `DeplacementAnime`).
static func _preparer(lecteur_du_boss: AnimationPlayer) -> AnimationLibrary:
	var scene: Node = FICHIER.instantiate()
	var lecteur: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var source: AnimationLibrary = lecteur.get_animation_library(&"")
	var reference: Animation = lecteur_du_boss.get_animation(&"repos")
	var prefixe: String = String(reference.track_get_path(0)).get_slice(":", 0)
	var bibliotheque: AnimationLibrary = AnimationLibrary.new()
	for nom: StringName in source.get_animation_list():
		var geste: Animation = source.get_animation(nom).duplicate(true)
		for piste: int in geste.get_track_count():
			var os: String = String(geste.track_get_path(piste)).get_slice(":", 1)
			geste.track_set_path(piste, NodePath(prefixe + ":" + os))
		bibliotheque.add_animation(nom, geste)
	scene.free()
	return bibliotheque
