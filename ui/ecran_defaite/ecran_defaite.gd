extends CanvasLayer
class_name EcranDefaite
## EcranDefaite : ce qui se passe quand le héros tombe.
##
## Il s'écroule au ralenti, filmé avec celui qui l'a frappé (`ChuteAuRalenti`), la
## musique se tait, puis la scène se fige et s'assombrit :
##   - « VOUS ÊTES TOMBÉ », le nom du coup qui l'a eu (`NomsDesCoups`) ;
##   - si c'est contre un boss, la vie qu'il lui restait ;
##   - un conseil, un seul, pour éviter ce coup ;
##   - deux choix : « Recommencer » à la porte de la salle, ou « Rentrer en
##     ville » (le donjon attend à la même porte, voir `Partie.etapes_des_donjons`).
##
## On choisit à la souris, au clavier (flèches, Entrée) ou à la manette (A). Les
## boutons ne répondent qu'après un court instant : on tape encore sur « frapper »
## quand on tombe, et ça ne doit rien choisir.
##
## Si le boss tombe en même temps que le héros, c'est gagné : le héros se relève.
##
## Il est dans `principal.tscn`, toujours là, et n'écoute que les annonces
## d'`Evenements`.

enum Moment { FERME, CHUTE, OUVERT, DEPART }

## Au-dessus de l'interface et de la boutique (40), sous les voyages (100).
const CALQUE: int = 50
const SHADER_SCENE: Shader = preload("res://ui/ecran_defaite/scene_assombrie.gdshader")
const DUREE_DE_L_APPARITION: float = 0.7
const DELAI_AVANT_DE_CHOISIR: float = 0.5
## Le noir entre deux essais.
const DUREE_DU_NOIR: float = 0.2
const DUREE_DU_RETOUR: float = 0.45
## Assez pour que la nouvelle zone soit dessinée une fois avant de lever le noir.
const IMAGES_AVANT_DE_MONTRER: int = 3
## Le boss est tombé aussi : le héros reste à terre ce temps-là, puis se relève.
const DELAI_DU_RELEVE: float = 1.0

const TAILLE_TITRE: int = 72
const TAILLE_COUP: int = 44
const TAILLE_RESTE: int = 32
const TAILLE_CONSEIL: int = 34
const TAILLE_BOUTON: int = 32
const TAILLE_LIEU: int = 24
const LARGEUR_DU_FILET: float = 520.0
const TAILLE_DU_BOUTON: Vector2 = Vector2(390, 78)
const MARGE: float = 44.0

var _moment: Moment = Moment.FERME
var _dernier_coup: Coup = null
var _boss_est_vaincu: bool = false
var _chute: ChuteAuRalenti = null
var _souris_avant: Input.MouseMode = Input.MOUSE_MODE_CAPTURED

var _tout: Control = null
var _scene: ShaderMaterial = null
var _textes: Control = null
var _coup: Label = null
var _reste: Label = null
var _conseil: Label = null
var _lieu: Label = null
var _recommencer: Button = null
var _rentrer: Button = null
var _noir: ColorRect = null


func _ready() -> void:
	layer = CALQUE
	process_mode = Node.PROCESS_MODE_ALWAYS   # il met le jeu en pause
	_fabriquer()
	Evenements.heros_blesse.connect(func(coup: Coup) -> void: _dernier_coup = coup)
	Evenements.heros_mort.connect(_on_heros_mort)
	Evenements.boss_vaincu.connect(func() -> void: _boss_est_vaincu = true)
	Evenements.zone_changee.connect(_on_zone_changee)


## Vrai quand on peut choisir.
func attend_un_choix() -> bool:
	return _moment == Moment.OUVERT and not _recommencer.disabled


## Refait la salle : le héros est à sa porte, debout, avec toute sa vie.
func recommencer() -> void:
	if not attend_un_choix():
		return
	_partir()
	var fondu: Tween = _nouveau_fondu()
	fondu.tween_property(_noir, "modulate:a", 1.0, DUREE_DU_NOIR)
	fondu.tween_callback(Partie.recommencer)


## Rentre dans la ville du donjon. Il attendra à la même porte.
func rentrer_en_ville() -> void:
	if not attend_un_choix():
		return
	_partir()
	Partie.rendre_ce_qu_il_avait_a_la_porte()
	var ville: String = Sauvegarde.derniere_ville
	if Partie.zone_actuelle.has_method(&"preparer_le_retour"):
		ville = Partie.zone_actuelle.call(&"preparer_le_retour")
	var voile := VoileDeVoyage.new()
	get_tree().root.add_child(voile)
	voile.voyager(Sauvegarde.VILLES[ville], ChoixDeVille.FICHES[ville][0])


