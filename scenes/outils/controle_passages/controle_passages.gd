extends Node
## ControlePassages : vérifie qu'on passe encore partout dans le château.
##
## À lancer après avoir refait les boîtes du décor (`controle_decor`, option
## `--generer`) : une boîte mal placée pourrait boucher une porte. Il regarde :
##   1. LES PLACES IMPORTANTES (départ du héros, herses, arrivées des
##      créatures, coffre, portail du retour, trajet du boss, caméras de la
##      cinématique) : aucune boîte de `decor_solide.tscn` ne les touche ;
##   2. LES CHEMINS sur la carte de navigation : de l'entrée au trône, et de
##      chaque arrivée de créature jusqu'au milieu de sa salle.
##
## Lancer, depuis le dossier du jeu :
##     godot --headless --path . res://scenes/outils/controle_passages/controle_passages.tscn
## Avec `-- --sans-boites`, on retire les boîtes (pour comparer).

const CHATEAU: PackedScene = preload("res://scenes/zones/chateau/chateau.tscn")
## Les couches du monde et des obstacles bas (voir `controle_decor.gd`).
const COUCHES: int = 1 | 1 << 9
## La place d'un corps debout : sa demi-largeur et sa hauteur.
const RAYON: float = 0.5
const HAUTEUR: float = 1.8
## Les battants ouverts du hall dépassent un peu dans la porte.
const EPAISSEUR_D_UN_BATTANT: float = 0.3
## Un chemin est bon s'il finit à moins de ça du but (la carte a des cases de 25 cm).
const ECART_ACCEPTE: float = 0.8
## Le temps laissé à la carte pour se calculer (secondes).
const ATTENTE_DE_LA_CARTE: float = 6.0

var _chateau: Chateau = null
var _boites: Node3D = null
var _problemes: int = 0


func _ready() -> void:
	_chateau = CHATEAU.instantiate() as Chateau
	add_child(_chateau)
	_boites = _chateau.get_node("Navigation/DecorSolide")
	if "--sans-boites" in OS.get_cmdline_user_args():
		_boites.free()
		_boites = null
		await _chateau.get_node("Navigation").bake_finished
		_chateau.get_node("Navigation").bake_navigation_mesh(true)
	await get_tree().create_timer(ATTENTE_DE_LA_CARTE).timeout
	_controler_les_places()
	_controler_les_chemins()
	_controler_les_cotes_de_l_estrade()
	print("[passages] %s" % ("tout est libre" if _problemes == 0 else "%d PROBLÈMES" % _problemes))
	get_tree().quit()


# --- Les places ---------------------------------------------------------------

func _controler_les_places() -> void:
	var places: Dictionary = {"départ du héros": (_chateau.get_node("DepartHeros") as Node3D).position,
			"portail du retour": Chateau.POSITION_DU_RETOUR, "coffre": Chateau.POSITION_DU_COFFRE,
			"héros pendant la cinématique": EntreeDuBoss.PLACE_DU_HEROS}
	for salle: Dictionary in _chateau.SALLES:
		for fiche: Dictionary in salle["apparitions"]:
			places["%s : arrivée %s" % [salle["nom"], _arrivee(fiche)]] = _arrivee(fiche)
		for herse: Array in salle["herses"]:
			# La largeur de la porte (moins les battants ouverts), tous les 50 cm.
			var demi: float = herse[1] / 2.0 - RAYON - EPAISSEUR_D_UN_BATTANT
			var x: float = -demi
			while x <= demi:
				places["%s : herse %s, x %.1f" % [salle["nom"], herse[0], x]] = herse[0] + Vector3(x, 0.0, 0.0)
				x += 0.5
	# Le boss marche tout droit du trône au pied de l'estrade.
	for pas: int in 21:
		var z: float = lerpf(-179.5, EntreeDuBoss.BOSS_EN_BAS.z, pas / 20.0)
		places["trajet du boss, z %.1f" % z] = Vector3(0.0, 1.3 if z < -175.0 else 0.0, z)
	for nom: String in places:
		if _touche_une_boite(places[nom] + Vector3.UP * (HAUTEUR / 2.0 + 0.05), Vector3(RAYON * 2.0, HAUTEUR, RAYON * 2.0)):
			_probleme("une boîte bouche : " + nom)
	var plans: Dictionary = (_chateau.get_node("EntreeDuBoss") as EntreeDuBoss).PLANS
	for nom: String in plans:
		for part: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
			if _touche_une_boite((plans[nom][0] as Vector3).lerp(plans[nom][1], part), Vector3.ONE * 0.4):
				_probleme("une boîte sur la caméra du plan : " + nom)
	print("[passages] %d places regardées" % (places.size() + plans.size() * 5))


