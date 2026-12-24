extends Node3D
class_name EntreeDuBoss
## EntreeDuBoss : la cinématique de la salle du trône (environ 17 secondes).
##
## Le Chevalier du Néant est DÉJÀ là quand on entre : assis sur son trône,
## dans l'ombre, les poings sur les genoux, l'épée dans la main droite, la
## pointe posée au sol (`installer_le_boss`, dès le chargement du château). Pas de
## portail : c'est le maître des lieux.
##
## Quand le héros passe la porte (`Chateau` appelle `lancer`), il s'arrête net,
## la caméra de cinéma prend la main, les bandes noires entrent, et tout se
## déroule plan par plan :
##
##   1. LES PORTES     les deux battants claquent derrière le héros ;
##   2. L'ALLÉE        la caméra glisse vers le trône ; les torches
##                     s'éteignent une à une, puis les braseros : le noir ;
##   3. LES YEUX       gros plan sur le heaume : ses yeux s'allument, violets ;
##   4. IL SE LÈVE     il pousse sur ses genoux et se dresse, bien droit : une
##                     onde de choc court sur les dalles et rallume les
##                     braseros en violet ;
##   5. IL DESCEND     les marches de l'estrade, droit, sans se presser ;
##   6. LA PHRASE      gros plan, il parle, en japonais (sous-titre en
##                     français ; sa voix si le fichier existe) ;
##   7. LE NOM         il rugit, son nom s'affiche en grand ; la musique du
##                     boss démarre et le combat commence.
##
## Le déroulé est une RECETTE, dans `_jouer_la_recette()` : chaque ligne
## attend, puis fait quelque chose. Les plans de caméra sont dans PLANS.
## Les gestes du boss pour cette scène (assis, se lever, debout, marche lente)
## sont écrits dans `assets/animations/boss/gestes_boss.py` et ajoutés au boss
## par `GestesDeLaCinematique`.
##
## On peut passer la cinématique (Espace, ou Échap) dès la deuxième fois.
## La voix : `assets/sons/voix/boss_entree.mp3` (ou .ogg, .wav), jouée si le
## fichier existe ; le sous-titre s'affiche dans tous les cas.

## Annoncé quand le boss est vaincu (le château ouvre le portail du retour).
signal boss_vaincu

const BOSS: PackedScene = preload("res://scenes/ennemis/chevalier_neant/chevalier_neant.tscn")

const NOM_DU_BOSS: String = "Le Chevalier du Néant"
const TITRE_DU_BOSS: String = "Seigneur du château abandonné"
## Il parle japonais (la voix vient d'ElevenLabs) ; le sous-titre est en français.
const PHRASE: String = "Les flammes de ce château… sont toutes à moi. Les tiennes aussi."
## La durée de la phrase (celle du fichier de voix, 6 s).
const DUREE_PHRASE: float = 6.3
const CHEMIN_DE_LA_VOIX: String = "res://assets/sons/voix/boss_entree"
const COULEUR_NEANT: Color = Color("9b4dff")

