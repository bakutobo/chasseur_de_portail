extends Node3D
class_name CombatHeros
## CombatHeros : les coups, les combos et le contre du héros.
##
## Ce nœud est accroché sous `Heros/Modele`. Comme `Modele` tourne avec le
## héros, « devant ce nœud » veut toujours dire « devant le héros ».
##
## Comment se passe UN coup :
##   1. Le joueur appuie sur `attaquer`. Si l'attente est finie, le coup part.
##      Le héros se tourne tout seul vers la créature la plus proche.
##   2. Le geste dure un moment (`duree`). Le héros fait un petit pas en avant.
##   3. Au `moment_touche`, on pose la zone du coup devant le héros
##      (voir `ZonesTouche`). Tout ce qui est dedans reçoit une fiche `Coup`.
##   4. Si quelque chose est touché : étincelles, arrêt sur image, tremblement.
##
## Le combo : si on frappe de nouveau moins de 0,8 seconde après le coup
## précédent, on passe au coup suivant (1, 2, puis 3, le final). Sinon on
## repart au coup 1. On peut garder le bouton enfoncé.
##
## Le contre : `contrer` lève une garde de 0,3 seconde. Si un coup arrive
## pendant la garde, c'est l'attaquant qui le paie (voir `reussir_contre`).
##
## Ce nœud ne déplace jamais le héros lui-même. Il annonce ce qu'il veut
## (signaux, valeurs à lire) et le script du héros décide : c'est la règle
## « on signale vers le haut » d'ARCHITECTURE.md.
##
## Les chiffres des armes sont dans `scripts/combat/armes.gd`.

## Un coup part. Le héros doit se tourner vers `direction`.
signal attaque_commencee(direction: Vector3)
## L'arme en main vient de changer.
signal arme_changee(arme: Arme)

const SCENE_TRACE: PackedScene = preload("res://scenes/effets/trace_coup/trace_coup.tscn")
const SCENE_IMPACT: PackedScene = preload("res://scenes/effets/impact/impact.tscn")
const SCENE_ONDE_LAME: PackedScene = preload("res://scenes/effets/onde_lame/onde_lame.tscn")

## Combo (cahier des charges, « Les combos »).
const NOMBRE_DE_COUPS: int = 3
const DELAI_COMBO: float = 0.8
const MULTIPLICATEUR_ATTENTE_FINAL: float = 1.6
## Un appui un tout petit peu trop tôt est gardé en mémoire ce temps-là.
const DELAI_MEMOIRE_APPUI: float = 0.15
## Le héros se tourne vers une créature si elle est à portée + cette marge.
const MARGE_VISEE: float = 1.5
## Le héros ne fait pas son pas en avant s'il est déjà collé à une créature.
const DISTANCE_SANS_PAS: float = 0.95

## Dégâts (« Les dégâts d'un coup du héros »).
const CHANCE_CRITIQUE: float = 0.15
const MULTIPLICATEUR_CRITIQUE: float = 2.0
## Une créature nous tourne le dos si elle regarde assez à l'opposé de nous.
const SEUIL_DOS: float = -0.15

## Vitesse du héros pendant un coup et pendant la garde (« Les déplacements »).
const VITESSE_EN_ATTAQUE: float = 0.45
const VITESSE_EN_GARDE: float = 0.3

## Contre (« Le contre »).
const DUREE_GARDE: float = 0.3
const RECHARGE_GARDE: float = 0.7
const DEGATS_CONTRE: int = 5
const RECUL_CONTRE: float = 25.0
const ETOURDISSEMENT_CONTRE: float = 1.5
const RALENTI_CONTRE: float = 0.4
const SECOUSSE_CONTRE: float = 0.8
const ZOOM_CONTRE: float = 0.7
const COULEUR_CONTRE: Color = Color("66ffff")
const RAYON_ANNEAU_CONTRE: float = 4.0

