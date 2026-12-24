extends Node3D
class_name SalleChateau
## SalleChateau : une salle du château qu'il faut nettoyer.
##
## Comme `SalleDonjon` (donjon_ville), mais les barrières sont des HERSES de
## fer qui tombent dans les portes, et la salle peut être n'importe où (au
## sol, à l'étage, dans la crypte) :
##   1. le héros franchit le seuil : les herses tombent derrière et devant lui ;
##   2. les créatures entrent en scène : sans portail (statues qui
##      s'éveillent, sauts depuis un balcon, fissures, tombeaux : voir
##      `Apparitions`), ou, si la salle n'a pas d'« apparitions », par deux
##      portails ;
##   3. quand toutes sont mortes, les herses remontent et le héros récupère
##      15 % de ses PV.
##
## On la fabrique avec `configurer()` (voir le tableau SALLES de chateau.gd).
## Tout est en coordonnées de la zone.

signal salle_terminee(numero: int)
## Annoncé quand le héros franchit le seuil : la salle se ferme derrière lui.
signal salle_fermee(numero: int)

const PORTAIL: PackedScene = preload("res://scenes/ennemis/portail_creatures/portail_creatures.tscn")

## Le seuil : une bande en travers de la salle, haute de 4 m.
const HAUTEUR_SEUIL: float = 4.0
const DELAI_AVANT_VAGUE: float = 2.0
## Entre deux créatures qui sortent du même endroit (secondes).
const ECART_ENTRE_APPARITIONS: float = 1.3
## Entre deux statues qui s'éveillent.
const ECART_ENTRE_STATUES: float = 0.45
## Chance qu'une créature soit une élite (cahier des charges : 6 %).
const CHANCE_ELITE: float = 0.06
## À chaque nouvelle salle, +20 % de vie et +7 % de dégâts.
const VIE_EN_PLUS_PAR_SALLE: float = 0.2
const DEGATS_EN_PLUS_PAR_SALLE: float = 0.07
const PART_DE_SOIN: float = 0.15
## La herse : un barreau tous les tant de mètres, la vitesse de chute.
const ECART_BARREAUX: float = 0.32
const DUREE_CHUTE: float = 0.35
const DUREE_REMONTEE: float = 1.6
const COULEUR_DU_SOIN: Color = Color(0.55, 1.0, 0.6)

var numero: int = 1
var nom: String = ""
var creatures: Array[PackedScene] = []

var _seuil: Dictionary = {}
var _herses_a_poser: Array[Dictionary] = []
var _portails_a_poser: Array[Vector3] = []
var _apparitions: Array = []
var _statues: Array[Creature] = []
var _en_vie: int = 0
var _a_venir: int = 0
var _est_lancee: bool = false
var _portails: Array[PortailCreatures] = []
var _portails_finis: int = 0
var _herses: Array[StaticBody3D] = []
var _annonce: Label3D = null
var _position_annonce: Vector3 = Vector3.ZERO


## `fiche` : une ligne du tableau SALLES de chateau.gd.
func configurer(numero_salle: int, fiche: Dictionary, liste: Array[PackedScene]) -> void:
	numero = numero_salle
	nom = fiche["nom"]
	creatures = liste
	_seuil = {"centre": fiche["seuil"], "taille": fiche["taille_seuil"]}
	for herse: Array in fiche["herses"]:
		_herses_a_poser.append({"centre": herse[0], "largeur": herse[1], "hauteur": herse[2],
				"angle": herse[3] if herse.size() > 3 else 0.0})
	_portails_a_poser.assign(fiche.get("portails", []))
	_apparitions = fiche.get("apparitions", [])
	_position_annonce = fiche["annonce"]


## La salle a été nettoyée avant que le héros ne tombe plus loin : plus personne,
## et ses herses ne tombent plus. À appeler avant de l'ajouter à la scène.
func laisser_nettoyee() -> void:
	_est_lancee = true
	_apparitions = []
	_portails_a_poser = []


func _ready() -> void:
	name = "Salle%d" % numero
	_fabriquer_seuil()
	for herse: Dictionary in _herses_a_poser:
		_herses.append(_fabriquer_herse(herse))
	if _apparitions.is_empty():
		for position_portail: Vector3 in _portails_a_poser:
			_fabriquer_portail(position_portail)
	else:
		_poser_les_statues.call_deferred()
	_annonce = Label3D.new()
	_annonce.pixel_size = 0.016
	_annonce.font_size = 72
	_annonce.outline_size = 18
	_annonce.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_annonce.no_depth_test = true
	_annonce.modulate = Color(0.95, 0.9, 0.82)
	_annonce.position = _position_annonce
	_annonce.text = ""
	add_child(_annonce)


func _process(_delta: float) -> void:
	if not _est_lancee:
		return
	if _apparitions.is_empty() and _portails_finis < _portails.size():
		_annonce.text = "%s\n%d à battre" % [nom, _restantes()]
	elif not _apparitions.is_empty() and _en_vie + _a_venir > 0:
		_annonce.text = "%s\n%d à battre" % [nom, _en_vie + _a_venir]


