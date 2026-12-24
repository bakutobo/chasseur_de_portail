extends Node
## ControleEnnemisMine : vérifie le Piocheur et le Porte-lanterne, dans la salle
## de test, sans que personne ne joue.
##
##     godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://scenes/outils/controle_mine/controle_ennemis_mine.tscn
##
## Le Piocheur : planté seulement s'il rate, 1,5 s, immobile, plus fragile.
## Le Porte-lanterne : protège ceux du cercle, pas lui-même, sans s'ajouter à
## un autre, et plus du tout dès qu'il meurt.
## Le programme répond 1 si un contrôle échoue.

const SALLE: String = "res://scenes/zones/salle_test/salle_test.tscn"
const PIOCHEUR: PackedScene = preload("res://scenes/ennemis/piocheur/piocheur.tscn")
const PORTEUR: PackedScene = preload("res://scenes/ennemis/porte_lanterne/porte_lanterne.tscn")
const RODEUR: PackedScene = preload("res://scenes/ennemis/rodeur/rodeur.tscn")

var _heros: Heros
var _zone: Node3D
var _echecs: int = 0


func _ready() -> void:
	Heros.renait_tout_seul = true   # sans l'écran de défaite
	add_child((load("res://scenes/principal/principal.tscn") as PackedScene).instantiate())
	await _images(120)
	Partie.changer_zone(SALLE)
	await _images(120)
	_zone = Partie.zone_actuelle
	for nom: String in ["Mannequins", "PortailArene", "PortailDonjon", "Fruits"]:
		if _zone.has_node(nom):
			_zone.get_node(nom).queue_free()
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	await _images(30)
	await _piocheur_qui_rate()
	await _piocheur_qui_touche()
	await _piocheur_contre_une_esquive()
	await _piocheur_contre_le_bouclier()
	await _piocheur_coupe()
	await _porte_lanterne()
	await _porte_lanterne_derriere()
	print("[ennemis] fini : ", "TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs)
	get_tree().quit(1 if _echecs > 0 else 0)


func _piocheur_qui_rate() -> void:
	var p: Piocheur = await _duel_jusqu_a_la_preparation()
	var debut: int = Engine.get_physics_frames()
	await _images(35)
	_heros.teleporter(Vector3(6.0, 0.0, 0.0), Vector3.LEFT)
	while p.etat == Creature.Etat.PREPARATION:
		await _images(1)
	_verifier(absi(Engine.get_physics_frames() - debut - 54) <= 2, "le Piocheur prévient %.2f s" % ((Engine.get_physics_frames() - debut) / 60.0))
	await _images(12)
	_verifier(p.est_plantee, "il a raté : sa pioche est plantée")
	var bec: Vector3 = p.bec_de_la_pioche()
	print("[ennemis]        bec à %.2f m de haut, à %.2f m devant lui, %.2f m de côté" % [bec.y,
			(bec - p.global_position).dot(p.direction_regard()), (bec - p.global_position).dot(p.global_basis.x)])
	_verifier(bec.y < 0.15 and bec.y > -0.35, "le bec est bien dans le sol")
	var vrai_bec: Vector3 = _bec_du_maillage(p)
	print("[ennemis]        sur le modèle : bec à %.2f m de haut, à %.2f m de la place notée dans le code" % [
			vrai_bec.y, vrai_bec.distance_to(bec)])
	_verifier(vrai_bec.y < 0.02 and vrai_bec.distance_to(bec) < 0.12, "la pioche qu'on voit est bien dans le sol, là où le code le croit")
	var place: Vector3 = p.global_position
	var vie: int = 100
	p.points_de_vie = vie
	p.recevoir_coup(_coup(4))
	_verifier(vie - p.points_de_vie == 6, "planté, un coup de 4 lui enlève %d" % (vie - p.points_de_vie))
	var duree: int = 12 - 8
	while p.est_plantee and duree < 300:
		duree += 1
		await _images(1)
	_verifier(absf(duree / 60.0 - 1.5) < 0.1, "il reste planté %.2f s" % (duree / 60.0))
	_verifier(p.global_position.distance_to(place) < 0.05, "il n'a pas bougé (%.2f m), même frappé" % p.global_position.distance_to(place))
	await _images(60)
	p.points_de_vie = vie
	p.recevoir_coup(_coup(4))
	_verifier(vie - p.points_de_vie == 4, "libéré, un coup de 4 lui enlève %d" % (vie - p.points_de_vie))
	await _nettoyer()


func _piocheur_qui_touche() -> void:
	var p: Piocheur = await _duel_jusqu_a_la_preparation()
	while p.etat == Creature.Etat.PREPARATION:
		await _images(1)
	await _images(14)
	_verifier(_heros.points_de_vie == _heros.points_de_vie_max - p.degats and not p.est_plantee,
			"il touche : le héros perd %d PV, la pioche n'est pas plantée" % (_heros.points_de_vie_max - _heros.points_de_vie))
	await _nettoyer()


func _piocheur_contre_une_esquive() -> void:
	var p: Piocheur = await _duel_jusqu_a_la_preparation()
	while p.etat == Creature.Etat.PREPARATION:
		await _images(1)
	_heros.est_intouchable = true
	_heros.set("_temps_intouchable", 1.0)
	await _images(14)
	_verifier(p.est_plantee and _heros.points_de_vie == _heros.points_de_vie_max, "esquivé : il est planté, le héros n'a rien")
	await _nettoyer()


func _piocheur_contre_le_bouclier() -> void:
	var p: Piocheur = await _duel_jusqu_a_la_preparation()
	_heros.combat().set("_temps_garde", 0.0)
	while p.etat == Creature.Etat.PREPARATION:
		await _images(1)
	_heros.combat().set("_temps_garde", 0.5)
	await _images(9)
	_verifier(not p.est_plantee and p.est_etourdi and _heros.points_de_vie == _heros.points_de_vie_max,
			"paré : il est sonné, pas planté")
	_heros.combat().set("_temps_garde", 0.0)
	await _nettoyer()


func _piocheur_coupe() -> void:
	var p: Piocheur = await _duel_jusqu_a_la_preparation()
	p.points_de_vie = 50
	await _images(20)
	p.recevoir_coup(_coup(1))
	_verifier(p.etat == Creature.Etat.POURSUITE, "frappé pendant son signal, son coup est coupé")
	await _nettoyer()


func _porte_lanterne() -> void:
	_heros.teleporter(Vector3(0, 0, 12), Vector3.FORWARD)
	var r: Creature = _poser(RODEUR, Vector3(0, 0, -6))
	var loin: Creature = _poser(RODEUR, Vector3(9, 0, -6))
	var a: PorteLanterne = _poser(PORTEUR, Vector3(1.5, 0, -7))
	for creature: Creature in [r, loin, a]:
		creature.vitesse = 0.0
		creature.points_de_vie = 100
	await _images(5)
	_verifier(PorteLanterne.est_protegee(r), "celui du cercle est protégé")
	_verifier((r.get("_voile") as Material).next_pass != null, "et on le voit (lueur au bord)")
	_verifier(not PorteLanterne.est_protegee(loin), "celui qui est loin ne l'est pas")
	_verifier(_perte(r, 4) == 2, "protégé, un coup de 4 enlève 2")
	_verifier(_perte(loin, 4) == 4, "pas protégé, un coup de 4 enlève 4")
	_verifier(_perte(a, 4) == 4, "la lanterne ne se protège pas elle-même")
	r.points_de_vie = 1
	await _images(2)
	var b: PorteLanterne = _poser(PORTEUR, Vector3(-1.5, 0, -7))
	b.vitesse = 0.0
	b.points_de_vie = 100
	r.points_de_vie = 100
	await _images(5)
	_verifier(_perte(r, 4) == 2, "deux lanternes : toujours 2, elles ne s'ajoutent pas")
	_verifier(not PorteLanterne.est_protegee(a) and not PorteLanterne.est_protegee(b), "deux lanternes ne se protègent pas l'une l'autre")
	a.points_de_vie = 1
	a.recevoir_coup(_coup(5))
	await _images(2)
	_verifier(_perte(r, 4) == 2, "la première meurt : la seconde prend le relais")
	b.points_de_vie = 1
	b.recevoir_coup(_coup(5))
	_verifier(not PorteLanterne.est_protegee(r) and _perte(r, 4) == 4, "la dernière meurt : protection coupée dans l'instant")
	_verifier((r.get("_voile") as Material).next_pass == null, "et la lueur a disparu")
	r.points_de_vie = 3
	var c: PorteLanterne = _poser(PORTEUR, Vector3(1.5, 0, -7))
	c.vitesse = 0.0
	await _images(5)
	r.recevoir_coup(_coup(4))
	_verifier(not r.est_mort and r.points_de_vie == 1, "protégé avec 3 PV, il survit à un coup de 4")
	await _images(2)
	r.recevoir_coup(_coup(4))
	_verifier(r.est_mort, "et meurt au suivant")
	await _nettoyer()


# Il se place derrière ses alliés, et laisse les autres frapper.
func _porte_lanterne_derriere() -> void:
	_heros.teleporter(Vector3.ZERO, Vector3.FORWARD)
	_heros.points_de_vie_max = 5000
	_heros.points_de_vie = 5000
	var p1: Creature = _poser(PIOCHEUR, Vector3(-2, 0, -7))
	var p2: Creature = _poser(PIOCHEUR, Vector3(2, 0, -7))
	var a: PorteLanterne = _poser(PORTEUR, Vector3(0, 0, -5))
	var plus_loin: int = 0
	var attaques: Array[int] = [0, 0]
	var avant: Array[int] = [0, 0, 0]
	var couverts: int = 0
	for i: int in 1200:
		await _images(1)
		if i < 300:
			continue
		var d: float = a.global_position.length()
		plus_loin += 1 if d > maxf(p1.global_position.length(), p2.global_position.length()) else 0
		couverts += 1 if PorteLanterne.est_protegee(p1) and PorteLanterne.est_protegee(p2) else 0
		var ici: Array[Creature] = [p1, p2, a]
		for k: int in 3:
			if ici[k].etat == Creature.Etat.ATTAQUE and avant[k] != Creature.Etat.ATTAQUE:
				attaques[1 if k == 2 else 0] += 1
			avant[k] = ici[k].etat
	_verifier(plus_loin > 800, "il est derrière les autres %d %% du temps" % (plus_loin / 9))
	_verifier(couverts > 700, "il couvre les deux Piocheurs %d %% du temps" % (couverts / 9))
	_verifier(attaques[1] <= 1 and attaques[0] >= 3, "en 15 s : %d coups de pioche, %d coup de crochet" % attaques)
	p1.recevoir_coup(_coup(9999))
	p2.recevoir_coup(_coup(9999))
	var seul: int = 0
	for i: int in 900:
		await _images(1)
		if a.etat == Creature.Etat.ATTAQUE:
			seul = i
			break
	_verifier(seul > 0, "resté seul, il vient se battre (au bout de %.1f s)" % (seul / 60.0))
	await _nettoyer()


# --- Les outils -----------------------------------------------------------------

func _duel_jusqu_a_la_preparation() -> Piocheur:
	_heros.points_de_vie = _heros.points_de_vie_max
	_heros.est_intouchable = false
	_heros.teleporter(Vector3.ZERO, Vector3.FORWARD)
	var p: Piocheur = _poser(PIOCHEUR, Vector3(0, 0, -4))
	for i: int in 900:
		await _images(1)
		if p.etat == Creature.Etat.PREPARATION:
			break
	return p


func _poser(scene: PackedScene, place: Vector3) -> Creature:
	var creature: Creature = scene.instantiate()
	_zone.add_child(creature)
	creature.global_position = place
	return creature


func _coup(degats: int) -> Coup:
	var coup := Coup.new()
	coup.degats = degats
	coup.direction = Vector3.RIGHT
	coup.force_recul = 1.0
	return coup


func _perte(creature: Creature, degats: int) -> int:
	var avant: int = creature.points_de_vie
	creature.recevoir_coup(_coup(degats))
	return avant - creature.points_de_vie


func _nettoyer() -> void:
	for noeud: Node in get_tree().get_nodes_in_group(&"ennemis"):
		noeud.queue_free()
	await _images(40)


func _images(nombre: int) -> void:
	for i: int in nombre:
		await get_tree().physics_frame


func _verifier(juste: bool, texte: String) -> void:
	print("[ennemis] ", "OK     " if juste else "ÉCHEC  ", texte)
	if not juste:
		_echecs += 1


# Le point le plus bas de la pioche qu'on voit : la place notée dans
# `piocheur.gd` peut être restée celle d'un ancien modèle.
func _bec_du_maillage(p: Piocheur) -> Vector3:
	var squelette: Skeleton3D = p.find_children("*", "Skeleton3D", true, false)[0]
	var main_: int = squelette.find_bone(Piocheur.OS_DE_LA_MAIN)
	var pose: Transform3D = squelette.global_transform * squelette.get_bone_global_pose(main_)
	var plus_bas := Vector3(0.0, INF, 0.0)
	for maillage: MeshInstance3D in p.find_children("Equipement*", "MeshInstance3D", true, false):
		for lien: int in maillage.skin.get_bind_count():
			if maillage.skin.get_bind_name(lien) != Piocheur.OS_DE_LA_MAIN and maillage.skin.get_bind_bone(lien) != main_:
				continue
			var vers_le_monde: Transform3D = pose * maillage.skin.get_bind_pose(lien)
			for surface: int in maillage.mesh.get_surface_count():
				var donnees: Array = maillage.mesh.surface_get_arrays(surface)
				var points: PackedVector3Array = donnees[Mesh.ARRAY_VERTEX]
				var os_par_point: int = donnees[Mesh.ARRAY_BONES].size() / points.size()
				for i: int in donnees[Mesh.ARRAY_BONES].size():
					if donnees[Mesh.ARRAY_BONES][i] == lien and donnees[Mesh.ARRAY_WEIGHTS][i] > 0.95:
						var point: Vector3 = vers_le_monde * points[i / os_par_point]
						if point.y < plus_bas.y:
							plus_bas = point
	return plus_bas
