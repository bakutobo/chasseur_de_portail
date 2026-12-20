extends Node3D
class_name EntreeDuBoss
## EntreeDuBoss : la cinématique de la salle du trône (environ 15 secondes).
##
## Elle part quand le héros entre dans la salle (`Chateau` appelle `lancer`).
## La caméra du jeu est remplacée par une caméra de cinéma, les bandes
## noires entrent, et tout se déroule tout seul, plan par plan :
##
##   1. LES PORTES     les deux battants claquent derrière le héros ;
##   2. L'ALLÉE        la caméra glisse vers le trône ; les torches
##                     s'éteignent une à une, puis les braseros : le noir ;
##   3. LE TRÔNE       le trône est vide ; l'air se déchire au-dessus de lui
##                     (un portail violet du Néant) ;
##   4. LA DESCENTE    le Chevalier du Néant descend lentement de la faille,
##                     sa cape flotte ;
##   5. L'ÉPÉE         il plante son épée : une onde de choc court sur les
##                     dalles et rallume les braseros, en violet ;
##   6. LA PHRASE      gros plan, il parle (sous-titre, et sa voix si le
##                     fichier existe) ;
##   7. LE NOM         il rugit, son nom s'affiche en grand ; la musique du
##                     boss démarre et le combat commence.
##
## Le déroulé est une RECETTE, dans `_jouer_la_recette()` : chaque ligne
## attend, puis fait quelque chose. On peut changer l'ordre ou les durées sans
## toucher au reste. Les plans de caméra sont dans PLANS.
##
## On peut passer la cinématique (Espace, ou Échap) dès la deuxième fois.
## La voix : `assets/sons/voix/boss_entree.mp3` (ou .ogg, .wav), jouée si le
## fichier existe ; le sous-titre s'affiche dans tous les cas.

## Annoncé quand le boss est vaincu (le château ouvre le portail du retour).
signal boss_vaincu

const BOSS: PackedScene = preload("res://scenes/ennemis/chevalier_neant/chevalier_neant.tscn")
const PORTAIL: PackedScene = preload("res://scenes/effets/portail/portail.tscn")

const NOM_DU_BOSS: String = "Le Chevalier du Néant"
const TITRE_DU_BOSS: String = "Seigneur du château abandonné"
const PHRASE: String = "Chaque flamme ici m'appartient. Même la tienne."
const CHEMIN_DE_LA_VOIX: String = "res://assets/sons/voix/boss_entree"
const COULEUR_NEANT: Color = Color("9b4dff")

## Où est le héros pendant la scène, et vers où il regarde.
const PLACE_DU_HEROS: Vector3 = Vector3(0.0, 0.0, -148.5)
## La porte (pour la collision qui la ferme) et la faille au-dessus du trône.
const CENTRE_DE_LA_PORTE: Vector3 = Vector3(0.0, 4.3, -143.3)
const TAILLE_DE_LA_PORTE: Vector3 = Vector3(7.6, 8.6, 0.6)
const RAYON_DE_LA_FAILLE: float = 2.6
const DUREE_CLAQUEMENT: float = 0.3
## Le boss descend de la faille jusqu'au sol en tant de secondes.
const DUREE_DESCENTE: float = 2.4
const HAUTEUR_DU_BOSS_SOUS_LA_FAILLE: float = 2.2
## L'onde de choc quand il plante son épée.
const RAYON_ONDE: float = 30.0
const DUREE_ONDE: float = 1.4
const VITESSE_DU_RALLUMAGE: float = 0.035   # secondes par mètre depuis le boss
const LUMIERE_AMBIANTE_DANS_LE_NOIR: float = 0.18