## Poings, final : l'onde de choc autour du héros.
const RAYON_ONDE_DE_CHOC: float = 3.2
const DEGATS_ONDE_DE_CHOC: float = 0.8
const RECUL_ONDE_DE_CHOC: float = 18.0
const ETOURDISSEMENT_ONDE_DE_CHOC: float = 0.5
## Dague, final : la traversée.
const DISTANCE_PAS_DE_L_OMBRE: float = 4.8
const MARGE_PAS_DE_L_OMBRE: float = 0.8
## Katana, final : l'onde de lame.
const DEGATS_ONDE_DE_LAME: float = 1.2
const RECUL_ONDE_DE_LAME: float = 16.0

## Effets de rythme (« Les effets de rythme »).
const ARRET_IMAGE_NORMAL: float = 0.05
const ARRET_IMAGE_CRITIQUE: float = 0.09
const ARRET_IMAGE_MORT_EN_PLUS: float = 0.035
const PAS_D_ARRET_IMAGE: float = -1.0
const SECOUSSE_COUP: float = 0.25
const SECOUSSE_CRITIQUE: float = 0.5
const SECOUSSE_MORT_EN_PLUS: float = 0.15
const SECOUSSE_FINAL: float = 0.45
const ZOOM_CRITIQUE: float = 0.3
const ZOOM_FINAL: float = 0.5
const ETINCELLES_COUP: int = 9
const ETINCELLES_CRITIQUE: int = 16
const ETINCELLES_CONTRE: int = 18
const COULEUR_CRITIQUE: Color = Color("ffdd33")
const HAUTEUR_IMPACT: float = 1.2
const DEBUT_ANNEAU: float = 0.8

## Le geste du corps (en attendant les vraies animations).
const ELAN: float = 0.5              # De combien le corps part en arrière avant de frapper.
const AVANCEE_ESTOC: float = 0.45    # De combien le corps plonge vers l'avant.
const HAUTEUR_UPPERCUT: float = 0.5
const TORSION_UPPERCUT: float = 0.6

## La statistique Force du héros : elle s'ajoute aux dégâts de chaque coup.
@export var force: int = 1

## L'arme en main.
var arme: Arme = null
## Vrai pendant le geste d'un coup.
var est_en_attaque: bool = false
## Le héros met ça à faux quand il ne peut pas frapper (pendant une esquive).
var peut_attaquer: bool = true
## Vrai pendant la garde.
var est_en_garde: bool:
	get:
		return _temps_garde > 0.0
## La pose du corps pendant le coup. Le script du héros les lit à chaque image.
var torsion: float = 0.0    # Rotation du corps (radians, positif = vers la gauche).
var avancee: float = 0.0    # Décalage vers l'avant (unités).
var elevation: float = 0.0  # Décalage vers le haut (unités).

var _armes: Array[Arme] = []
var _numero_arme: int = 0
var _coup: CoupArme = null          # Le coup en train d'être donné.
var _numero_coup: int = 0           # 1, 2 ou 3. 0 = pas encore de combo.
var _temps_coup: float = 0.0        # Depuis combien de temps le geste a commencé.
var _est_touche_faite: bool = false
var _pas_fait: float = 0.0          # Part du pas en avant déjà faite (de 0 à 1).
var _attente: float = 0.0           # Temps avant de pouvoir refrapper.
var _temps_depuis_attaque: float = 999.0
var _temps_depuis_appui: float = 999.0
var _temps_garde: float = 0.0
var _recharge_garde: float = 0.0
var _deplacement_demande: Vector3 = Vector3.ZERO


func _ready() -> void:
	_armes = Armes.creer_toutes()
	arme = _armes[0]
	# On annonce l'arme de départ une fois que tout le jeu est prêt à écouter.
	equiper.call_deferred(0)


func _input(evenement: InputEvent) -> void:
	# Un clic qui sert à reprendre la souris ne doit pas donner un coup.
	if evenement is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if evenement.is_action_pressed("attaquer"):
		_temps_depuis_appui = 0.0
	elif evenement.is_action_pressed("contrer"):
		_essayer_contrer()
	elif evenement.is_action_pressed("equiper_poings"):
		equiper(0)
	elif evenement.is_action_pressed("equiper_dague"):
		equiper(1)
	elif evenement.is_action_pressed("equiper_katana"):
		equiper(2)
	elif evenement.is_action_pressed("equiper_lance"):
		equiper(3)
	elif evenement.is_action_pressed("equiper_arme_suivante"):
		equiper(_numero_arme + 1)
	elif evenement.is_action_pressed("equiper_arme_precedente"):
		equiper(_numero_arme - 1)


