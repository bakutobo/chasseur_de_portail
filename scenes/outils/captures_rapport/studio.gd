extends Node
## Studio : ce qu'il faut pour photographier le vrai jeu. Les photos elles-mêmes
## sont dans `captures_rapport.gd`.
##
## L'image est calculée à part, en 2560 × 1440, réglages au plus haut : la
## fenêtre du jeu reste petite et ne gêne pas celui qui travaille à côté.
## Rien n'est changé dans les scènes ni dans les réglages du projet.
##
## POUR LE RETIRER : supprimer le dossier `scenes/outils/captures_rapport/`.

const PRINCIPAL: PackedScene = preload("res://scenes/principal/principal.tscn")
const JEU_DIRECT: Script = preload("res://scenes/outils/captures_rapport/jeu_direct.gd")
const VILLE: String = "res://scenes/zones/ville_accueil/ville_accueil.tscn"
const BRUMEFER: String = "res://scenes/zones/brumefer/brumefer.tscn"
const CHATEAU: String = "res://scenes/zones/chateau/chateau.tscn"
const MINE: String = "res://scenes/zones/mine/mine.tscn"
const TAILLE: Vector2i = Vector2i(2560, 1440)
const TAILLE_ESSAI: Vector2i = Vector2i(1280, 720)
## Les textes posés dans le décor vont sur ce calque, que la caméra ignore.
const CALQUE_DES_TEXTES: int = 2
## Images calculées avant une photo, le temps que brouillard et ombres se posent.
const IMAGES_DE_CHAUFFE: int = 40
## Les petits détails du décor restent visibles de plus loin.
const DETAILS_AU_LOIN: float = 5.0

var heros: Heros = null
var jeu: Node = null
var dossier: String = ""
var est_un_essai: bool = false
var image: SubViewport = null
var camera: Camera3D = null
# La même caméra dans la fenêtre du jeu : des scripts regardent où elle est.
var _camera_du_jeu: Camera3D = null
var _optique: CameraAttributesPractical = null


func ouvrir(zone: String) -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--sortie="):
			dossier = argument.trim_prefix("--sortie=")
	est_un_essai = "--essai" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(dossier)
	_laisser_le_clavier_et_la_souris()
	get_tree().node_added.connect(_ranger)
	_fabriquer_l_appareil()
	_regler_au_plus_haut()
	Partie.portail_de_la_ville_a_surgi = true
	JEU_DIRECT.set("depart", zone)
	jeu = PRINCIPAL.instantiate()
	jeu.set_script(JEU_DIRECT)
	add_child(jeu)
	_laisser_le_clavier_et_la_souris()
	while Partie.zone_actuelle == null:
		await get_tree().process_frame
	await attendre(2.5)
	heros = get_tree().get_first_node_in_group(&"heros") as Heros
	heros.combat().equiper(1)
	montrer_l_interface(false)


func _laisser_le_clavier_et_la_souris() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for action: StringName in InputMap.get_actions():
		InputMap.action_erase_events(action)


func _fabriquer_l_appareil() -> void:
	image = SubViewport.new()
	image.size = TAILLE_ESSAI if est_un_essai else TAILLE
	image.size_2d_override = Vector2i(1920, 1080)
	image.size_2d_override_stretch = true
	# Les lettres sont dessinées pour la grande image, pas pour la petite fenêtre.
	for vue: Viewport in [image, get_viewport()]:
		vue.oversampling_override = image.size.x / 1920.0
	image.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(image)
	camera = Camera3D.new()
	camera.far = 2500.0
	_optique = CameraAttributesPractical.new()
	camera.attributes = _optique
	image.add_child(camera)
	camera.make_current()
	_camera_du_jeu = Camera3D.new()
	add_child(_camera_du_jeu)
	get_viewport().disable_3d = true


func _regler_au_plus_haut() -> void:
	image.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	image.scaling_3d_scale = 1.0 if est_un_essai else 2.0
	image.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	image.msaa_3d = Viewport.MSAA_4X if est_un_essai else Viewport.MSAA_DISABLED
	image.positional_shadow_atlas_size = 8192
	image.mesh_lod_threshold = 0.0
	image.use_debanding = true
	RenderingServer.directional_shadow_atlas_set_size(8192, false)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA)
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_ULTRA, false, 0.5, 4, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_ULTRA, false, 0.5, 4, 50.0, 300.0)
	RenderingServer.environment_glow_set_use_bicubic_upscale(true)
	RenderingServer.environment_set_volumetric_fog_volume_size(160, 128)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)
	RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_HIGH, true)


