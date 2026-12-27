extends Node
## MesureZones : mesure ce que coûte chaque zone du vrai jeu, image par image.
##
## Pour chaque zone (les villes, les donjons, l'arène) :
##   1. le temps des images (moyenne, pire, nombre d'images de plus de 20 ms),
##      le temps de la carte graphique (GPU) et du processeur (CPU) ;
##   2. le même, caméra tournée vers les quatre côtés ;
##   3. « qui coûte quoi » côté GPU : on coupe un effet à la fois (ombres,
##      SSAO, brouillard...) et on regarde ce qu'on gagne ;
##   4. « qui coûte quoi » côté CPU : on arrête les scripts d'une sorte à la
##      fois (tous les habitants, tous les pigeons...) et on regarde le gain.
##
## Lancer EN FENÊTRE (la carte graphique doit vraiment dessiner), depuis le
## dossier du jeu :
##     godot --path . res://scenes/outils/mesure_zones/mesure_zones.tscn -- --sortie=C:/chemin/mesures.json
## Options : `--zones=ville,chateau` (les zones à mesurer), `--vsync` (garder
## la synchronisation verticale ; sans, on voit le vrai maximum d'images/s).

const ZONES: Dictionary = {
	"ville": "res://scenes/zones/ville_accueil/ville_accueil.tscn",
	"chateau": "res://scenes/zones/chateau/chateau.tscn",
	"donjon": "res://scenes/zones/donjon_ville/donjon_ville.tscn",
	"arene": "res://scenes/zones/arene_test/arene_test.tscn",
	"brumefer": "res://scenes/zones/brumefer/brumefer.tscn",
	"mine": "res://scenes/zones/mine/mine.tscn",
	"vertombre": "res://scenes/zones/vertombre/vertombre.tscn",
	"ronciere": "res://scenes/zones/ronciere/ronciere.tscn",
}
const ATTENTE_ZONE: float = 5.0
const DUREE_BASE: float = 6.0
const DUREE_ESSAI: float = 2.0
const SEUIL_A_COUP_MS: float = 20.0

var _durees: Array[float] = []
var _gpu: Array[float] = []
var _cpu_rendu: Array[float] = []
var _scripts: Array[float] = []
var _physique: Array[float] = []
var _avant: int = 0
var _note: bool = false
var _resultats: Dictionary = {}
var _jeu: Node = null
var _rapide: bool = false
var _ab: bool = false


func _process(_delta: float) -> void:
	var maintenant: int = Time.get_ticks_usec()
	if _note and _avant > 0:
		_durees.append((maintenant - _avant) / 1000.0)
		var vue: RID = get_viewport().get_viewport_rid()
		_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vue))
		_cpu_rendu.append(RenderingServer.viewport_get_measured_render_time_cpu(vue))
		_scripts.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		_physique.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_avant = maintenant


func _ready() -> void:
	process_priority = -1000
	var sortie: String = OS.get_user_data_dir() + "/mesures_zones.json"
	var choisies: PackedStringArray = PackedStringArray(ZONES.keys())
	var garder_vsync: bool = false
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--sortie="):
			sortie = argument.trim_prefix("--sortie=")
		elif argument.begins_with("--zones="):
			choisies = argument.trim_prefix("--zones=").split(",")
		elif argument == "--vsync":
			garder_vsync = true
		elif argument == "--rapide":
			_rapide = true
		elif argument == "--ab":
			_ab = true
	if not garder_vsync:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_resultats["machine"] = {
		"carte": RenderingServer.get_video_adapter_name(),
		"fabricant": RenderingServer.get_video_adapter_vendor(),
		"api": RenderingServer.get_video_adapter_api_version(),
		"ecran_hz": DisplayServer.screen_get_refresh_rate(),
		"fenetre": str(DisplayServer.window_get_size()),
		"physique_hz": Engine.physics_ticks_per_second,
		"interpolation_physique": ProjectSettings.get_setting("physics/common/physics_interpolation", false),
		"vsync": garder_vsync,
	}
	print("[mesure] machine : ", _resultats["machine"])

	_jeu = (load("res://scenes/principal/principal.tscn") as PackedScene).instantiate()
	add_child(_jeu)
	await _attendre(1.0)
	for nom: String in choisies:
		if not ZONES.has(nom):
			continue
		_resultats[nom] = await _mesurer_zone(ZONES[nom])
		print("[mesure] ", nom, " : ", JSON.stringify(_resultats[nom].get("base", {})))
	var fichier: FileAccess = FileAccess.open(sortie, FileAccess.WRITE)
	if fichier != null:
		fichier.store_string(JSON.stringify(_resultats, "\t"))
		fichier.close()
	print("[mesure] fini, écrit dans ", sortie)
	get_tree().quit()