func _physics_process(delta: float) -> void:
	_mettre_a_jour_chronos(delta)
	if _veut_attaquer():
		_essayer_attaquer()
	if est_en_attaque:
		_avancer_coup(delta)


## Prend l'arme numéro `numero` (0 = poings, 1 = dague, 2 = katana, 3 = lance).
func equiper(numero: int) -> void:
	_numero_arme = posmod(numero, _armes.size())
	arme = _armes[_numero_arme]
	annuler_attaque()
	_numero_coup = 0
	arme_changee.emit(arme)
	Evenements.arme_changee.emit(arme)


## Arrête le coup en cours (une esquive annule le coup).
func annuler_attaque() -> void:
	est_en_attaque = false
	_coup = null
	torsion = 0.0
	avancee = 0.0
	elevation = 0.0
	_deplacement_demande = Vector3.ZERO


## Par combien multiplier la vitesse de marche du héros en ce moment.
func facteur_vitesse() -> float:
	if est_en_garde:
		return VITESSE_EN_GARDE
	if est_en_attaque:
		return VITESSE_EN_ATTAQUE
	return 1.0


## Combien de secondes de garde il reste (0 = pas en garde).
func temps_de_garde_restant() -> float:
	return _temps_garde


## Le déplacement que le coup demande au héros (pas en avant, traversée).
## Le héros l'applique lui-même, puis la demande est effacée.
func prendre_deplacement() -> Vector3:
	var deplacement: Vector3 = _deplacement_demande
	_deplacement_demande = Vector3.ZERO
	return deplacement


## Un coup vient d'arriver sur la garde : c'est un contre réussi.
## L'attaquant perd des PV, recule fort et reste sonné. Le temps ralentit.
## (Le contre sur un boss aura ses propres chiffres : étape des boss.)
func reussir_contre(coup_recu: Coup) -> void:
	_temps_garde = 0.0

	var attaquant: Ennemi = coup_recu.attaquant as Ennemi
	if attaquant != null:
		var riposte: Coup = Coup.new()
		riposte.degats = DEGATS_CONTRE
		riposte.est_contre = true
		riposte.direction = _a_plat(attaquant.global_position - global_position, _avant())
		riposte.force_recul = RECUL_CONTRE
		riposte.etourdissement = ETOURDISSEMENT_CONTRE
		riposte.attaquant = self
		attaquant.recevoir_coup(riposte)
		# La riposte compte comme un coup porté : chiffres, compteur de coups...
		Evenements.coup_porte.emit(riposte, attaquant)

	Rythme.ralentir(RALENTI_CONTRE)
	Rythme.secouer(SECOUSSE_CONTRE)
	Rythme.zoomer(ZOOM_CONTRE)
	_creer_impact(global_position, COULEUR_CONTRE, ETINCELLES_CONTRE)
	_creer_trace().montrer_cone(RAYON_ANNEAU_CONTRE, -1.0, COULEUR_CONTRE, DEBUT_ANNEAU)
	Evenements.contre_reussi.emit(coup_recu.attaquant)


# --- Lancer un coup --------------------------------------------------------

func _veut_attaquer() -> bool:
	# Un appui récent, ou le bouton gardé enfoncé.
	return _temps_depuis_appui <= DELAI_MEMOIRE_APPUI or Input.is_action_pressed("attaquer")