## Où est le héros pendant la scène, et vers où il regarde.
const PLACE_DU_HEROS: Vector3 = Vector3(0.0, 0.0, -148.5)
## La porte (pour la collision qui la ferme).
const CENTRE_DE_LA_PORTE: Vector3 = Vector3(0.0, 4.3, -143.3)
const TAILLE_DE_LA_PORTE: Vector3 = Vector3(7.6, 8.6, 0.6)
const DUREE_CLAQUEMENT: float = 0.3
## Le boss assis : son bassin est posé sur le siège du trône (repère `Trone`,
## au pied du trône ; le siège est à 1 m au-dessus).
const HAUTEUR_DU_SIEGE: float = 1.0
const BASSIN_AU_DESSUS_DU_SIEGE: float = 0.3
const BASSIN_DEVANT_LE_DOSSIER: float = 0.31
## Les yeux : par rapport à l'os de la tête, vers l'avant et vers le haut (m).
const YEUX_DEVANT: float = 0.23
const YEUX_AU_DESSUS: float = 0.27
## Tant qu'il dort, les fentes de son heaume et les veines de son armure sont
## presque éteintes (part de leur lueur normale).
const LUEUR_ENDORMIE: float = 0.04
const DUREE_DU_REVEIL: float = 0.9
## Là où il s'arrête, au pied de l'estrade, et le temps qu'il met à y aller.
const BOSS_EN_BAS: Vector3 = Vector3(0.0, 0.0, -173.5)
const DUREE_SE_LEVER: float = 2.33      # la durée du geste (voir LISEZMOI de assets/animations/boss)
const MOMENT_DEBOUT: float = 1.33        # dans `se_lever`, il est debout et droit
## Là où part l'onde de choc : devant le trône (vers la porte).
const POINTE_DEVANT_LE_TRONE: float = 3.82
const DUREE_DESCENTE: float = 4.2       # 2,1 m/s : la vitesse de `marche_lente`
## Les yeux qui s'allument.
const FORCE_DES_YEUX: float = 3.0
## Une lumière froide tombe sur le trône : on devine sa silhouette dans l'ombre.
const COULEUR_DU_TRONE: Color = Color(0.55, 0.65, 1.0)
const FORCE_DU_TRONE: float = 7.0
## L'onde de choc quand il se dresse.
const RAYON_ONDE: float = 30.0
const DUREE_ONDE: float = 1.4
const VITESSE_DU_RALLUMAGE: float = 0.035   # secondes par mètre depuis le boss
const LUMIERE_AMBIANTE_DANS_LE_NOIR: float = 0.22

## Les plans : [départ caméra, arrivée caméra, regard au départ, regard à l'arrivée].
## Un regard `null` : la caméra suit le boss.
var PLANS: Dictionary = {
	"portes": [Vector3(3.2, 1.5, -152.0), Vector3(2.5, 1.7, -150.6), Vector3(0, 3.4, -143.5), Vector3(0, 3.4, -143.5)],
	"allee": [Vector3(0, 0.7, -147.5), Vector3(0, 2.0, -160.0), Vector3(0, 3.0, -183), Vector3(0, 3.3, -183)],
	"yeux": [Vector3(0.8, 3.55, -180.3), Vector3(0.55, 3.65, -180.9), Vector3(0, 3.8, -182.9), Vector3(0, 3.85, -182.9)],
	"lever": [Vector3(-3.2, 1.35, -177.0), Vector3(-2.6, 1.45, -178.2), null, null],
	"descente": [Vector3(2.4, 0.7, -169.8), Vector3(2.0, 0.8, -170.6), null, null],
	"phrase": [Vector3(2.2, 0.9, -167.5), Vector3(1.2, 1.0, -169.3), Vector3(-0.2, 2.8, -173.5), Vector3(-0.2, 2.9, -173.5)],
	"nom": [Vector3(0.0, 2.6, -166.5), Vector3(0.0, 4.4, -157.5), Vector3(0, 2.7, -173.5), Vector3(0, 2.5, -173.5)],
}

var est_en_cours: bool = false
## Vrai si le boss a déjà été vaincu : le trône est vide.
var est_vide: bool = false

var _chateau: Chateau = null
var _heros: Heros = null
var _boss: Boss = null
var _yeux: OmniLight3D = null
var _lueur_des_yeux: MeshInstance3D = null
# Ses matières qui luisent : { matière : force normale de sa lueur }.
var _lueurs_de_l_armure: Dictionary[BaseMaterial3D, float] = {}
var _camera: Camera3D = null
var _cinematique: Cinematique = null
var _recette: Tween = null
var _plan_en_cours: Tween = null
var _porte_fermee: StaticBody3D = null
var _regard: Variant = null
var _peut_passer: bool = false
var _interface: Node = null
# Le boss suit le héros du regard pendant sa phrase (`Regard`).
var _regard_du_boss: Regard = null
# Sa voix, lue au chargement du château (pas pendant la scène : lire un fichier
# fige l'image un instant).
var _voix: AudioStream = null


func _ready() -> void:
	_chateau = get_parent() as Chateau
	_voix = _charger_la_voix()
	_prechauffer.call_deferred()
	installer_le_boss.call_deferred()


