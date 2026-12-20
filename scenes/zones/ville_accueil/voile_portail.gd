extends CanvasLayer
class_name VoilePortail
## VoilePortail : le passage d'un portail, vu de l'intérieur.
##
## Un éclair blanc-bleu couvre l'écran, on change de zone pendant qu'il est
## là, puis, dans la nouvelle zone, le héros tombe d'un portail ouvert
## au-dessus de son point de départ. Le portail se referme derrière lui, il
## atterrit dans un petit nuage de poussière, et l'éclair s'efface.
##
## Ce nœud est accroché à la racine du jeu (pas dans la zone) : il survit au
## changement de zone, puis s'efface tout seul.
##
##     var voile := VoilePortail.new()
##     get_tree().root.add_child(voile)
##     voile.traverser("res://scenes/zones/donjon_ville/donjon_ville.tscn", Color("5fc8ff"))

const PORTAIL: PackedScene = preload("res://scenes/effets/portail/portail.tscn")
## Par-dessus tout le reste de l'interface.
const CALQUE: int = 100
## La couleur de l'éclair : du blanc, avec un peu de la couleur du portail.
const PART_DE_COULEUR: float = 0.25
const DUREE_DE_L_EFFACEMENT: float = 0.6
## Le portail d'arrivée : sa taille, sa hauteur, et quand il se referme.
const RAYON_DU_PORTAIL: float = 1.3
const HAUTEUR_DU_PORTAIL: float = 1.5
const HAUTEUR_DE_LA_CHUTE: float = 2.8
const DELAI_AVANT_DE_REFERMER: float = 0.9
## L'atterrissage.
const SECOUSSE_ATTERRISSAGE: float = 0.45
const DUREE_MAX_DE_LA_CHUTE: float = 2.0
const DUREE_DE_LA_POUSSIERE: float = 1.6
const COULEUR_POUSSIERE: Color = Color(0.55, 0.5, 0.44, 0.55)

var _zone: String = ""
var _couleur: Color = Color.WHITE
var _distance_camera: float = 5.0
var _ecran: ColorRect = null
var _heros: Heros = null
var _temps_de_chute: float = -1.0


func _ready() -> void:
	layer = CALQUE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ecran = ColorRect.new()
	_ecran.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ecran.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ecran.color = Color(1, 1, 1, 0)
	add_child(_ecran)


func _physics_process(delta: float) -> void:
	if _temps_de_chute < 0.0 or _heros == null:
		return
	_temps_de_chute += delta
	if _heros.is_on_floor() or _temps_de_chute > DUREE_MAX_DE_LA_CHUTE:
		_temps_de_chute = -1.0
		_atterrir()


## L'éclair, le changement de zone, puis l'arrivée dans la nouvelle zone.
## `distance_camera` : la distance de la caméra à remettre à l'arrivée.
func traverser(zone: String, couleur: Color, duree_eclair: float = 0.2, distance_camera: float = 5.0) -> void:
	_zone = zone
	_couleur = couleur
	_distance_camera = distance_camera
	_ecran.color = Color(Color.WHITE.lerp(couleur, PART_DE_COULEUR), 0.0)
	var eclair: Tween = create_tween()
	eclair.tween_property(_ecran, "color:a", 1.0, duree_eclair).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	eclair.tween_callback(_changer_de_zone)


func _changer_de_zone() -> void:
	Evenements.zone_changee.connect(_on_zone_changee, CONNECT_ONE_SHOT)
	Partie.changer_zone(_zone)


# La scène principale pose le héros sur DepartHeros pendant cette annonce :
# on attend la fin de l'image pour le reprendre de là.
func _on_zone_changee(zone: Node3D) -> void:
	_arriver.call_deferred(zone)


