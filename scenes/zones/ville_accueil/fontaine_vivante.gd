extends Node3D
class_name FontaineVivante
## FontaineVivante : l'eau qui coule dans la fontaine de la grand-rue.
##
## La pierre vient du décor de Blender (`fontaine()` dans `ville_accueil.py`),
## avec trois surfaces d'eau à part : `EauBassin`, `EauVasque`,
## `EauVasqueHaute`. Ce nœud, posé au milieu de la fontaine (marqueur
## `Fontaine` du décor), ajoute tout ce qui bouge :
##
## - le shader d'eau (`eau.gdshader`) sur les trois surfaces, avec des ronds
##   là où l'eau tombe ;
## - un petit bouillon au sommet de la pomme de pin ;
## - le rideau d'eau qui déborde de la vasque du haut ;
## - les quatre jets qui sortent des becs et tombent dans le bassin ;
## - les éclaboussures là où ils frappent l'eau ;
## - le bruit de l'eau (`eau_fontaine_boucle.ogg`), en 3D.
##
## Toutes les mesures sont celles du script Blender (en mètres, à partir du
## pied de la fontaine). Si on change la fontaine là-bas, on les change ici.

## La hauteur des surfaces d'eau et le rayon des vasques.
const HAUTEUR_BASSIN: float = 0.52
const HAUTEUR_VASQUE: float = 1.995
const HAUTEUR_VASQUE_HAUTE: float = 2.82
const RAYON_VASQUE_HAUTE: float = 0.57
const HAUTEUR_SOMMET: float = 3.22
## Les becs : à ce rayon et cette hauteur, tournés vers les diagonales.
const RAYON_BECS: float = 1.27
const HAUTEUR_BECS: float = 1.83
const NOMBRE_DE_BECS: int = 4
## La vitesse de l'eau qui sort d'un bec (vers l'extérieur, et un peu vers le bas).
const VITESSE_JET: float = 0.95
## Combien de gouttes à la fois, et leur durée de vie (le temps de la chute).
const GOUTTES_PAR_JET: int = 170
const DUREE_DE_CHUTE_JET: float = 0.52
const GOUTTES_RIDEAU: int = 420
const DUREE_DE_CHUTE_RIDEAU: float = 0.42
const GOUTTES_ECLABOUSSURES: int = 36
const GRAVITE: Vector3 = Vector3(0.0, -9.8, 0.0)
## La couleur des gouttes (blanc bleuté, en partie transparent).
const COULEUR_GOUTTE: Color = Color(0.82, 0.9, 0.95, 0.5)
## Le son de l'eau.
const SON_EAU: AudioStream = preload("res://assets/sons/elevenlabs/eau_fontaine_boucle.ogg")
const VOLUME_EAU: float = -3.0
const TAILLE_DU_SON: float = 3.5
const DISTANCE_DU_SON: float = 32.0

## Le décor de la ville (pour trouver les surfaces d'eau).
@export var decor: Node3D

var _matiere_goutte: StandardMaterial3D


func _ready() -> void:
	_matiere_goutte = _faire_la_matiere_des_gouttes()
	_poser_les_surfaces_d_eau()
	_ajouter_le_bouillon()
	_ajouter_le_rideau()
	for i: int in NOMBRE_DE_BECS:
		_ajouter_un_jet(i)
	_ajouter_le_son()


## Coupe l'eau (pendant la tempête, par exemple) ou la rouvre.
func couler(oui: bool) -> void:
	for jet: Node in find_children("*", "GPUParticles3D", false, false):
		(jet as GPUParticles3D).emitting = oui


# Les trois surfaces : le shader d'eau, avec les ronds là où l'eau tombe.
func _poser_les_surfaces_d_eau() -> void:
	if decor == null:
		return
	var centre: Vector3 = global_position
	var points_des_becs: Array[Vector4] = []
	for i: int in NOMBRE_DE_BECS:
		var impact: Vector3 = centre + _direction_du_bec(i) * (RAYON_BECS + _portee_du_jet())
		points_des_becs.append(Vector4(impact.x, impact.z, 0.0, 1.0))
	var anneau: Array[Vector4] = [Vector4(centre.x, centre.z, RAYON_VASQUE_HAUTE + 0.08, 0.8)]
	var bouillon: Array[Vector4] = [Vector4(centre.x, centre.z, 0.0, 0.5)]
	var reglages: Dictionary = {"EauBassin": points_des_becs, "EauVasque": anneau, "EauVasqueHaute": bouillon}
	for nom: String in reglages:
		var surface: MeshInstance3D = decor.find_child(nom, true, false) as MeshInstance3D
		if surface != null:
			surface.set_surface_override_material(0, MatieresVille.eau(reglages[nom]))
			surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# Au sommet, l'eau sort en un petit bouillon qui retombe dans la vasque du haut.
func _ajouter_le_bouillon() -> void:
	var processus := ParticleProcessMaterial.new()
	processus.direction = Vector3.UP
	processus.spread = 28.0
	processus.initial_velocity_min = 0.9
	processus.initial_velocity_max = 1.3
	processus.gravity = GRAVITE
	processus.scale_min = 0.7
	processus.scale_max = 1.2
	processus.particle_flag_align_y = true
	_ajouter_des_gouttes("Bouillon", Vector3(0.0, HAUTEUR_SOMMET - 0.02, 0.0), processus, 90, 0.32)