## Les plans : [départ caméra, arrivée caméra, regard au départ, regard à l'arrivée].
## Un regard `null` : la caméra suit le boss.
var PLANS: Dictionary = {
	"portes": [Vector3(3.2, 1.5, -152.0), Vector3(2.5, 1.7, -150.6), Vector3(0, 3.4, -143.5), Vector3(0, 3.4, -143.5)],
	"allee": [Vector3(0, 0.6, -147.5), Vector3(0, 2.1, -158.5), Vector3(0, 3.2, -183), Vector3(0, 3.8, -183)],
	"trone": [Vector3(-6.5, 1.4, -161.0), Vector3(-5.0, 2.2, -164.5), Vector3(0, 3.6, -182), Vector3(0, 5.8, -182)],
	"descente": [Vector3(3.0, 0.4, -159.5), Vector3(2.4, 0.5, -160.5), null, null],
	"epee": [Vector3(0.2, 2.2, -162.0), Vector3(0.0, 2.0, -163.0), Vector3(0, 1.8, -170), Vector3(0, 1.6, -170)],
	"phrase": [Vector3(1.6, 2.9, -165.0), Vector3(1.3, 3.0, -165.6), Vector3(-0.3, 2.6, -170), Vector3(-0.3, 2.7, -170)],
	"nom": [Vector3(0.0, 2.8, -163.0), Vector3(0.0, 4.6, -154.0), Vector3(0, 2.8, -170), Vector3(0, 2.6, -170)],
}

var est_en_cours: bool = false

var _chateau: Chateau = null
var _heros: Heros = null
var _boss: Boss = null
var _camera: Camera3D = null
var _cinematique: Cinematique = null
var _faille: Portail = null
var _lueur_faille: OmniLight3D = null
var _recette: Tween = null
var _plan_en_cours: Tween = null
var _porte_fermee: StaticBody3D = null
var _regard: Variant = null
var _peut_passer: bool = false
var _interface: Node = null


## Lance la cinématique. `chateau` : la zone (elle connaît les feux).
func _ready() -> void:
	# On fabrique une fois, tout de suite, ce qui servira pendant la scène
	# (poussière, onde) : Godot prépare ses dessins à l'avance, et la
	# cinématique ne saccade pas quand ils apparaissent.
	_chateau = get_parent() as Chateau
	_prechauffer.call_deferred()


func _prechauffer() -> void:
	_souffle_de_poussiere(Vector3(0, -60, 0))
	OndeAuSol.lancer(_chateau, Vector3(0, -60, 0), COULEUR_NEANT, 1.0, 0.2)


func lancer(heros: Heros, chateau: Chateau) -> void:
	_heros = heros
	_chateau = chateau
	est_en_cours = true
	_peut_passer = Partie.cinematique_du_boss_vue
	_heros.commencer_cinematique()
	_heros.teleporter(PLACE_DU_HEROS, Vector3.FORWARD)
	_cacher_l_interface(true)
	Sons.jouer_musique("")
	_camera = Camera3D.new()
	_camera.fov = 55.0
	_camera.far = 400.0
	add_child(_camera)
	_camera.make_current()
	_cinematique = Cinematique.new()
	add_child(_cinematique)
	_cinematique.montrer_les_bandes()
	_cinematique.montrer_le_rappel(_peut_passer)
	_fabriquer_la_porte_fermee()
	_jouer_la_recette()


## Après le boss : les portes se rouvrent.
func ouvrir_les_portes() -> void:
	for battant: Node3D in _battants():
		var sens: float = -1.0 if battant.name.ends_with("G") else 1.0
		create_tween().tween_property(battant, "rotation:y", deg_to_rad(-sens * 90.0), 2.5) \
				.set_trans(Tween.TRANS_SINE)
	if _porte_fermee != null:
		_porte_fermee.queue_free()


func _process(_delta: float) -> void:
	if not est_en_cours or _camera == null:
		return
	if _regard == null and is_instance_valid(_boss):
		_viser(_boss.global_position + Vector3.UP * 2.2)
	if _peut_passer and (Input.is_action_just_pressed(&"sauter") or Input.is_action_just_pressed(&"ui_cancel")):
		_passer()


# --- La recette --------------------------------------------------------------

func _jouer_la_recette() -> void:
	_recette = create_tween()
	var r: Tween = _recette
	# 1. Les portes claquent derrière le héros.
	r.tween_callback(_filmer.bind("portes", 1.4))
	r.tween_interval(0.25)
	r.tween_callback(_claquer_les_portes)
	r.tween_interval(1.15)
	# 2. L'allée : les feux meurent un à un.
	r.tween_callback(_filmer.bind("allee", 3.0))
	r.tween_interval(0.2)
	r.tween_callback(_eteindre_les_feux)
	r.tween_interval(2.8)
	# 3. Le trône vide ; l'air se déchire au-dessus.
	r.tween_callback(_filmer.bind("trone", 2.2))
	r.tween_interval(0.25)
	r.tween_callback(_ouvrir_la_faille)
	r.tween_interval(1.95)
	# 4. Il descend.
	r.tween_callback(_filmer.bind("descente", 2.6))
	r.tween_callback(_faire_descendre_le_boss)
	r.tween_interval(2.6)
	# 5. Il plante son épée : l'onde, les braseros violets.
	r.tween_callback(_filmer.bind("epee", 1.4))
	r.tween_callback(_planter_l_epee)
	r.tween_interval(1.4)
	# 6. Il parle.
	r.tween_callback(_filmer.bind("phrase", 2.6))
	r.tween_callback(_dire_la_phrase)
	r.tween_interval(2.6)
	# 7. Son nom ; le combat commence.
	r.tween_callback(_filmer.bind("nom", 2.0))
	r.tween_callback(_montrer_le_nom)
	r.tween_interval(2.0)
	r.tween_callback(_finir)