func _mesurer_zone(chemin: String) -> Dictionary:
	var debut_chargement: int = Time.get_ticks_msec()
	Partie.changer_zone(chemin)
	await get_tree().process_frame
	await get_tree().process_frame
	var resultat: Dictionary = {"chargement_ms": Time.get_ticks_msec() - debut_chargement}
	var heros: Node = get_tree().get_first_node_in_group(&"heros")
	if heros == null:
		heros = _jeu.find_child("Heros", true, false)
	_rendre_invincible(heros)
	await _attendre(ATTENTE_ZONE)
	_rendre_invincible(heros)
	resultat["base"] = await _periode(DUREE_BASE)
	resultat["compte"] = _compter(Partie.zone_actuelle)
	if _rapide:
		return resultat
	if _ab:
		resultat["ab"] = await _essais_ab()
		return resultat

	# 2. La caméra tournée vers les quatre côtés.
	var cotes: Dictionary = {}
	if heros != null and "_angle_horizontal" in heros:
		var depart: float = heros.get("_angle_horizontal")
		for quart: int in 4:
			heros.set("_angle_horizontal", depart + quart * PI * 0.5)
			await _attendre(0.5)
			cotes[str(quart * 90)] = await _periode(DUREE_ESSAI)
		heros.set("_angle_horizontal", depart)
		await _attendre(0.5)
	resultat["cotes_camera"] = cotes

	# 3. Côté carte graphique : on coupe un effet à la fois.
	var reference: Dictionary = await _periode(DUREE_ESSAI)
	resultat["reference_essais"] = reference
	resultat["gpu_sans"] = await _essais_gpu(Partie.zone_actuelle, reference)

	# 4. Côté processeur : on arrête une sorte de script à la fois.
	resultat["cpu_sans"] = await _essais_cpu(reference)
	return resultat


func _rendre_invincible(heros: Node) -> void:
	if heros == null:
		return
	if "points_de_vie_max" in heros:
		heros.set("points_de_vie_max", 1000000)
		heros.set("points_de_vie", 1000000)


# Moyenne, pire et à-coups sur une période.
func _periode(duree: float) -> Dictionary:
	_durees.clear()
	_gpu.clear()
	_cpu_rendu.clear()
	_scripts.clear()
	_physique.clear()
	_note = true
	await _attendre(duree)
	_note = false
	var triees: Array[float] = _durees.duplicate()
	triees.sort()
	var n: int = triees.size()
	if n == 0:
		return {}
	var a_coups: int = 0
	for d: float in _durees:
		if d > SEUIL_A_COUP_MS:
			a_coups += 1
	var moyenne: float = _moyenne(_durees)
	var mediane: float = triees[n / 2]
	var irregulieres: int = 0
	for d: float in _durees:
		if d > mediane * 1.5:
			irregulieres += 1
	return {
		"mediane_ms": snappedf(mediane, 0.01),
		"irregulieres_pct": snappedf(100.0 * irregulieres / n, 0.1),
		"images_s": snappedf(1000.0 / moyenne, 0.1),
		"image_ms": snappedf(moyenne, 0.01),
		"p99_ms": snappedf(triees[mini(n - 1, int(n * 0.99))], 0.01),
		"pire_ms": snappedf(triees[n - 1], 0.01),
		"a_coups_20ms": a_coups,
		"images": n,
		"gpu_ms": snappedf(_moyenne(_gpu), 0.01),
		"gpu_pire_ms": snappedf(_gpu.max(), 0.01),
		"cpu_rendu_ms": snappedf(_moyenne(_cpu_rendu), 0.01),
		"scripts_ms": snappedf(_moyenne(_scripts), 0.01),
		"physique_ms": snappedf(_moyenne(_physique), 0.01),
		"appels_dessin": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"objets_dessines": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"triangles": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"memoire_video_mo": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 1.0),
		"corps_physiques_actifs": Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
		"noeuds": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"ennemis": get_tree().get_nodes_in_group(&"ennemis").size(),
	}


