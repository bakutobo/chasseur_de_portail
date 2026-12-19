extends Node3D
class_name AreneTest
## AreneTest : une arène pour essayer les créatures.
##
## Trois vagues sortent du portail, comme les trois salles du premier donjon
## (5, 7 puis 9 créatures). Entre deux vagues, le héros récupère 15 % de ses
## PV. Après la troisième, tout recommence.
##
## Pour changer ce qui sort du portail : la constante `VAGUES`, juste en dessous.
##
## Les chemins des créatures : tout ce qui est accroché sous le nœud
## `Navigation` (le sol, les murs, les obstacles) sert à calculer la carte
## des endroits où l'on peut marcher (le « navmesh »). Elle est calculée au
## lancement de la zone : on peut donc déplacer ou ajouter un obstacle dans
## l'éditeur sans rien refaire à la main, à condition de le laisser sous
## `Navigation`.

const RODEUR: PackedScene = preload("res://scenes/ennemis/rodeur/rodeur.tscn")
const OMBRE_RAPIDE: PackedScene = preload("res://scenes/ennemis/ombre_rapide/ombre_rapide.tscn")
const COLOSSE: PackedScene = preload("res://scenes/ennemis/colosse/colosse.tscn")
const MAGE_NEANT: PackedScene = preload("res://scenes/ennemis/mage_neant/mage_neant.tscn")

## Une ligne par vague : quelle créature, et combien. Les Mages arrivent à la
## vague 2. (Un Colosse vient dès la vague 1 pour l'instant, le temps de
## travailler l'aspect des créatures : normalement il n'arrive qu'à la vague 3.)
const VAGUES: Array[Dictionary] = [
	{RODEUR: 2, OMBRE_RAPIDE: 2, COLOSSE: 1},
	{RODEUR: 3, OMBRE_RAPIDE: 2, MAGE_NEANT: 2},
	{RODEUR: 3, OMBRE_RAPIDE: 3, MAGE_NEANT: 2, COLOSSE: 1},
]
## À chaque vague, les créatures ont 20 % de vie en plus et frappent 7 % plus fort.
const VIE_EN_PLUS_PAR_VAGUE: float = 0.2
const DEGATS_EN_PLUS_PAR_VAGUE: float = 0.07
## Le héros récupère 15 % de ses PV max à la fin d'une vague.
const PART_DE_SOIN: float = 0.15
## Temps de calme (secondes) avant une vague, et avant de tout recommencer.
const PAUSE_AVANT_VAGUE: float = 3.5
const PAUSE_AVANT_DE_RECOMMENCER: float = 8.0

var _numero_vague: int = 0   # 0 = pas encore commencé, 1 = première vague...
var _temps_avant_vague: float = PAUSE_AVANT_VAGUE
var _est_carte_prete: bool = false

@onready var _navigation: NavigationRegion3D = $Navigation
@onready var _portail: PortailCreatures = $PortailCreatures
@onready var _annonce: Label3D = $PortailCreatures/Annonce


func _ready() -> void:
	_portail.vague_terminee.connect(_on_portail_vague_terminee)
	# Le calcul de la carte prend un instant : il se fait en arrière-plan.
	_navigation.bake_finished.connect(_on_navigation_bake_finished)
	_navigation.bake_navigation_mesh()
	_annonce.text = "Prépare-toi..."


func _process(delta: float) -> void:
	if _portail.creatures_restantes() > 0:
		_annonce.text = "Vague %d / %d\n%d à battre" % [
				_numero_vague, VAGUES.size(), _portail.creatures_restantes()]
		return
	if not _est_carte_prete:
		return
	_temps_avant_vague -= delta
	if _temps_avant_vague <= 0.0:
		_lancer_vague_suivante()


func _lancer_vague_suivante() -> void:
	_numero_vague = _numero_vague % VAGUES.size() + 1

	# On fait la liste des créatures de la vague, puis on la mélange.
	var liste: Array[PackedScene] = []
	var vague: Dictionary = VAGUES[_numero_vague - 1]
	for scene: PackedScene in vague:
		for i: int in vague[scene]:
			liste.append(scene)
	liste.shuffle()

	var rang: int = _numero_vague - 1
	_portail.lancer_vague(liste, 1.0 + VIE_EN_PLUS_PAR_VAGUE * rang,
			1.0 + DEGATS_EN_PLUS_PAR_VAGUE * rang)


func _on_portail_vague_terminee() -> void:
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if heros != null:
		heros.soigner(roundi(heros.points_de_vie_max * PART_DE_SOIN))

	if _numero_vague == VAGUES.size():
		_annonce.text = "Arène nettoyée !\nÇa recommence bientôt..."
		_temps_avant_vague = PAUSE_AVANT_DE_RECOMMENCER
	else:
		_annonce.text = "Vague %d terminée\n+%d %% de vie" % [_numero_vague, roundi(PART_DE_SOIN * 100.0)]
		_temps_avant_vague = PAUSE_AVANT_VAGUE


func _on_navigation_bake_finished() -> void:
	_est_carte_prete = true
