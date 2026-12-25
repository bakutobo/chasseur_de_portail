extends Creature
class_name Boss
## Boss : ce que tous les boss ont en commun (cahier des charges, « Les boss »).
##
## Trois étages : `Ennemi` sait ENCAISSER, `Creature` sait marcher vers sa cible
## et frapper, `Boss` ajoute ce qui fait un boss :
##   - une entrée en scène (il sort d'un portail, dit une phrase, rugit) ;
##   - des PHASES : sous la moitié de ses PV il rugit, puis devient plus rapide ;
##   - plusieurs ATTAQUES, tirées au sort, jamais deux fois la même d'affilée ;
##   - une zone rouge au sol avant chaque attaque (`ZoneDanger`) ;
##   - le contre parfait : contrer un de ses coups le met à genoux ;
##   - sa jauge d'équilibre : une vraie série de coups le met à genoux aussi ;
##   - la barre de vie du haut de l'écran, prévenue par `Evenements`.
##
## Un boss ne recule pas, ne peut être ni étourdi ni projeté, et ne vise que
## le héros (réglé dans sa scène : `facteur_recul = 0`, `peut_etre_etourdi` décoché).
##
## LES MOMENTS. Comme une créature, le boss est toujours dans UN seul moment :
##
##     ENTREE → MARCHE → ATTAQUE → MARCHE → ATTAQUE → ...
##                 RUGISSEMENT (changement de phase)   A_GENOUX (contré, essoufflé)
##                 MORT
##
## ÉCRIRE UNE ATTAQUE. Dans le script d'un boss, une attaque est une fonction
## qui se lit de haut en bas, comme une recette :
##
##     func balayage() -> void:
##         _viser_le_heros()
##         _annoncer_cone(7.5, 0.25, 0.9)            # la zone rouge, 0,9 s
##         if not await _annonce(0.9): return        # on attend 0,9 s
##         _rejouer(&"attaque")
##         if not await _attendre(0.12): return      # l'épée arrive
##         _frapper_cone(7.5, 0.25, 1.0)             # le coup
##
## `await` veut dire « mets cette fonction en pause, et reprends plus tard ».
## `_attendre(0.9)` répond vrai au bout de 0,9 s. Il répond FAUX si l'attaque
## a été coupée entre-temps (contre parfait, changement de phase, mort) : d'où
## le `if not ... : return` à chaque attente, qui abandonne la recette.
##
## Le boss précis (`chevalier_neant.gd`) écrit ses attaques et dit lesquelles
## sont possibles dans `_attaques_possibles`. Tout le reste est ici.

## Annoncé quand une attente se termine (sert à `_attendre`).
signal chrono_fini

enum Moment { ENTREE, MARCHE, ATTAQUE, RUGISSEMENT, A_GENOUX, MORT }

const SCENE_ZONE_DANGER: PackedScene = preload("res://scenes/effets/zone_danger/zone_danger.tscn")

## Les phases (cahier des charges, « Les trois phases »).
const SEUIL_PHASE_2: float = 0.5
const PAUSE_PHASE_1: float = 1.0
const PAUSE_PHASE_2: float = 0.6
const VITESSE_PHASE_2: float = 1.3
## En phase 2, ses attaques de base préviennent 25 % moins longtemps.
const ANNONCE_PHASE_2: float = 0.75
const DUREE_RUGISSEMENT: float = 1.6
const RALENTI_PHASE: float = 0.5
const SECOUSSE_RUGISSEMENT: float = 0.7

## Le contre parfait : 40 + 3 × Force PV, et 2,5 s à genoux.
const CONTRE_DEGATS_BASE: int = 40
const CONTRE_DEGATS_PAR_FORCE: int = 3
const CONTRE_DUREE_A_GENOUX: float = 2.5

## « Après plusieurs attaques, le boss reste vulnérable un court instant. »
const ATTAQUES_AVANT_FATIGUE: int = 3
const DUREE_FATIGUE: float = 1.3

