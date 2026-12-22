extends Node
## Allures : fabrique et range à l'avance les allures de course de chaque
## créature (voir `scripts/animation/deplacement_anime.gd`), et la mesure de
## leur corps en capsules (`scripts/combat/corps_en_capsules.gd`, pour la
## garde de lame), héros compris.
##
## Les fabriquer pendant le jeu prend du temps (un quart de seconde pour la
## première créature, puis une vingtaine de millisecondes par sorte) : le jeu
## se figeait à l'apparition des créatures. Rangées dans
## `scripts/animation/allures/`, elles se chargent presque instantanément.
##
## À relancer quand on change les gestes d'une créature ou `deplacement_anime.gd` :
##     godot --headless --path . res://scenes/outils/allures/allures.tscn

const DOSSIER_DES_ENNEMIS: String = "res://scenes/ennemis/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DeplacementAnime.DOSSIER_DES_ALLURES))
	CorpsEnCapsules.sauver_les_mesures = true
	var heros: Node3D = (load("res://assets/modeles/chevalier/chevalier.glb") as PackedScene).instantiate()
	add_child(heros)
	CorpsEnCapsules.mesurer(heros.find_children("*", "Skeleton3D", true, false)[0])
	heros.queue_free()
	for dossier: String in DirAccess.get_directories_at(DOSSIER_DES_ENNEMIS):
		var scene: String = DOSSIER_DES_ENNEMIS + dossier + "/" + dossier + ".tscn"
		if not ResourceLoader.exists(scene):
			continue
		var bras: Array = SujetDeControle._lire_un_reglage(scene, &"bras_armes", ["R"])
		var tenue: StringName = SujetDeControle._lire_un_reglage(scene, &"geste_de_tenue", &"repos")
		var corps: Node3D = SujetDeControle._instancier_sans_scripts(scene)
		var joueurs: Array[Node] = corps.find_children("*", "AnimationPlayer", true, false)
		if joueurs.is_empty() or not (joueurs[0] as AnimationPlayer).has_animation(&"repos"):
			corps.free()
			continue
		add_child(corps)
		# Une créature qui a ses propres gestes n'a pas besoin d'allures rangées.
		var propres: Dictionary = SujetDeControle._lire_un_reglage(scene, &"gestes_propres", {})
		if propres.is_empty():
			DeplacementAnime.installer(joueurs[0], bras, tenue, true)
		CorpsEnCapsules.mesurer(corps.find_children("*", "Skeleton3D", true, false)[0])
		print("allures rangées : ", dossier)
		corps.queue_free()
	get_tree().quit()