func _moyenne(valeurs: Array[float]) -> float:
	if valeurs.is_empty():
		return 0.0
	var somme: float = 0.0
	for v: float in valeurs:
		somme += v
	return somme / valeurs.size()


func _compter(zone: Node) -> Dictionary:
	var compte: Dictionary = {}
	for noeud: Node in zone.find_children("*", "", true, false):
		var sorte: String = noeud.get_class()
		if noeud is Light3D:
			sorte += "_ombre" if (noeud as Light3D).shadow_enabled else ""
		compte[sorte] = compte.get(sorte, 0) + 1
	var garde: Dictionary = {}
	for sorte: String in compte:
		if compte[sorte] >= 5 or sorte.contains("Light") or sorte.contains("Particles") \
				or sorte.contains("Animation") or sorte.contains("Skeleton") or sorte.contains("Navigation"):
			garde[sorte] = compte[sorte]
	return garde


func _essais_gpu(zone: Node, reference: Dictionary) -> Dictionary:
	var essais: Dictionary = {}
	var environnements: Array[Node] = get_tree().root.find_children("*", "WorldEnvironment", true, false)
	for noeud: Node in environnements:
		var env: Environment = (noeud as WorldEnvironment).environment
		if env == null:
			continue
		for effet: String in ["ssao_enabled", "ssil_enabled", "sdfgi_enabled", "ssr_enabled",
				"volumetric_fog_enabled", "glow_enabled", "fog_enabled"]:
			if env.get(effet):
				env.set(effet, false)
				await _attendre(0.3)
				essais[effet] = _gain(reference, await _periode(DUREE_ESSAI))
				env.set(effet, true)
				await _attendre(0.3)
	var lumieres: Array[Node] = get_tree().root.find_children("*", "Light3D", true, false)
	var directionnelles: Array[Light3D] = []
	var autres_ombres: Array[Light3D] = []
	var autres: Array[Light3D] = []
	for noeud: Node in lumieres:
		var lumiere: Light3D = noeud as Light3D
		if not lumiere.is_visible_in_tree():
			continue
		if lumiere is DirectionalLight3D:
			if lumiere.shadow_enabled:
				directionnelles.append(lumiere)
		elif lumiere.shadow_enabled:
			autres_ombres.append(lumiere)
		else:
			autres.append(lumiere)
	essais["nb_lumieres_ombre_locales"] = autres_ombres.size()
	essais["nb_lumieres_sans_ombre"] = autres.size()
	if not directionnelles.is_empty():
		essais["ombre_soleil"] = await _essai_proprietes(directionnelles, "shadow_enabled", false, reference)
	if not autres_ombres.is_empty():
		essais["ombres_lumieres_locales"] = await _essai_proprietes(autres_ombres, "shadow_enabled", false, reference)
	if not autres.is_empty():
		essais["lumieres_locales"] = await _essai_proprietes(autres, "visible", false, reference)
	var particules: Array[Node] = get_tree().root.find_children("*", "GPUParticles3D", true, false)
	if not particules.is_empty():
		essais["particules_" + str(particules.size())] = await _essai_proprietes(particules, "visible", false, reference)
	# Tout le décor caché sauf le héros : ce qui reste, c'est le coût fixe de l'image.
	var zone_3d: Node3D = zone as Node3D
	if zone_3d != null:
		essais["zone_entiere_cachee"] = await _essai_proprietes([zone_3d], "visible", false, reference)
	return essais