## Sa jauge d'équilibre (comme les boss d'Elden Ring) : chaque coup reçu la
## remplit du poids de son recul (un coup d'épée pèse 4, le coup final 7).
## Pleine, il pose un genou à terre, même au milieu d'une attaque : c'est le
## moment de le punir. Elle ne redescend qu'après un moment sans être touché,
## puis vite : il faut une vraie série de coups (une quinzaine), pas des coups
## isolés. Le contre parfait, lui, le met à genoux tout de suite.
const EQUILIBRE_DU_BOSS: float = 70.0
const POIDS_MINIMAL_D_UN_COUP_SUR_LE_BOSS: float = 1.0
const DELAI_AVANT_RETOUR_DE_LA_JAUGE: float = 2.5
const RETOUR_DE_LA_JAUGE: float = 12.0
const DUREE_A_GENOUX_EQUILIBRE: float = 2.0
const SECOUSSE_EQUILIBRE_BRISE: float = 0.6
const RALENTI_EQUILIBRE_BRISE: float = 0.25
const ETINCELLES_EQUILIBRE_BRISE: int = 20

## Ses PV s'adaptent au niveau du héros : 5 % par niveau d'écart, entre 75 % et 135 %.
const PV_PAR_NIVEAU: float = 0.05
const FACTEUR_NIVEAU_MIN: float = 0.75
const FACTEUR_NIVEAU_MAX: float = 1.35

## La victoire.
const POINTS_DE_COMPETENCE: int = 2
const RALENTI_MORT: float = 0.7
const SECOUSSE_MORT: float = 0.9
const ETINCELLES_MORT: int = 30

## L'entrée en scène.
const DUREE_SORTIE_PORTAIL: float = 1.2
const VITESSE_SORTIE_PORTAIL: float = 2.6
const DUREE_PHRASE: float = 1.6
const HAUTEUR_PHRASE: float = 4.9

## En rage (phase 2), une teinte rouge sombre, à peine posée : on garde le
## dessin de l'armure (à 0,16 il devenait un bonhomme rouge uni).
const COULEUR_RAGE: Color = Color("b3122e")
const OPACITE_RAGE: float = 0.035
## Quand il est touché, un éclair blanc léger (pas une silhouette toute blanche).
const COULEUR_FLASH_BOSS: Color = Color(1.0, 0.95, 0.9, 0.35)
## Le fondu entre deux animations du boss, et celui, plus long, du rugissement.
const FONDU_BOSS: float = 0.18
const FONDU_RUGISSEMENT: float = 0.35
## L'éclat sur son épée est plus gros que sur une créature (l'épée est plus grande).
const TAILLE_DE_L_ECLAT: float = 1.6
const SECOUSSE_COUP: float = 0.3
## Quand sa lame blesse le héros, les deux se figent un instant (voir
## `GelDeCoup`) : on sent le poids du coup.
const ARRET_IMAGE_COUP: float = 0.09
const ANNEAU_DEBUT: float = 0.0
# Un boss est grand : quand la caméra se retrouve collée à lui (il vient de se
# téléporter dans le dos du héros), il devient presque transparent pour qu'on
# continue à voir le combat.
const MARGE_CAMERA: float = 1.6
const TRANSPARENCE_PRES_CAMERA: float = 0.8
const VITESSE_TRANSPARENCE: float = 6.0

## Sa course commence à cette distance du héros (voir `facteur_de_course`).
const DISTANCE_DE_COURSE: float = 9.0

@export_group("Boss")
## Le nom et le titre affichés sur la barre du haut.
@export var nom_affiche: String = "Boss"
@export var titre: String = ""
## Ce qu'il dit en sortant du portail.
@export var phrase: String = ""
## Le niveau conseillé du donjon (sert au calcul de ses PV).
@export var niveau_conseille: int = 3
## Il s'arrête de marcher quand le héros est à cette distance.
@export var distance_d_arret: float = 3.0
## Loin du héros, il court (sa vitesse × ce facteur) ; plus près, il trotte à sa
## vitesse normale. Il reste plus lent que le héros (7 m/s). 1 = il ne court pas.
@export var facteur_de_course: float = 1.45
## Il commence à se relever un peu avant la fin de sa mise à genoux : la durée
## de son geste `genoux_lever`.
@export var duree_pour_se_relever: float = 0.6
## Une fois à genoux, il y reste au moins ce temps-là (pour un géant dont la chute
## et le relevé sont lents).
@export var duree_a_genoux_minimale: float = 0.0
## Faux : après plusieurs attaques il ne pose pas le genou à terre (un boss qui
## se découvre déjà après chaque coup).
@export var s_essouffle: bool = true