func _arriver(zone: Node3D) -> void:
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if _heros == null:
		queue_free()
		return
	var pied: Vector3 = _heros.global_position
	# Un portail ouvert, juste au-dessus du point de départ.
	var portail: Portail = PORTAIL.instantiate()
	portail.couleur = _couleur
	portail.rayon = RAYON_DU_PORTAIL
	portail.est_ouvert = true
	zone.add_child(portail)
	portail.global_position = pied + Vector3(0.0, HAUTEUR_DU_PORTAIL, 0.0)
	portail.pulser()
	get_tree().create_timer(DELAI_AVANT_DE_REFERMER).timeout.connect(portail.fermer)
	# Le héros en tombe.
	_heros.finir_cinematique()
	_heros.distance_camera = _distance_camera
	_heros.global_position = pied + Vector3(0.0, HAUTEUR_DE_LA_CHUTE, 0.0)
	_temps_de_chute = 0.0
	# L'éclair s'efface.
	var effacement: Tween = create_tween()
	effacement.tween_property(_ecran, "color:a", 0.0, DUREE_DE_L_EFFACEMENT) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _atterrir() -> void:
	Rythme.secouer(SECOUSSE_ATTERRISSAGE)
	Sons.jouer("heros_chute", null, -8.0)
	var poussiere: GPUParticles3D = _fabriquer_la_poussiere()
	Partie.zone_actuelle.add_child(poussiere)
	poussiere.global_position = _heros.global_position + Vector3(0.0, 0.1, 0.0)
	poussiere.emitting = true
	get_tree().create_timer(DUREE_DE_LA_POUSSIERE + 0.5).timeout.connect(poussiere.queue_free)
	get_tree().create_timer(DUREE_DE_LA_POUSSIERE + 0.5).timeout.connect(queue_free)


# Un petit nuage de poussière qui s'étale au ras du sol.
func _fabriquer_la_poussiere() -> GPUParticles3D:
	var particules: GPUParticles3D = GPUParticles3D.new()
	particules.amount = 40
	particules.lifetime = DUREE_DE_LA_POUSSIERE
	particules.one_shot = true
	particules.explosiveness = 0.95
	particules.emitting = false
	var mouvement: ParticleProcessMaterial = ParticleProcessMaterial.new()
	mouvement.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	mouvement.emission_ring_axis = Vector3.UP
	mouvement.emission_ring_radius = 0.4
	mouvement.emission_ring_inner_radius = 0.1
	mouvement.emission_ring_height = 0.05
	mouvement.direction = Vector3(1.0, 0.15, 0.0)
	mouvement.spread = 180.0
	mouvement.flatness = 0.85
	mouvement.initial_velocity_min = 1.5
	mouvement.initial_velocity_max = 3.2
	mouvement.damping_min = 3.0
	mouvement.damping_max = 4.5
	mouvement.gravity = Vector3(0.0, 0.25, 0.0)
	mouvement.scale_min = 0.6
	mouvement.scale_max = 1.3
	var grossit: Curve = Curve.new()
	grossit.add_point(Vector2(0.0, 0.4))
	grossit.add_point(Vector2(1.0, 1.0))
	var taille: CurveTexture = CurveTexture.new()
	taille.curve = grossit
	mouvement.scale_curve = taille
	var fondu: Gradient = Gradient.new()
	fondu.set_color(0, COULEUR_POUSSIERE)
	fondu.set_color(1, Color(COULEUR_POUSSIERE, 0.0))
	var degrade: GradientTexture1D = GradientTexture1D.new()
	degrade.gradient = fondu
	mouvement.color_ramp = degrade
	particules.process_material = mouvement
	var matiere: StandardMaterial3D = StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.vertex_color_use_as_albedo = true
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var tache: GradientTexture2D = GradientTexture2D.new()
	tache.fill = GradientTexture2D.FILL_RADIAL
	tache.fill_from = Vector2(0.5, 0.5)
	tache.fill_to = Vector2(1.0, 0.5)
	var bord: Gradient = Gradient.new()
	bord.set_color(0, Color.WHITE)
	bord.set_color(1, Color(1, 1, 1, 0))
	tache.gradient = bord
	matiere.albedo_texture = tache
	var carre: QuadMesh = QuadMesh.new()
	carre.size = Vector2(0.9, 0.9)
	carre.material = matiere
	particules.draw_pass_1 = carre
	return particules
