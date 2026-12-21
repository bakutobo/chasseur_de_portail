extends RefCounted
class_name JetonsDAttaque
## JetonsDAttaque : les créatures attaquent le héros chacune leur tour.
##
## LE PROBLÈME. Chaque créature attaquait dès qu'elle était prête, sans
## regarder les autres. À cinq (la salle 4 du château), une attaque arrivait
## toutes les 0,74 s : sans parer, impossible de s'en sortir.
##
## L'IDÉE (God of War, Ghost of Tsushima et la plupart des jeux d'action) :
## avant de préparer un coup, une créature doit prendre un « jeton ». Il y a
## peu de jetons par cible :
##   - CORPS_A_CORPS : 1 seul. Une seule lame arrive à la fois.
##   - DISTANCE : 1 seul. Un seul tir se prépare à la fois (le Mage).
## Elle rend son jeton quand son attaque est finie ou coupée, ou quand elle
## meurt. Celles qui n'ont pas de jeton attendent leur tour à bonne distance
## (voir `_vitesse_de_poursuite` dans `creature.gd`).
##
## Trois règles en plus, pour que le combat reste lisible :
##   - deux attaques ne commencent jamais à moins de ECART_ENTRE_DEPARTS l'une
##     de l'autre, même d'une sorte différente (une lame et un tir) ;
##   - un jeton rendu ne se reprend qu'après REPIT (le héros souffle) ;
##   - une créature que la caméra ne voit pas (dans le dos du héros) doit
##     attendre ATTENTE_HORS_ECRAN de plus : on n'est presque jamais frappé
##     par quelqu'un qu'on ne pouvait pas voir.
##
## Les temps sont comptés en images de physique : un ralenti ou un arrêt sur
## image les ralentit aussi.
##
## Utilisation (dans une créature) :
##     if JetonsDAttaque.prendre(self, cible, JetonsDAttaque.Sorte.CORPS_A_CORPS, attente, est_vue):
##         ... préparer le coup ...
##     JetonsDAttaque.rendre(self)   # attaque finie, coupée, ou mort

enum Sorte { CORPS_A_CORPS, DISTANCE }

## Combien de créatures de chaque sorte peuvent attaquer la même cible à la fois.
const NOMBRE_PAR_SORTE: Dictionary = {Sorte.CORPS_A_CORPS: 1, Sorte.DISTANCE: 1}
## Deux attaques (de n'importe quelle sorte) commencent à au moins ce temps d'écart.
const ECART_ENTRE_DEPARTS: float = 0.6
## Après une attaque, son jeton ne se reprend qu'au bout de ce temps.
const REPIT: float = 0.5
## Une créature que la caméra ne voit pas attend ce temps de plus avant d'attaquer.
const ATTENTE_HORS_ECRAN: float = 1.5

# On range les créatures et les cibles par leur identifiant (`get_instance_id`) :
# il reste valable même si la créature a disparu, ce qui permet de faire le ménage.
# Les porteurs de jetons : { cible : { sorte : [créatures] } }.
static var _porteurs: Dictionary = {}
# Ce que chaque créature porte : { créature : [cible, sorte] }.
static var _jeton_de: Dictionary = {}
# Quand la dernière attaque a commencé, par cible (en secondes de jeu).
static var _dernier_depart: Dictionary = {}
# Quand un jeton a été rendu, par cible et par sorte (en secondes de jeu).
static var _dernier_retour: Dictionary = {}


## Essaie de prendre un jeton pour attaquer `cible`. Répond vrai si c'est fait
## (ou si la créature en porte déjà un).
## `attente` : depuis combien de secondes elle attend son tour.
## `est_vue` : vrai si la caméra la voit.
static func prendre(creature: Node, cible: Node, sorte: Sorte, attente: float, est_vue: bool) -> bool:
	var qui: int = creature.get_instance_id()
	if _jeton_de.has(qui):
		return true
	if cible == null:
		return false
	if not est_vue and attente < ATTENTE_HORS_ECRAN:
		return false
	var id: int = cible.get_instance_id()
	var maintenant: float = _maintenant()
	if maintenant - float(_dernier_depart.get(id, -INF)) < ECART_ENTRE_DEPARTS:
		return false
	if maintenant - float(_dernier_retour.get([id, sorte], -INF)) < REPIT:
		return false
	var porteurs: Array = _liste(id, sorte)
	if porteurs.size() >= int(NOMBRE_PAR_SORTE[sorte]):
		return false
	porteurs.append(qui)
	_jeton_de[qui] = [id, sorte]
	_dernier_depart[id] = maintenant
	return true


## Rend le jeton de la créature, si elle en porte un.
static func rendre(creature: Node) -> void:
	var qui: int = creature.get_instance_id()
	if not _jeton_de.has(qui):
		return
	var id: int = _jeton_de[qui][0]
	var sorte: Sorte = _jeton_de[qui][1]
	_jeton_de.erase(qui)
	_liste(id, sorte).erase(qui)
	_dernier_retour[[id, sorte]] = _maintenant()


## Vrai si la créature porte un jeton.
static func porte_un_jeton(creature: Node) -> bool:
	return _jeton_de.has(creature.get_instance_id())


# La liste des porteurs d'une sorte de jeton pour une cible. On en profite
# pour oublier ceux qui n'existent plus (créature supprimée sans avoir rendu
# son jeton, changement de zone...).
static func _liste(id: int, sorte: Sorte) -> Array:
	if not _porteurs.has(id):
		_porteurs[id] = {}
	var par_sorte: Dictionary = _porteurs[id]
	if not par_sorte.has(sorte):
		par_sorte[sorte] = []
	var porteurs: Array = par_sorte[sorte]
	for i: int in range(porteurs.size() - 1, -1, -1):
		var porteur: Object = instance_from_id(porteurs[i])
		if porteur == null or porteur.get("est_mort") == true:
			_jeton_de.erase(porteurs[i])
			porteurs.remove_at(i)
	return porteurs


# Le temps de jeu, en secondes : le nombre d'images de physique déjà faites.
static func _maintenant() -> float:
	return float(Engine.get_physics_frames()) / float(Engine.physics_ticks_per_second)