var phase: int = 1
var moment: Moment = Moment.MARCHE

var _temps_moment: float = 0.0        # Depuis combien de temps il est dans ce moment.
var _pause: float = 0.0               # Avant de pouvoir lancer une nouvelle attaque.
var _derniere_attaque: StringName = &""
var _attaques_depuis_repos: int = 0
var _duree_a_genoux: float = 0.0
# La vitesse que l'attaque en cours lui donne (un pas en avant, une charge).
var _elan: Vector3 = Vector3.ZERO
# Le pas en avant d'un coup (voir `_faire_un_pas`).
var _pas_longueur: float = 0.0
var _pas_debut: float = 0.0
var _pas_fin: float = 0.0
var _pas_temps: float = 0.0
var _se_releve: bool = false
var _est_en_annonce: bool = false
var _zones: Array[ZoneDanger] = []
var _fondu_modele: Tween = null
var _transparence: float = 0.0

# Le chrono de `_attendre`, et le numéro de l'action en cours. Quand une action
# est coupée, le numéro change : c'est comme ça qu'une recette en pause sait
# qu'elle ne doit pas continuer.
var _chrono: float = 0.0
var _numero_action: int = 0

# Ce qui a été demandé pendant cette image, et sera fait au début de la
# suivante (on ne coupe pas une attaque au milieu d'une ligne).
var _demande_mort: bool = false
var _demande_phase: bool = false
var _demande_a_genoux: float = 0.0
# Sa jauge d'équilibre (voir EQUILIBRE_DU_BOSS), et depuis quand il n'a pas été touché.
var _jauge_d_equilibre: float = 0.0
var _temps_sans_coup: float = 0.0


# --- Ce que les autres peuvent demander ------------------------------------

## Fait entrer le boss : il sort du portail vers `direction`, dit sa phrase,
## rugit, puis le combat commence. À appeler juste après l'avoir ajouté à la scène.
func entrer_en_scene(direction: Vector3) -> void:
	_adapter_au_heros()
	Evenements.boss_apparu.emit(nom_affiche, titre, points_de_vie_max)

	_changer_moment(Moment.ENTREE)
	var sortie: Vector3 = _a_plat(direction).normalized()
	_tourner_vers(sortie, 1.0)
	_modele.scale = Vector3.ONE * TAILLE_AU_DEPART
	_fondre_modele(Vector3.ONE, DUREE_SORTIE_PORTAIL * 0.7)
	_rejouer(&"apparition")
	_elan = sortie * VITESSE_SORTIE_PORTAIL
	if not await _attendre(DUREE_SORTIE_PORTAIL):
		return
	_elan = Vector3.ZERO
	_jouer(&"repos")
	_montrer_phrase()
	if not await _attendre(DUREE_PHRASE):
		return
	_rejouer(&"rugissement")
	Rythme.secouer(SECOUSSE_RUGISSEMENT)
	if not await _attendre(DUREE_RUGISSEMENT):
		return
	_reprendre_la_marche()


## Pour une cinématique : le boss attend, intouchable, sans bouger ni
## attaquer, pendant que la cinématique le déplace et l'anime
## (`jouer_un_geste`). Puis `commencer_le_combat()` le lâche sur le héros.
func attendre_en_coulisse() -> void:
	_changer_moment(Moment.ENTREE)
	_elan = Vector3.ZERO
	_jouer(&"repos")


