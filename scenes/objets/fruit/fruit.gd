extends Node3D
class_name Fruit
## Fruit : un fruit de pouvoir posé sur son autel. Le héros s'en approche, le
## mange, et gagne ses pouvoirs (voir `scenes/heros/pouvoirs_heros.gd`).
##
## On choisit le fruit dans l'inspecteur (`pouvoir` : une des clés de
## `PouvoirsHeros.FRUITS`). Le modèle, la couleur de la lueur et le texte
## suivent tout seuls. Trois façons de s'en servir :
##   - `repousse` : un nouveau fruit pousse quelques secondes après (salle de test) ;
##   - `avec_touche` : le héros ne le mange pas en passant, il doit appuyer
##     sur [G] (coffre du donjon, autels de la ville) ;
##   - `sur_autel` décoché : il flotte sans socle (au-dessus du coffre).
## `garde_sa_place` : l'autel est vide tant que le héros porte ce fruit, et le
## retrouve dès qu'il en mange un autre (autels de la ville).
##
## Le fruit flotte et tourne lentement, sa lueur respire, et des poussières
## de lumière tournent autour de lui. Chacun a en plus sa petite vie :
##   - Seuil : ses deux failles bleues vacillent ;
##   - Écho : des anneaux de lumière dorée partent du sommet et descendent ;
##   - Ronce : ses veines cramoisies battent comme un cœur ;
##   - Braise : le feu respire dans ses fentes, des étincelles s'en échappent ;
##   - Serment : la lumière de ses rainures monte et descend, très lentement ;
##   - Givre : la vraie glace du jeu, un souffle froid coule dessous.
## Les modèles sont fabriqués par `assets/modeles/scripts_blender/fruits.py`.

const DOSSIER_DES_MODELES: String = "res://assets/modeles/objets/fruit_%s.glb"
## Le fruit flotte et tourne doucement.
const HAUTEUR: float = 1.25
const AMPLITUDE: float = 0.09
const VITESSE_DE_LA_LEVITATION: float = 1.6
const TOURS_PAR_SECONDE: float = 0.12
const DELAI_DE_REPOUSSE: float = 4.0
const DUREE_DE_POUSSE: float = 0.5
## La lueur colorée, faible, autour du fruit.
const FORCE_LUMIERE: float = 0.45
const PORTEE_LUMIERE: float = 2.6
## Le nom des matières qui brillent dans les modèles (voir fruits.py).
const MATIERES_QUI_BRILLENT: Array[String] = [
	"FailleSeuil", "VeineRonce", "CoeurBraise", "LueurSerment"]
## Les anneaux de l'Écho.
const RAYON_DU_FRUIT: float = 0.125
const NOMBRE_D_ANNEAUX: int = 3
const DUREE_D_UN_ANNEAU: float = 2.4
const BATTEMENTS_PAR_SECONDE: float = 1.1
## La lueur respire doucement (sauf la Ronce, qui bat comme un cœur).
const RESPIRATION_PAR_SECONDE: float = 0.35
const AMPLEUR_DE_LA_RESPIRATION: float = 0.35
## Les poussières de lumière qui tournent autour du fruit.
const COULEUR_DU_COEUR_DE_BRAISE: Color = Color(1.0, 0.24, 0.03)
const NOMBRE_DE_POUSSIERES: int = 12
const RAYON_MIN_DES_POUSSIERES: float = 0.22
const RAYON_MAX_DES_POUSSIERES: float = 0.42
const TOURS_MIN_PAR_SECONDE: float = 0.15
const TOURS_MAX_PAR_SECONDE: float = 0.45
const TAILLE_D_UNE_POUSSIERE: float = 0.012

## Avec la touche : on l'attrape d'un peu plus loin qu'en marchant dessus.
const RAYON_AVEC_TOUCHE: float = 1.9
## Les fruits à portée du héros : [G] ne sert que le plus proche.
const GROUPE_A_PORTEE: StringName = &"fruits_a_portee"
const TEXTE_MANGER: String = "[G] Manger"
const DUREE_POUR_SURGIR: float = 0.9

@export_enum("seuil", "echo", "ronce", "braise", "serment", "givre") var pouvoir: String = "seuil"
@export var repousse: bool = true
@export var avec_touche: bool = false
@export var sur_autel: bool = true
@export var garde_sa_place: bool = false