# --- Le déroulé -----------------------------------------------------------------

func _on_heros_mort() -> void:
	if Heros.renait_tout_seul:
		return
	_moment = Moment.CHUTE
	if not _boss_est_vaincu:
		Sons.jouer_musique("")
	Sons.jouer("defaite")
	_souris_avant = Input.mouse_mode
	_montrer_l_interface(false)
	# Pas tout de suite : on est au milieu d'un coup, la physique n'a pas fini.
	await get_tree().process_frame
	_chute = ChuteAuRalenti.lancer(self, _heros(), _dernier_coup)
	await _chute.finie
	if _moment != Moment.CHUTE:
		return   # Il a changé de zone en tombant.
	if _boss_est_vaincu:
		await get_tree().create_timer(DELAI_DU_RELEVE, true, false, true).timeout
		_moment = Moment.FERME
		_rendre_la_camera()
		_montrer_l_interface(true)
		_heros().renaitre()
		return
	_ouvrir()


func _ouvrir() -> void:
	_moment = Moment.OUVERT
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_coup.text = NomsDesCoups.nom(_dernier_coup)
	_conseil.text = NomsDesCoups.conseil(_dernier_coup)
	_reste.text = _vie_du_boss()
	_reste.visible = _reste.text != ""
	_lieu.text = _ou_l_on_reprend()
	_activer_les_boutons(false)
	_noir.modulate.a = 0.0
	_textes.modulate.a = 0.0
	_tout.visible = true
	var fondu: Tween = _nouveau_fondu().set_parallel()
	fondu.tween_method(func(part: float) -> void: _scene.set_shader_parameter(&"part", part), 0.0, 1.0,
			DUREE_DE_L_APPARITION)
	fondu.tween_property(_textes, "modulate:a", 1.0, DUREE_DE_L_APPARITION)
	await get_tree().create_timer(DELAI_AVANT_DE_CHOISIR, true, false, true).timeout
	_activer_les_boutons(true)
	_recommencer.grab_focus()


func _partir() -> void:
	_moment = Moment.DEPART
	_activer_les_boutons(false)


# La salle est refaite, ou l'on est en ville : le jeu reprend. (`Principal` pose
# le héros au départ de la zone pendant cette même annonce.)
func _on_zone_changee(_zone: Node3D) -> void:
	_boss_est_vaincu = false
	_dernier_coup = null
	if _moment == Moment.FERME:
		return
	var etait_ouvert: bool = _moment != Moment.CHUTE
	_moment = Moment.FERME
	_rendre_la_camera()
	_montrer_l_interface(true)
	_heros().renaitre(true)
	if not etait_ouvert:
		return
	get_tree().paused = false
	Input.mouse_mode = _souris_avant
	_textes.modulate.a = 0.0
	_scene.set_shader_parameter(&"part", 0.0)
	for i: int in IMAGES_AVANT_DE_MONTRER:
		await get_tree().process_frame
	var fondu: Tween = _nouveau_fondu()
	fondu.tween_property(_noir, "modulate:a", 0.0, DUREE_DU_RETOUR)
	fondu.tween_callback(_tout.hide)


# --- Ce qui est écrit -------------------------------------------------------------

# « Il lui restait 22 % de sa vie », si un boss était en train de se battre.
func _vie_du_boss() -> String:
	for ennemi: Node in get_tree().get_nodes_in_group(&"ennemis"):
		var boss: Boss = ennemi as Boss
		if boss != null and not boss.est_mort and boss.moment != Boss.Moment.ENTREE:
			return "Il lui restait %d %% de sa vie" % ceili(100.0 * boss.points_de_vie / boss.points_de_vie_max)
	return ""


# « À la porte de la crypte · 2 potions · 12 flèches »
func _ou_l_on_reprend() -> String:
	var morceaux: PackedStringArray = []
	if Partie.zone_actuelle.has_method(&"lieu_de_reprise"):
		morceaux.append("À " + String(Partie.zone_actuelle.call(&"lieu_de_reprise")))
	morceaux.append(_compter(Partie.potions_a_la_porte, "potion"))
	if Partie.possede_l_arc:
		morceaux.append(_compter(Partie.fleches_a_la_porte, "flèche"))
	return "  ·  ".join(morceaux)


