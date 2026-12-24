extends Control
class_name BarreCompetences
## BarreCompetences : les cases des pouvoirs du fruit, en bas à droite.
##
## Trois cases, de gauche à droite :
##   - A : la compétence du fruit ;
##   - R : son pouvoir (la grande case du milieu) ;
##   - V : son ultime, avec sa jauge qui monte en frappant et en parant.
## Au-dessus : le nom du fruit et de son passif. Tout reste caché tant que le
## héros n'a rien mangé.
##
## Elle écoute les annonces d'`Evenements` :
##   - `pouvoir_change(fruit)` : couleurs et noms du nouveau fruit ;
##   - `competence_utilisee(case, recharge)` : un voile sombre recouvre la case
##     et se retire pendant la recharge, avec les secondes qui restent ;
##   - `jauge_ultime_changee(valeur, maximum)` : la jauge de la case V ;
##   - `ancre_posee(oui ou non)` : la case A montre qu'une ancre attend ;
##   - `suite_du_pouvoir(nom, image)` : un deuxième R est possible, la case R
##     montre lequel et respire, sans attendre la fin de la recharge ;
##   - `suite_de_la_competence(nom, image)` : pareil pour la case A.

const TAILLE_GRANDE: float = 96.0
const TAILLE_PETITE: float = 72.0
const ECART: float = 14.0
const MARGE: float = 48.0
const HAUTEUR_AU_DESSUS_DU_BAS: float = 84.0
## Quand la jauge est pleine, la case V respire.
const VITESSE_RESPIRATION: float = 3.0

## Une case : sa touche, sa taille, et le mot de la fiche du fruit qui la nomme.
## Rangées dans l'ordre des emplacements de PouvoirsHeros : R, A, V.
const CASES: Array[Dictionary] = [
	{"touche": "R", "taille": TAILLE_GRANDE, "nom": "pouvoir"},
	{"touche": "A", "taille": TAILLE_PETITE, "nom": "competence"},
	{"touche": "V", "taille": TAILLE_PETITE, "nom": "ultime"},
]

## L'image de chaque pouvoir : `braise_pouvoir.png`, `braise_competence.png`,
## `braise_ultime.png`... Un fruit qui n'a pas encore ses images garde sa pastille.
const DOSSIER_DES_ICONES: String = "res://assets/textures/pouvoirs/"

var _couleur: Color = Color.WHITE
var _cases: Array[Dictionary] = []   # Les morceaux de chaque case (voir `_fabriquer_case`).
var _titre: Label
var _jauge_pleine: bool = false
var _fruit: String = ""
## Les cases dont une suite est prête (un deuxième appui) : { emplacement : vrai }.
var _suites: Dictionary[int, bool] = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fabriquer()
	visible = false
	Evenements.pouvoir_change.connect(_on_pouvoir_change)
	Evenements.competence_utilisee.connect(_on_competence_utilisee)
	Evenements.jauge_ultime_changee.connect(_on_jauge_ultime_changee)
	Evenements.ancre_posee.connect(_on_ancre_posee)
	Evenements.suite_du_pouvoir.connect(_on_suite.bind(PouvoirsHeros.CASE_POUVOIR))
	Evenements.suite_de_la_competence.connect(_on_suite.bind(PouvoirsHeros.CASE_COMPETENCE))


func _process(_delta: float) -> void:
	var maintenant: float = Time.get_ticks_msec() / 1000.0
	for numero: int in _cases.size():
		var case: Dictionary = _cases[numero]
		var reste: float = case["fin_recharge"] - maintenant
		if _suites.has(numero):
			reste = 0.0   # La recharge continue, mais la touche peut encore servir.
		var voile: ColorRect = case["voile"]
		voile.visible = reste > 0.0
		(case["temps"] as Label).text = ("%.0f" % ceilf(reste)) if reste > 0.0 else ""
		if reste > 0.0:
			# Le voile couvre la case, puis se retire par le haut.
			voile.anchor_top = 1.0 - clampf(reste / case["duree_recharge"], 0.0, 1.0)
	# L'ultime prêt, ou une suite à lancer : la case respire doucement.
	_faire_respirer(PouvoirsHeros.CASE_ULTIME, _jauge_pleine, maintenant)
	for emplacement: int in [PouvoirsHeros.CASE_POUVOIR, PouvoirsHeros.CASE_COMPETENCE]:
		_faire_respirer(emplacement, _suites.has(emplacement), maintenant)