func _essayer_attaquer() -> void:
	if not peut_attaquer or _attente > 0.0:
		return
	# On laisse toujours le coup en cours toucher avant de lancer le suivant.
	if est_en_attaque and not _est_touche_faite:
		return

	# Assez vite après le coup précédent : on continue le combo. Sinon : coup 1.
	if _temps_depuis_attaque < DELAI_COMBO and _numero_coup < NOMBRE_DE_COUPS:
		_numero_coup += 1
	else:
		_numero_coup = 1
	_coup = arme.coups[_numero_coup - 1]

	_attente = arme.attente
	if _numero_coup == NOMBRE_DE_COUPS:
		_attente *= MULTIPLICATEUR_ATTENTE_FINAL
	_temps_depuis_attaque = 0.0
	_temps_depuis_appui = 999.0
	_temps_coup = 0.0
	_pas_fait = 0.0
	_est_touche_faite = false
	est_en_attaque = true

	attaque_commencee.emit(_direction_de_visee())


# L'aide à la visée : vers la créature la plus proche, sinon droit devant.
func _direction_de_visee() -> Vector3:
	var cible: Node3D = ZonesTouche.plus_proche(
			get_world_3d(), global_position, arme.portee + MARGE_VISEE, ZonesTouche.MASQUE_ENNEMIS)
	if cible == null:
		return _avant()
	return _a_plat(cible.global_position - global_position, _avant())


func _avancer_coup(delta: float) -> void:
	_temps_coup += delta
	_calculer_pose()
	_demander_pas()

	if not _est_touche_faite and _temps_coup >= _coup.moment_touche:
		_est_touche_faite = true
		_porter_coup()

	# `_coup` peut avoir disparu si le coup a été annulé pendant la touche.
	if _coup != null and _temps_coup >= _coup.duree:
		annuler_attaque()


# Le petit pas en avant : rapide au début, puis il freine.
func _demander_pas() -> void:
	var debut: float = _coup.moment_touche * 0.3
	var fin: float = _coup.moment_touche * 1.05
	var avancement: float = clampf((_temps_coup - debut) / (fin - debut), 0.0, 1.0)
	var part: float = 1.0 - (1.0 - avancement) * (1.0 - avancement)
	var distance: float = (part - _pas_fait) * _coup.pas
	_pas_fait = part
	if distance <= 0.0:
		return

	# On ne marche pas dans une créature.
	var arrivee: Vector3 = global_position + _avant() * distance
	var genants: Array[Node3D] = ZonesTouche.cercle(
			get_world_3d(), arrivee, DISTANCE_SANS_PAS, ZonesTouche.MASQUE_ENNEMIS)
	if genants.is_empty():
		_deplacement_demande += _avant() * distance


# --- Le moment où le coup touche -------------------------------------------

func _porter_coup() -> void:
	var avant: Vector3 = _avant()
	var est_final: bool = _numero_coup == NOMBRE_DE_COUPS
	var portee: float = arme.portee * _coup.multiplicateur_portee
	var touches: Array[Node3D] = []

	if _coup.forme == CoupArme.Forme.CONE:
		touches = ZonesTouche.cone(get_world_3d(), global_position, avant, portee,
				_coup.ouverture, ZonesTouche.MASQUE_ENNEMIS)
		_creer_trace().montrer_cone(portee, _coup.ouverture, arme.couleur)
	else:
		if _coup.special == CoupArme.Special.PAS_DE_L_OMBRE:
			portee = DISTANCE_PAS_DE_L_OMBRE + MARGE_PAS_DE_L_OMBRE
		touches = ZonesTouche.ligne(get_world_3d(), global_position, avant, portee,
				_coup.demi_largeur, ZonesTouche.MASQUE_ENNEMIS)
		_creer_trace().montrer_ligne(portee, _coup.demi_largeur, arme.couleur)

	var droite: Vector3 = avant.cross(Vector3.UP)
	for cible: Node3D in touches:
		# Un cône pousse la créature loin du héros, une ligne la pousse tout droit.
		var vers_cible: Vector3 = avant
		if _coup.forme == CoupArme.Forme.CONE:
			vers_cible = _a_plat(cible.global_position - global_position, avant)
		var direction: Vector3 = _a_plat(
				vers_cible * _coup.poussee_avant + droite * _coup.poussee_cote, avant)
		_frapper(cible, _coup.multiplicateur_degats, direction, _coup.force_recul,
				_coup.etourdissement, _coup.arret_image,
				_coup.hauteur_projection, _coup.duree_projection)

	match _coup.special:
		CoupArme.Special.ONDE_DE_CHOC:
			_lancer_onde_de_choc(touches)
		CoupArme.Special.PAS_DE_L_OMBRE:
			_deplacement_demande += avant * DISTANCE_PAS_DE_L_OMBRE
		CoupArme.Special.ONDE_DE_LAME:
			_lancer_onde_de_lame(avant)

	if est_final:
		Rythme.secouer(SECOUSSE_FINAL)
		Rythme.zoomer(ZOOM_FINAL)


