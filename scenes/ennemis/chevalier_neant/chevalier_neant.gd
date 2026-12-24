extends Boss
class_name ChevalierNeant
## ChevalierNeant : le boss du donjon 1, « le duelliste » (cahier des charges).
##
## Tout ce qui fait un boss (phases, zones rouges, contre parfait, barre de
## vie) vient de `Boss` (boss.gd). Ce script n'écrit que SES attaques :
##
##   Phase 1   balayage         un grand coup en arc devant lui
##             combo            trois coups d'épée en avançant
##             charge           il fonce en ligne droite
##   Phase 2   teleportation    il disparaît et frappe dans le dos du héros
##   (rage)    ondes_de_lame    deux salves de trois projectiles, à renvoyer
##             saut_ecrasant    il saute sur le héros ; ça ne se contre pas
##
## Chaque attaque est une fonction qui se lit de haut en bas (voir le début
## de boss.gd pour `await`, `_attendre` et `_annonce`).
##
## Ses chiffres (420 PV, 18 dégâts, vitesse 3,5, 40 XP) sont dans la scène
## `chevalier_neant.tscn`, panneau Inspecteur. Les dégâts d'une attaque sont
## un multiple de ses dégâts de base : ×1, ×1,4...
##
## La phase 3 du cahier des charges (la nova) n'est pas encore faite.

const SCENE_ONDE: PackedScene = preload("res://scenes/ennemis/chevalier_neant/onde_neant.tscn")

## Les horaires des animations : l'instant où l'épée touche. Les mêmes chiffres
## sont dans `assets/animations/boss/gestes_boss.py` (ses gestes, posés à la
## main : longue préparation, coup très court, pose finale tenue).
const TOUCHE_BALAYAGE: float = 0.13
const TOUCHE_TOURBILLON: float = 0.22
const TOUCHE_COMBO_1: float = 0.22
const TOUCHE_COMBO_2: float = 0.22
const TOUCHE_COMBO_3: float = 0.65
const DUREE_COMBO_1: float = 0.45
const DUREE_COMBO_2: float = 0.5
const DUREE_VOL: float = 0.8
## Le souffle de sa lame part un peu avant le contact, et plus fort que celui
## du héros : c'est une très grande épée.
const AVANCE_DU_SOUFFLE: float = 0.12
const VOLUME_DU_SOUFFLE: float = 3.0

## Balayage : portée 7,5, prévient 0,9 s, dégâts ×1.
const BALAYAGE_PORTEE: float = 7.5
const BALAYAGE_OUVERTURE: float = 0.2
const BALAYAGE_ANNONCE: float = 0.9
const BALAYAGE_DISTANCE_MAX: float = 6.0
## Il reste dans sa pose finale, lame tendue : c'est le moment de le frapper.
const BALAYAGE_RETOUR: float = 0.85

## Combo : 3 coups en avançant, ×1, ×1 puis ×1,5.
const COMBO_PORTEE: float = 5.2
const COMBO_OUVERTURE: float = 0.3
const COMBO_ANNONCE: float = 0.6
## De combien il avance à chaque coup (en mètres), et quand (début, fin du
## pas). Les mêmes chiffres que dans le geste, sinon ses pieds glissent.
const COMBO_AVANCE: float = 1.152
const PAS_DU_COMBO: Vector2 = Vector2(0.0, 0.24)
const PAS_DU_DERNIER_COUP: Vector2 = Vector2(0.38, 0.64)
const COMBO_DISTANCE_MAX: float = 6.5
const COMBO_DEGATS_FINAL: float = 1.5
const COMBO_RETOUR: float = 0.7
## Entre deux coups du combo, il se retourne en partie vers le héros (1 = complètement).
const COMBO_PART_DE_VISEE: float = 0.7

