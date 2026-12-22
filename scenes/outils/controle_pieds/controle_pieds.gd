extends Node
## ControlePieds : mesure l'écart entre les pieds du héros et le vrai sol
## (les marches qu'on voit) dans les escaliers du château, sans puis avec
## `PiedsAuSol`.
##
## On démarre le vrai jeu, on passe au château, puis on pose le héros, debout
## au repos, à plusieurs endroits : l'escalier du hall, l'escalier en
## colimaçon de la tour, l'escalier de la crypte, l'estrade du trône. Pour
## chaque pied : écart = hauteur de la semelle − hauteur de la marche sous
## le pied (+ : le pied flotte, − : il s'enfonce dans la marche).
##
## Lancer, depuis le dossier du jeu :
##     godot --headless --path . res://scenes/outils/controle_pieds/controle_pieds.tscn
## Le rapport va dans `captures/controles/pieds_<date>.md`.
##
## Pour filmer les pieds (une caméra près des jambes, à chaque endroit) :
##     godot --path . --write-movie captures/pieds.avi --fixed-fps 30 res://scenes/outils/controle_pieds/controle_pieds.tscn -- --film=avec
## (`--film=sans` : la même chose sans les pieds au sol, pour comparer.)

const CHATEAU: String = "res://scenes/zones/chateau/chateau.tscn"
const IMAGES_POUR_SE_POSER: int = 40

var _lignes: PackedStringArray = PackedStringArray()
# La mesure se fait pendant `skeleton_updated` : c'est le seul moment où la
# pose corrigée par `PiedsAuSol` est lisible (après, Godot remet la pose du geste).
var _derniere_mesure: Array[float] = []
var _heros: Node3D = null


func _ready() -> void:
	var jeu: Node = (load("res://scenes/principal/principal.tscn") as PackedScene).instantiate()
	add_child(jeu)
	await get_tree().create_timer(1.0).timeout
	Partie.changer_zone(CHATEAU)
	await get_tree().create_timer(1.5).timeout
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	var pieds: PiedsAuSol = heros.find_children("PiedsAuSol", "", true, false)[0] as PiedsAuSol
	var squelette: Skeleton3D = pieds.get_skeleton()
	_heros = heros
	squelette.skeleton_updated.connect(func() -> void: _derniere_mesure = _ecart_des_pieds(squelette, heros))
	var points: Array = _endroits_a_tester()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--film="):
			await _filmer(heros, pieds, points, argument.ends_with("avec"))
			get_tree().quit()
			return
	var bilans: Dictionary = {}
	for avec: bool in [false, true]:
		pieds.influence = 1.0 if avec else 0.0
		var ecarts: Array[float] = []
		var detail: PackedStringArray = PackedStringArray()
		for endroit: Array in points:
			heros.teleporter(endroit[1], Vector3.FORWARD)
			for _image: int in IMAGES_POUR_SE_POSER:
				await get_tree().physics_frame
			var mesure: Array[float] = _derniere_mesure.duplicate()
			ecarts.append_array(mesure)
			detail.append("| %s | %s | %.1f | %.1f |" % [endroit[0], "avec" if avec else "sans",
					mesure[0] * 100.0, mesure[1] * 100.0])
		bilans[avec] = {"ecarts": ecarts, "detail": detail}
	_ecrire(bilans)
	get_tree().quit()


func _filmer(heros: Heros, pieds: PiedsAuSol, points: Array, avec: bool) -> void:
	pieds.influence = 1.0 if avec else 0.0
	var camera: Camera3D = Camera3D.new()
	camera.fov = 50.0
	add_child(camera)
	camera.make_current()
	for endroit: Array in points.slice(0, 6) + points.slice(-1):
		heros.teleporter(endroit[1], Vector3.FORWARD)
		for _image: int in 75:
			await get_tree().process_frame
			var vers_le_centre: Vector3 = Vector3(-heros.global_position.x, 0.0, -100.0 - heros.global_position.z)
			var cote: Vector3 = vers_le_centre.normalized() if vers_le_centre.length() > 0.1 else Vector3.RIGHT
			camera.global_position = heros.global_position + cote * 2.2 + Vector3.UP * 0.9
			camera.look_at(heros.global_position + Vector3.UP * 0.5)