# On fabrique une fois, tout de suite, ce qui servira pendant la scène
# (poussière, onde) : Godot prépare ses dessins à l'avance, et la cinématique
# ne saccade pas quand ils apparaissent.
func _prechauffer() -> void:
	# Juste devant la caméra (sous le sol, rien n'est dessiné, donc rien
	# n'était préparé : 42 ms au premier passage de l'onde).
	await get_tree().process_frame
	var camera: Camera3D = get_viewport().get_camera_3d()
	var devant: Vector3 = camera.global_position - camera.global_basis.z * 3.0 if camera != null else Vector3(0, -60, 0)
	_souffle_de_poussiere(devant)
	OndeAuSol.lancer(_chateau, devant, Color(COULEUR_NEANT, 0.02), 0.05, 0.2)


## Le boss attend sur son trône, immobile, intouchable, les yeux éteints.
func installer_le_boss() -> void:
	if est_vide:
		return
	var trone: Node3D = _repere("Trone")
	_boss = BOSS.instantiate() as Boss
	_chateau.add_child(_boss)
	_boss.global_position = trone.global_position
	_boss.rotation.y = PI            # il regarde vers la porte (+Z)
	_boss.attendre_en_coulisse()
	_boss.set_physics_process(false) # pas de gravité : il est assis
	(_boss.get_node("Collision") as CollisionShape3D).disabled = true
	GestesDeLaCinematique.ajouter(_boss)
	_boss.jouer_un_geste(GestesDeLaCinematique.ASSIS)
	_boss.mort.connect(_on_boss_mort)
	_boss.add_child(BruitsDuBoss.new())   # ses pas lourds, sa lame qui racle
	# On cale son bassin sur le siège. Le geste est posé d'un coup, sans le
	# fondu habituel : sinon on mesurerait une pose à moitié debout, et il
	# s'enfoncerait dans le dossier.
	var squelette: Skeleton3D = _boss.find_children("*", "Skeleton3D", true, false)[0]
	var lecteur: AnimationPlayer = _boss.find_children("*", "AnimationPlayer", true, false)[0]
	lecteur.play(GestesDeLaCinematique.ASSIS, 0.0)
	lecteur.advance(0.0)
	var bassin: Vector3 = squelette.global_transform * squelette.get_bone_global_pose(
			squelette.find_bone("DEF-hips")).origin
	var voulu: Vector3 = trone.global_position + Vector3(0.0, HAUTEUR_DU_SIEGE + BASSIN_AU_DESSUS_DU_SIEGE,
			BASSIN_DEVANT_LE_DOSSIER)
	_boss.global_position += voulu - bassin
	_fabriquer_les_yeux(squelette)
	_endormir_son_armure(squelette)
	_eclairer_le_trone(trone)


## Lance la cinématique. `chateau` : la zone (elle connaît les feux).
## `est_courte` : juste son nom (1,4 s), pour recommencer le combat.
func lancer(heros: Heros, chateau: Chateau, est_courte: bool = false) -> void:
	_heros = heros
	_chateau = chateau
	est_en_cours = true
	_peut_passer = Partie.cinematique_du_boss_vue
	_heros.commencer_cinematique()        # il s'arrête net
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
	_cinematique.montrer_le_rappel(_peut_passer and not est_courte)
	_fabriquer_la_porte_fermee()
	if est_courte:
		_passer()
	else:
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
		_viser(_boss.global_position + Vector3.UP * 2.4)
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
	# 2. L'allée : les feux meurent un à un ; au fond, une silhouette assise.
	r.tween_callback(_filmer.bind("allee", 3.2))
	r.tween_interval(0.2)
	r.tween_callback(_eteindre_les_feux)
	r.tween_interval(3.0)
	# 3. Ses yeux s'allument.
	r.tween_callback(_filmer.bind("yeux", 2.0))
	r.tween_interval(0.7)
	r.tween_callback(_allumer_les_yeux)
	r.tween_interval(1.3)
	# 4. Il se lève ; une fois droit, l'onde de choc part.
	r.tween_callback(_filmer.bind("lever", DUREE_SE_LEVER + 0.4))
	r.tween_callback(_se_lever)
	r.tween_interval(DUREE_SE_LEVER + 0.4)
	# 5. Il descend les marches.
	r.tween_callback(_filmer.bind("descente", DUREE_DESCENTE))
	r.tween_callback(_descendre)
	r.tween_interval(DUREE_DESCENTE)
	# 6. Il parle.
	r.tween_callback(_filmer.bind("phrase", DUREE_PHRASE))
	r.tween_callback(_dire_la_phrase)
	r.tween_interval(DUREE_PHRASE)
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
	var delai: float = 0.0
	for feu: Flamme in _chateau.torches_du_trone:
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


