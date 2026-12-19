extends Node3D
class_name SalleDonjon
## SalleDonjon : une salle de combat du donjon (cahier des charges, « Le
## déroulement d'un donjon »).
##
## Quand le héros franchit le seuil, deux barrières l'enferment. Des portails
## font sortir les créatures. Quand toutes sont mortes, les barrières tombent
## et le héros récupère 15 % de ses PV max.
##
## La salle occupe l'espace entre `z_debut` (côté entrée) et
## `z_debut - longueur` (côté sortie). On la fabrique avec `configurer()`.

signal salle_terminee(numero: int)

const PORTAIL: PackedScene = preload("res://scenes/ennemis/portail_creatures/portail_creatures.tscn")

const LARGEUR: float = 22.0
## Le seuil est un peu à l'intérieur de la salle, la barrière d'entrée juste derrière.
const DISTANCE_SEUIL: float = 4.0
const DISTANCE_BARRIERE_ENTREE: float = 1.5
const HAUTEUR_BARRIERE: float = 5.0
const COULEUR_BARRIERE: Color = Color(0.5, 0.25, 1.0, 0.45)
const DELAI_AVANT_VAGUE: float = 2.0
## À chaque nouvelle salle, +20 % de vie et +7 % de dégâts.
const VIE_EN_PLUS_PAR_SALLE: float = 0.2
const DEGATS_EN_PLUS_PAR_SALLE: float = 0.07
const PART_DE_SOIN: float = 0.15

var numero: int = 1
var z_debut: float = 0.0
var longueur: float = 22.0
## La liste des créatures à faire sortir (des PackedScene), déjà mélangée.
var creatures: Array[PackedScene] = []

var _est_lancee: bool = false
var _portails: Array[PortailCreatures] = []
var _portails_finis: int = 0
var _barrieres: Array[StaticBody3D] = []
var _annonce: Label3D = null


func configurer(numero_salle: int, debut: float, longueur_salle: float,
		liste: Array[PackedScene]) -> void:
	numero = numero_salle
	z_debut = debut
	longueur = longueur_salle
	creatures = liste


func _ready() -> void:
	name = "Salle%d" % numero
	_fabriquer_seuil()
	_barrieres.append(_fabriquer_barriere(z_debut - DISTANCE_BARRIERE_ENTREE))
	_barrieres.append(_fabriquer_barriere(z_debut - longueur))
	_fabriquer_portail(-6.0)
	_fabriquer_portail(6.0)
	_annonce = Label3D.new()
	_annonce.pixel_size = 0.02
	_annonce.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_annonce.no_depth_test = true
	_annonce.position = Vector3(0.0, 6.0, z_debut - longueur / 2.0)
	add_child(_annonce)
	_annonce.text = ""
	_changer_barrieres(false)


func _process(_delta: float) -> void:
	if _est_lancee and _portails_finis < _portails.size():
		_annonce.text = "Salle %d\n%d à battre" % [numero, _restantes()]


func _restantes() -> int:
	var total: int = 0
	for portail: PortailCreatures in _portails:
		total += portail.creatures_restantes()
	return total


func _fabriquer_seuil() -> void:
	var zone: Area3D = Area3D.new()
	zone.name = "Seuil"
	zone.collision_layer = 1 << 6    # couche 7 : interactions
	zone.collision_mask = 1 << 1     # couche 2 : le héros
	var forme: BoxShape3D = BoxShape3D.new()
	forme.size = Vector3(LARGEUR, 4.0, 1.0)
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = forme
	collision.position = Vector3(0.0, 2.0, z_debut - DISTANCE_SEUIL)
	zone.add_child(collision)
	zone.body_entered.connect(_on_seuil_franchi)
	add_child(zone)


func _fabriquer_barriere(z: float) -> StaticBody3D:
	var corps: StaticBody3D = creer_barriere(z)
	add_child(corps)
	return corps


## Fabrique une barrière en travers du couloir, à la profondeur `z`. Elle
## n'est pas encore accrochée : celui qui l'a demandée fait `add_child`.
## (`static` : on peut l'appeler sans avoir de salle, la salle du boss s'en sert.)
static func creer_barriere(z: float) -> StaticBody3D:
	var corps: StaticBody3D = StaticBody3D.new()
	corps.collision_layer = 1
	corps.collision_mask = 0
	var forme: BoxShape3D = BoxShape3D.new()
	forme.size = Vector3(LARGEUR, HAUTEUR_BARRIERE, 0.4)
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = forme
	corps.add_child(collision)
	var maillage: MeshInstance3D = MeshInstance3D.new()
	var boite: BoxMesh = BoxMesh.new()
	boite.size = forme.size
	var matiere: StandardMaterial3D = StandardMaterial3D.new()
	matiere.albedo_color = COULEUR_BARRIERE
	matiere.emission_enabled = true
	matiere.emission = Color(0.6, 0.3, 1.0)
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	boite.material = matiere
	maillage.mesh = boite
	corps.add_child(maillage)
	corps.position = Vector3(0.0, HAUTEUR_BARRIERE / 2.0, z)
	return corps


func _fabriquer_portail(x: float) -> void:
	var portail: PortailCreatures = PORTAIL.instantiate() as PortailCreatures
	add_child(portail)
	# Le portail regarde vers +Z : les créatures sortent vers le héros.
	portail.transform = Transform3D(Basis(Vector3.UP, PI),
			Vector3(x, 0.0, z_debut - longueur + 3.0))
	portail.vague_terminee.connect(_on_portail_vague_terminee)
	_portails.append(portail)


func _changer_barrieres(fermees: bool) -> void:
	for barriere: StaticBody3D in _barrieres:
		barriere.visible = fermees
		# set_deferred : Godot n'aime pas qu'on change une collision en pleine physique.
		for enfant: Node in barriere.get_children():
			if enfant is CollisionShape3D:
				(enfant as CollisionShape3D).set_deferred("disabled", not fermees)


func _on_seuil_franchi(_corps: Node3D) -> void:
	if _est_lancee:
		return
	_est_lancee = true
	_changer_barrieres(true)
	_annonce.text = "Salle %d" % numero
	await get_tree().create_timer(DELAI_AVANT_VAGUE).timeout
	var rang: int = numero - 1
	var moitie: int = ceili(creatures.size() / 2.0)
	var lots: Array = [creatures.slice(0, moitie), creatures.slice(moitie)]
	for i: int in _portails.size():
		var lot: Array[PackedScene] = []
		lot.assign(lots[i])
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
	_changer_barrieres(false)
	_annonce.text = "Salle %d terminée\n+%d %% de vie" % [numero, roundi(PART_DE_SOIN * 100.0)]
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if heros != null:
		heros.soigner(roundi(heros.points_de_vie_max * PART_DE_SOIN))
	salle_terminee.emit(numero)