func _ranger(noeud: Node) -> void:
	if noeud is Label3D:
		(noeud as Label3D).layers = 1 << (CALQUE_DES_TEXTES - 1)


## `true` : l'interface et les textes du décor sont sur la photo.
func montrer_l_interface(visible_: bool) -> void:
	var interface: CanvasLayer = jeu.get_node("Interface") as CanvasLayer
	interface.visible = visible_
	if visible_:
		interface.custom_viewport = image
	camera.set_cull_mask_value(CALQUE_DES_TEXTES, visible_)


func garder_les_details_au_loin() -> void:
	for noeud: Node in Partie.zone_actuelle.find_children("*", "GeometryInstance3D", true, false):
		var forme: GeometryInstance3D = noeud as GeometryInstance3D
		if forme.visibility_range_end > 0.0:
			forme.visibility_range_end *= DETAILS_AU_LOIN


## Place la caméra. `net` : la distance nette ; tout ce qui est plus loin est flou (0 = tout net).
func cadrer(oeil: Vector3, regard: Vector3, champ: float = 60.0, net: float = 0.0, flou: float = 0.06) -> void:
	for une: Camera3D in [camera, _camera_du_jeu]:
		une.fov = champ
		une.look_at_from_position(oeil, regard)
	_optique.dof_blur_far_enabled = net > 0.0
	_optique.dof_blur_far_distance = net
	_optique.dof_blur_far_transition = maxf(1.5, net)
	_optique.dof_blur_amount = flou
	_camera_du_jeu.make_current()


## La vue du joueur, par-dessus l'épaule : la caméra du héros.
func cadrer_comme_le_joueur() -> void:
	var sienne: Camera3D = heros.camera()
	_optique.dof_blur_far_enabled = false
	for une: Camera3D in [camera, _camera_du_jeu]:
		une.fov = sienne.fov
		une.global_transform = sienne.global_transform
	_camera_du_jeu.make_current()


func filmer(est_allume: bool) -> void:
	image.render_target_update_mode = SubViewport.UPDATE_ALWAYS if est_allume else SubViewport.UPDATE_DISABLED


func photo(nom: String, chauffe: int = IMAGES_DE_CHAUFFE) -> void:
	filmer(true)
	for _i: int in chauffe:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	enregistrer(nom)
	filmer(false)


func enregistrer(nom: String) -> void:
	var chemin: String = dossier.path_join(nom + ".png")
	image.get_texture().get_image().save_png(chemin)
	print("[photo] ", chemin)


## Une photo toutes les `pas` images, pour garder la meilleure ensuite.
func rafale(nom: String, nombre: int, pas: int = 2, a_chaque_image: Callable = Callable()) -> void:
	filmer(true)
	for i: int in nombre:
		for _j: int in pas:
			await get_tree().process_frame
			if a_chaque_image.is_valid():
				a_chaque_image.call()
		await RenderingServer.frame_post_draw
		enregistrer("%s_%02d" % [nom, i])
	filmer(false)


func attendre(secondes: float) -> void:
	await get_tree().create_timer(secondes).timeout


func appuyer(action: StringName) -> void:
	for appuye: bool in [true, false]:
		var evenement := InputEventAction.new()
		evenement.action = action
		evenement.pressed = appuye
		Input.parse_input_event(evenement)


## Pose une créature. Elle ne bouge pas si `immobile`.
func poser(chemin: String, place: Vector3, vers: Vector3, immobile: bool = true) -> Ennemi:
	var ennemi: Ennemi = (load(chemin) as PackedScene).instantiate() as Ennemi
	Partie.zone_actuelle.add_child(ennemi)
	ennemi.global_position = place
	var sens: Vector3 = vers - place
	ennemi.rotation.y = atan2(-sens.x, -sens.z)
	if immobile:
		ennemi.set_physics_process(false)
	return ennemi


func fermer() -> void:
	get_tree().quit()