func _allumer_les_yeux() -> void:
	Sons.jouer("feu_violet", _boss.global_position + Vector3.UP * 3.0)
	Sons.jouer("grondement")
	_lueur_des_yeux.visible = true
	var anime: Tween = create_tween().set_parallel()
	anime.tween_property(_yeux, "light_energy", FORCE_DES_YEUX, 0.35).set_trans(Tween.TRANS_EXPO)
	anime.tween_property(_lueur_des_yeux, "transparency", 0.0, 0.35)
	# Puis la lueur gagne les veines de toute l'armure.
	anime.tween_method(_regler_la_lueur, LUEUR_ENDORMIE, 1.0, DUREE_DU_REVEIL).set_trans(Tween.TRANS_QUAD)


func _se_lever() -> void:
	# Ses pieds ne bougent pas : c'est le geste qui le fait avancer au-dessus d'eux.
	_boss.jouer_un_geste(GestesDeLaCinematique.SE_LEVER, DUREE_SE_LEVER)
	_plus_tard(MOMENT_DEBOUT, _onde_de_choc)


# Il est debout : l'onde part du pied de l'estrade et rallume les braseros
# en violet, du plus proche au plus loin ; les cristaux du Néant s'embrasent.
func _onde_de_choc() -> void:
	var sol: Vector3 = _repere("Trone").global_position + Vector3(0, 0, POINTE_DEVANT_LE_TRONE)
	OndeAuSol.lancer(_chateau, sol, COULEUR_NEANT, RAYON_ONDE, DUREE_ONDE)
	Sons.jouer("onde_neant")
	Sons.jouer("impact_lourd", sol)
	Rythme.secouer(0.9)
	_cinematique.eclair(Color(COULEUR_NEANT, 0.3), 0.5)
	_souffle_de_poussiere(sol)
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
		create_tween().tween_property(environnement, "ambient_light_energy", 0.32, 1.0)


# Il descend de l'estrade, droit, d'un pas lent, jusqu'au pied des marches.
func _descendre() -> void:
	_boss.jouer_un_geste(GestesDeLaCinematique.MARCHE_LENTE)
	# Il avance en ligne droite, mais sa hauteur suit le sol (les marches) :
	# ses pieds se posent dessus (`PiedsAuSol`).
	var depart: Vector3 = _boss.global_position
	var descente: Tween = create_tween()
	descente.tween_method(func(part: float) -> void:
		_boss.global_position = _sur_le_sol(depart.lerp(BOSS_EN_BAS, part)), 0.0, 1.0, DUREE_DESCENTE)
	descente.tween_callback(_boss.jouer_un_geste.bind(GestesDeLaCinematique.DEBOUT))


func _dire_la_phrase() -> void:
	_boss.jouer_un_geste(GestesDeLaCinematique.DEBOUT)
	_regard_du_boss = Regard.installer(_boss, _boss.find_children("*", "Skeleton3D", true, false)[0], _heros, 60.0)
	_cinematique.sous_titre("« %s »" % PHRASE, DUREE_PHRASE - 0.2)
	if _voix != null:
		var lecteur := AudioStreamPlayer.new()
		lecteur.stream = _voix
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
	if _regard_du_boss != null:
		_regard_du_boss.retirer()
	Partie.cinematique_du_boss_vue = true
	_cinematique.cacher_les_bandes()
	_cacher_l_interface(false)
	_camera.queue_free()
	_camera = null
	var camera_du_heros: Camera3D = _heros.find_children("*", "Camera3D", true, false)[0]
	camera_du_heros.make_current()
	_heros.finir_cinematique()
	(_boss.get_node("Collision") as CollisionShape3D).disabled = false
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
	_yeux.light_energy = FORCE_DES_YEUX
	_lueur_des_yeux.transparency = 0.0
	_lueur_des_yeux.visible = true
	_regler_la_lueur(1.0)
	_boss.global_position = BOSS_EN_BAS
	_boss.jouer_un_geste(GestesDeLaCinematique.DEBOUT)
	var environnement: Environment = _environnement()
	if environnement != null:
		environnement.ambient_light_energy = 0.32
	_filmer("nom", 1.4)
	_cinematique.carton(NOM_DU_BOSS, TITRE_DU_BOSS, 1.0)
	_recette = create_tween()
	_recette.tween_interval(1.4)
	_recette.tween_callback(_finir)