func _essai_proprietes(noeuds: Array, propriete: String, valeur: Variant, reference: Dictionary) -> Dictionary:
	var avant: Array = []
	for noeud: Object in noeuds:
		avant.append(noeud.get(propriete))
		noeud.set(propriete, valeur)
	await _attendre(0.3)
	var mesure: Dictionary = await _periode(DUREE_ESSAI)
	for i: int in noeuds.size():
		if is_instance_valid(noeuds[i]):
			noeuds[i].set(propriete, avant[i])
	await _attendre(0.3)
	return _gain(reference, mesure)


func _essais_cpu(reference: Dictionary) -> Dictionary:
	# Les nœuds qui tournent un script à chaque image, rangés par script.
	var par_script: Dictionary = {}
	for noeud: Node in get_tree().root.find_children("*", "", true, false):
		if noeud == self or noeud.get_script() == null:
			continue
		if not (noeud.is_processing() or noeud.is_physics_processing()):
			continue
		var chemin: String = (noeud.get_script() as Script).resource_path.get_file()
		if not par_script.has(chemin):
			par_script[chemin] = []
		par_script[chemin].append(noeud)
	var animations: Array = []
	for noeud: Node in get_tree().root.find_children("*", "AnimationMixer", true, false):
		if (noeud as AnimationMixer).active:
			animations.append(noeud)
	var essais: Dictionary = {}
	for chemin: String in par_script:
		var noeuds: Array = par_script[chemin]
		var etats: Array = []
		for noeud: Node in noeuds:
			etats.append([noeud.is_processing(), noeud.is_physics_processing()])
			noeud.set_process(false)
			noeud.set_physics_process(false)
		await _attendre(0.2)
		var mesure: Dictionary = await _periode(DUREE_ESSAI)
		for i: int in noeuds.size():
			if is_instance_valid(noeuds[i]):
				noeuds[i].set_process(etats[i][0])
				noeuds[i].set_physics_process(etats[i][1])
		var gain: Dictionary = _gain(reference, mesure)
		gain["nb"] = noeuds.size()
		essais[chemin] = gain
		await _attendre(0.2)
	var modificateurs: Array = get_tree().root.find_children("*", "SkeletonModifier3D", true, false)
	if not modificateurs.is_empty():
		var gain_m: Dictionary = await _essai_proprietes(modificateurs, "active", false, reference)
		gain_m["nb"] = modificateurs.size()
		essais["(modificateurs de squelette)"] = gain_m
	var ennemis: Array = get_tree().get_nodes_in_group(&"ennemis")
	if not ennemis.is_empty():
		var gain_e: Dictionary = await _essai_proprietes(ennemis, "process_mode", Node.PROCESS_MODE_DISABLED, reference)
		gain_e["nb"] = ennemis.size()
		essais["(tous les ennemis arretes)"] = gain_e
	if not animations.is_empty():
		var gain: Dictionary = await _essai_proprietes(animations, "active", false, reference)
		gain["nb"] = animations.size()
		essais["(animations : AnimationPlayer/Tree)"] = gain
	return essais


# Ce qu'on gagne en ms par rapport à la référence (positif = moins cher sans).
func _gain(reference: Dictionary, mesure: Dictionary) -> Dictionary:
	if mesure.is_empty() or reference.is_empty():
		return {}
	return {
		"image_ms": snappedf(reference["image_ms"] - mesure["image_ms"], 0.01),
		"gpu_ms": snappedf(reference["gpu_ms"] - mesure["gpu_ms"], 0.01),
		"cpu_rendu_ms": snappedf(reference["cpu_rendu_ms"] - mesure["cpu_rendu_ms"], 0.01),
		"scripts_ms": snappedf(reference["scripts_ms"] - mesure["scripts_ms"], 0.01),
		"physique_ms": snappedf(reference["physique_ms"] - mesure["physique_ms"], 0.01),
		"a_coups_20ms": mesure["a_coups_20ms"],
	}