var _est_mur: bool = true   # Faux entre le moment où il est mangé et celui où il a repoussé.
var _heros_proche: Heros = null
var _decalage_hauteur: float = 0.0   # Pendant qu'il sort du coffre.
var _lueurs: Array[StandardMaterial3D] = []    # Les matières qui brillent (copiées).
var _forces_de_depart: Array[float] = []
var _anneaux: Array[MeshInstance3D] = []
# Chaque poussière : [le nœud, son rayon, sa vitesse, son départ, son inclinaison].
var _poussieres: Array[Array] = []

@onready var _support: Node3D = $Support
@onready var _lumiere: OmniLight3D = $Support/Lumiere
@onready var _etiquette: Label3D = $Etiquette


func _ready() -> void:
	var fiche: Dictionary = PouvoirsHeros.FRUITS[pouvoir]
	var modele: Node3D = (load(DOSSIER_DES_MODELES % pouvoir) as PackedScene).instantiate()
	_support.add_child(modele)
	_lumiere.light_color = fiche["couleur"]
	_lumiere.light_energy = FORCE_LUMIERE
	_lumiere.omni_range = PORTEE_LUMIERE
	_mettre_a_jour_l_etiquette()
	_etiquette.modulate = (fiche["couleur"] as Color).lightened(0.5)
	_trouver_les_lueurs(modele)
	if pouvoir == "echo":
		_fabriquer_les_anneaux(fiche["couleur"])
	if pouvoir == "givre":
		_geler_le_modele(modele)
	if pouvoir == "braise":
		_allumer_la_braise()
	else:
		_fabriquer_les_poussieres(fiche["couleur"])
	if not sur_autel:
		$Socle.queue_free()
		$Corps.queue_free()
	if avec_touche:
		var forme := CylinderShape3D.new()
		forme.height = 2.4
		forme.radius = RAYON_AVEC_TOUCHE
		($Detection/Collision as CollisionShape3D).shape = forme
	if garde_sa_place:
		Evenements.pouvoir_change.connect(_on_pouvoir_change)
		var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
		if heros != null:
			_on_pouvoir_change(heros.pouvoirs().fruit)


func _process(_delta: float) -> void:
	var temps: float = Time.get_ticks_msec() / 1000.0
	_support.position.y = HAUTEUR + _decalage_hauteur + sin(temps * VITESSE_DE_LA_LEVITATION) * AMPLITUDE
	_support.rotation.y = temps * TAU * TOURS_PAR_SECONDE
	_lumiere.light_energy = FORCE_LUMIERE * (1.0 + AMPLEUR_DE_LA_RESPIRATION
			* sin(temps * TAU * RESPIRATION_PAR_SECONDE))
	_faire_tourner_les_poussieres(temps)
	if _heros_proche != null:
		_mettre_a_jour_l_etiquette()   # Un fruit voisin est peut-être devenu plus proche.
	match pouvoir:
		"seuil":
			# Les failles vacillent, comme une lumière qui passe par une fente.
			_regler_les_lueurs(0.75 + 0.25 * sin(temps * 9.0) * sin(temps * 3.7))
		"ronce":
			# Deux coups rapprochés, puis un repos : un cœur qui bat.
			var phase: float = fmod(temps * BATTEMENTS_PAR_SECONDE, 1.0)
			var battement: float = exp(-pow((phase - 0.1) * 14.0, 2.0)) \
					+ 0.6 * exp(-pow((phase - 0.3) * 14.0, 2.0))
			_regler_les_lueurs(0.35 + battement)
			_lumiere.light_energy = FORCE_LUMIERE * (0.6 + 0.6 * battement)
		"braise":
			# Des braises sur lesquelles on souffle : lent, jamais régulier.
			var souffle: float = 0.5 + 0.5 * sin(temps * 1.7) * sin(temps * 0.73 + 1.0)
			# Assez bas pour rester orange : trop fort, l'écran le montre blanc.
			_regler_les_lueurs(0.2 + 0.22 * souffle + 0.02 * sin(temps * 13.0))
			_lumiere.light_energy = FORCE_LUMIERE * (0.8 + 0.7 * souffle)
		"serment":
			_regler_les_lueurs(0.8 + 0.35 * sin(temps * 1.3))
		"echo":
			_faire_descendre_les_anneaux(temps)


# Sa peau devient la vraie glace du jeu : on voit le décor à travers.
func _geler_le_modele(modele: Node3D) -> void:
	for maillage: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		for numero: int in maillage.mesh.get_surface_count():
			var matiere: Material = maillage.mesh.surface_get_material(numero)
			if matiere != null and matiere.resource_name == "PeauGivre":
				maillage.set_surface_override_material(numero, Givre.matiere_de_glace_d_un_objet())
	var souffle: GPUParticles3D = Givre.brume(7, 2.6, 0.42, 0.22)
	(souffle.process_material as ParticleProcessMaterial).gravity = Vector3.DOWN * 0.25
	_support.add_child(souffle)


