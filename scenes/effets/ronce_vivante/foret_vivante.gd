extends Node3D
class_name ForetVivante
## ForetVivante : l'ultime du Fruit de Ronce. Des racines géantes jaillissent
## en cercles de plus en plus loin, puis des arbres entiers poussent autour du
## héros, rouges de la sève volée. À la fin, tout sèche et les feuilles tombent.
##
##     var foret := ForetVivante.lancer(parent, position, direction)
##     foret.secher()        # le fruit choisit le moment
##
## Elle ne blesse personne elle-même : c'est le fruit qui tient et qui frappe.

const RAYON: float = BoisVivant.RAYON_DE_LA_COURONNE
## Le temps que mettent les racines pour aller au bord.
const DUREE_DE_LA_COURSE: float = 0.55
const DUREE_DES_ARBRES: float = 0.95
const DUREE_POUR_SECHER: float = 1.6
## Chaque arbre : son angle (degrés, 0 = devant), sa distance, sa taille.
const ARBRES: Array[Vector3] = [Vector3(-34.0, 9.6, 1.0), Vector3(26.0, 11.0, 1.12), Vector3(-92.0, 9.0, 0.8),
		Vector3(88.0, 9.4, 0.9), Vector3(180.0, 10.5, 0.85)]
const MASQUE_MONDE: int = 1
const FORCE_ECLAIR: float = 4.5

var _couronne: BoisVivant = null
var _arbres: Array[BoisVivant] = []
var _sol: TerreFendue = null


static func lancer(parent: Node, centre: Vector3, devant: Vector3) -> ForetVivante:
	var foret := ForetVivante.new()
	parent.add_child(foret)
	foret.global_position = centre
	foret._naitre(devant)
	return foret


func _naitre(devant: Vector3) -> void:
	_sol = TerreFendue.poser(get_parent(), global_position, RAYON * 1.15, 3.6, DUREE_DE_LA_COURSE)
	_couronne = BoisVivant.planter(self, global_position, BoisVivant.COURONNE)
	_couronne.rotation.y = randf() * TAU
	_couronne.jaillir(DUREE_DE_LA_COURSE + 0.25)
	RonceVivante.crever_le_sol(self, global_position, 2.4, 1.3)
	_crever_plus_loin()
	for i: int in ARBRES.size():
		_planter_un_arbre(devant.rotated(Vector3.UP, -deg_to_rad(ARBRES[i].x)), ARBRES[i].y, ARBRES[i].z, i)
	RonceVivante.eclairer(self, global_position + Vector3.UP * 3.0, FORCE_ECLAIR, RAYON * 2.2, 4.2)


func _crever_plus_loin() -> void:
	await get_tree().create_timer(DUREE_DE_LA_COURSE * 0.55, false).timeout
	RonceVivante.crever_le_sol(self, global_position, RAYON * 0.85, 0.8)


# Un arbre ne pousse pas dans un mur : il se rapproche, ou il ne vient pas.
func _planter_un_arbre(vers: Vector3, distance: float, taille: float, numero: int) -> void:
	var poitrine: Vector3 = global_position + Vector3.UP * 1.5
	var rayon := PhysicsRayQueryParameters3D.create(poitrine, poitrine + vers * (distance + 1.5), MASQUE_MONDE)
	var mur: Dictionary = get_world_3d().direct_space_state.intersect_ray(rayon)
	if not mur.is_empty():
		distance = poitrine.distance_to(mur["position"]) - 1.5
		if distance < RAYON * 0.7:
			return
	var arbre: BoisVivant = BoisVivant.planter(self, global_position + vers * distance, BoisVivant.ARBRE, numero)
	arbre.scale = Vector3.ONE * taille
	arbre.rotation.y = randf() * TAU
	_arbres.append(arbre)
	var retard: float = DUREE_DE_LA_COURSE * 0.5 + 0.07 * numero
	await get_tree().create_timer(retard, false).timeout
	RonceVivante.crever_le_sol(self, arbre.global_position, 1.8 * taille, 1.1)
	TerreFendue.poser(get_parent(), arbre.global_position, 4.2 * taille, 3.2, 0.3)
	arbre.jaillir(DUREE_DES_ARBRES)


## La sève volée monte dans tout le bois.
func boire(duree: float) -> void:
	_sol.boire(duree)
	for bois: BoisVivant in _arbres + [_couronne]:
		bois.boire(true)


## Tout pâlit, craque et tombe en miettes.
func secher() -> void:
	for bois: BoisVivant in _arbres + [_couronne]:
		bois.boire(false)
		bois.secher(DUREE_POUR_SECHER)
	RonceVivante.tomber_en_miettes(self, global_position, RAYON * 0.9, 2.4, 130)
	for arbre: BoisVivant in _arbres:
		var taille: float = arbre.scale.x
		RonceVivante.tomber_en_miettes(self, arbre.global_position, 1.6 * taille, 7.0 * taille, 40)
		RonceVivante.feuilles_qui_tombent(self, arbre.global_position + Vector3.UP * 8.0 * taille, 3.2 * taille, 1.4, 46)
	get_tree().create_timer(6.5).timeout.connect(queue_free)