# Le colimaçon (centre (0, -100), rayon moyen 2,8 m, de y 6,4 à -3), les
# escaliers droits du hall et de la crypte, et l'estrade du trône
# (d'après `assets/modeles/scripts_blender/chateau.py`).
func _endroits_a_tester() -> Array:
	var points: Array = []
	var debut: float = deg_to_rad(-65.0)
	var fin: float = deg_to_rad(425.0)
	for i: int in 6:
		var a: float = lerpf(debut, fin, (i + 1) / 7.0)
		var y: float = lerpf(6.4, -3.0, (i + 1) / 7.0)
		points.append(["colimaçon %d" % (i + 1), Vector3(cos(a) * 2.8, y + 0.4, -(100.0 + sin(a) * 2.8))])
	for i: int in 3:
		var t: float = (i + 1) / 4.0
		points.append(["escalier du hall %d" % (i + 1), Vector3(0.0, lerpf(0.0, 6.4, t) + 0.4, -lerpf(50.0, 62.0, t))])
		points.append(["escalier de la crypte %d" % (i + 1), Vector3(0.0, lerpf(-3.0, 0.0, t) + 0.4, -lerpf(128.6, 136.0, t))])
	# L'estrade : le bas, le milieu et le haut des sept marches.
	for i: int in 3:
		var t: float = [0.2, 0.5, 0.85][i]
		points.append(["marches de l'estrade %d" % (i + 1), Vector3(1.5, lerpf(0.0, 1.2, t) + 0.4, -lerpf(174.2, 176.0, t))])
	return points


# Pour chaque pied : la semelle (cheville − sa hauteur au repos) moins le sol dessous.
func _ecart_des_pieds(squelette: Skeleton3D, heros: Node3D) -> Array[float]:
	var resultat: Array[float] = []
	var monde: PhysicsDirectSpaceState3D = squelette.get_world_3d().direct_space_state
	for nom: String in ["LeftFoot", "RightFoot"]:
		var os: int = squelette.find_bone(nom)
		var taille: float = absf(squelette.global_basis.get_scale().y)
		var cheville: Vector3 = squelette.global_transform * squelette.get_bone_global_pose(os).origin
		var semelle: float = cheville.y - squelette.get_bone_global_rest(os).origin.y * taille
		var question: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
				cheville + Vector3.UP * 0.8, cheville + Vector3.DOWN * 1.5, SolDesPieds.COUCHE)
		var touche: Dictionary = monde.intersect_ray(question)
		resultat.append(semelle - (touche["position"] as Vector3).y if not touche.is_empty() else 0.0)
	return resultat


func _ecrire(bilans: Dictionary) -> void:
	var date: String = Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	_lignes.append("# Contrôle des pieds — %s" % date)
	_lignes.append("")
	_lignes.append("Écart = semelle − marche sous le pied, en cm (+ : flotte, − : s'enfonce). Héros debout au repos.")
	_lignes.append("")
	for avec: bool in [false, true]:
		var ecarts: Array[float] = bilans[avec]["ecarts"]
		var moyenne: float = 0.0
		var pire: float = 0.0
		for e: float in ecarts:
			moyenne += absf(e)
			pire = maxf(pire, absf(e))
		moyenne /= maxi(1, ecarts.size())
		var titre: String = "AVEC les pieds au sol" if avec else "SANS (comme avant)"
		_lignes.append("**%s : écart moyen %.1f cm, pire %.1f cm.**" % [titre, moyenne * 100.0, pire * 100.0])
		_lignes.append("")
		print("%s : écart moyen %.1f cm, pire %.1f cm" % [titre, moyenne * 100.0, pire * 100.0])
	_lignes.append("| Endroit | Pieds au sol | Pied gauche (cm) | Pied droit (cm) |")
	_lignes.append("|---|---|---|---|")
	for avec: bool in [false, true]:
		_lignes.append_array(bilans[avec]["detail"])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://captures/controles/"))
	var chemin: String = "res://captures/controles/pieds_%s.md" % date
	var fichier: FileAccess = FileAccess.open(chemin, FileAccess.WRITE)
	fichier.store_string("\n".join(_lignes) + "\n")
	fichier.close()
	print("Rapport : " + ProjectSettings.globalize_path(chemin))