## Joue un de ses gestes depuis le début (pour une cinématique).
## `duree` > 0 : le geste est accéléré ou ralenti pour durer pile ça.
func jouer_un_geste(nom: StringName, duree: float = 0.0) -> void:
	if duree > 0.0:
		_jouer_pendant(nom, duree)
	else:
		_rejouer(nom)


## Fin de la cinématique : la barre de vie apparaît, la musique du boss
## démarre et il attaque.
func commencer_le_combat() -> void:
	_adapter_au_heros()
	Evenements.boss_apparu.emit(nom_affiche, titre, points_de_vie_max)
	_reprendre_la_marche()


# Ses PV s'adaptent au niveau du héros.
func _adapter_au_heros() -> void:
	var facteur: float = clampf(1.0 + PV_PAR_NIVEAU * (Partie.niveau - niveau_conseille),
			FACTEUR_NIVEAU_MIN, FACTEUR_NIVEAU_MAX)
	points_de_vie_max = roundi(points_de_vie_max * facteur)
	points_de_vie = points_de_vie_max


## Un coup arrive. Deux cas en plus d'une créature : il est intouchable
## pendant son entrée, et la riposte d'un contre lui coûte cher.
func recevoir_coup(coup: Coup) -> bool:
	if moment == Moment.ENTREE:
		return false
	var combat: CombatHeros = coup.attaquant as CombatHeros
	if coup.est_contre and combat != null:
		coup.degats = CONTRE_DEGATS_BASE + CONTRE_DEGATS_PAR_FORCE * combat.force
		_demande_a_genoux = CONTRE_DUREE_A_GENOUX
	elif not coup.est_sans_reaction:
		_remplir_la_jauge(maxf(POIDS_MINIMAL_D_UN_COUP_SUR_LE_BOSS, coup.force_recul))
	return super(coup)


# Un coup remplit sa jauge d'équilibre. Pleine, il tombe à genoux.
# (Déjà à genoux, en train de rugir ou mort : la jauge ne bouge pas.)
func _remplir_la_jauge(poids: float) -> void:
	if moment == Moment.A_GENOUX or moment == Moment.RUGISSEMENT or moment == Moment.MORT:
		return
	_temps_sans_coup = 0.0
	_jauge_d_equilibre += poids
	if _jauge_d_equilibre < EQUILIBRE_DU_BOSS:
		return
	_jauge_d_equilibre = 0.0
	_demande_a_genoux = maxf(_demande_a_genoux, DUREE_A_GENOUX_EQUILIBRE)
	Rythme.secouer(SECOUSSE_EQUILIBRE_BRISE)
	Rythme.ralentir(RALENTI_EQUILIBRE_BRISE)
	_creer_impact(Color.WHITE, ETINCELLES_EQUILIBRE_BRISE)


# --- Le cerveau (appelé à chaque image par Ennemi) -------------------------

func _agir(delta: float) -> void:
	_traiter_les_demandes()
	_temps_moment += delta
	# Sa jauge d'équilibre redescend après un moment sans être touché.
	_temps_sans_coup += delta
	if _temps_sans_coup >= DELAI_AVANT_RETOUR_DE_LA_JAUGE:
		_jauge_d_equilibre = maxf(0.0, _jauge_d_equilibre - RETOUR_DE_LA_JAUGE * delta)
	vitesse_voulue = _elan + _vitesse_du_pas(delta)

	match moment:
		Moment.MARCHE:
			_agir_en_marche(delta)
		Moment.RUGISSEMENT:
			if _temps_moment >= DUREE_RUGISSEMENT:
				_reprendre_la_marche()
		Moment.A_GENOUX:
			if not _se_releve and _temps_moment >= _duree_a_genoux - duree_pour_se_relever \
					and _animation.has_animation(&"genoux_lever"):
				_se_releve = true
				_rejouer(&"genoux_lever")
			if _temps_moment >= _duree_a_genoux:
				_reprendre_la_marche()

	# Le chrono des attaques : quand il tombe à zéro, la recette en pause reprend.
	if _chrono > 0.0:
		_chrono -= delta
		if _chrono <= 0.0:
			chrono_fini.emit()


