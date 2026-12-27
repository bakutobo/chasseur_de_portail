extends Node
## EssaiConseils : l'écran de défaite donne un conseil par coup (`NomsDesCoups`).
## Cet outil vérifie que ces conseils sont VRAIS.
##
##     godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://scenes/outils/essai_conseils/essai_conseils.tscn
##
## Pour chaque coup : le héros reste planté devant (il doit être touché, sinon
## l'essai ne prouve rien), puis il suit le conseil, avec les vraies commandes et
## le temps de réaction d'un joueur (il ne doit rien perdre). Les boss sont
## essayés dans leurs deux phases : la seconde prévient moins longtemps.
##
## `-- --seulement=Contremaitre` : seulement les coups dont le nom commence ainsi.
## `-- --fois=10` : le nombre d'essais par conseil.
## `-- --action=recule` : essaie cette réaction au lieu de celle du conseil, pour
## chercher ce qui marche vraiment (les réactions sont dans `_agir`).
##
## Le pilier qui arrête la chaîne est essayé par `controle_contremaitre`.
## Le programme répond 1 si un conseil est faux.

const PRINCIPAL: PackedScene = preload("res://scenes/principal/principal.tscn")
const SALLE: String = "res://scenes/zones/salle_test/salle_test.tscn"
const A_ENLEVER: Array[String] = ["Mannequins", "PortailArene", "PortailDonjon", "Fruits"]
const ENNEMIS: String = "res://scenes/ennemis/"

## Le temps que met un joueur à réagir, en secondes : du plus vif au plus lent.
const REACTION_MIN: float = 0.25
const REACTION_MAX: float = 0.45
const DUREE_MAX: float = 14.0
## Le temps laissé à ce qui vole encore quand l'attaque est finie.
const APRES_L_ATTAQUE: float = 1.6
## Une parade ou une roulade se lance quand le projectile est à ce temps du héros.
const AVANT_LE_PROJECTILE: float = 0.16

## [nom du coup, scène, distance de départ, ce que fait le héros, phases du boss]
const CAS: Array[Array] = [
	["Rodeur", "rodeur/rodeur", 5.0, "roule_de_cote", [0]],
	["OmbreRapide", "ombre_rapide/ombre_rapide", 6.0, "bouclier_d_avance", [0]],
	["Colosse", "colosse/colosse", 6.0, "recule", [0]],
	["GardeMaudite", "garde_maudite/garde_maudite", 5.0, "recule", [0]],
	["Piocheur", "piocheur/piocheur", 4.0, "cote", [0]],
	["PorteLanterne", "porte_lanterne/porte_lanterne", 2.4, "recule", [0]],
	["MageNeant/boule", "mage_neant/mage_neant", 8.0, "parade", [0]],
	["MageNeant/rafale", "mage_neant/mage_neant", 8.0, "bouclier", [0]],
	["MageNeant/rafale", "mage_neant/mage_neant", 8.0, "roule_au_travers", [0]],
	["MageNeant/pilier", "mage_neant/mage_neant", 8.0, "cote", [0]],
	["ChevalierNeant/balayage", "chevalier_neant/chevalier_neant", 2.6, "bouclier", [1, 2]],
	["ChevalierNeant/combo", "chevalier_neant/chevalier_neant", 2.6, "bouclier", [1, 2]],
	["ChevalierNeant/charge", "chevalier_neant/chevalier_neant", 8.0, "roule_de_cote", [1, 2]],
	["ChevalierNeant/teleportation", "chevalier_neant/chevalier_neant", 6.0, "se_retourne", [2]],
	["ChevalierNeant/teleportation", "chevalier_neant/chevalier_neant", 6.0, "roule_loin", [2]],
	["ChevalierNeant/ondes_de_lame", "chevalier_neant/chevalier_neant", 8.0, "parade", [2]],
	["ChevalierNeant/saut_ecrasant", "chevalier_neant/chevalier_neant", 7.0, "court_loin", [2]],
	["Contremaitre/coup_de_masse", "contremaitre/contremaitre", 3.7, "recule", [1, 2]],
	["Contremaitre/balayage", "contremaitre/contremaitre", 3.0, "recule", [1, 2]],
	["Contremaitre/lancer_chaine", "contremaitre/contremaitre", 9.0, "bouclier", [1, 2]],
	["Semeur/ronces", "semeur/semeur", 8.0, "sort_des_cercles", [0]],
	["Jardinier/grande_fauche", "jardinier/jardinier", 4.0, "bouclier", [1, 2]],
	["Jardinier/abattre", "jardinier/jardinier", 4.5, "cote", [1, 2]],
	["Jardinier/moisson", "jardinier/jardinier", 4.0, "bouclier_puis_roulade", [2]],
	["Jardinier/semer", "jardinier/jardinier", 9.0, "cote", [1]],
	["Jardinier/semer", "jardinier/jardinier", 9.0, "sort_des_cercles", [1, 2]],
]

