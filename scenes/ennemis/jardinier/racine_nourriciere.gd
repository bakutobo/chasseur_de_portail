extends Ennemi
class_name RacineNourriciere
## RacineNourriciere : une des quatre racines où le Jardinier boit la force de l'arbre.
##
## Elle dort sous le jardin : on ne la voit pas, on ne peut pas la toucher. Quand il
## boit (`sortir`), elle crève le sol et une veine de sève court jusqu'à lui. Quelques
## coups d'épée ou de flèche la tranchent, pour de bon : `mort` prévient le Jardinier.
## S'il a fini de boire avant, elle rentre sous terre (`rentrer`).
##
## C'est un `Ennemi` : l'épée, l'arc et la visée la connaissent sans rien ajouter.

const MODELE: PackedScene = preload("res://assets/modeles/monstres/racine_nourriciere.glb")
const MODELE_TRANCHE: PackedScene = preload("res://assets/modeles/monstres/racine_tranchee.glb")
## Un enchaînement complet de l'épée de départ (2 + 2 + 7) la tranche.
const POINTS_DE_VIE: int = 10
const PROFONDEUR: float = 2.7
const DUREE_SORTIE: float = 0.35
const DUREE_RENTREE: float = 0.8
const RAYON_DU_CORPS: float = 0.95
const HAUTEUR_DU_CORPS: float = 2.2
## La veine de sève, posée sur le sol.
const LARGEUR_DE_LA_VEINE: float = 0.5
const PAS_DE_LA_VEINE: float = 0.4
const DUREE_DE_LA_VEINE: float = 0.7
const LUEUR: Color = Color(1.0, 0.5, 0.15)
const FORCE_DE_LA_LUEUR: float = 3.5

var est_sortie: bool = false

var _modele: Node3D = null
var _seve: ShaderMaterial = null
var _veine: MeshInstance3D = null
var _lampe: OmniLight3D = null
var _mouvement: Tween = null


func _init() -> void:
	points_de_vie_max = POINTS_DE_VIE
	facteur_recul = 0.0
	peut_etre_etourdi = false
	peut_etre_projete = false
	equilibre = 0.0


func _ready() -> void:
	super()
	collision_layer = 0      # Sous terre : personne ne la touche.
	collision_mask = 0
	var forme := CapsuleShape3D.new()
	forme.radius = RAYON_DU_CORPS
	forme.height = HAUTEUR_DU_CORPS
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position.y = HAUTEUR_DU_CORPS / 2.0
	add_child(collision)
	_modele = MODELE.instantiate()
	add_child(_modele)
	_seve = MatieresRonciere.habiller_une_bete(_modele)
	_modele.position.y = -PROFONDEUR
	_modele.visible = false
	_lampe = OmniLight3D.new()
	_lampe.light_color = LUEUR
	_lampe.light_energy = 0.0
	_lampe.omni_range = 7.0
	_lampe.position.y = 1.4
	_lampe.visible = false
	add_child(_lampe)


# Elle est plantée : ni gravité, ni recul. Seuls ses effets (saignement) comptent.
func _physics_process(delta: float) -> void:
	_faire_saigner(delta)


## Elle crève le sol, et la sève part vers `buveur`.
func sortir(buveur: Vector3) -> void:
	if est_mort or est_sortie:
		return
	est_sortie = true
	points_de_vie = points_de_vie_max
	collision_layer = ZonesTouche.MASQUE_ENNEMIS
	add_to_group(&"ennemis")
	_modele.visible = true
	_lampe.visible = true
	EclatsDeTerre.lancer(get_parent(), global_position, 1.8)
	Sons.jouer("ronces_jaillissent", global_position, 2.0)
	_repartir()
	_mouvement.set_parallel()
	_mouvement.tween_property(_modele, "position:y", 0.0, DUREE_SORTIE).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_mouvement.tween_property(_lampe, "light_energy", FORCE_DE_LA_LUEUR, 0.6)
	_tracer_la_veine(buveur)


## Il a fini de boire : elle rentre sous terre.
func rentrer() -> void:
	if est_mort or not est_sortie:
		return
	_se_cacher()
	_repartir()
	_mouvement.tween_property(_modele, "position:y", -PROFONDEUR, DUREE_RENTREE).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_mouvement.tween_callback(_modele.hide)