## Charge : 11 unités en ligne droite, prévient 0,75 s, dégâts ×1,4.
const CHARGE_LONGUEUR: float = 11.0
const CHARGE_DEMI_LARGEUR: float = 1.9
const CHARGE_ANNONCE: float = 0.75
## Un seul bond : il est déjà loin quand on le voit partir. Il freine en
## arrivant (plus la courbe est forte, plus il part vite et finit doucement).
const CHARGE_DUREE: float = 0.24
const CHARGE_COURBE: float = 1.7
const HAUTEUR_DE_LA_TRAINEE: float = 1.5
const SECOUSSE_DU_BOND: float = 0.45
const POUSSIERE_DU_BOND: int = 14
const CHARGE_DEGATS: float = 1.4
## De la charge au freinage, presque pas de fondu : les deux gestes s'enchaînent.
const FONDU_DU_FREINAGE: float = 0.05
const CHARGE_DISTANCE_MIN: float = 5.0
const CHARGE_DISTANCE_MAX: float = 13.0
const CHARGE_RETOUR: float = 0.7

## Téléportation : réapparaît dans le dos du héros, rayon 3,8, dégâts ×1,3.
const TELEPORTATION_RAYON: float = 4.3
const TELEPORTATION_DEGATS: float = 1.3
const TELEPORTATION_ANNONCE: float = 0.6
const TOURBILLON_RETOUR: float = 0.8
const TELEPORTATION_DISPARITION: float = 0.35
const TELEPORTATION_DISTANCE_DOS: float = 3.1
const TELEPORTATION_TAILLE: float = 0.05
const COULEUR_NEANT: Color = Color("a970ff")
const ETINCELLES_NEANT: int = 22

## Ondes de lame : 2 salves de 3 projectiles, ×0,6 par projectile.
const ONDES_SALVES: int = 2
const ONDES_ANGLES: Array[float] = [-16.0, 0.0, 16.0]
const ONDES_DEGATS: float = 0.6
const ONDES_ANNONCE: float = 0.6
const ONDES_PORTEE_ANNONCE: float = 12.0
const ONDES_OUVERTURE_ANNONCE: float = 0.93
const ONDES_ENTRE_SALVES: float = 0.4
const ONDES_DISTANCE_MIN: float = 5.0
const ONDES_HAUTEUR: float = 1.4
const ONDES_AVANCE: float = 1.4

## Saut écrasant : rayon 5, dégâts ×1,2, vulnérable 0,8 s après. Imparable.
const SAUT_RAYON: float = 5.6
const SAUT_DEGATS: float = 1.2
const SAUT_ELAN: float = 0.5
const SAUT_HAUTEUR: float = 4.5
const SAUT_VULNERABLE: float = 0.8
const SAUT_DISTANCE_MIN: float = 4.0
const SECOUSSE_SAUT: float = 0.8

## Ce qui pend sur lui : [début du nom des os, raideur du haut vers le bas, frein].
const TISSUS: Array[Array] = [
	["Cape", [8.0, 2.5, 0.8, 0.4, 0.3], 2.6],
	["Pagne", [14.0, 5.0, 1.6, 0.9], 3.2],
]
## Les étincelles de sa lame qui frotte un mur.
const COULEUR_ETINCELLES_DE_PIERRE: Color = Color(1.0, 0.72, 0.35)
const ETINCELLES_DE_PIERRE: int = 10

var _ondes: Array[BouleNeant] = []


func _ready() -> void:
	super()
	# Sa lame s'arrête aux murs (voir `lame_et_murs.gd`), et sa cape et son
	# pagne pendent pour de vrai (voir `tissu_souple.gd`). Dans cet ordre, après
	# toutes les autres corrections du squelette.
	if not _garde_de_lame.lames().is_empty():
		var lame: LameEtMurs = LameEtMurs.installer(_squelette, _garde_de_lame, self)
		lame.mur_touche.connect(_quand_la_lame_frotte)
		PointeQuiRacle.installer(lame, self, COULEUR_ETINCELLES_DE_PIERRE)
	for piece: Array in TISSUS:
		var tissu := TissuSouple.new()
		tissu.name = "Tissu" + (piece[0] as String)
		tissu.prefixe = piece[0]
		tissu.raideur = PackedFloat32Array(piece[1])
		tissu.frein = piece[2]
		_squelette.add_child(tissu)