func _on_detection_body_entered(corps: Node3D) -> void:
	var heros: Heros = corps as Heros
	if heros == null:
		return
	if avec_touche:
		_heros_proche = heros
		add_to_group(GROUPE_A_PORTEE)
		_mettre_a_jour_l_etiquette()
		return
	_etre_mange_par(heros)


func _on_detection_body_exited(corps: Node3D) -> void:
	if corps == _heros_proche:
		_heros_proche = null
		remove_from_group(GROUPE_A_PORTEE)
		_mettre_a_jour_l_etiquette()


func _unhandled_input(evenement: InputEvent) -> void:
	if not avec_touche or not _est_le_plus_proche() \
			or not evenement.is_action_pressed(&"interagir"):
		return
	if not _heros_proche.peut_agir() or _heros_proche.est_en_cinematique:
		return
	get_viewport().set_input_as_handled()
	_etre_mange_par(_heros_proche)


## Le fruit monte de `profondeur` mètres au-dessus du sol jusqu'à sa place.
func surgir(profondeur: float) -> void:
	_decalage_hauteur = profondeur - HAUTEUR
	_support.scale = Vector3.ONE * 0.3
	_est_mur = false
	_etiquette.visible = false
	var montee: Tween = create_tween()
	montee.tween_property(self, "_decalage_hauteur", 0.0, DUREE_POUR_SURGIR) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	montee.parallel().tween_property(_support, "scale", Vector3.ONE, DUREE_POUR_SURGIR * 0.6)
	montee.tween_callback(_montrer.bind(true))


func _etre_mange_par(heros: Heros) -> void:
	if not _est_mur:
		return
	if heros.pouvoirs().fruit == pouvoir:
		return   # Il a déjà ce pouvoir : on lui laisse le fruit.
	_montrer(false)
	heros.manger_un_fruit(pouvoir)
	if repousse and not garde_sa_place:
		get_tree().create_timer(DELAI_DE_REPOUSSE).timeout.connect(_repousser)


func _repousser() -> void:
	_montrer(true)
	_support.scale = Vector3.ONE * 0.05
	create_tween().tween_property(_support, "scale", Vector3.ONE, DUREE_DE_POUSSE) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# Le fruit est là (mûr, bon à manger), ou il n'y en a plus.
func _montrer(est_la: bool) -> void:
	_est_mur = est_la
	_support.visible = est_la
	_etiquette.visible = est_la
	_mettre_a_jour_l_etiquette()


# Autel de la ville : le fruit que le héros porte n'est plus sur son autel.
func _on_pouvoir_change(fruit_porte: String) -> void:
	var doit_etre_la: bool = fruit_porte != pouvoir
	if doit_etre_la and not _est_mur:
		_repousser()
	elif not doit_etre_la and _est_mur:
		_montrer(false)


func _mettre_a_jour_l_etiquette() -> void:
	var fiche: Dictionary = PouvoirsHeros.FRUITS[pouvoir]
	_etiquette.text = "%s\n%s" % [fiche["nom"], fiche["passif"]]
	if avec_touche and _est_le_plus_proche():
		_etiquette.text = "%s\n%s" % [fiche["nom"], TEXTE_MANGER]


# Deux autels voisins peuvent être à portée en même temps : on mange le plus près.
func _est_le_plus_proche() -> bool:
	if _heros_proche == null or not _est_mur:
		return false
	var ici: float = global_position.distance_squared_to(_heros_proche.global_position)
	for noeud: Node in get_tree().get_nodes_in_group(GROUPE_A_PORTEE):
		var autre: Fruit = noeud as Fruit
		if autre != self and autre._est_mur \
				and autre.global_position.distance_squared_to(_heros_proche.global_position) < ici:
			return false
	return true


# On cherche, dans le modèle, les matières qui brillent. On en fait une copie
# à nous (sinon les autels battraient ensemble) pour pouvoir les animer.
func _trouver_les_lueurs(modele: Node) -> void:
	for noeud: Node in modele.find_children("*", "MeshInstance3D", true, false):
		var maillage: MeshInstance3D = noeud as MeshInstance3D
		for numero: int in maillage.mesh.get_surface_count():
			var matiere: StandardMaterial3D = maillage.mesh.surface_get_material(numero) as StandardMaterial3D
			if matiere == null or not MATIERES_QUI_BRILLENT.has(matiere.resource_name):
				continue
			var copie: StandardMaterial3D = matiere.duplicate()
			maillage.set_surface_override_material(numero, copie)
			_lueurs.append(copie)
			_forces_de_depart.append(copie.emission_energy_multiplier)