func _faire_respirer(emplacement: int, est_prete: bool, maintenant: float) -> void:
	var bord: StyleBoxFlat = _cases[emplacement]["style"]
	if est_prete:
		var souffle: float = 0.5 + 0.5 * sin(maintenant * VITESSE_RESPIRATION * PI)
		bord.border_color = _couleur.lerp(Color.WHITE, souffle * 0.6)
	else:
		bord.border_color = _couleur.darkened(0.25)


func _on_pouvoir_change(fruit: String) -> void:
	var fiche: Dictionary = PouvoirsHeros.FRUITS[fruit]
	_fruit = fruit
	_suites.clear()
	_couleur = fiche["couleur"]
	_titre.text = "%s  ·  %s" % [fiche["nom"], fiche["passif"]]
	for numero: int in _cases.size():
		var case: Dictionary = _cases[numero]
		(case["style"] as StyleBoxFlat).border_color = _couleur.darkened(0.25)
		(case["pastille"] as StyleBoxFlat).bg_color = _couleur
		_mettre_l_icone(case, _icone_normale(numero))
		(case["nom"] as Label).text = fiche[CASES[numero]["nom"]]
		case["fin_recharge"] = 0.0
	visible = true
	# Les cases arrivent en grossissant un peu : on remarque le nouveau fruit.
	for case: Dictionary in _cases:
		var panneau: Panel = case["case"]
		panneau.pivot_offset = panneau.size * 0.5
		panneau.scale = Vector2.ONE * 1.35
		create_tween().tween_property(panneau, "scale", Vector2.ONE, 0.35) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _icone_normale(numero: int) -> String:
	return "%s%s_%s.png" % [DOSSIER_DES_ICONES, _fruit, CASES[numero]["nom"]]


func _on_suite(nom: String, icone: String, numero: int) -> void:
	var est_prete: bool = nom != ""
	if est_prete:
		_suites[numero] = true
	else:
		_suites.erase(numero)
	var case: Dictionary = _cases[numero]
	_mettre_l_icone(case, icone if est_prete else _icone_normale(numero))
	(case["nom"] as Label).text = nom if est_prete else PouvoirsHeros.FRUITS[_fruit][CASES[numero]["nom"]]


func _mettre_l_icone(case: Dictionary, chemin: String) -> void:
	var icone: TextureRect = case["icone"]
	icone.texture = load(chemin) as Texture2D if ResourceLoader.exists(chemin) else null
	(case["rond"] as Panel).visible = icone.texture == null


func _on_competence_utilisee(emplacement: int, recharge: float) -> void:
	if emplacement < 0 or emplacement >= _cases.size() or recharge <= 0.0:
		return
	var case: Dictionary = _cases[emplacement]
	case["duree_recharge"] = maxf(recharge, 0.01)
	case["fin_recharge"] = Time.get_ticks_msec() / 1000.0 + recharge


func _on_jauge_ultime_changee(valeur: float, maximum: float) -> void:
	var part: float = clampf(valeur / maxf(maximum, 0.01), 0.0, 1.0)
	var remplissage: ColorRect = _cases[PouvoirsHeros.CASE_ULTIME]["jauge"]
	remplissage.anchor_top = 1.0 - part
	remplissage.color = Color(_couleur, 0.5)
	_jauge_pleine = part >= 1.0


func _on_ancre_posee(est_posee: bool) -> void:
	var case: Dictionary = _cases[PouvoirsHeros.CASE_COMPETENCE]
	(case["nom"] as Label).text = "Retour" if est_posee else "Ancre"
	(case["pastille"] as StyleBoxFlat).bg_color = _couleur.lerp(Color.WHITE, 0.5) if est_posee else _couleur


# --- Construction ---------------------------------------------------------------

func _fabriquer() -> void:
	# À l'écran, de gauche à droite : A, R, V. On les place depuis le bord droit.
	var a_l_ecran: Array[int] = [PouvoirsHeros.CASE_COMPETENCE, PouvoirsHeros.CASE_POUVOIR,
			PouvoirsHeros.CASE_ULTIME]
	var depuis_la_droite: Dictionary = {}
	var droite: float = MARGE
	for rang: int in range(a_l_ecran.size() - 1, -1, -1):
		var emplacement: int = a_l_ecran[rang]
		depuis_la_droite[emplacement] = droite
		droite += CASES[emplacement]["taille"] + ECART
	for emplacement: int in CASES.size():
		_cases.append(_fabriquer_case(CASES[emplacement], depuis_la_droite[emplacement]))

	_titre = Label.new()
	_titre.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_titre.offset_left = -MARGE - 700.0
	_titre.offset_right = -MARGE
	_titre.offset_top = -HAUTEUR_AU_DESSUS_DU_BAS - TAILLE_GRANDE - 40.0
	_titre.offset_bottom = -HAUTEUR_AU_DESSUS_DU_BAS - TAILLE_GRANDE - 8.0
	_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	StyleJeu.habiller_texte(_titre, 22)
	add_child(_titre)


