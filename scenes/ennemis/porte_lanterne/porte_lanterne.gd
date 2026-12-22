extends Creature
class_name PorteLanterne
## PorteLanterne : il se tient derrière les autres maudits et les éclaire.
##
## LA PROTECTION. Tant qu'une autre créature est dans le cercle de sa lumière
## violette, elle ne prend que la moitié des dégâts. On voit le cercle au sol,
## et une lueur violette borde le corps de celles qu'il protège.
##   - il ne se protège pas lui-même, ni un autre Porte-lanterne ;
##   - deux lanternes ne s'ajoutent pas : une créature n'a qu'un protecteur ;
##   - quand il meurt, la lanterne se brise et la protection s'arrête aussitôt.
## La réponse du joueur : aller le chercher en premier.
##
## COMMENT C'EST FAIT. `Ennemi` annonce chaque coup reçu (`blesse`) avant de
## regarder si la créature est morte. Le Porte-lanterne écoute ce signal chez
## celles qu'il protège et leur rend la moitié des PV perdus. Rien n'est changé
## dans `ennemi.gd`.
##
## SON COMBAT. Il reste derrière ses alliés, loin du héros. Il ne frappe, d'un
## crochet de mine, que si l'on vient à lui, et rarement. S'il est seul, il se
## bat comme les autres.
##
## Ses chiffres sont dans `porte_lanterne.tscn` (panneau Inspecteur).

## Le cercle de lumière, au sol, et la hauteur où il agit encore.
const RAYON_DE_LA_LUMIERE: float = 5.5
const HAUTEUR_DE_LA_LUMIERE: float = 2.5
## La part des dégâts qui passe quand même.
const PART_DES_DEGATS: float = 0.5
## Il se place à cette distance derrière le milieu de ses alliés...
const RECUL_DERRIERE_LES_AUTRES: float = 3.0
## ... et jamais plus près du héros que cela, s'il le peut.
const DISTANCE_DE_SECURITE: float = 6.0
const PLACE_ASSEZ_BONNE: float = 0.8
## Il ne pense à frapper que si le héros est aussi près.
const DISTANCE_OU_IL_FRAPPE: float = 2.6
const PAUSE_EN_PLUS: float = 2.2

const COULEUR: Color = Color("9b4dff")
## L'os de la lanterne, qui se balance au bout de la crosse (voir `pendants.gd`).
const OS_DE_LA_LANTERNE: String = "Lanterne.1.2"
## Le cœur de la lanterne dans le repère du squelette, bras en croix.
const LANTERNE_BRAS_EN_CROIX: Vector3 = Vector3(-1.047, 1.46, 0.444)
const FORCE_DE_LA_LUMIERE: float = 3.4
## Les vitres du modèle sont opaques : elles cachent le cristal. Cette image est
## la lueur du modèle, avec les vitres allumées en plus.
const LUEUR_ALLUMEE: Texture2D = preload("res://scenes/ennemis/porte_lanterne/lanterne_allumee.png")
const FORCE_DE_LA_LUEUR: float = 2.0
## Où sont les vitres sur l'image du modèle : brisée, on les assombrit, sinon
## elles restent blanches.
const VITRES: Texture2D = preload("res://scenes/ennemis/porte_lanterne/vitres.png")
const COULEUR_DES_VITRES_ETEINTES: Color = Color(0.09, 0.07, 0.11)
const MAILLAGE_DE_LA_LANTERNE: String = "Equipement"

## Qui protège qui : créature -> son Porte-lanterne. Commun à tous.
static var _protecteurs: Dictionary = {}
static var _halo: ShaderMaterial = null
static var _matiere_allumee: BaseMaterial3D = null

# Les créatures que CE Porte-lanterne protège : créature -> ses PV connus.
var _protegees: Dictionary = {}
# Ce qu'il reste après avoir coupé un dégât impair en deux.
var _restes: Dictionary = {}
var _fonctions: Dictionary = {}
var _cercle: Decal = null
var _lumiere: OmniLight3D = null
var _lanterne_est_brisee: bool = false


func _ready() -> void:
	super()
	_accrocher_la_lumiere()
	_allumer_les_vitres()
	_poser_le_cercle()
	tree_exiting.connect(_ne_plus_proteger)


func _physics_process(delta: float) -> void:
	_proteger_ceux_du_cercle()
	super(delta)