var _heros: Heros
var _zone: Node3D
var _echecs: int = 0
var _blessures: Array[StringName] = []
var _parades: int = 0
var _reaction: float = 0.0
var _depuis_le_coup_droit: float = 0.0
var _appuyees: Array[StringName] = []


func _ready() -> void:
	Heros.renait_tout_seul = true
	seed(7)
	var seulement: String = ""
	var fois: int = 8
	var action: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--seulement="):
			seulement = argument.get_slice("=", 1)
		if argument.begins_with("--fois="):
			fois = int(argument.get_slice("=", 1))
		if argument.begins_with("--action="):
			action = argument.get_slice("=", 1)
	add_child(PRINCIPAL.instantiate())
	await _patienter(2.0)
	Partie.changer_zone(SALLE)
	await _patienter(2.0)
	_zone = Partie.zone_actuelle
	for nom: String in A_ENLEVER:
		if _zone.has_node(nom):
			_zone.get_node(nom).queue_free()
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	Evenements.heros_blesse.connect(func(coup: Coup) -> void: _blessures.append(coup.nom))
	Evenements.contre_reussi.connect(func(_attaquant: Node3D) -> void: _parades += 1)
	for cas: Array in CAS:
		if not (cas[0] as String).begins_with(seulement):
			continue
		var essai: Array = cas.duplicate()
		if action != "":
			essai[3] = action
		for phase: int in essai[4]:
			await _essayer(essai, phase, fois)
	print("[conseils] fini : ", "TOUT EST BON" if _echecs == 0 else "%d CONSEIL(S) FAUX" % _echecs)
	get_tree().quit(1 if _echecs > 0 else 0)


# Les ralentis durent de vraies secondes : ici ils ne finiraient jamais.
func _process(_delta: float) -> void:
	Rythme.set("_temps_ralenti", 0.0)


func _essayer(cas: Array, phase: int, fois: int) -> void:
	var temoins: int = 0
	for _i: int in 2:
		if await _un_coup(cas, phase, "rien", 0.0):
			temoins += 1
	var touches: int = 0
	var lents: Array[String] = []
	for i: int in fois:
		var reaction: float = lerpf(REACTION_MIN, REACTION_MAX, float(i) / maxf(1.0, fois - 1))
		if await _un_coup(cas, phase, cas[3], reaction):
			touches += 1
			lents.append("%.2f" % reaction)
	var est_bon: bool = temoins == 2 and touches == 0
	if not est_bon:
		_echecs += 1
	print("[conseils] %s %s%s, « %s » : planté devant, touché %d fois sur 2 ; en suivant le conseil, %d sur %d%s%s" % [
			"bon  " if est_bon else "FAUX ", cas[0], " (phase %d)" % phase if phase > 0 else "", cas[3], temoins,
			touches, fois, " (réactions : %s s)" % ", ".join(lents) if touches > 0 else "",
			", %d parades" % _parades if cas[3] == "parade" else ""])
	_parades = 0