# Une case : un cadre, une pastille de la couleur du fruit, la touche, le
# voile de recharge, et le nom en dessous. La case V a aussi sa jauge.
func _fabriquer_case(fiche: Dictionary, depuis_la_droite: float) -> Dictionary:
	var taille: float = fiche["taille"]
	var case := Panel.new()
	case.mouse_filter = Control.MOUSE_FILTER_IGNORE
	case.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	case.offset_left = -depuis_la_droite - taille
	case.offset_right = -depuis_la_droite
	case.offset_bottom = -HAUTEUR_AU_DESSUS_DU_BAS
	case.offset_top = -HAUTEUR_AU_DESSUS_DU_BAS - taille
	var style: StyleBoxFlat = StyleJeu.boite(StyleJeu.FOND, 3, StyleJeu.LAITON, 6)
	case.add_theme_stylebox_override("panel", style)
	add_child(case)

	var icone := TextureRect.new()
	icone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icone.set_anchors_preset(Control.PRESET_FULL_RECT)
	icone.offset_left = 3.0
	icone.offset_top = 3.0
	icone.offset_right = -3.0
	icone.offset_bottom = -3.0
	icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	case.add_child(icone)

	# La jauge (case V seulement) : elle monte du bas de la case.
	var jauge := ColorRect.new()
	jauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	jauge.anchor_right = 1.0
	jauge.anchor_bottom = 1.0
	jauge.anchor_top = 1.0
	jauge.offset_left = 3.0
	jauge.offset_right = -3.0
	jauge.offset_bottom = -3.0
	jauge.color = Color(1.0, 1.0, 1.0, 0.0)
	jauge.visible = fiche["nom"] == "ultime"
	case.add_child(jauge)

	var marge_pastille: float = taille * 0.27
	var pastille := Panel.new()
	pastille.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pastille.set_anchors_preset(Control.PRESET_FULL_RECT)
	pastille.offset_left = marge_pastille
	pastille.offset_top = marge_pastille
	pastille.offset_right = -marge_pastille
	pastille.offset_bottom = -marge_pastille
	var style_pastille: StyleBoxFlat = StyleJeu.boite(Color.WHITE, 0, StyleJeu.LAITON, 30)
	pastille.add_theme_stylebox_override("panel", style_pastille)
	case.add_child(pastille)

	var voile := ColorRect.new()
	voile.color = Color(0.0, 0.0, 0.0, 0.75)
	voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	voile.anchor_right = 1.0
	voile.anchor_bottom = 1.0
	voile.offset_left = 3.0
	voile.offset_top = 3.0
	voile.offset_right = -3.0
	voile.offset_bottom = -3.0
	voile.visible = false
	case.add_child(voile)

	var temps := Label.new()
	temps.set_anchors_preset(Control.PRESET_FULL_RECT)
	temps.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	temps.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	StyleJeu.habiller_texte(temps, int(taille * 0.4))
	case.add_child(temps)

	var touche := Label.new()
	touche.text = fiche["touche"]
	touche.position = Vector2(7.0, 1.0)
	StyleJeu.habiller_texte(touche, 20, StyleJeu.LAITON_CLAIR)
	case.add_child(touche)

	var nom := Label.new()
	nom.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	# Le nom tient sous sa case (sur deux lignes s'il est long).
	nom.offset_left = -depuis_la_droite - taille - ECART * 0.5
	nom.offset_right = -depuis_la_droite + ECART * 0.5
	nom.offset_top = -HAUTEUR_AU_DESSUS_DU_BAS + 3.0
	nom.offset_bottom = -HAUTEUR_AU_DESSUS_DU_BAS + 40.0
	nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nom.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nom.add_theme_constant_override("line_spacing", -4)
	StyleJeu.habiller_texte(nom, 15, StyleJeu.TEXTE_DISCRET)
	add_child(nom)

	return {"case": case, "style": style, "pastille": style_pastille, "rond": pastille, "icone": icone, "voile": voile,
			"temps": temps, "nom": nom, "jauge": jauge,
			"fin_recharge": 0.0, "duree_recharge": 1.0}