# --- Les étapes ------------------------------------------------------------

func _claquer_les_portes() -> void:
	for battant: Node3D in _battants():
		create_tween().tween_property(battant, "rotation:y", 0.0, DUREE_CLAQUEMENT) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var choc: Tween = create_tween()
	choc.tween_interval(DUREE_CLAQUEMENT)
	choc.tween_callback(func() -> void:
		(_porte_fermee.get_child(0) as CollisionShape3D).disabled = false
		Sons.jouer("porte_claque")
		Rythme.secouer(0.7)
		_cinematique.eclair(Color(1, 1, 1, 0.12), 0.25)
		_souffle_de_poussiere(CENTRE_DE_LA_PORTE + Vector3(0, -4.1, -0.8)))


func _eteindre_les_feux() -> void:
	var feux: Array[Flamme] = []
	feux.append_array(_chateau.torches_du_trone)
	var delai: float = 0.0
	for feu: Flamme in feux:
		_plus_tard(delai, func() -> void:
			feu.eteindre(0.25)
			Sons.jouer("torche_eteinte", feu.global_position, -3.0))
		delai += 0.16
	for feu: Flamme in _chateau.braseros_du_trone:
		_plus_tard(delai, func() -> void:
			feu.eteindre(0.35)
			Sons.jouer("torche_eteinte", feu.global_position))
		delai += 0.09
	var environnement: Environment = _environnement()
	if environnement != null:
		create_tween().tween_property(environnement, "ambient_light_energy", LUMIERE_AMBIANTE_DANS_LE_NOIR,
				delai + 0.4)
	for lueur: OmniLight3D in _chateau.cristaux_du_trone:
		lueur.set_meta(&"fige", true)
		create_tween().tween_property(lueur, "light_energy", 0.4, delai)


func _ouvrir_la_faille() -> void:
	var trone: Node3D = _repere("Faille")
	_faille = PORTAIL.instantiate() as Portail
	_faille.est_ouvert = false
	_faille.couleur = COULEUR_NEANT
	_faille.rayon = RAYON_DE_LA_FAILLE
	_faille.force_lumiere = 7.0
	_faille.portee_lumiere = 6.0
	_chateau.add_child(_faille)
	_faille.global_position = trone.global_position - Vector3.UP * RAYON_DE_LA_FAILLE * Portail.HAUTEUR_PAR_RAYON
	_faille.surgir()
	Sons.jouer("grondement")
	Rythme.secouer(0.35)
	_lueur_faille = OmniLight3D.new()
	_lueur_faille.light_color = COULEUR_NEANT
	_lueur_faille.omni_range = 22.0
	_lueur_faille.light_energy = 0.0
	_lueur_faille.shadow_enabled = true
	_lueur_faille.light_volumetric_fog_energy = 3.0
	_chateau.add_child(_lueur_faille)
	_lueur_faille.global_position = trone.global_position + Vector3(0, 0, 1.5)
	create_tween().tween_property(_lueur_faille, "light_energy", 5.0, 1.2)


func _faire_descendre_le_boss() -> void:
	var faille: Node3D = _repere("Faille")
	var sol: Node3D = _repere("BossSol")
	_boss = BOSS.instantiate() as Boss
	_chateau.add_child(_boss)
	_boss.global_position = faille.global_position - Vector3.UP * HAUTEUR_DU_BOSS_SOUS_LA_FAILLE
	_boss.rotation.y = PI            # il regarde vers la porte (+Z)
	_boss.attendre_en_coulisse()
	_boss.set_physics_process(false) # pas de gravité : c'est nous qui le posons
	_boss.mort.connect(_on_boss_mort)
	_faille.pulser()
	var descente: Tween = create_tween()
	descente.tween_property(_boss, "global_position", sol.global_position, DUREE_DESCENTE) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_plus_tard(DUREE_DESCENTE - 0.3, func() -> void:
		if is_instance_valid(_faille):
			_faille.fermer()
		create_tween().tween_property(_lueur_faille, "light_energy", 0.0, 0.8))