## Donne un coup à `cible` : calcule les dégâts, remplit la fiche `Coup`,
## l'envoie, puis joue les effets.
func _frapper(cible: Node3D, multiplicateur: float, direction: Vector3, force_recul: float,
		etourdissement: float, arret_image: float,
		hauteur_projection: float = 0.0, duree_projection: float = 0.0) -> void:
	var ennemi: Ennemi = cible as Ennemi
	if ennemi == null or ennemi.est_mort:
		return

	# 1. Les dégâts, dans l'ordre du cahier des charges.
	var degats: float = (arme.degats + force - 1) * multiplicateur
	if arme.multiplicateur_dos > 1.0 and _est_dans_le_dos(ennemi):
		degats *= arme.multiplicateur_dos
	var chance: float = CHANCE_CRITIQUE + arme.bonus_critique
	if _numero_coup == NOMBRE_DE_COUPS:
		chance = CHANCE_CRITIQUE + arme.bonus_critique_final
	var est_critique: bool = randf() < chance
	if est_critique:
		degats *= MULTIPLICATEUR_CRITIQUE

	# 2. La fiche du coup.
	var fiche: Coup = Coup.new()
	fiche.degats = maxi(1, roundi(degats))
	fiche.direction = direction
	fiche.force_recul = force_recul
	fiche.est_critique = est_critique
	fiche.etourdissement = etourdissement
	fiche.hauteur_projection = hauteur_projection
	fiche.duree_projection = duree_projection
	fiche.attaquant = self

	# 3. La créature encaisse. Elle répond vrai si ce coup l'a achevée.
	var est_achevee: bool = ennemi.recevoir_coup(fiche)

	# 4. Les effets : étincelles, tremblement, arrêt sur image.
	var couleur: Color = COULEUR_CRITIQUE if est_critique else arme.couleur
	var etincelles: int = ETINCELLES_CRITIQUE if est_critique else ETINCELLES_COUP
	_creer_impact(ennemi.global_position, couleur, etincelles)

	var secousse: float = SECOUSSE_CRITIQUE if est_critique else SECOUSSE_COUP
	if est_achevee:
		secousse += SECOUSSE_MORT_EN_PLUS
	Rythme.secouer(secousse)
	if est_critique:
		Rythme.zoomer(ZOOM_CRITIQUE)

	if arret_image >= 0.0:
		var arret: float = maxf(ARRET_IMAGE_CRITIQUE, arret_image) if est_critique else arret_image
		if est_achevee:
			arret += ARRET_IMAGE_MORT_EN_PLUS
		Rythme.figer(arret)

	Evenements.coup_porte.emit(fiche, ennemi)


func _est_dans_le_dos(ennemi: Ennemi) -> bool:
	var vers_heros: Vector3 = _a_plat(global_position - ennemi.global_position, _avant())
	return ennemi.direction_regard().dot(vers_heros) < SEUIL_DOS


# Poings, final : tout ce qui est autour du héros (et pas déjà touché par
# l'uppercut) est repoussé et étourdi.
func _lancer_onde_de_choc(deja_touches: Array[Node3D]) -> void:
	_creer_trace().montrer_cone(RAYON_ONDE_DE_CHOC, -1.0, arme.couleur, DEBUT_ANNEAU)
	for cible: Node3D in ZonesTouche.cercle(
			get_world_3d(), global_position, RAYON_ONDE_DE_CHOC, ZonesTouche.MASQUE_ENNEMIS):
		if deja_touches.has(cible):
			continue
		var direction: Vector3 = _a_plat(cible.global_position - global_position, _avant())
		_frapper(cible, DEGATS_ONDE_DE_CHOC, direction, RECUL_ONDE_DE_CHOC,
				ETOURDISSEMENT_ONDE_DE_CHOC, PAS_D_ARRET_IMAGE)