# Le Fruit de Braise brûle vraiment : de petites flammes courent sur l'écorce,
# et ses braises s'envolent à la place des poussières de lumière.
func _allumer_la_braise() -> void:
	for coeur: StandardMaterial3D in _lueurs:
		coeur.albedo_color = Color.BLACK      # Seule la braise éclaire, pas le soleil.
		coeur.emission = COULEUR_DU_COEUR_DE_BRAISE
	var flammes: GPUParticles3D = Feu.flammes(9, 0.8, Vector2(0.24, 0.4), 0.13, 2.4, 0.0, 0.3)
	((flammes.draw_pass_1 as QuadMesh).material as ShaderMaterial).set_shader_parameter(&"fondu", 0.04)
	_support.add_child(flammes)
	_support.add_child(Feu.braises(9, 1.5, 0.11, 0.35, 0.02))


func _regler_les_lueurs(force: float) -> void:
	for numero: int in _lueurs.size():
		_lueurs[numero].emission_energy_multiplier = _forces_de_depart[numero] * force


# Les anneaux de l'Écho : de fins cercles de lumière dorée.
func _fabriquer_les_anneaux(couleur: Color) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.albedo_color = couleur
	for i: int in NOMBRE_D_ANNEAUX:
		var forme := TorusMesh.new()
		forme.inner_radius = 0.96
		forme.outer_radius = 1.0
		forme.rings = 40
		forme.ring_segments = 6
		var anneau := MeshInstance3D.new()
		anneau.mesh = forme
		anneau.material_override = matiere.duplicate()
		anneau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_support.add_child(anneau)
		_anneaux.append(anneau)


# Des grains de lumière de la couleur du fruit, chacun sur son orbite penchée.
func _fabriquer_les_poussieres(couleur: Color) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.albedo_color = couleur.lightened(0.4)
	var grain := SphereMesh.new()
	grain.radius = TAILLE_D_UNE_POUSSIERE
	grain.height = TAILLE_D_UNE_POUSSIERE * 2.0
	grain.radial_segments = 6
	grain.rings = 3
	for i: int in NOMBRE_DE_POUSSIERES:
		var poussiere := MeshInstance3D.new()
		poussiere.mesh = grain
		poussiere.material_override = matiere.duplicate()
		poussiere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(poussiere)
		var inclinaison := Basis.from_euler(Vector3(randf_range(-0.7, 0.7), randf() * TAU, randf_range(-0.7, 0.7)))
		_poussieres.append([poussiere, randf_range(RAYON_MIN_DES_POUSSIERES, RAYON_MAX_DES_POUSSIERES),
				randf_range(TOURS_MIN_PAR_SECONDE, TOURS_MAX_PAR_SECONDE) * TAU, randf() * TAU, inclinaison])


func _faire_tourner_les_poussieres(temps: float) -> void:
	if not _support.visible:
		for fiche: Array in _poussieres:
			(fiche[0] as Node3D).visible = false
		return
	for fiche: Array in _poussieres:
		var poussiere: MeshInstance3D = fiche[0]
		var angle: float = fiche[3] + temps * float(fiche[2])
		var sur_l_orbite: Vector3 = Vector3(cos(angle), 0.0, sin(angle)) * float(fiche[1])
		poussiere.visible = true
		poussiere.position = _support.position + (fiche[4] as Basis) * sur_l_orbite
		# Elles scintillent, chacune à son rythme.
		(poussiere.material_override as StandardMaterial3D).albedo_color.a = 0.45 + 0.55 * absf(sin(angle * 2.3))


# Chaque anneau part du sommet du fruit, descend en suivant sa peau (il
# s'élargit puis se resserre), et s'éteint en bas.
func _faire_descendre_les_anneaux(temps: float) -> void:
	for i: int in _anneaux.size():
		var part: float = fmod(temps / DUREE_D_UN_ANNEAU + float(i) / _anneaux.size(), 1.0)
		var hauteur: float = lerpf(0.95, -0.95, part)          # de +1 (haut) à -1 (bas)
		var largeur: float = sqrt(maxf(0.0, 1.0 - hauteur * hauteur))
		var anneau: MeshInstance3D = _anneaux[i]
		anneau.position.y = hauteur * RAYON_DU_FRUIT * 1.05
		anneau.scale = Vector3(largeur, 1.0, largeur) * RAYON_DU_FRUIT * 1.06
		var eclat: float = sin(part * PI)
		(anneau.material_override as StandardMaterial3D).albedo_color.a = eclat