func _attaques_possibles(distance: float) -> Array[StringName]:
	var liste: Array[StringName] = []
	if distance <= BALAYAGE_DISTANCE_MAX:
		liste.append(&"balayage")
	if distance <= COMBO_DISTANCE_MAX:
		liste.append(&"combo")
	if distance >= CHARGE_DISTANCE_MIN and distance <= CHARGE_DISTANCE_MAX:
		liste.append(&"charge")
	if phase >= 2:
		liste.append(&"teleportation")
		if distance >= ONDES_DISTANCE_MIN:
			liste.append(&"ondes_de_lame")
		if distance >= SAUT_DISTANCE_MIN:
			liste.append(&"saut_ecrasant")
	return liste


# --- Phase 1 ---------------------------------------------------------------

func balayage() -> void:
	_viser_le_heros()
	var annonce: float = _duree_annonce(BALAYAGE_ANNONCE)
	_annoncer_cone(BALAYAGE_PORTEE, BALAYAGE_OUVERTURE, annonce)
	_jouer_pendant(&"preparation", annonce)
	if not await _annonce(annonce):
		return
	_rejouer(&"attaque")
	if not await _attendre_le_coup(TOUCHE_BALAYAGE):
		return
	_frapper_cone(BALAYAGE_PORTEE, BALAYAGE_OUVERTURE, 1.0)
	await _attendre(BALAYAGE_RETOUR)


func combo() -> void:
	_viser_le_heros()
	var annonce: float = _duree_annonce(COMBO_ANNONCE)
	_annoncer_cone(COMBO_PORTEE, COMBO_OUVERTURE, annonce)
	_jouer_pendant(&"combo_prep", annonce)
	if not await _annonce(annonce):
		return

	# Premier coup : en travers, vers le bas.
	if not await _coup_de_combo(&"combo_1", TOUCHE_COMBO_1, 1.0):
		return
	if not await _attendre(DUREE_COMBO_1 - TOUCHE_COMBO_1):
		return
	# Deuxième coup : le revers.
	if not await _coup_de_combo(&"combo_2", TOUCHE_COMBO_2, 1.0):
		return
	if not await _attendre(DUREE_COMBO_2 - TOUCHE_COMBO_2):
		return
	# Troisième coup : de haut en bas, plus fort.
	if not await _coup_de_combo(&"combo_3", TOUCHE_COMBO_3, COMBO_DEGATS_FINAL):
		return
	await _attendre(COMBO_RETOUR)


func charge() -> void:
	_viser_le_heros()
	var annonce: float = _duree_annonce(CHARGE_ANNONCE)
	_annoncer_ligne(CHARGE_LONGUEUR, CHARGE_DEMI_LARGEUR, annonce)
	_jouer_pendant(&"charge_prep", annonce)
	if not await _annonce(annonce):
		return

	_rejouer(&"charge", FONDU_DU_FREINAGE)
	Sons.jouer("impact_lourd", global_position)
	Sons.jouer("epee", global_position, VOLUME_DU_SOUFFLE)
	Rythme.secouer(SECOUSSE_DU_BOND)
	Apparitions._poussiere(get_parent(), global_position, 2.4, POUSSIERE_DU_BOND)
	var trainee: TraineeDeCharge = TraineeDeCharge.lancer(get_parent(),
			global_position + Vector3.UP * HAUTEUR_DE_LA_TRAINEE, COULEUR_NEANT)
	var a_touche: bool = false
	var temps: float = 0.0
	# À chaque image de la charge, il regarde si le héros est sur son passage.
	while temps < CHARGE_DUREE:
		var pas: float = get_physics_process_delta_time()
		_elan = direction_regard() * CHARGE_LONGUEUR * (_part_du_bond(temps + pas) - _part_du_bond(temps)) / pas
		if not a_touche:
			var touches: Array[Node3D] = ZonesTouche.cercle(get_world_3d(),
					global_position + direction_regard(), CHARGE_DEMI_LARGEUR, ZonesTouche.MASQUE_HEROS)
			if not touches.is_empty():
				a_touche = true
				_donner_coup(touches, CHARGE_DEGATS)
		if not await _image_suivante():
			trainee.finir()
			return
		trainee.suivre(global_position + Vector3.UP * HAUTEUR_DE_LA_TRAINEE)
		temps += pas
	trainee.finir()
	Apparitions._poussiere(get_parent(), global_position + direction_regard(), 1.6, POUSSIERE_DU_BOND)
	_elan = Vector3.ZERO
	_rejouer(&"charge_fin", FONDU_DU_FREINAGE)
	await _attendre(CHARGE_RETOUR)


