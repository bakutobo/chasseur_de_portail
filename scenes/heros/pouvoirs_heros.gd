extends Node
class_name PouvoirsHeros
## PouvoirsHeros : les pouvoirs que le héros tient du fruit qu'il a mangé.
##
## Le héros ne porte qu'UN fruit à la fois : manger un autre fruit remplace le
## précédent. Chaque fruit donne quatre choses :
##   - un PASSIF, toujours actif tant qu'on a le fruit ;
##   - un POUVOIR (touche R, manette RB), puis il faut attendre sa recharge ;
##   - une COMPÉTENCE (touche A, manette LB), avec sa propre recharge ;
##   - un ULTIME (touche V, manette gâchette droite), quand la jauge est pleine.
##     La jauge se remplit en frappant et en parant.
##
## Les six fruits (inventés pour ce jeu) :
##   - Fruit du Seuil (bleu) : Pas de faille, Passage, Ancre, Effondrement ;
##   - Fruit d'Écho (or) : Réplique, Résonance, Double, Glas ;
##   - Fruit de Ronce (cramoisi) : Sève volée, Branche vorace, Étreinte, Forêt vivante ;
##   - Fruit de Braise (orange brûlé) : Embrasement, Lame ardente, Ruée, Brasier ;
##   - Fruit du Serment (argent pâle) : Riposte, Rempart, Charge, Jugement ;
##   - Fruit de Givre (bleu glacier) : Engelure, Lance de glace, Muraille, Grand Froid.
## Ce que fait chacun est expliqué en haut de son script, dans `pouvoirs/`.
##
## Ce script-ci ne fait que le commun : lire les touches, compter les
## recharges, remplir la jauge, savoir ce qui est débloqué. Le reste est dans
## le script du fruit (voir `pouvoirs/pouvoir_fruit.gd`).
##
## Pour ajouter un fruit : une fiche dans FRUITS, un script dans `pouvoirs/`
## (copier un des autres), une ligne dans SCRIPTS, et un modèle dans
## `assets/modeles/objets/`.

## La carte d'identité de chaque fruit. `recharge` : secondes entre deux usages
## du pouvoir (R) ; `recharge_competence` : pareil pour la compétence (A).
const FRUITS: Dictionary = {
	"seuil": {"nom": "Fruit du Seuil", "couleur": Color("5fc8ff"),
			"passif": "Pas de faille", "pouvoir": "Passage", "competence": "Ancre",
			"ultime": "Effondrement", "recharge": 5.0, "recharge_competence": 8.0},
	"echo": {"nom": "Fruit d'Écho", "couleur": Color("e8d38a"),
			"passif": "Réplique", "pouvoir": "Résonance", "competence": "Double",
			"ultime": "Glas", "recharge": 16.0, "recharge_competence": 12.0},
	"ronce": {"nom": "Fruit de Ronce", "couleur": Color("c4283f"),
			"passif": "Sève volée", "pouvoir": "Branche vorace", "competence": "Étreinte",
			"ultime": "Forêt vivante", "recharge": 8.0, "recharge_competence": 8.0},
	"braise": {"nom": "Fruit de Braise", "couleur": Color("e8622a"),
			"passif": "Embrasement", "pouvoir": "Lame ardente", "competence": "Ruée",
			"ultime": "Brasier", "recharge": 16.0, "recharge_competence": 7.0},
	"serment": {"nom": "Fruit du Serment", "couleur": Color("c9d6e6"),
			"passif": "Riposte", "pouvoir": "Rempart", "competence": "Charge",
			"ultime": "Jugement", "recharge": 15.0, "recharge_competence": 8.0},
	"givre": {"nom": "Fruit de Givre", "couleur": Color("7fe3e6"),
			"passif": "Engelure", "pouvoir": "Lance de glace", "competence": "Muraille",
			"ultime": "Grand Froid", "recharge": 8.0, "recharge_competence": 9.0},
}
const SCRIPTS: Dictionary = {
	"seuil": preload("res://scenes/heros/pouvoirs/fruit_seuil.gd"),
	"echo": preload("res://scenes/heros/pouvoirs/fruit_echo.gd"),
	"ronce": preload("res://scenes/heros/pouvoirs/fruit_ronce.gd"),
	"braise": preload("res://scenes/heros/pouvoirs/fruit_braise.gd"),
	"serment": preload("res://scenes/heros/pouvoirs/fruit_serment.gd"),
	"givre": preload("res://scenes/heros/pouvoirs/fruit_givre.gd"),
}

## Les emplacements de la barre de compétences (voir `ui/barre_competences/`).
const CASE_POUVOIR: int = 0
const CASE_COMPETENCE: int = 1
const CASE_ULTIME: int = 2

## La jauge de l'ultime : ce qu'il faut, ce que rapporte chaque point de
## dégâts d'un coup normal, et ce que rapporte une parade (un contre).
const JAUGE_MAX: float = 100.0
const JAUGE_PAR_DEGAT: float = 5.0
const JAUGE_PAR_CONTRE: float = 25.0

