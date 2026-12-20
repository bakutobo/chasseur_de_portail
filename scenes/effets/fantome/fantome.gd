extends Node3D
class_name Fantome
## Fantome : un double doré et translucide du héros (compétence « Double » du
## Fruit d'Écho). Il reste où le héros était et rejoue ses derniers coups :
## mêmes gestes, mêmes dégâts, sur ce qui se trouve devant lui.
##
## Il est fabriqué au moment voulu : le même modèle que le héros, la même épée,
## un lecteur de gestes à lui qui emprunte les gestes du héros, et une matière
## dorée posée sur tout.

const SHADER: Shader = preload("res://scenes/effets/fantome/fantome.gdshader")
const MODELE: PackedScene = preload("res://assets/modeles/chevalier/chevalier.glb")
const EPEE: PackedScene = preload("res://assets/modeles/chevalier/epee.glb")
const COULEUR: Color = Color("e8d38a")
## Ce que touche un coup du fantôme : une part de tarte devant lui.
const PORTEE: float = 2.6
const OUVERTURE: float = 0.0
const DUREE_APPARITION: float = 0.15
const DUREE_DISPARITION: float = 0.5
const FONDU_GESTE: float = 0.1

## Appelé à chaque coup que le fantôme donne : (cibles touchées, fiche du geste).
signal coup_donne(cibles: Array[Node3D], geste: Dictionary)

var _joueur: AnimationPlayer = null
var _matiere: ShaderMaterial = null


## Crée le fantôme à la place du héros. `gestes` : les coups à rejouer, chacun
## { "animation", "duree", "moment_touche", "degats" }.
static func creer(heros: Heros, modele_du_heros: Node3D, joueur_du_heros: AnimationPlayer,
		epee_du_heros: Node3D) -> Fantome:
	var fantome := Fantome.new()
	heros.get_parent().add_child(fantome)
	fantome.global_transform = modele_du_heros.global_transform
	fantome._fabriquer(joueur_du_heros, epee_du_heros)
	return fantome


## Rejoue les gestes, l'un après l'autre, puis s'efface.
func rejouer(gestes: Array[Dictionary]) -> void:
	var apparition: Tween = create_tween()
	apparition.tween_method(_regler_force, 0.0, 1.0, DUREE_APPARITION)
	for geste: Dictionary in gestes:
		_joueur.play(geste["animation"], FONDU_GESTE)
		_joueur.seek(0.0, true)
		await get_tree().create_timer(geste["moment_touche"], false, true).timeout
		if not is_inside_tree():
			return
		# Le modèle .glb regarde vers +Z (comme celui du héros, voir heros.tscn).
		var avant: Vector3 = global_basis.z
		avant.y = 0.0
		var cibles: Array[Node3D] = ZonesTouche.cone(get_world_3d(), global_position,
				avant.normalized(), PORTEE, OUVERTURE, ZonesTouche.MASQUE_ENNEMIS)
		coup_donne.emit(cibles, geste)
		var reste: float = maxf(0.05, geste["duree"] - geste["moment_touche"])
		await get_tree().create_timer(reste, false, true).timeout
		if not is_inside_tree():
			return
	var disparition: Tween = create_tween()
	disparition.tween_method(_regler_force, 1.0, 0.0, DUREE_DISPARITION)
	disparition.tween_callback(queue_free)


func _fabriquer(joueur_du_heros: AnimationPlayer, epee_du_heros: Node3D) -> void:
	# Le corps : le même modèle que le héros, tourné pareil.
	var corps: Node3D = MODELE.instantiate()
	add_child(corps)
	var squelette: Skeleton3D = corps.find_children("*", "Skeleton3D", true, false)[0]
	# Les gestes déplacent un os « Root » (voir animation_heros.gd) : on l'ajoute.
	if squelette.find_bone(&"Root") < 0:
		var racine: int = squelette.add_bone(&"Root")
		squelette.set_bone_parent(squelette.find_bone(&"Hips"), racine)
	# Son lecteur de gestes emprunte ceux du héros (on ne recharge rien).
	_joueur = AnimationPlayer.new()
	_joueur.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	corps.add_child(_joueur)
	for nom: StringName in joueur_du_heros.get_animation_library_list():
		_joueur.add_animation_library(nom, joueur_du_heros.get_animation_library(nom))
	# L'épée dans la main droite.
	var main := BoneAttachment3D.new()
	main.bone_name = "RightHand"
	squelette.add_child(main)
	var epee: Node3D = EPEE.instantiate()
	main.add_child(epee)
	epee.transform = epee_du_heros.transform
	# La matière dorée, sur tout ce qui se voit.
	_matiere = ShaderMaterial.new()
	_matiere.shader = SHADER
	_matiere.set_shader_parameter(&"couleur", COULEUR)
	_matiere.set_shader_parameter(&"force", 0.0)
	for maillage: Node in find_children("*", "MeshInstance3D", true, false):
		(maillage as MeshInstance3D).material_override = _matiere
		(maillage as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Une faible lueur dorée autour de lui.
	var lueur := OmniLight3D.new()
	lueur.light_color = COULEUR
	lueur.light_energy = 0.8
	lueur.omni_range = 3.5
	lueur.position = Vector3.UP * 1.1
	add_child(lueur)


func _regler_force(valeur: float) -> void:
	_matiere.set_shader_parameter(&"force", valeur)