func _planter_l_epee() -> void:
	_boss.jouer_un_geste(&"attaque", 1.0)
	_plus_tard(0.42, func() -> void:
		var sol: Vector3 = _boss.global_position
		OndeAuSol.lancer(_chateau, sol, COULEUR_NEANT, RAYON_ONDE, DUREE_ONDE)
		Sons.jouer("onde_neant")
		Sons.jouer("impact_lourd", sol)
		Rythme.secouer(0.9)
		_cinematique.eclair(Color(COULEUR_NEANT, 0.35), 0.5)
		_souffle_de_poussiere(sol)
		# L'onde rallume les braseros en violet, du plus proche au plus loin.
		for feu: Flamme in _chateau.braseros_du_trone:
			var distance: float = feu.global_position.distance_to(sol)
			_plus_tard(distance * VITESSE_DU_RALLUMAGE, func() -> void:
				feu.rallumer(COULEUR_NEANT, 0.3)
				Sons.jouer("feu_violet", feu.global_position))
		for lueur: OmniLight3D in _chateau.cristaux_du_trone:
			var flash: Tween = create_tween()
			flash.tween_property(lueur, "light_energy", 7.0, 0.15)
			flash.tween_property(lueur, "light_energy", 2.2, 1.2)
		var environnement: Environment = _environnement()
		if environnement != null:
			create_tween().tween_property(environnement, "ambient_light_energy", 0.32, 1.0))


func _dire_la_phrase() -> void:
	_boss.jouer_un_geste(&"repos")
	_cinematique.sous_titre("« %s »" % PHRASE, 2.5)
	var voix: AudioStream = _charger_la_voix()
	if voix != null:
		var lecteur := AudioStreamPlayer.new()
		lecteur.stream = voix
		lecteur.volume_db = 2.0
		add_child(lecteur)
		lecteur.finished.connect(lecteur.queue_free)
		lecteur.play()


func _montrer_le_nom() -> void:
	_boss.jouer_un_geste(&"rugissement")
	Rythme.secouer(0.6)
	_plus_tard(0.2, _cinematique.carton.bind(NOM_DU_BOSS, TITRE_DU_BOSS, 1.6))


func _finir() -> void:
	est_en_cours = false
	Partie.cinematique_du_boss_vue = true
	_cinematique.cacher_les_bandes()
	_cacher_l_interface(false)
	_camera.queue_free()
	_camera = null
	var camera_du_heros: Camera3D = _heros.find_children("*", "Camera3D", true, false)[0]
	camera_du_heros.make_current()
	_heros.finir_cinematique()
	_boss.set_physics_process(true)
	_boss.commencer_le_combat()


# On passe la cinématique : tout se met d'un coup dans l'état de la fin.
func _passer() -> void:
	_peut_passer = false
	if _recette != null:
		_recette.kill()
	if _plan_en_cours != null:
		_plan_en_cours.kill()
	for battant: Node3D in _battants():
		battant.rotation.y = 0.0
	(_porte_fermee.get_child(0) as CollisionShape3D).set_deferred(&"disabled", false)
	for feu: Flamme in _chateau.torches_du_trone:
		feu.eteindre(0.05)
	for feu: Flamme in _chateau.braseros_du_trone:
		feu.rallumer(COULEUR_NEANT, 0.2)
	if is_instance_valid(_faille):
		_faille.queue_free()
	if is_instance_valid(_lueur_faille):
		_lueur_faille.queue_free()
	if not is_instance_valid(_boss):
		_faire_descendre_le_boss()
	_boss.global_position = _repere("BossSol").global_position
	var environnement: Environment = _environnement()
	if environnement != null:
		environnement.ambient_light_energy = 0.32
	_filmer("nom", 1.4)
	_cinematique.carton(NOM_DU_BOSS, TITRE_DU_BOSS, 1.0)
	_recette = create_tween()
	_recette.tween_interval(1.4)
	_recette.tween_callback(_finir)