# Un seul coup, du début à la fin. Répond vrai si le héros a été touché.
func _un_coup(cas: Array, phase: int, action: String, reaction: float) -> bool:
	_reaction = reaction
	var chemin: String = ENNEMIS + cas[1] + ".tscn"
	var ennemi: Creature = (load(chemin) as PackedScene).instantiate() as Creature
	_zone.add_child(ennemi)
	ennemi.global_position = Vector3(0, 0, -3)
	_heros.teleporter(ennemi.global_position + Vector3(0, 0.02, cas[2]), Vector3.FORWARD)
	_heros.soigner(100000)
	var geste: StringName = StringName((cas[0] as String).get_slice("/", 1)) if "/" in cas[0] else &""
	var boss: Boss = ennemi as Boss
	if boss != null:
		boss.attendre_en_coulisse()
		boss.cible = _heros
		boss.phase = phase
		await _patienter(1.0)
		_blessures.clear()
		boss.call(&"_lancer_attaque", geste)
	else:
		_blessures.clear()
	var a_commence: bool = boss != null
	var temps: float = 0.0
	var total: float = 0.0
	var fin: float = 0.0
	while total < DUREE_MAX and fin < APRES_L_ATTAQUE:
		await get_tree().physics_frame
		var pas: float = get_physics_process_delta_time()
		total += pas
		if not a_commence:
			a_commence = ennemi.etat == Creature.Etat.PREPARATION
			if a_commence and geste != &"":
				ennemi.set("_sort", ["boule", "rafale", "pilier"].find(String(geste)))
			if action == "bouclier_d_avance":
				_tenir(&"contrer", true)   # dès qu'elle approche, sans attendre qu'elle prévienne
			continue
		temps += pas
		var a_fini: bool = boss.moment != Boss.Moment.ATTAQUE if boss != null \
				else ennemi.etat == Creature.Etat.POURSUITE
		if a_fini:
			fin += pas
			ennemi.process_mode = Node.PROCESS_MODE_DISABLED   # pas de deuxième coup
			if boss == null and geste == &"":
				break
		if temps >= reaction and action not in ["rien", "bouclier_d_avance"]:
			_agir(action, ennemi, temps - reaction)
	_lacher_tout()
	ennemi.queue_free()
	for sorte: String in ["BouleNeant", "RonceSemee"]:
		for reste: Node in _zone.find_children("*", sorte, true, false):
			reste.queue_free()
	var touche: bool = not _blessures.is_empty()
	await _patienter(1.2)
	return touche


# --- Ce que fait le héros --------------------------------------------------------

func _agir(action: String, ennemi: Node3D, depuis: float) -> void:
	var vers: Vector3 = ennemi.global_position - _heros.global_position
	vers.y = 0.0
	var loin: float = vers.length()
	vers = vers.normalized()
	var cote: Vector3 = vers.cross(Vector3.UP)
	match action:
		"cote":
			_marcher(cote if depuis < 1.2 else Vector3.ZERO)
		"roule_de_cote":
			_marcher(cote if depuis < 0.7 else Vector3.ZERO)
			_tenir(&"esquiver", depuis > 0.05 and depuis < 0.15)
		"court_loin":
			_tenir(&"sprinter", depuis < 1.5)
			_marcher(-vers if depuis < 1.5 else Vector3.ZERO)
		"court_de_cote":
			_tenir(&"sprinter", depuis < 1.5)
			_marcher(cote if depuis < 1.5 else Vector3.ZERO)
		"recule":
			_marcher(-vers if depuis < 1.2 else Vector3.ZERO)
		"dos":
			# Il tourne autour de lui, assez près, jusque dans son dos.
			var regard: Vector3 = (ennemi as Creature).direction_regard()
			var est_dans_le_dos: bool = (-vers).dot(regard) < -0.6
			var tour: Vector3 = cote + vers * clampf(loin - 2.2, -1.0, 1.0)
			_marcher(Vector3.ZERO if est_dans_le_dos else tour.normalized())
		"bouclier":
			_tenir(&"contrer", true)
		"bouclier_puis_roulade":
			# Le bras ne tient pas le coup droit après les trois fauches : dès que
			# le joueur le voit venir, il baisse le bouclier et roule de côté.
			var geste: AnimationPlayer = ennemi.get("_animation")
			if geste.current_animation_position < Jardinier.ABATTRE_DEBUT:
				_depuis_le_coup_droit = 0.0
			else:
				_depuis_le_coup_droit += get_physics_process_delta_time()
			var le_voit: bool = _depuis_le_coup_droit > _reaction
			_tenir(&"contrer", not le_voit)
			_marcher(cote if le_voit and _depuis_le_coup_droit < _reaction + 0.7 else Vector3.ZERO)
			_tenir(&"esquiver", _depuis_le_coup_droit > _reaction + 0.05 and _depuis_le_coup_droit < _reaction + 0.15)
		"se_retourne":
			# Le boss a disparu 0,35 s, puis il est derrière : on lui fait face, bouclier levé.
			var est_revenu: bool = depuis > 0.35
			_marcher(vers if est_revenu and depuis < 0.5 else Vector3.ZERO)
			_tenir(&"contrer", depuis >= 0.5)
		"roule_loin":
			_marcher(-vers if depuis > 0.35 and depuis < 1.4 else Vector3.ZERO)
			_tenir(&"esquiver", depuis > 0.4 and depuis < 0.5)
		"parade":
			_tenir(&"contrer", _temps_du_projectile() < AVANT_LE_PROJECTILE)
		"sort_des_cercles":
			_marcher(_sortie_des_cercles())
		"roule_au_travers":
			var arrive: bool = _temps_du_projectile() < AVANT_LE_PROJECTILE
			_marcher(vers if arrive or _temps_du_projectile() < 0.3 else Vector3.ZERO)
			_tenir(&"esquiver", arrive)