func _agir_en_marche(delta: float) -> void:
	if not is_instance_valid(cible):
		cible = get_tree().get_first_node_in_group(&"heros") as Node3D
	if cible == null or cible.get("est_mort") == true:
		_jouer(&"repos")  # Le héros est à terre : il attend.
		_deplacement.arreter()
		return

	var vers_heros: Vector3 = _a_plat(cible.global_position - global_position)
	var distance: float = vers_heros.length()

	_pause -= delta
	if _pause <= 0.0:
		var attaque: StringName = _choisir_attaque(distance)
		if attaque != &"":
			_lancer_attaque(attaque)
			return

	# Il avance comme un corps lourd : il prend de l'élan, tourne large en
	# courant, et freine assez tôt pour s'arrêter devant le héros.
	_temps_avant_chemin -= delta
	var allure: float = vitesse * (facteur_de_course if distance > DISTANCE_DE_COURSE else 1.0)
	allure = minf(allure, DeplacementAnime.vitesse_pour_s_arreter_dans(distance - distance_d_arret))
	var direction: Vector3 = _direction_vers(cible.global_position) if distance > distance_d_arret else vers_heros
	vitesse_voulue += _deplacement.conduire(self, direction, allure, delta)


# Tire une attaque au sort parmi celles qui sont possibles, sauf la dernière.
func _choisir_attaque(distance: float) -> StringName:
	var possibles: Array[StringName] = _attaques_possibles(distance)
	possibles.erase(_derniere_attaque)
	if possibles.is_empty():
		return &""
	return possibles.pick_random()


# Lance la recette d'une attaque, et décide de la suite quand elle est finie.
func _lancer_attaque(nom: StringName) -> void:
	_changer_moment(Moment.ATTAQUE)
	_derniere_attaque = nom
	var numero: int = _numero_action
	await call(nom)
	if numero != _numero_action:
		return  # L'attaque a été coupée : la suite est déjà décidée ailleurs.
	_elan = Vector3.ZERO
	_attaques_depuis_repos += 1
	if s_essouffle and _attaques_depuis_repos >= ATTAQUES_AVANT_FATIGUE:
		_demande_a_genoux = DUREE_FATIGUE  # Essoufflé : c'est le moment de frapper.
	else:
		_reprendre_la_marche()


func _reprendre_la_marche() -> void:
	_changer_moment(Moment.MARCHE)
	_deplacement.arreter()  # Il repart de l'arrêt, sans élan.
	_pause = PAUSE_PHASE_1 if phase == 1 else PAUSE_PHASE_2


func _changer_moment(nouveau: Moment) -> void:
	moment = nouveau
	_temps_moment = 0.0


# Mort, changement de phase, mise à genoux : dans cet ordre de priorité.
# Le changement de phase attend qu'il ait fini son coup (ou de se relever) :
# le couper au milieu d'un geste le faisait sauter d'une pose à l'autre.
func _traiter_les_demandes() -> void:
	var peut_changer_de_phase: bool = moment == Moment.MARCHE
	if _demande_mort:
		_demande_mort = false
		_demande_phase = false
		_demande_a_genoux = 0.0
		_interrompre()
		_changer_moment(Moment.MORT)
		_rejouer(&"mort")
	elif _demande_phase and peut_changer_de_phase:
		_demande_phase = false
		_demande_a_genoux = 0.0
		_interrompre()
		phase = 2
		vitesse *= VITESSE_PHASE_2
		_attaques_depuis_repos = 0
		_changer_moment(Moment.RUGISSEMENT)
		_rejouer(&"rugissement", FONDU_RUGISSEMENT)
		Rythme.ralentir(RALENTI_PHASE)
		Rythme.secouer(SECOUSSE_RUGISSEMENT)
		_creer_impact(COULEUR_RAGE, ETINCELLES_MORT)
		Evenements.boss_vie_changee.emit(points_de_vie, points_de_vie_max, phase)
	elif _demande_a_genoux > 0.0:
		_duree_a_genoux = maxf(_demande_a_genoux, duree_a_genoux_minimale)
		_demande_a_genoux = 0.0
		_attaques_depuis_repos = 0
		_interrompre()
		_changer_moment(Moment.A_GENOUX)
		_se_releve = false
		if _animation.has_animation(&"genoux_chute"):
			_rejouer(&"genoux_chute")
			_animation.queue(&"genoux")
		else:
			_jouer(&"genoux")