# La part du chemin déjà faite `temps` secondes après le départ du bond (0 à 1).
func _part_du_bond(temps: float) -> float:
	return 1.0 - pow(1.0 - clampf(temps / CHARGE_DUREE, 0.0, 1.0), CHARGE_COURBE)


# --- Phase 2 ---------------------------------------------------------------

func teleportation() -> void:
	# Il disparaît...
	_creer_impact(COULEUR_NEANT, ETINCELLES_NEANT)
	_fondre_modele(Vector3.ONE * TELEPORTATION_TAILLE, TELEPORTATION_DISPARITION)
	if not await _attendre(TELEPORTATION_DISPARITION):
		return
	# ... et réapparaît derrière le héros.
	var heros: Heros = cible as Heros
	if heros != null:
		global_position = _point_praticable(
				heros.global_position - heros.direction_regard() * TELEPORTATION_DISTANCE_DOS)
	_viser_le_heros()
	_creer_impact(COULEUR_NEANT, ETINCELLES_NEANT)
	_fondre_modele(Vector3.ONE, TELEPORTATION_DISPARITION * 0.5)

	var annonce: float = _duree_annonce(TELEPORTATION_ANNONCE)
	_annoncer_cercle(global_position, TELEPORTATION_RAYON, annonce)
	_jouer_pendant(&"preparation", annonce)
	if not await _annonce(annonce):
		return
	_rejouer(&"tourbillon")
	if not await _attendre_le_coup(TOUCHE_TOURBILLON):
		return
	_frapper_cercle(TELEPORTATION_RAYON, TELEPORTATION_DEGATS)
	await _attendre(TOURBILLON_RETOUR)


func ondes_de_lame() -> void:
	_viser_le_heros()
	var annonce: float = _duree_annonce(ONDES_ANNONCE)
	_annoncer_cone(ONDES_PORTEE_ANNONCE, ONDES_OUVERTURE_ANNONCE, annonce)
	_jouer_pendant(&"combo_prep", annonce)
	if not await _annonce(annonce):
		return
	for salve: int in ONDES_SALVES:
		_viser_le_heros()
		# Un coup dans un sens, puis dans l'autre.
		var est_aller: bool = salve % 2 == 0
		_rejouer(&"combo_1" if est_aller else &"combo_2")
		_faire_un_pas(COMBO_AVANCE, PAS_DU_COMBO.x, PAS_DU_COMBO.y)
		if not await _attendre_le_coup(TOUCHE_COMBO_1 if est_aller else TOUCHE_COMBO_2):
			return
		_tirer_une_salve()
		if not await _attendre(ONDES_ENTRE_SALVES):
			return


func saut_ecrasant() -> void:
	_viser_le_heros()
	# Il vise l'endroit où le héros se trouve au moment où il s'accroupit.
	var arrivee: Vector3 = _point_praticable(cible.global_position)
	_annoncer_cercle(arrivee, SAUT_RAYON, SAUT_ELAN + DUREE_VOL)
	_jouer_pendant(&"saut_prep", SAUT_ELAN)
	if not await _annonce(SAUT_ELAN):
		return

	_rejouer(&"saut")
	_elan = _a_plat(arrivee - global_position) / DUREE_VOL
	var temps: float = 0.0
	while temps < DUREE_VOL:
		# Une cloche : 0 au départ, `SAUT_HAUTEUR` au milieu, 0 à l'arrivée.
		var part: float = temps / DUREE_VOL
		_modele.position.y = SAUT_HAUTEUR * 4.0 * part * (1.0 - part)
		if not await _image_suivante():
			return
		temps += get_physics_process_delta_time()
	_modele.position.y = 0.0
	_elan = Vector3.ZERO
	_frapper_cercle(SAUT_RAYON, SAUT_DEGATS, true)
	Rythme.secouer(SECOUSSE_SAUT)
	Sons.jouer("impact_lourd", global_position, 3.0)
	# Il reste accroupi un instant : c'est le moment de le frapper.
	await _attendre(SAUT_VULNERABLE)