func _process(delta: float) -> void:
	super(delta)
	if _lanterne_est_brisee:
		return
	var souffle: float = 0.9 + 0.1 * sin(Time.get_ticks_msec() * 0.0021 + get_instance_id() % 7)
	_lumiere.light_energy = FORCE_DE_LA_LUMIERE * souffle
	_cercle.emission_energy = 0.8 * souffle
	_cercle.visible = etat != Etat.APPARITION and not est_absente


## Vrai si une lanterne protège cette créature en ce moment.
static func est_protegee(creature: Node) -> bool:
	return _protecteurs.has(creature)


# --- La protection -------------------------------------------------------------

func _proteger_ceux_du_cercle() -> void:
	var peut: bool = not est_mort and not est_absente and etat != Etat.APPARITION
	for creature: Variant in _protegees.keys():
		if not is_instance_valid(creature) or not peut or not _est_dans_le_cercle(creature):
			_lacher(creature)
	if not peut:
		return
	for noeud: Node in get_tree().get_nodes_in_group(&"ennemis"):
		var creature: Creature = noeud as Creature
		if creature == null or creature is PorteLanterne or creature.est_mort:
			continue
		if _protegees.has(creature):
			_protegees[creature] = creature.points_de_vie
		elif not _protecteurs.has(creature) and _est_dans_le_cercle(creature):
			_prendre(creature)


func _est_dans_le_cercle(creature: Creature) -> bool:
	if creature.est_mort:
		return false
	var ecart: Vector3 = creature.global_position - global_position
	return absf(ecart.y) <= HAUTEUR_DE_LA_LUMIERE and _a_plat(ecart).length() <= RAYON_DE_LA_LUMIERE


func _prendre(creature: Creature) -> void:
	_protecteurs[creature] = self
	_protegees[creature] = creature.points_de_vie
	_restes[creature] = PART_DES_DEGATS
	var fonction: Callable = _adoucir.bind(creature)
	_fonctions[creature] = fonction
	creature.blesse.connect(fonction)
	_border_de_violet(creature, true)


func _lacher(creature: Variant) -> void:
	if is_instance_valid(creature):
		if (creature as Creature).blesse.is_connected(_fonctions[creature]):
			(creature as Creature).blesse.disconnect(_fonctions[creature])
		_border_de_violet(creature, false)
	_protecteurs.erase(creature)
	_protegees.erase(creature)
	_restes.erase(creature)
	_fonctions.erase(creature)


func _ne_plus_proteger() -> void:
	for creature: Variant in _protegees.keys():
		_lacher(creature)


# Appelé juste après qu'une créature protégée a perdu des PV, et avant qu'on
# regarde si elle est morte : on lui en rend la moitié. Le chiffre affiché
# au-dessus d'elle est celui du dégât vraiment pris.
func _adoucir(coup: Coup, creature: Creature) -> void:
	var exact: float = coup.degats * PART_DES_DEGATS + _restes[creature]
	var pris: int = floori(exact)
	_restes[creature] = exact - pris
	creature.points_de_vie = maxi(0, int(_protegees[creature]) - pris)
	_protegees[creature] = creature.points_de_vie
	coup.degats = pris


# La lueur au bord du corps : un voile de plus, par-dessus celui de `Creature`.
func _border_de_violet(creature: Creature, oui: bool) -> void:
	var voile: Material = creature.get("_voile") as Material
	if voile != null:
		voile.next_pass = _matiere_du_halo() if oui else null


# --- Son combat -------------------------------------------------------------------

func _agir_en_poursuite(delta: float) -> void:
	# Tant qu'il a quelqu'un devant lui et que le héros est loin, il ne demande
	# pas son tour : il laisse les autres frapper.
	if is_instance_valid(cible) and _a_des_allies() \
			and _a_plat(cible.global_position - global_position).length() > DISTANCE_OU_IL_FRAPPE:
		_pause_attaque = maxf(_pause_attaque, 0.2)
	super(delta)


func _changer_etat(nouvel_etat: Etat) -> void:
	if etat == Etat.ATTAQUE and nouvel_etat == Etat.POURSUITE:
		_pause_attaque += PAUSE_EN_PLUS
	super(nouvel_etat)