# Le rideau : l'eau déborde tout autour de la vasque du haut.
func _ajouter_le_rideau() -> void:
	var processus := ParticleProcessMaterial.new()
	processus.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	processus.emission_ring_axis = Vector3.UP
	processus.emission_ring_radius = RAYON_VASQUE_HAUTE + 0.01
	processus.emission_ring_inner_radius = RAYON_VASQUE_HAUTE - 0.01
	processus.emission_ring_height = 0.0
	processus.direction = Vector3.DOWN
	processus.spread = 4.0
	processus.initial_velocity_min = 0.2
	processus.initial_velocity_max = 0.35
	# Les gouttes partent vers l'extérieur : la vitesse « radiale » les écarte du milieu.
	processus.radial_velocity_min = 0.22
	processus.radial_velocity_max = 0.32
	processus.gravity = GRAVITE
	processus.scale_min = 0.8
	processus.scale_max = 1.3
	processus.particle_flag_align_y = true
	_ajouter_des_gouttes("Rideau", Vector3(0.0, HAUTEUR_VASQUE_HAUTE + 0.02, 0.0), processus,
			GOUTTES_RIDEAU, DUREE_DE_CHUTE_RIDEAU)
	# Les éclaboussures sur la vasque du bas, tout autour.
	var gouttelettes := _processus_d_eclaboussures()
	gouttelettes.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	gouttelettes.emission_ring_axis = Vector3.UP
	gouttelettes.emission_ring_radius = RAYON_VASQUE_HAUTE + 0.12
	gouttelettes.emission_ring_inner_radius = RAYON_VASQUE_HAUTE + 0.04
	gouttelettes.emission_ring_height = 0.0
	_ajouter_des_gouttes("EclaboussuresVasque", Vector3(0.0, HAUTEUR_VASQUE + 0.01, 0.0), gouttelettes,
			GOUTTES_ECLABOUSSURES * 2, 0.3, 0.5)


# Un jet qui sort d'un bec, et ses éclaboussures dans le bassin.
func _ajouter_un_jet(numero: int) -> void:
	var direction: Vector3 = _direction_du_bec(numero)
	var processus := ParticleProcessMaterial.new()
	processus.direction = (direction + Vector3(0.0, -0.15, 0.0)).normalized()
	processus.spread = 2.5
	processus.initial_velocity_min = VITESSE_JET * 0.95
	processus.initial_velocity_max = VITESSE_JET * 1.05
	processus.gravity = GRAVITE
	processus.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	processus.emission_sphere_radius = 0.012
	processus.scale_min = 1.0
	processus.scale_max = 1.4
	processus.particle_flag_align_y = true
	var bec: Vector3 = direction * RAYON_BECS + Vector3(0.0, HAUTEUR_BECS, 0.0)
	_ajouter_des_gouttes("Jet%d" % numero, bec, processus, GOUTTES_PAR_JET, DUREE_DE_CHUTE_JET)
	var impact: Vector3 = direction * (RAYON_BECS + _portee_du_jet()) + Vector3(0.0, HAUTEUR_BASSIN + 0.01, 0.0)
	_ajouter_des_gouttes("Eclaboussures%d" % numero, impact, _processus_d_eclaboussures(),
			GOUTTES_ECLABOUSSURES, 0.35, 0.55)


func _processus_d_eclaboussures() -> ParticleProcessMaterial:
	var processus := ParticleProcessMaterial.new()
	processus.direction = Vector3.UP
	processus.spread = 55.0
	processus.initial_velocity_min = 0.5
	processus.initial_velocity_max = 1.3
	processus.gravity = GRAVITE
	processus.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	processus.emission_sphere_radius = 0.06
	processus.particle_flag_align_y = true
	return processus


# Un émetteur de gouttes (une goutte = une petite capsule étirée dans le sens de sa chute).
func _ajouter_des_gouttes(nom: String, ou: Vector3, processus: ParticleProcessMaterial, nombre: int,
		duree: float, taille: float = 1.0) -> void:
	var goutte := CapsuleMesh.new()
	goutte.radius = 0.011 * taille
	goutte.height = 0.09 * taille
	goutte.radial_segments = 6
	goutte.rings = 1
	goutte.material = _matiere_goutte
	var gouttes := GPUParticles3D.new()
	gouttes.name = nom
	gouttes.position = ou
	gouttes.amount = nombre
	gouttes.lifetime = duree
	gouttes.preprocess = duree
	gouttes.process_material = processus
	gouttes.draw_pass_1 = goutte
	gouttes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gouttes.visibility_aabb = AABB(Vector3(-2.5, -3.5, -2.5), Vector3(5.0, 5.0, 5.0))
	add_child(gouttes)


func _faire_la_matiere_des_gouttes() -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = COULEUR_GOUTTE
	matiere.roughness = 0.05
	matiere.metallic_specular = 0.9
	matiere.rim_enabled = true
	matiere.rim = 0.6
	return matiere


func _ajouter_le_son() -> void:
	var son := AudioStreamPlayer3D.new()
	son.name = "BruitDeLEau"
	son.stream = SON_EAU
	son.bus = &"Ambiances"
	son.volume_db = VOLUME_EAU
	son.unit_size = TAILLE_DU_SON
	son.max_distance = DISTANCE_DU_SON
	son.position = Vector3(0.0, 1.0, 0.0)
	son.autoplay = true
	add_child(son)


# La direction horizontale du bec `numero` (les becs regardent les diagonales).
func _direction_du_bec(numero: int) -> Vector3:
	var angle: float = numero * TAU / NOMBRE_DE_BECS + PI / 4.0
	# Blender (x, y) devient Godot (x, -z).
	return Vector3(cos(angle), 0.0, -sin(angle))


# Jusqu'où va l'eau d'un bec avant de toucher le bassin (une parabole).
func _portee_du_jet() -> float:
	var chute: float = HAUTEUR_BECS - HAUTEUR_BASSIN
	var temps: float = sqrt(2.0 * chute / -GRAVITE.y)
	return VITESSE_JET * temps