## LA MAÎTRISE. Plus tard, il faudra mériter la compétence et l'ultime :
##   - la compétence (A) après avoir vaincu quelques ennemis avec ce fruit ;
##   - l'ultime (V) après avoir vaincu un premier boss avec ce fruit.
## Pour tester, tout est débloqué tant que ce réglage est vrai.
const MODE_TEST_TOUT_DEBLOQUE: bool = true
const VICTOIRES_POUR_LA_COMPETENCE: int = 15

## Les touches, si `project.godot` ne les a pas (voir `_ajouter_les_touches`).
const TOUCHE_COMPETENCE: Key = KEY_Q          # La touche A d'un clavier AZERTY.
const BOUTON_COMPETENCE: JoyButton = JOY_BUTTON_LEFT_SHOULDER
const TOUCHE_ULTIME: Key = KEY_V
const AXE_ULTIME: JoyAxis = JOY_AXIS_TRIGGER_RIGHT

## La lueur qui entoure le héros quand un pouvoir est chargé.
const FORCE_LUEUR: float = 1.6

## Le fruit mangé : une des clés de FRUITS, ou "" (aucun).
var fruit: String = ""
## De 0 à JAUGE_MAX. Pleine, l'ultime est prêt.
var jauge: float = 0.0
## Combien d'ennemis vaincus avec chaque fruit, et s'il a déjà battu un boss.
var victoires: Dictionary = {}
var boss_vaincus: Dictionary = {}
## Vrai pendant qu'un pouvoir frappe : ses coups ne remplissent pas la jauge
## et ne réveillent pas les passifs (sinon un écho ferait un écho, etc.).
var est_un_coup_de_pouvoir: bool = false

var _effet: PouvoirFruit = null
var _recharge: float = 0.0
var _recharge_competence: float = 0.0
var _lueur: OmniLight3D = null
var _lueur_voulue: float = 0.0

@onready var _heros: Heros = get_parent() as Heros


func _ready() -> void:
	_ajouter_les_touches()
	Evenements.coup_porte.connect(_on_coup_porte)
	Evenements.contre_reussi.connect(_on_contre_reussi)
	Evenements.ennemi_tue.connect(_on_ennemi_tue)
	Evenements.boss_vaincu.connect(_on_boss_vaincu)
	Evenements.heros_mort.connect(_on_heros_mort)
	_heros.esquive_commencee.connect(_on_esquive_commencee)
	# Une lueur accrochée au héros : elle s'allume quand un pouvoir est chargé.
	_lueur = OmniLight3D.new()
	_lueur.position = Vector3(0.0, 1.2, 0.0)
	_lueur.omni_range = 4.0
	_lueur.light_energy = 0.0
	_heros.add_child.call_deferred(_lueur)


func _input(evenement: InputEvent) -> void:
	if evenement.is_echo():
		return
	if evenement.is_action_pressed("pouvoir"):
		utiliser()
	elif evenement.is_action_pressed("competence"):
		utiliser_competence()
	elif evenement.is_action_pressed("ultime"):
		utiliser_ultime()


func _physics_process(delta: float) -> void:
	_recharge = maxf(0.0, _recharge - delta)
	_recharge_competence = maxf(0.0, _recharge_competence - delta)
	_lueur.light_energy = move_toward(_lueur.light_energy, _lueur_voulue, 4.0 * delta)


## Le héros mange un fruit : il gagne ses pouvoirs (et perd les anciens).
func manger(nom: String) -> void:
	if not FRUITS.has(nom):
		push_warning("Fruit inconnu : « %s »." % nom)
		return
	if _effet != null:
		_effet.finir()
	fruit = nom
	_recharge = 0.0
	_recharge_competence = 0.0
	_lueur_voulue = 0.0
	_lueur.light_color = FRUITS[nom]["couleur"]
	_effet = (SCRIPTS[nom] as GDScript).new() as PouvoirFruit
	_effet.name = "Fruit"
	add_child(_effet)
	_effet.commencer(_heros, self, FRUITS[nom]["couleur"])
	Evenements.pouvoir_change.emit(nom)
	Evenements.jauge_ultime_changee.emit(jauge, JAUGE_MAX)


## Le temps qu'il reste avant de pouvoir relancer le pouvoir (0 = prêt).
func recharge_restante() -> float:
	return _recharge


## La compétence (A) du fruit actuel est-elle débloquée ?
func competence_debloquee() -> bool:
	return MODE_TEST_TOUT_DEBLOQUE or victoires.get(fruit, 0) >= VICTOIRES_POUR_LA_COMPETENCE


## L'ultime (V) du fruit actuel est-il débloqué ?
func ultime_debloque() -> bool:
	return MODE_TEST_TOUT_DEBLOQUE or boss_vaincus.get(fruit, false)


## La touche R : le pouvoir, s'il y en a un et s'il est prêt.
func utiliser() -> void:
	if _effet == null or not _heros.peut_agir():
		return
	# Certains pouvoirs ont une suite : un deuxième R pendant qu'ils durent.
	if _effet.enchainer_le_pouvoir() or _recharge > 0.0:
		return
	_effet.lancer_pouvoir()
	_recharge = FRUITS[fruit]["recharge"]
	Evenements.competence_utilisee.emit(CASE_POUVOIR, _recharge)