func _vitesse_de_poursuite(vers_cible: Vector3, distance: float) -> Vector3:
	var milieu: Vector3 = _milieu_des_allies()
	if milieu == Vector3.INF:
		return super(vers_cible, distance)
	# Il se place derrière le milieu de ses alliés, vu du héros.
	var derriere: Vector3 = _a_plat(milieu - cible.global_position)
	derriere = derriere.normalized() if derriere.length() > 0.5 else -vers_cible.normalized()
	var ecart: float = maxf(DISTANCE_DE_SECURITE, _a_plat(milieu - cible.global_position).length() + RECUL_DERRIERE_LES_AUTRES)
	var place: Vector3 = cible.global_position + derriere * ecart
	# Jamais au-dessus du vide ni dans un mur : au plus près, là où l'on marche.
	var carte: RID = get_world_3d().navigation_map
	if not NavigationServer3D.map_get_regions(carte).is_empty():
		place = NavigationServer3D.map_get_closest_point(carte, place)
	if _a_plat(place - global_position).length() <= PLACE_ASSEZ_BONNE:
		return Vector3.ZERO
	var presse: float = 1.0 if distance > DISTANCE_DE_SECURITE else PART_VITESSE_RECUL
	return _direction_vers(place) * vitesse * presse


func _frapper() -> void:
	_blesser(ZonesTouche.cone(get_world_3d(), global_position, direction_regard(),
			portee_attaque, 0.5, ZonesTouche.MASQUE_HEROS))


func _allies() -> Array[Creature]:
	var allies: Array[Creature] = []
	for noeud: Node in get_tree().get_nodes_in_group(&"ennemis"):
		var creature: Creature = noeud as Creature
		if creature != null and not creature is PorteLanterne and not creature.est_mort \
				and absf(creature.global_position.y - global_position.y) < 4.0 \
				and creature.global_position.distance_to(global_position) < 22.0:
			allies.append(creature)
	return allies


func _a_des_allies() -> bool:
	return not _allies().is_empty()


func _milieu_des_allies() -> Vector3:
	var allies: Array[Creature] = _allies()
	if allies.is_empty():
		return Vector3.INF
	var somme: Vector3 = Vector3.ZERO
	for creature: Creature in allies:
		somme += creature.global_position
	return somme / allies.size()


func _quand_mort(coup: Coup) -> void:
	_briser_la_lanterne()
	super(coup)


# --- La lanterne --------------------------------------------------------------------

func _briser_la_lanterne() -> void:
	if _lanterne_est_brisee:
		return
	_lanterne_est_brisee = true
	_ne_plus_proteger()
	_cercle.visible = false
	Sons.jouer("casse_poterie", _lumiere.global_position)
	Sons.jouer("feu_violet", _lumiere.global_position, -4.0)
	_lancer_les_eclats(_lumiere.global_position)
	# Un dernier éclair, puis plus rien.
	_lumiere.light_energy = FORCE_DE_LA_LUMIERE * 3.0
	var eteindre: Tween = create_tween()
	eteindre.tween_property(_lumiere, "light_energy", 0.0, 0.18)
	eteindre.tween_callback(_lumiere.hide)
	# La lanterne et ses yeux s'éteignent, pour cette créature seulement.
	for maillage: MeshInstance3D in _modele.find_children("*", "MeshInstance3D", true, false):
		for surface: int in maillage.mesh.get_surface_count():
			var matiere: BaseMaterial3D = maillage.get_active_material(surface) as BaseMaterial3D
			if matiere != null and matiere.emission_enabled:
				var eteinte: BaseMaterial3D = matiere.duplicate() as BaseMaterial3D
				eteinte.emission_enabled = false
				if maillage.name == MAILLAGE_DE_LA_LANTERNE:
					var sombre := GradientTexture1D.new()
					sombre.width = 1
					sombre.gradient = Gradient.new()
					sombre.gradient.colors = PackedColorArray([COULEUR_DES_VITRES_ETEINTES, COULEUR_DES_VITRES_ETEINTES])
					eteinte.detail_enabled = true
					eteinte.detail_mask = VITRES
					eteinte.detail_albedo = sombre
				maillage.set_surface_override_material(surface, eteinte)