# Katana, final : un croissant part devant et frappe tout ce qu'il traverse.
func _lancer_onde_de_lame(direction: Vector3) -> void:
	var onde: OndeLame = SCENE_ONDE_LAME.instantiate()
	add_child(onde)
	onde.global_position = global_position
	onde.lancer(direction, arme.couleur)
	# `bind` ajoute la direction à la fin des paramètres du signal.
	onde.cible_touchee.connect(_on_onde_lame_cible_touchee.bind(direction))


func _on_onde_lame_cible_touchee(cible: Node3D, direction: Vector3) -> void:
	_frapper(cible, DEGATS_ONDE_DE_LAME, direction, RECUL_ONDE_DE_LAME, 0.0, ARRET_IMAGE_NORMAL)


# --- Le contre -------------------------------------------------------------

func _essayer_contrer() -> void:
	if _recharge_garde > 0.0:
		return
	_temps_garde = DUREE_GARDE
	_recharge_garde = RECHARGE_GARDE


# --- Petits outils ---------------------------------------------------------

func _mettre_a_jour_chronos(delta: float) -> void:
	_attente = maxf(0.0, _attente - delta)
	_temps_garde = maxf(0.0, _temps_garde - delta)
	_recharge_garde = maxf(0.0, _recharge_garde - delta)
	_temps_depuis_attaque += delta
	_temps_depuis_appui += delta


# La pose du corps selon l'avancement du geste : élan, frappe, retour.
func _calculer_pose() -> void:
	var fin_elan: float = _coup.moment_touche * 0.6
	var fin_frappe: float = _coup.moment_touche * 1.1
	# `elan` va de 0 à -ELAN (on arme le coup), file à 1 (on frappe), revient à 0.
	var elan: float = 0.0
	if _temps_coup < fin_elan:
		elan = -ELAN * smoothstep(0.0, fin_elan, _temps_coup)
	elif _temps_coup < fin_frappe:
		elan = lerpf(-ELAN, 1.0, smoothstep(fin_elan, fin_frappe, _temps_coup))
	else:
		elan = 1.0 - smoothstep(fin_frappe, _coup.duree, _temps_coup)

	torsion = 0.0
	avancee = 0.0
	elevation = 0.0
	match _coup.geste:
		CoupArme.Geste.BALAYAGE:
			torsion = elan * _coup.amplitude * _coup.sens
		CoupArme.Geste.ESTOC:
			avancee = elan * AVANCEE_ESTOC
		CoupArme.Geste.UPPERCUT:
			elevation = elan * HAUTEUR_UPPERCUT
			torsion = elan * TORSION_UPPERCUT


func _avant() -> Vector3:
	return _a_plat(-global_basis.z, Vector3.FORWARD)


# Couche une flèche sur le sol et lui donne la longueur 1.
# Si la flèche est trop petite pour avoir un sens, on rend `secours`.
func _a_plat(fleche: Vector3, secours: Vector3) -> Vector3:
	fleche.y = 0.0
	if fleche.length_squared() < 0.0001:
		return secours
	return fleche.normalized()


func _creer_trace() -> TraceCoup:
	var trace: TraceCoup = SCENE_TRACE.instantiate()
	add_child(trace)
	trace.global_transform = Transform3D(Basis.looking_at(_avant(), Vector3.UP), global_position)
	return trace


func _creer_impact(position_cible: Vector3, couleur: Color, nombre: int) -> void:
	var impact: Impact = SCENE_IMPACT.instantiate()
	add_child(impact)
	impact.global_position = position_cible + Vector3.UP * HAUTEUR_IMPACT
	impact.lancer(couleur, nombre)