## La touche A : la compétence. Elle ne se recharge que si elle a servi
## (poser l'ancre du Seuil, par exemple, ne coûte rien).
func utiliser_competence() -> void:
	if _effet == null or _recharge_competence > 0.0 or not competence_debloquee():
		return
	if _heros.est_mort:
		return
	if _effet.lancer_competence():
		recharger_la_competence()


## La compétence a servi : elle se recharge. Un fruit l'appelle lui-même quand
## elle dure (l'Étreinte de la Ronce).
func recharger_la_competence() -> void:
	_recharge_competence = FRUITS[fruit]["recharge_competence"]
	Evenements.competence_utilisee.emit(CASE_COMPETENCE, _recharge_competence)


## La touche V : l'ultime, si la jauge est pleine.
func utiliser_ultime() -> void:
	if _effet == null or jauge < JAUGE_MAX or not ultime_debloque() or not _heros.peut_agir():
		return
	jauge = 0.0
	Evenements.jauge_ultime_changee.emit(jauge, JAUGE_MAX)
	Evenements.competence_utilisee.emit(CASE_ULTIME, 0.0)
	_effet.lancer_ultime()


## Remplit la jauge (pour les essais, ou un objet qui la recharge).
func remplir_la_jauge(quantite: float = JAUGE_MAX) -> void:
	jauge = minf(JAUGE_MAX, jauge + quantite)
	Evenements.jauge_ultime_changee.emit(jauge, JAUGE_MAX)


## Allume (ou éteint) la lueur du héros, à la couleur du fruit.
func allumer_la_lueur(est_allumee: bool) -> void:
	_lueur_voulue = FORCE_LUEUR if est_allumee else 0.0


## Un pouvoir frappe un ennemi. Toutes les touches des pouvoirs passent par
## ici : la fiche est remplie, envoyée, et le jeu est prévenu (chiffres, sons).
func frapper(ennemi: Ennemi, degats: int, direction: Vector3 = Vector3.ZERO,
		force_recul: float = 0.0, etourdissement: float = 0.0,
		hauteur_projection: float = 0.0, duree_projection: float = 0.0) -> Coup:
	if ennemi == null or ennemi.est_mort or ennemi.est_absente:
		return null
	var coup: Coup = Coup.new()
	coup.degats = maxi(1, degats)
	coup.direction = direction
	coup.force_recul = force_recul
	coup.etourdissement = etourdissement
	coup.hauteur_projection = hauteur_projection
	coup.duree_projection = duree_projection
	coup.attaquant = _heros.combat()
	est_un_coup_de_pouvoir = true
	ennemi.recevoir_coup(coup)
	Evenements.coup_porte.emit(coup, ennemi)
	est_un_coup_de_pouvoir = false
	return coup


# --- Ce que le jeu annonce ----------------------------------------------------

func _on_coup_porte(coup: Coup, cible: Node3D) -> void:
	if est_un_coup_de_pouvoir or coup.est_sans_reaction or coup.attaquant != _heros.combat():
		return
	var ennemi: Ennemi = cible as Ennemi
	if _effet == null or ennemi == null:
		return
	if ultime_debloque():
		remplir_la_jauge(coup.degats * JAUGE_PAR_DEGAT)
	_effet._quand_le_heros_frappe(coup, ennemi)


func _on_contre_reussi(attaquant: Node3D) -> void:
	if _effet == null:
		return
	if ultime_debloque():
		remplir_la_jauge(JAUGE_PAR_CONTRE)
	_effet._quand_le_heros_pare(attaquant)


func _on_heros_mort() -> void:
	if _effet != null:
		_effet._quand_le_heros_tombe()


func _on_esquive_commencee() -> void:
	if _effet != null:
		_effet._quand_le_heros_esquive()


func _on_ennemi_tue(_ennemi: Ennemi) -> void:
	if fruit != "":
		victoires[fruit] = victoires.get(fruit, 0) + 1


func _on_boss_vaincu() -> void:
	if fruit != "":
		boss_vaincus[fruit] = true


# Les touches A et V sont réglées dans Projet > Paramètres du projet > Contrôles
# (actions `competence` et `ultime`). Si elles n'y sont pas (un project.godot
# plus ancien), on les ajoute ici pour que le jeu marche quand même.
func _ajouter_les_touches() -> void:
	if not InputMap.has_action("competence"):
		InputMap.add_action("competence")
		var touche := InputEventKey.new()
		touche.physical_keycode = TOUCHE_COMPETENCE
		InputMap.action_add_event("competence", touche)
		var bouton := InputEventJoypadButton.new()
		bouton.button_index = BOUTON_COMPETENCE
		InputMap.action_add_event("competence", bouton)
	if not InputMap.has_action("ultime"):
		InputMap.add_action("ultime")
		var touche := InputEventKey.new()
		touche.physical_keycode = TOUCHE_ULTIME
		InputMap.action_add_event("ultime", touche)
		var gachette := InputEventJoypadMotion.new()
		gachette.axis = AXE_ULTIME
		gachette.axis_value = 1.0
		InputMap.action_add_event("ultime", gachette)