# Là où une créature arrive et se met à se battre.
func _arrivee(fiche: Dictionary) -> Vector3:
	if fiche["sorte"] == Apparitions.Sorte.STATUE:
		return fiche["point"] + Vector3.DOWN * 0.5 + fiche["regard"] * Apparitions.ECART_DU_SOCLE
	return fiche["arrivee"] if fiche.has("arrivee") else fiche["sortie"]


func _touche_une_boite(centre: Vector3, taille: Vector3) -> bool:
	var forme := BoxShape3D.new()
	forme.size = taille
	var question := PhysicsShapeQueryParameters3D.new()
	question.shape = forme
	question.transform.origin = centre
	question.collision_mask = COUCHES
	for touche: Dictionary in _chateau.get_world_3d().direct_space_state.intersect_shape(question, 32):
		var corps: Node = touche["collider"]
		if _boites != null and (corps == _boites or _boites.is_ancestor_of(corps)):
			return true
	return false


# --- Les chemins --------------------------------------------------------------

func _controler_les_chemins() -> void:
	var trone: Vector3 = Vector3(0.0, 1.2, -180.5)
	var etapes: Array[Vector3] = [(_chateau.get_node("DepartHeros") as Node3D).position]
	for salle: Dictionary in _chateau.SALLES:
		etapes.append(_sol_du_seuil(salle))
	etapes.append_array([Chateau.SEUIL_DU_TRONE - Vector3.UP * 2.0, EntreeDuBoss.BOSS_EN_BAS, trone] as Array[Vector3])
	for i: int in etapes.size() - 1:
		_controler_un_chemin("étape %d" % (i + 1), etapes[i], etapes[i + 1])
	_controler_un_chemin("de l'entrée au trône", etapes[0], trone)
	for salle: Dictionary in _chateau.SALLES:
		for fiche: Dictionary in salle["apparitions"]:
			_controler_un_chemin("%s, créature %s" % [salle["nom"], _arrivee(fiche)], _arrivee(fiche), _sol_du_seuil(salle))


# Les marches du trône se montent par devant : par le côté, le bord est trop
# haut, et une créature qui voudrait y passer resterait bloquée.
func _controler_les_cotes_de_l_estrade() -> void:
	var carte: RID = (_chateau.get_node("Navigation") as NavigationRegion3D).get_navigation_map()
	for cote: float in [-1.0, 1.0]:
		for z: float in [-174.4, -174.7, -175.0, -175.3]:
			var chemin: PackedVector3Array = NavigationServer3D.map_get_path(carte,
					Vector3(cote * 6.0, 0.0, z), Vector3(0.0, 1.2, -178.0), true)
			for i: int in range(1, chemin.size()):
				var a: Vector3 = chemin[i - 1]
				var b: Vector3 = chemin[i]
				if absf(a.x) > 5.0 and absf(b.x) < 5.0:
					var part: float = (absf(a.x) - 5.0) / (absf(a.x) - absf(b.x))
					if lerpf(a.z, b.z, part) < -174.3:
						_probleme("on monte sur l'estrade par le côté, depuis x %.0f, z %.1f" % [cote * 6.0, z])


func _sol_du_seuil(salle: Dictionary) -> Vector3:
	return (salle["seuil"] as Vector3) - Vector3.UP * 2.0


func _controler_un_chemin(nom: String, de: Vector3, a: Vector3) -> void:
	var carte: RID = (_chateau.get_node("Navigation") as NavigationRegion3D).get_navigation_map()
	var chemin: PackedVector3Array = NavigationServer3D.map_get_path(carte, de, a, true)
	if chemin.is_empty():
		_probleme("pas de chemin : " + nom)
		return
	var longueur: float = 0.0
	for i: int in range(1, chemin.size()):
		longueur += chemin[i].distance_to(chemin[i - 1])
	var ecart: Vector3 = chemin[-1] - a
	var depart: Vector3 = chemin[0] - de
	print("[passages] %-60s %6.1f m, finit à %.2f m du but" % [nom, longueur, Vector2(ecart.x, ecart.z).length()])
	if Vector2(ecart.x, ecart.z).length() > ECART_ACCEPTE or Vector2(depart.x, depart.z).length() > ECART_ACCEPTE:
		_probleme("chemin incomplet : " + nom)


func _probleme(texte: String) -> void:
	_problemes += 1
	print("[passages] PROBLÈME, ", texte)