# --- Réactions (appelées par Ennemi) ---------------------------------------

func _quand_mort(coup: Coup) -> void:
	super(coup)
	# Ses projectiles disparaissent avec lui.
	for onde: Variant in _ondes:
		if is_instance_valid(onde):
			onde.queue_free()
	_ondes.clear()


# --- Privé -----------------------------------------------------------------

# Un coup du combo : il se retourne un peu vers le héros, fait un pas, frappe.
# Répond faux si le combo a été coupé.
func _coup_de_combo(animation: StringName, moment_touche: float, multiplicateur: float) -> bool:
	if is_instance_valid(cible):
		_tourner_vers(_a_plat(cible.global_position - global_position), COMBO_PART_DE_VISEE)
	_rejouer(animation)
	var est_le_dernier: bool = multiplicateur > 1.0
	var pas: Vector2 = PAS_DU_DERNIER_COUP if est_le_dernier else PAS_DU_COMBO
	_faire_un_pas(COMBO_AVANCE, pas.x, pas.y)
	_annoncer_cone(COMBO_PORTEE, COMBO_OUVERTURE, moment_touche)
	if not await _attendre_le_coup(moment_touche):
		return false
	_frapper_cone(COMBO_PORTEE, COMBO_OUVERTURE, multiplicateur)
	# Le dernier coup du combo écrase la lame sur les dalles.
	if est_le_dernier:
		Sons.jouer("impact_lourd", global_position)
	return true


# Attend l'instant où l'épée touche, avec le souffle de la lame juste avant.
# Répond faux si l'attaque a été coupée.
func _attendre_le_coup(moment_touche: float) -> bool:
	var avant_le_souffle: float = maxf(0.0, moment_touche - AVANCE_DU_SOUFFLE)
	if avant_le_souffle > 0.0 and not await _attendre(avant_le_souffle):
		return false
	Sons.jouer("epee", global_position, VOLUME_DU_SOUFFLE)
	return await _attendre(moment_touche - avant_le_souffle)


# Sa lame rencontre un mur : des étincelles, et le bruit du métal sur la pierre.
func _quand_la_lame_frotte(point: Vector3) -> void:
	if moment != Moment.ATTAQUE or _est_en_annonce:
		return
	var impact: Impact = SCENE_IMPACT.instantiate()
	add_child(impact)
	impact.global_position = point
	impact.lancer(COULEUR_ETINCELLES_DE_PIERRE, ETINCELLES_DE_PIERRE, false)
	Sons.jouer("boss_epee_racle", point)


func _tirer_une_salve() -> void:
	# Sans type pour `onde` : Godot refuse de donner un type à un objet déjà effacé.
	_ondes = _ondes.filter(func(onde: Variant) -> bool: return is_instance_valid(onde))
	for angle: float in ONDES_ANGLES:
		var direction: Vector3 = direction_regard().rotated(Vector3.UP, deg_to_rad(angle))
		var onde: BouleNeant = SCENE_ONDE.instantiate()
		# L'onde est accrochée à la zone, pas au boss : elle vole toute seule.
		get_parent().add_child(onde, true)
		var depart: Vector3 = global_position + Vector3.UP * ONDES_HAUTEUR + direction * ONDES_AVANCE
		onde.global_transform = Transform3D(Basis.looking_at(direction, Vector3.UP), depart)
		onde.lancer(direction, maxi(1, roundi(degats * ONDES_DEGATS)), recul_du_coup * 0.5, self,
				nom_du_coup(&"ondes_de_lame"))
		_ondes.append(onde)