func _compter(nombre: int, chose: String) -> String:
	if nombre == 0:
		return "aucune " + chose
	return "%d %s%s" % [nombre, chose, "s" if nombre > 1 else ""]


# --- Outils ------------------------------------------------------------------------

func _heros() -> Heros:
	return get_tree().get_first_node_in_group(&"heros") as Heros


# Un fondu en vraies secondes, même si la chute est encore au ralenti.
func _nouveau_fondu() -> Tween:
	return create_tween().set_ignore_time_scale(true)


func _rendre_la_camera() -> void:
	if _chute != null:
		_chute.arreter()
		_chute = null


func _montrer_l_interface(est_visible: bool) -> void:
	var interface: CanvasLayer = get_parent().get_node_or_null(^"Interface") as CanvasLayer
	if interface != null:
		interface.visible = est_visible


func _activer_les_boutons(oui: bool) -> void:
	_recommencer.disabled = not oui
	_rentrer.disabled = not oui


# --- La fabrication -----------------------------------------------------------------

func _fabriquer() -> void:
	_tout = Control.new()
	_tout.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tout.visible = false
	add_child(_tout)

	var scene := ColorRect.new()
	scene.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scene = ShaderMaterial.new()
	_scene.shader = SHADER_SCENE
	scene.material = _scene
	_tout.add_child(scene)

	_textes = Control.new()
	_textes.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tout.add_child(_textes)

	var haut: VBoxContainer = _colonne(Control.PRESET_TOP_WIDE, 10)
	haut.offset_top = MARGE
	haut.add_child(_texte("VOUS ÊTES TOMBÉ", TAILLE_TITRE, StyleJeu.SANG_VIF))
	var filet := ColorRect.new()
	filet.color = StyleJeu.LAITON
	filet.custom_minimum_size = Vector2(LARGEUR_DU_FILET, 2)
	filet.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	haut.add_child(filet)
	_coup = _texte("", TAILLE_COUP, StyleJeu.LAITON_CLAIR)
	haut.add_child(_coup)
	_reste = _texte("", TAILLE_RESTE, StyleJeu.TEXTE)
	haut.add_child(_reste)

	var bas: VBoxContainer = _colonne(Control.PRESET_BOTTOM_WIDE, 22)
	bas.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bas.offset_bottom = -MARGE
	bas.offset_top = -MARGE
	_conseil = _texte("", TAILLE_CONSEIL, StyleJeu.TEXTE)
	# La police du jeu n'a pas d'italique : on la penche.
	var penchee := FontVariation.new()
	penchee.base_font = _conseil.get_theme_font(&"font")
	penchee.variation_transform = Transform2D(Vector2(1.0, 0.2), Vector2(0.0, 1.0), Vector2.ZERO)
	_conseil.add_theme_font_override(&"font", penchee)
	bas.add_child(_conseil)
	var ligne := HBoxContainer.new()
	ligne.alignment = BoxContainer.ALIGNMENT_CENTER
	ligne.add_theme_constant_override("separation", 50)
	bas.add_child(ligne)
	_recommencer = _bouton("Recommencer", recommencer)
	_rentrer = _bouton("Rentrer en ville", rentrer_en_ville)
	ligne.add_child(_recommencer)
	ligne.add_child(_rentrer)
	_lieu = _texte("", TAILLE_LIEU, StyleJeu.TEXTE_DISCRET)
	bas.add_child(_lieu)

	_noir = ColorRect.new()
	_noir.color = Color.BLACK
	_noir.modulate.a = 0.0
	_noir.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_noir.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tout.add_child(_noir)


func _colonne(place: Control.LayoutPreset, ecart: int) -> VBoxContainer:
	var colonne := VBoxContainer.new()
	colonne.set_anchors_preset(place)
	colonne.add_theme_constant_override("separation", ecart)
	_textes.add_child(colonne)
	return colonne


func _texte(texte: String, taille: int, couleur: Color) -> Label:
	var etiquette := Label.new()
	etiquette.text = texte
	etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	StyleJeu.habiller_texte(etiquette, taille, couleur)
	return etiquette


func _bouton(texte: String, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.custom_minimum_size = TAILLE_DU_BOUTON
	StyleJeu.habiller_bouton(bouton, TAILLE_BOUTON)
	bouton.pressed.connect(action)
	return bouton