# Coupe l'action en cours et range tout ce qu'elle avait sorti.
func _interrompre() -> void:
	_numero_action += 1
	_chrono = 0.0
	_elan = Vector3.ZERO
	_pas_longueur = 0.0
	_est_en_annonce = false
	_alerte.visible = false
	if _fondu_modele != null:
		_fondu_modele.kill()
	_modele.position = Vector3.ZERO
	_modele.scale = Vector3.ONE
	for zone: ZoneDanger in _zones:
		if is_instance_valid(zone):
			zone.queue_free()
	_zones.clear()


# --- À réécrire dans chaque boss -------------------------------------------

## Le nom des attaques qu'il peut lancer maintenant, selon sa phase et la
## distance du héros. Chaque nom est celui d'une fonction du boss.
func _attaques_possibles(_distance: float) -> Array[StringName]:
	return []


# --- Réactions aux coups reçus (appelées par Ennemi) -----------------------

func _quand_blesse(_coup: Coup) -> void:
	_temps_flash = DUREE_FLASH
	Evenements.boss_vie_changee.emit(points_de_vie, points_de_vie_max, phase)
	if phase == 1 and points_de_vie > 0 and points_de_vie <= points_de_vie_max * SEUIL_PHASE_2:
		_demande_phase = true


## Le boss a sa propre fin (à genoux) : son corps ne tombe pas.
func _tombe_en_corps_inerte() -> bool:
	return false


func _quand_mort(_coup: Coup) -> void:
	etat = Etat.MORTE
	_demande_mort = true
	# Plus personne ne peut le toucher, mais son corps reste là, à genoux.
	collision_layer = 0
	remove_from_group(&"ennemis")
	Partie.points_de_competence += POINTS_DE_COMPETENCE
	Rythme.ralentir(RALENTI_MORT)
	Rythme.secouer(SECOUSSE_MORT)
	_creer_impact(COULEUR_DISPARITION, ETINCELLES_MORT)
	Evenements.ennemi_tue.emit(self)   # L'expérience (voir `Partie`).
	Evenements.boss_vaincu.emit()


# --- Outils pour écrire une attaque ----------------------------------------

## Met la recette en pause pendant `duree` secondes. Répond faux si l'attaque
## a été coupée pendant l'attente : il faut alors abandonner (`return`).
func _attendre(duree: float) -> bool:
	var numero: int = _numero_action
	_chrono = maxf(duree, 0.0001)
	await chrono_fini
	return numero == _numero_action


## Un pas en avant pendant un geste : il avance de `longueur` mètres entre les
## instants `debut` et `fin` (en secondes, comptées à partir de maintenant),
## en partant et en s'arrêtant en douceur. C'est la même courbe que dans le
## geste : ses pieds ne glissent pas sur le sol.
func _faire_un_pas(longueur: float, debut: float, fin: float) -> void:
	_pas_longueur = longueur
	_pas_debut = debut
	_pas_fin = fin
	_pas_temps = 0.0


# La vitesse que le pas en cours lui donne pendant cette image.
func _vitesse_du_pas(delta: float) -> Vector3:
	if _pas_longueur == 0.0 or delta <= 0.0:
		return Vector3.ZERO
	var avant: float = smoothstep(_pas_debut, _pas_fin, _pas_temps)
	_pas_temps += delta
	var apres: float = smoothstep(_pas_debut, _pas_fin, _pas_temps)
	var avance: float = _pas_longueur * (apres - avant)
	if _pas_temps >= _pas_fin:
		_pas_longueur = 0.0
	return direction_regard() * avance / delta


## Attend une seule image (pour une attaque qui fait quelque chose à chaque image).
func _image_suivante() -> bool:
	return await _attendre(0.0)