func _quand_blesse(_coup: Coup) -> void:
	var secousse: Tween = create_tween()
	secousse.tween_property(_modele, "rotation:z", randf_range(0.05, 0.09) * (1.0 if randf() < 0.5 else -1.0), 0.05)
	secousse.tween_property(_modele, "rotation:z", 0.0, 0.22).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	Sons.jouer("casse_bois", global_position, -4.0)


# Tranchée : le haut s'écroule, le moignon reste, et ne donnera plus jamais rien.
func _quand_mort(_coup: Coup) -> void:
	_se_cacher()
	_seve.set_shader_parameter(&"vie", 0.1)
	var moignon: Node3D = MODELE_TRANCHE.instantiate()
	add_child(moignon)
	MatieresRonciere.habiller_une_bete(moignon)
	EclatsDeTerre.lancer(get_parent(), global_position + Vector3.UP * 0.8, 2.2)
	Apparitions._poussiere(get_parent(), global_position + Vector3.UP * 0.6, 1.4, 20)
	Sons.jouer("casse_bois", global_position, 4.0)
	Rythme.secouer(0.6)
	_repartir()
	_mouvement.set_parallel()
	_mouvement.tween_property(_modele, "position:y", -1.5, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_mouvement.tween_property(_modele, "rotation:x", 0.5, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_mouvement.chain().tween_property(_modele, "position:y", -PROFONDEUR, 0.6)
	_mouvement.tween_callback(_modele.hide)


# --- Privé -------------------------------------------------------------------

func _repartir() -> void:
	if _mouvement != null:
		_mouvement.kill()
	_mouvement = create_tween()


# Plus rien à toucher ni à viser ; la veine sèche et la lueur s'éteint.
func _se_cacher() -> void:
	est_sortie = false
	set_deferred(&"collision_layer", 0)
	remove_from_group(&"ennemis")
	var fin: Tween = create_tween().set_parallel()
	fin.tween_property(_lampe, "light_energy", 0.0, 0.5)
	if _veine != null:
		var veine: MeshInstance3D = _veine
		_veine = null
		fin.tween_property(veine, "scale:y", 0.02, 0.6)
		fin.tween_property(veine, "position:y", -0.1, 0.6)
		fin.chain().tween_callback(veine.queue_free)


# Un bourrelet de sève qui serpente sur le sol, d'elle jusqu'à lui.
func _tracer_la_veine(buveur: Vector3) -> void:
	var trajet: Vector3 = (buveur - global_position) * Vector3(1, 0, 1)
	var longueur: float = maxf(trajet.length() - 0.8, 1.0)
	var n: int = maxi(4, roundi(longueur / PAS_DE_LA_VEINE))
	var dessin := SurfaceTool.new()
	dessin.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in n + 1:
		var t: float = float(i) / n
		var large: float = LARGEUR_DE_LA_VEINE * (0.75 + 0.35 * sin(i * 1.7)) * (1.0 - 0.35 * t)
		var ecart: float = 0.45 * sin(t * 9.0 + global_position.x) * sin(PI * t)
		for k: int in 5:
			var a: float = PI * k / 4.0
			dessin.set_normal(Vector3(cos(a), sin(a), 0))
			dessin.add_vertex(Vector3(ecart + cos(a) * large, sin(a) * large * 0.42 - 0.02, -t))
	for i: int in n:
		for k: int in 4:
			var q: int = i * 5 + k
			for j: int in [q, q + 5, q + 1, q + 1, q + 5, q + 6]:
				dessin.add_index(j)
	_veine = MeshInstance3D.new()
	_veine.mesh = dessin.commit()
	_veine.material_override = MatieresRonciere.seve()
	_veine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_veine)
	_veine.global_basis = Basis(Vector3.UP, atan2(-trajet.x, -trajet.z))
	_veine.scale.z = 0.05
	create_tween().tween_property(_veine, "scale:z", longueur, DUREE_DE_LA_VEINE).set_trans(Tween.TRANS_SINE)