# --- Les outils ------------------------------------------------------------

# La caméra va d'un bout à l'autre du plan en `duree` secondes.
func _filmer(nom: String, duree: float) -> void:
	var plan: Array = PLANS[nom]
	if _plan_en_cours != null:
		_plan_en_cours.kill()
	_regard = plan[2]
	_camera.global_position = plan[0]
	if _regard != null:
		_viser(_regard)
	_plan_en_cours = create_tween()
	_plan_en_cours.tween_method(func(part: float) -> void:
		if _camera == null:
			return
		var tremble: Vector2 = Rythme.decalage_camera * 0.35
		_camera.global_position = (plan[0] as Vector3).lerp(plan[1], part) + Vector3(tremble.x, tremble.y, 0.0)
		if plan[2] != null:
			_regard = (plan[2] as Vector3).lerp(plan[3], part)
			_viser(_regard), 0.0, 1.0, duree).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _viser(point: Vector3) -> void:
	if not _camera.global_position.is_equal_approx(point):
		_camera.look_at(point, Vector3.UP)


func _plus_tard(delai: float, action: Callable) -> void:
	var attente: Tween = create_tween()
	attente.tween_interval(maxf(0.001, delai))
	attente.tween_callback(action)


func _battants() -> Array[Node3D]:
	var battants: Array[Node3D] = []
	for nom: String in ["PorteTroneG", "PorteTroneD"]:
		var battant: Node3D = _repere(nom)
		if battant != null:
			battants.append(battant)
	return battants


func _repere(nom: String) -> Node3D:
	return _chateau.get_node_or_null("Navigation/Decor/" + nom) as Node3D


func _environnement() -> Environment:
	var monde: WorldEnvironment = _chateau.get_node_or_null("Environnement") as WorldEnvironment
	return monde.environment if monde != null else null


# Une collision invisible ferme la porte une fois les battants claqués.
func _fabriquer_la_porte_fermee() -> void:
	_porte_fermee = StaticBody3D.new()
	_porte_fermee.collision_layer = 1
	_porte_fermee.collision_mask = 0
	var forme := BoxShape3D.new()
	forme.size = TAILLE_DE_LA_PORTE
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.disabled = true
	_porte_fermee.add_child(collision)
	_chateau.add_child(_porte_fermee)
	_porte_fermee.global_position = CENTRE_DE_LA_PORTE


# Un nuage de poussière qui s'étale au sol (le claquement, l'épée).
func _souffle_de_poussiere(position_au_sol: Vector3) -> void:
	var nuage := GPUParticles3D.new()
	nuage.amount = 70
	nuage.lifetime = 1.6
	nuage.one_shot = true
	nuage.explosiveness = 0.95
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.6
	process.direction = Vector3.UP
	process.spread = 90.0
	process.flatness = 0.7
	process.initial_velocity_min = 2.0
	process.initial_velocity_max = 6.0
	process.damping_min = 3.0
	process.damping_max = 5.0
	process.gravity = Vector3(0, 0.3, 0)
	process.scale_min = 1.0
	process.scale_max = 2.4
	var rampe := GradientTexture1D.new()
	rampe.gradient = Gradient.new()
	rampe.gradient.set_color(0, Color(0.5, 0.48, 0.46, 0.45))
	rampe.gradient.set_color(1, Color(0.5, 0.48, 0.46, 0.0))
	process.color_ramp = rampe
	nuage.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.9
	var matiere := StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = Flamme._texture_de_tache()
	quad.material = matiere
	nuage.draw_pass_1 = quad
	_chateau.add_child(nuage)
	nuage.global_position = position_au_sol + Vector3.UP * 0.3
	nuage.emitting = true
	nuage.finished.connect(nuage.queue_free)


func _charger_la_voix() -> AudioStream:
	for extension: String in [".mp3", ".ogg", ".wav"]:
		if ResourceLoader.exists(CHEMIN_DE_LA_VOIX + extension):
			return load(CHEMIN_DE_LA_VOIX + extension)
	return null


func _cacher_l_interface(cacher: bool) -> void:
	if _interface == null:
		_interface = get_tree().current_scene.get_node_or_null("Interface")
	if _interface != null:
		_interface.set("visible", not cacher)


func _on_boss_mort() -> void:
	boss_vaincu.emit()