## Comme `_attendre`, mais pendant un avertissement : un éclat brille sur son
## épée et il rougit à peine (en plus de la zone au sol). C'est le moment de
## contrer, d'esquiver ou de sortir de la zone.
func _annonce(duree: float) -> bool:
	_est_en_annonce = true
	var numero: int = _numero_action
	get_tree().create_timer(duree * MOMENT_DE_L_ECLAT, false).timeout.connect(func() -> void:
		if numero == _numero_action and _est_en_annonce:
			faire_briller_l_arme(TAILLE_DE_L_ECLAT))
	var est_valide: bool = await _attendre(duree)
	if est_valide:
		_est_en_annonce = false
	return est_valide


## La durée d'un avertissement, raccourcie en phase 2.
func _duree_annonce(duree: float) -> float:
	return duree if phase == 1 else duree * ANNONCE_PHASE_2


## Il fait face au héros, d'un coup. Ensuite il ne tourne plus : on peut
## passer dans son dos pendant l'avertissement.
func _viser_le_heros() -> void:
	if is_instance_valid(cible):
		_tourner_vers(_a_plat(cible.global_position - global_position), 1.0)


## Dessine la zone rouge d'un cône devant lui.
func _annoncer_cone(portee: float, ouverture: float, duree: float) -> void:
	_poser_zone(global_position).montrer_cone(portee, ouverture, duree)


## Dessine la zone rouge d'un cercle autour de `centre`.
func _annoncer_cercle(centre: Vector3, rayon: float, duree: float) -> void:
	_poser_zone(centre).montrer_cercle(rayon, duree)


## Dessine la zone rouge d'un couloir devant lui.
func _annoncer_ligne(longueur: float, demi_largeur: float, duree: float) -> void:
	_poser_zone(global_position).montrer_ligne(longueur, demi_largeur, duree)


## Le coup dans un cône devant lui. `multiplicateur` : ×1, ×1,5... de ses dégâts.
func _frapper_cone(portee: float, ouverture: float, multiplicateur: float) -> void:
	_montrer_trace(portee, ouverture)
	Rythme.secouer(SECOUSSE_COUP)
	_donner_coup(ZonesTouche.cone(get_world_3d(), global_position, direction_regard(),
			portee, ouverture, ZonesTouche.MASQUE_HEROS), multiplicateur)


## Le coup tout autour de lui. `est_imparable` : la garde n'y peut rien.
func _frapper_cercle(rayon: float, multiplicateur: float, est_imparable: bool = false) -> void:
	_montrer_trace(rayon, -1.0, ANNEAU_DEBUT)
	Rythme.secouer(SECOUSSE_COUP * 2.0)
	_donner_coup(ZonesTouche.cercle(get_world_3d(), global_position, rayon,
			ZonesTouche.MASQUE_HEROS), multiplicateur, est_imparable)


## Envoie la fiche du coup à chaque cible de la liste.
func _donner_coup(cibles: Array[Node3D], multiplicateur: float, est_imparable: bool = false) -> void:
	for touche: Node3D in cibles:
		if not touche.has_method("recevoir_coup"):
			continue
		var coup: Coup = Coup.new()
		coup.degats = maxi(1, roundi(degats * multiplicateur))
		coup.direction = _a_plat(touche.global_position - global_position).normalized()
		if coup.direction.is_zero_approx():
			coup.direction = direction_regard()
		coup.force_recul = recul_du_coup
		coup.est_imparable = est_imparable
		coup.attaquant = self
		coup.nom = nom_du_coup(_derniere_attaque)
		var vie_avant: Variant = touche.get("points_de_vie")
		touche.recevoir_coup(coup)
		# Le coup a vraiment blessé (ni paré, ni esquivé) : arrêt sur image.
		if vie_avant is int and touche.get("points_de_vie") < vie_avant:
			GelDeCoup.figer([self, touche], ARRET_IMAGE_COUP)