func _lancer_les_eclats(point: Vector3) -> void:
	var eclats := CPUParticles3D.new()
	eclats.one_shot = true
	eclats.explosiveness = 1.0
	eclats.amount = 26
	eclats.lifetime = 1.1
	eclats.direction = Vector3.UP
	eclats.spread = 180.0
	eclats.initial_velocity_min = 1.5
	eclats.initial_velocity_max = 4.5
	eclats.gravity = Vector3(0.0, -11.0, 0.0)
	eclats.angular_velocity_min = -500.0
	eclats.angular_velocity_max = 500.0
	eclats.scale_amount_min = 0.5
	eclats.scale_amount_max = 1.4
	var forme := PrismMesh.new()
	forme.size = Vector3(0.06, 0.14, 0.03)
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.2, 0.08, 0.35)
	matiere.emission_enabled = true
	matiere.emission = COULEUR
	matiere.emission_energy_multiplier = 1.6
	forme.material = matiere
	eclats.mesh = forme
	get_parent().add_child(eclats)
	eclats.global_position = point
	eclats.emitting = true
	eclats.finished.connect(eclats.queue_free)


func _accrocher_la_lumiere() -> void:
	var os_: int = _squelette.find_bone(OS_DE_LA_LANTERNE)
	var attache := BoneAttachment3D.new()
	_squelette.add_child(attache)
	attache.bone_name = OS_DE_LA_LANTERNE
	_lumiere = OmniLight3D.new()
	_lumiere.light_color = COULEUR
	_lumiere.light_energy = FORCE_DE_LA_LUMIERE
	_lumiere.omni_range = RAYON_DE_LA_LUMIERE + 1.5
	_lumiere.light_volumetric_fog_energy = 2.0
	attache.add_child(_lumiere)
	_lumiere.position = _squelette.get_bone_global_rest(os_).affine_inverse() * LANTERNE_BRAS_EN_CROIX


func _allumer_les_vitres() -> void:
	for maillage: MeshInstance3D in _modele.find_children(MAILLAGE_DE_LA_LANTERNE, "MeshInstance3D", true, false):
		for surface: int in maillage.mesh.get_surface_count():
			var matiere: BaseMaterial3D = maillage.get_active_material(surface) as BaseMaterial3D
			if matiere == null or not matiere.emission_enabled:
				continue
			if _matiere_allumee == null:
				_matiere_allumee = matiere.duplicate() as BaseMaterial3D
				_matiere_allumee.emission_texture = LUEUR_ALLUMEE
				_matiere_allumee.emission_energy_multiplier = FORCE_DE_LA_LUEUR
			maillage.set_surface_override_material(surface, _matiere_allumee)


# Le cercle est projeté sur le sol (« Decal ») : il suit les pentes et les marches.
func _poser_le_cercle() -> void:
	_cercle = Decal.new()
	_cercle.size = Vector3(RAYON_DE_LA_LUMIERE * 2.0, 2.4, RAYON_DE_LA_LUMIERE * 2.0)
	_cercle.texture_albedo = _anneau(true)
	_cercle.texture_emission = _anneau(false)
	_cercle.albedo_mix = 0.5
	_cercle.normal_fade = 0.6
	_cercle.upper_fade = 0.02
	_cercle.lower_fade = 0.02
	_cercle.visible = false
	add_child(_cercle)


static var _anneaux: Dictionary = {}


# Un disque à peine teinté, un anneau net au bord. Pour la lueur, la couleur est
# posée sur du noir ; pour la peinture, elle est transparente.
static func _anneau(transparent: bool) -> GradientTexture2D:
	if _anneaux.has(transparent):
		return _anneaux[transparent]
	var fondu := Gradient.new()
	fondu.offsets = PackedFloat32Array([0.0, 0.7, 0.9, 0.935, 0.965, 0.985, 1.0])
	var couleurs := PackedColorArray()
	for force: float in [0.05, 0.07, 0.16, 0.9, 1.0, 0.2, 0.0]:
		couleurs.append(Color(COULEUR, force) if transparent else Color(COULEUR.r * force, COULEUR.g * force, COULEUR.b * force))
	fondu.colors = couleurs
	var texture := GradientTexture2D.new()
	texture.width = 512
	texture.height = 512
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.gradient = fondu
	_anneaux[transparent] = texture
	return texture


static func _matiere_du_halo() -> ShaderMaterial:
	if _halo == null:
		_halo = ShaderMaterial.new()
		_halo.shader = preload("res://scenes/ennemis/porte_lanterne/halo_protege.gdshader")
		_halo.set_shader_parameter("couleur", COULEUR)
	return _halo