# Deux yeux violets dans la fente du heaume : une petite lueur collée à l'os
# de la tête, et une lumière qui éclaire un peu le heaume. Éteints au départ.
func _fabriquer_les_yeux(squelette: Skeleton3D) -> void:
	var attache := BoneAttachment3D.new()
	attache.bone_name = "DEF-head"
	squelette.add_child(attache)
	# La fente du heaume, mesurée sur le modèle au repos (il regarde vers son
	# +Z) : elle suit la tête, quelle que soit la pose.
	var tete: Transform3D = squelette.get_bone_global_rest(squelette.find_bone("DEF-head"))
	var taille: float = squelette.global_transform.basis.get_scale().x
	var fente: Vector3 = tete.origin + Vector3(0.0, YEUX_AU_DESSUS, YEUX_DEVANT) / taille
	var dans_l_os: Vector3 = tete.affine_inverse() * fente
	_yeux = OmniLight3D.new()
	_yeux.light_color = COULEUR_NEANT
	_yeux.light_energy = 0.0
	_yeux.omni_range = 2.5
	_yeux.position = dans_l_os
	attache.add_child(_yeux)
	_lueur_des_yeux = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.3, 0.1)
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	matiere.albedo_color = COULEUR_NEANT.lightened(0.4)
	matiere.albedo_texture = Flamme._texture_de_tache()
	quad.material = matiere
	_lueur_des_yeux.mesh = quad
	_lueur_des_yeux.transparency = 1.0
	_lueur_des_yeux.visible = false
	_lueur_des_yeux.position = dans_l_os
	_lueur_des_yeux.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	attache.add_child(_lueur_des_yeux)



# Son armure luit par elle-même. On en prend une copie pour lui seul, presque
# éteinte : elle se réveille avec ses yeux.
func _endormir_son_armure(squelette: Skeleton3D) -> void:
	for maillage: MeshInstance3D in squelette.find_children("*", "MeshInstance3D", true, false):
		if maillage.mesh == null:
			continue
		for i: int in maillage.mesh.get_surface_count():
			var matiere: BaseMaterial3D = maillage.get_active_material(i) as BaseMaterial3D
			if matiere == null or not matiere.emission_enabled:
				continue
			var copie: BaseMaterial3D = matiere.duplicate()
			maillage.set_surface_override_material(i, copie)
			_lueurs_de_l_armure[copie] = matiere.emission_energy_multiplier
	_regler_la_lueur(LUEUR_ENDORMIE)


func _regler_la_lueur(part: float) -> void:
	for matiere: BaseMaterial3D in _lueurs_de_l_armure:
		matiere.emission_energy_multiplier = _lueurs_de_l_armure[matiere] * part


# Un projecteur froid et faible, tombé de la rosace, dessine le trône dans le noir.
func _eclairer_le_trone(trone: Node3D) -> void:
	var projecteur := SpotLight3D.new()
	projecteur.light_color = COULEUR_DU_TRONE
	projecteur.light_energy = FORCE_DU_TRONE
	projecteur.spot_range = 16.0
	projecteur.spot_angle = 16.0
	projecteur.light_volumetric_fog_energy = 1.5
	projecteur.shadow_enabled = true
	_chateau.add_child(projecteur)
	projecteur.global_position = trone.global_position + Vector3(0.0, 9.0, 4.5)
	projecteur.look_at(trone.global_position + Vector3(0.0, 2.2, 0.0))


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


# Le même point, posé sur le sol (la rampe des marches comprise).
func _sur_le_sol(point: Vector3) -> Vector3:
	var question: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			point + Vector3.UP * 2.0, point + Vector3.DOWN * 3.0, 1, [_boss.get_rid()])
	var touche: Dictionary = get_world_3d().direct_space_state.intersect_ray(question)
	return Vector3(point.x, (touche["position"] as Vector3).y, point.z) if not touche.is_empty() else point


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