func _restantes() -> int:
	var total: int = 0
	for portail: PortailCreatures in _portails:
		total += portail.creatures_restantes()
	return total


func _fabriquer_seuil() -> void:
	var zone := Area3D.new()
	zone.name = "Seuil"
	zone.collision_layer = 1 << 6    # couche 7 : interactions
	zone.collision_mask = 1 << 1     # couche 2 : le héros
	var forme := BoxShape3D.new()
	forme.size = _seuil["taille"]
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position = _seuil["centre"]
	zone.add_child(collision)
	zone.body_entered.connect(_on_seuil_franchi)
	add_child(zone)


# Une herse de fer : des barreaux, des traverses, et des pointes en bas.
# Levée, elle est cachée dans le haut de la porte et ne bloque rien.
func _fabriquer_herse(fiche: Dictionary) -> StaticBody3D:
	var largeur: float = fiche["largeur"]
	var hauteur: float = fiche["hauteur"]
	var corps := StaticBody3D.new()
	corps.collision_layer = 1
	corps.collision_mask = 0
	var forme := BoxShape3D.new()
	forme.size = Vector3(largeur, hauteur, 0.3)
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position = Vector3(0.0, hauteur / 2.0, 0.0)
	collision.disabled = true
	corps.add_child(collision)
	corps.add_child(_dessiner_herse(largeur, hauteur))
	corps.position = fiche["centre"]
	corps.rotation.y = deg_to_rad(fiche["angle"])
	corps.set_meta(&"bas", fiche["centre"])
	corps.set_meta(&"haut", fiche["centre"] + Vector3.UP * (hauteur - 0.4))
	corps.position = corps.get_meta(&"haut")
	corps.visible = false
	add_child(corps)
	return corps


static func _dessiner_herse(largeur: float, hauteur: float) -> MultiMeshInstance3D:
	var barreaux: int = maxi(2, floori(largeur / ECART_BARREAUX))
	var traverses: int = maxi(2, floori(hauteur / 0.9))
	var boite := BoxMesh.new()
	boite.size = Vector3.ONE
	boite.material = ChateauMatieres.matiere("Fer")
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = boite
	multi.instance_count = (barreaux + 1) * 2 + traverses + 1
	var i: int = 0
	for b: int in barreaux + 1:
		var x: float = -largeur / 2.0 + largeur * b / barreaux
		multi.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(0.09, hauteur, 0.09)),
				Vector3(x, hauteur / 2.0, 0.0)))
		i += 1
		# La pointe, en bas.
		multi.set_instance_transform(i, Transform3D(Basis(Vector3.FORWARD, PI / 4.0).scaled(
				Vector3(0.11, 0.11, 0.09)), Vector3(x, 0.02, 0.0)))
		i += 1
	for t: int in traverses + 1:
		var y: float = 0.35 + (hauteur - 0.5) * t / traverses
		multi.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(largeur + 0.1, 0.11, 0.13)),
				Vector3(0.0, y, 0.0)))
		i += 1
	var dessin := MultiMeshInstance3D.new()
	dessin.multimesh = multi
	return dessin


func _fabriquer_portail(position_portail: Vector3) -> void:
	var portail: PortailCreatures = PORTAIL.instantiate() as PortailCreatures
	add_child(portail)
	# Le portail regarde vers +Z : les créatures sortent vers l'entrée de la salle.
	portail.transform = Transform3D(Basis(Vector3.UP, PI), position_portail)
	portail.vague_terminee.connect(_on_portail_vague_terminee)
	_portails.append(portail)


func _baisser_les_herses() -> void:
	Sons.combat_de_salle(true)
	for herse: StaticBody3D in _herses:
		herse.visible = true
		(herse.get_child(0) as CollisionShape3D).set_deferred(&"disabled", false)
		var chute: Tween = create_tween()
		chute.tween_property(herse, "position", herse.get_meta(&"bas"), DUREE_CHUTE) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		chute.tween_callback(func() -> void:
			Sons.jouer("herse", herse.global_position)
			Rythme.secouer(0.25))


func _lever_les_herses() -> void:
	for herse: StaticBody3D in _herses:
		Sons.jouer("herse", herse.global_position, -4.0)
		var montee: Tween = create_tween()
		montee.tween_property(herse, "position", herse.get_meta(&"haut"), DUREE_REMONTEE) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		montee.tween_callback(func() -> void:
			(herse.get_child(0) as CollisionShape3D).set_deferred(&"disabled", true)
			herse.visible = false)


func _on_seuil_franchi(_corps: Node3D) -> void:
	if _est_lancee:
		return
	_est_lancee = true
	salle_fermee.emit(numero)
	_baisser_les_herses()
	_annonce.text = nom
	await get_tree().create_timer(DELAI_AVANT_VAGUE).timeout
	if not _apparitions.is_empty():
		_lancer_les_apparitions()
		return
	var rang: int = numero - 1
	var moitie: int = ceili(creatures.size() / 2.0)
	var lots: Array = [creatures.slice(0, moitie), creatures.slice(moitie)]
	for i: int in _portails.size():
		var lot: Array[PackedScene] = []
		lot.assign(lots[i] if i < lots.size() else [])
		if lot.is_empty():
			_portails_finis += 1
			continue
		_portails[i].lancer_vague(lot, 1.0 + VIE_EN_PLUS_PAR_SALLE * rang,
				1.0 + DEGATS_EN_PLUS_PAR_SALLE * rang)
	if _portails_finis >= _portails.size():
		_terminer()