func _attendre(secondes: float) -> void:
	await get_tree().create_timer(secondes, true, false, true).timeout


# Essais « A/B » : on coupe et on remet une chose plusieurs fois de suite, et on
# compare la médiane des images. Plus lent, mais insensible aux variations.
func _essais_ab() -> Dictionary:
	var groupes: Dictionary = {}
	var par_script: Dictionary = {}
	for noeud: Node in get_tree().root.find_children("*", "", true, false):
		if noeud == self or noeud.get_script() == null:
			continue
		if not (noeud.is_processing() or noeud.is_physics_processing()):
			continue
		var chemin: String = (noeud.get_script() as Script).resource_path.get_file()
		if not par_script.has(chemin):
			par_script[chemin] = []
		par_script[chemin].append(noeud)
	for chemin: String in par_script:
		groupes["script " + chemin] = par_script[chemin]
	groupes["ennemis (tout arrete)"] = get_tree().get_nodes_in_group(&"ennemis")
	groupes["modificateurs de squelette"] = get_tree().root.find_children("*", "SkeletonModifier3D", true, false)
	groupes["animations"] = get_tree().root.find_children("*", "AnimationMixer", true, false)
	groupes["particules"] = get_tree().root.find_children("*", "GPUParticles3D", true, false)
	groupes["simulateurs d'os"] = get_tree().root.find_children("*", "PhysicalBoneSimulator3D", true, false)
	var ombres: Array = []
	for l: Node in get_tree().root.find_children("*", "Light3D", true, false):
		if (l as Light3D).shadow_enabled and not l is DirectionalLight3D:
			ombres.append(l)
	groupes["ombres des lumieres locales"] = ombres
	var resultats: Dictionary = {}
	for nom: String in groupes:
		var noeuds: Array = groupes[nom]
		if noeuds.is_empty():
			continue
		var sans: Array[float] = []
		var avec: Array[float] = []
		for _cycle: int in 4:
			var etats: Array = _couper(nom, noeuds)
			await _attendre(0.25)
			sans.append((await _periode(1.0)).get("mediane_ms", 0.0))
			_remettre(nom, noeuds, etats)
			await _attendre(0.25)
			avec.append((await _periode(1.0)).get("mediane_ms", 0.0))
		resultats[nom] = {"nb": noeuds.size(), "gain_ms": snappedf(_moyenne(avec) - _moyenne(sans), 0.01),
				"avec_ms": snappedf(_moyenne(avec), 0.01)}
		print("[ab] ", nom, " ", resultats[nom])
	return resultats


func _couper(nom: String, noeuds: Array) -> Array:
	var etats: Array = []
	for n: Node in noeuds:
		if not is_instance_valid(n):
			etats.append(null)
			continue
		if nom.begins_with("script "):
			etats.append([n.is_processing(), n.is_physics_processing()])
			n.set_process(false)
			n.set_physics_process(false)
		elif nom.begins_with("ennemis"):
			etats.append(n.process_mode)
			n.process_mode = Node.PROCESS_MODE_DISABLED
		elif nom.begins_with("ombres"):
			etats.append(true)
			n.shadow_enabled = false
		elif n is AnimationMixer or n is SkeletonModifier3D:
			etats.append(n.active)
			n.active = false
		else:
			etats.append(n.visible)
			n.visible = false
	return etats


func _remettre(nom: String, noeuds: Array, etats: Array) -> void:
	for i: int in noeuds.size():
		var n: Node = noeuds[i]
		if not is_instance_valid(n) or etats[i] == null:
			continue
		if nom.begins_with("script "):
			n.set_process(etats[i][0])
			n.set_physics_process(etats[i][1])
		elif nom.begins_with("ennemis"):
			n.process_mode = etats[i]
		elif nom.begins_with("ombres"):
			n.shadow_enabled = true
		elif n is AnimationMixer or n is SkeletonModifier3D:
			n.active = etats[i]
		else:
			n.visible = etats[i]