# Dans combien de temps le projectile le plus proche arrive sur le héros.
func _temps_du_projectile() -> float:
	var plus_tot: float = INF
	for boule: Node in _zone.get_children():
		if not boule is BouleNeant or boule.get("_est_renvoyee"):
			continue
		var vers: Vector3 = _heros.global_position - (boule as Node3D).global_position
		vers.y = 0.0
		var direction: Vector3 = boule.get("_direction")
		if direction.dot(vers.normalized()) > 0.95:
			plus_tot = minf(plus_tot, (vers.length() - 0.6) / BouleNeant.VITESSE)
	return plus_tot


# Vers où marcher pour quitter les cercles des ronces, sans entrer dans un autre.
# Un cercle ne compte qu'après le temps de réaction du joueur.
func _sortie_des_cercles() -> Vector3:
	var cercles: Array[Vector3] = []
	for ronce: Node in _zone.find_children("*", "RonceSemee", true, false):
		if ronce.get("_temps") >= _reaction:
			cercles.append((ronce as Node3D).global_position)
	var libre: Callable = func(point: Vector3) -> bool:
		return cercles.all(func(c: Vector3) -> bool: return Vector2(c.x - point.x, c.z - point.z).length() > RonceSemee.RAYON + 0.25)
	if libre.call(_heros.global_position):
		return Vector3.ZERO
	for loin: float in [0.6, 1.0, 1.4, 1.8, 2.4, 3.0]:
		for i: int in 16:
			var sens: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16.0)
			if libre.call(_heros.global_position + sens * loin):
				return sens
	return Vector3.RIGHT


# Pousse le joystick vers cette direction du monde.
func _marcher(direction: Vector3) -> void:
	var pousse: Vector3 = Basis(Vector3.UP, _heros.get("_angle_horizontal")).inverse() * direction
	for axe: Array in [[&"bouger_droite", pousse.x], [&"bouger_gauche", -pousse.x],
			[&"bouger_arriere", pousse.z], [&"bouger_avant", -pousse.z]]:
		if axe[1] > 0.01:
			Input.action_press(axe[0], axe[1])
		else:
			Input.action_release(axe[0])


# Garde une touche enfoncée, ou la relâche, comme un vrai doigt.
func _tenir(touche: StringName, est_enfoncee: bool) -> void:
	if est_enfoncee == (touche in _appuyees):
		return
	if est_enfoncee:
		_appuyees.append(touche)
	else:
		_appuyees.erase(touche)
	var appui := InputEventAction.new()
	appui.action = touche
	appui.pressed = est_enfoncee
	Input.parse_input_event(appui)


func _lacher_tout() -> void:
	_marcher(Vector3.ZERO)
	for touche: StringName in _appuyees.duplicate():
		_tenir(touche, false)


func _patienter(duree: float) -> void:
	for _i: int in int(duree * 60.0):
		await get_tree().physics_frame