func _on_portail_vague_terminee() -> void:
	_portails_finis += 1
	if _portails_finis >= _portails.size():
		_terminer()


func _terminer() -> void:
	_lever_les_herses()
	Sons.combat_de_salle(false)
	_annonce.text = "%s : nettoyée\n+%d %% de vie" % [nom, roundi(PART_DE_SOIN * 100.0)]
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if heros != null:
		heros.soigner(roundi(heros.points_de_vie_max * PART_DE_SOIN))
		OndeAuSol.lancer(get_parent(), heros.global_position, COULEUR_DU_SOIN, 3.0, 0.8)
	var effacement: Tween = create_tween()
	effacement.tween_interval(4.0)
	effacement.tween_property(_annonce, "modulate:a", 0.0, 1.0)
	salle_terminee.emit(numero)


# --- Les apparitions sans portail ------------------------------------------

# Les gardes attendent sur leurs socles dès le chargement : figés, comme des
# armures de décor.
func _poser_les_statues() -> void:
	var zone: Node3D = get_parent() as Node3D
	for fiche: Dictionary in _apparitions:
		if fiche["sorte"] != Apparitions.Sorte.STATUE:
			continue
		var statue: Creature = Apparitions.poser_statue(zone, fiche["scene"], fiche["point"], fiche["regard"])
		_preparer(statue)
		_statues.append(statue)


func _lancer_les_apparitions() -> void:
	var zone: Node3D = get_parent() as Node3D
	# On compte les statues encore debout (déjà là), et les créatures à venir.
	_en_vie = 0
	for statue: Creature in _statues:
		if is_instance_valid(statue) and not statue.est_mort:
			_en_vie += 1
	_a_venir = 0
	for fiche: Dictionary in _apparitions:
		if fiche["sorte"] != Apparitions.Sorte.STATUE:
			_a_venir += (fiche["scenes"] as Array).size()
	if _en_vie + _a_venir == 0:
		_terminer()
		return
	var delai: float = 0.0
	for statue: Creature in _statues:
		_plus_tard(delai, func() -> void:
			if is_instance_valid(statue):
				Apparitions.reveiller_statue(statue, _on_creature_arrivee))
		delai += ECART_ENTRE_STATUES
	for fiche: Dictionary in _apparitions:
		var scenes: Array = fiche.get("scenes", [])
		for i: int in scenes.size():
			var scene: PackedScene = scenes[i]
			_plus_tard(0.3 + i * ECART_ENTRE_APPARITIONS, func() -> void:
				var creature: Creature = null
				match fiche["sorte"]:
					Apparitions.Sorte.SAUT:
						creature = Apparitions.sauter(zone, scene, fiche["depart"], fiche["arrivee"],
								_on_creature_arrivee)
					Apparitions.Sorte.FISSURE:
						creature = Apparitions.sortir_d_une_fissure(zone, scene, fiche["point"], fiche["sortie"],
								_on_creature_arrivee)
					Apparitions.Sorte.TOMBEAU:
						var couvercle: Node3D = zone.get_node_or_null("Navigation/Decor/" + String(fiche["couvercle"]))
						if couvercle == null or i > 0:
							creature = Apparitions.sauter(zone, scene, fiche["sortie"] + Vector3.UP * 0.6,
									fiche["sortie"], _on_creature_arrivee)
						else:
							creature = Apparitions.sortir_d_un_tombeau(zone, scene, couvercle, fiche["sortie"],
									_on_creature_arrivee)
				if creature != null:
					_a_venir -= 1
					_en_vie += 1
					_preparer(creature))


# Plus forte de salle en salle, parfois une élite ; on la compte.
func _preparer(creature: Creature) -> void:
	var rang: int = numero - 1
	creature.renforcer(1.0 + VIE_EN_PLUS_PAR_SALLE * rang, 1.0 + DEGATS_EN_PLUS_PAR_SALLE * rang)
	if randf() < CHANCE_ELITE:
		creature.devenir_elite()
	creature.mort.connect(_on_creature_morte)


func _on_creature_arrivee(_creature: Creature) -> void:
	pass   # Elle est déjà comptée dès qu'elle est apparue.


func _on_creature_morte() -> void:
	if not _est_lancee:
		return   # Une statue abattue avant le début : elle ne compte plus.
	_en_vie -= 1
	if _en_vie <= 0 and _a_venir <= 0:
		_terminer()


func _plus_tard(delai: float, action: Callable) -> void:
	var attente: Tween = create_tween()
	attente.tween_interval(maxf(0.001, delai))
	attente.tween_callback(action)