## Joue une animation depuis son début, même si elle joue déjà.
## Joue une animation depuis son début, en fondu depuis la pose en cours.
## (Avant, `stop()` effaçait la pose d'avant : le fondu ne servait à rien et
## le boss sautait d'une pose à l'autre.)
func _rejouer(nom: StringName, fondu: float = FONDU_BOSS) -> void:
	_animation.speed_scale = 1.0
	if _animation.current_animation == nom:
		_animation.seek(0.0, true)
	else:
		_animation.play(nom, fondu)


## Joue une animation accélérée ou ralentie pour qu'elle dure pile `duree`.
func _jouer_pendant(nom: StringName, duree: float) -> void:
	_rejouer(nom)
	_animation.speed_scale = _animation.get_animation(nom).length / maxf(0.05, duree)


## Fait grossir ou rétrécir le modèle en douceur (portail, téléportation).
func _fondre_modele(taille: Vector3, duree: float) -> void:
	if _fondu_modele != null:
		_fondu_modele.kill()
	_fondu_modele = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fondu_modele.tween_property(_modele, "scale", taille, duree)


## Le point où l'on peut marcher le plus proche de `point` (pour ne pas
## retomber dans un mur après un saut ou une téléportation).
func _point_praticable(point: Vector3) -> Vector3:
	var carte: RID = _navigation.get_navigation_map()
	if NavigationServer3D.map_get_regions(carte).is_empty():
		return point  # Pas de carte des chemins dans cette zone.
	var proche: Vector3 = NavigationServer3D.map_get_closest_point(carte, point)
	if proche.distance_to(point) > 40.0:
		return point
	return Vector3(proche.x, global_position.y, proche.z)


# --- Privé -----------------------------------------------------------------

func _poser_zone(centre: Vector3) -> ZoneDanger:
	var zone: ZoneDanger = SCENE_ZONE_DANGER.instantiate()
	add_child(zone)
	zone.global_transform = Transform3D(Basis.looking_at(direction_regard(), Vector3.UP),
			Vector3(centre.x, global_position.y, centre.z))
	_zones.append(zone)
	return zone


func _montrer_phrase() -> void:
	if phrase == "":
		return
	var etiquette: Label3D = Label3D.new()
	etiquette.text = "« %s »" % phrase
	etiquette.pixel_size = 0.012
	etiquette.font_size = 64
	etiquette.outline_size = 18
	etiquette.modulate = Color(1.0, 0.85, 1.0)
	etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiquette.no_depth_test = true
	etiquette.position = Vector3.UP * HAUTEUR_PHRASE
	add_child(etiquette)
	var effacement: Tween = etiquette.create_tween()
	effacement.tween_interval(DUREE_PHRASE + DUREE_RUGISSEMENT * 0.5)
	effacement.tween_property(etiquette, "modulate:a", 0.0, 0.4)
	effacement.tween_callback(etiquette.queue_free)


func _couleur_du_voile() -> Color:
	if _temps_flash > 0.0:
		return COULEUR_FLASH_BOSS
	if _est_en_annonce:
		return Color(COULEUR_ALERTE, OPACITE_PREPARATION * 0.5)   # sa zone au sol prévient déjà
	if phase >= 2 and moment != Moment.MORT:
		return Color(COULEUR_RAGE, OPACITE_RAGE)  # En rage, il reste teinté de rouge.
	return Color(1.0, 1.0, 1.0, 0.0)


# À chaque image : le boss s'efface s'il cache la vue de la caméra.
func _process(delta: float) -> void:
	super(delta)  # Fait d'abord le `_process` de Creature (le voile de couleur).
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var ecart: float = _a_plat(camera.global_position - global_position).length()
	var cible: float = TRANSPARENCE_PRES_CAMERA if ecart < rayon + MARGE_CAMERA else 0.0
	if is_equal_approx(cible, _transparence):
		return
	_transparence = move_toward(_transparence, cible, VITESSE_TRANSPARENCE * delta)
	for maillage: MeshInstance3D in _modele.find_children("*", "MeshInstance3D", true, false):
		maillage.transparency = _transparence
