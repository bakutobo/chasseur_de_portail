extends RefCounted
class_name SujetDeControle
## SujetDeControle : un personnage posé sur la table du contrôle des traversées.
##
## Le contrôle (`controle_traversees.gd`) veut savoir si l'arme d'un
## personnage rentre dans son propre corps pendant un geste. Ce fichier prépare
## le personnage pour ça, et mesure une image.
##
## Le corps en capsules et la mesure de la lame sont dans
## `scripts/combat/corps_en_capsules.gd` : le jeu s'en sert aussi, pendant
## les combats, pour sortir la lame du corps (`garde_de_lame.gd`). Le contrôle
## pose la même garde que le jeu (sauf avec l'option `--sans-garde`).

## Vrai : on ne pose pas la garde de lame du jeu (pour mesurer les gestes bruts).
static var sans_garde: bool = false
## L'épée du héros, comme dans `armes.gd` : le premier quart est le manche.
const PART_DU_MANCHE_HEROS: float = 0.25

var nom: String = ""
var est_le_heros: bool = false
## Le personnage lui-même (sa scène, sans ses scripts de jeu).
var racine: Node3D = null
var squelette: Skeleton3D = null
var joueur: AnimationPlayer = null
## Les capsules, dans le repère de leur os : { nom, os, bas, haut, rayon }.
var capsules: Array[Dictionary] = []
## Les lames, dans le repère de la main : { nom, os, pied, pointe, ignore }.
var lames: Array[Dictionary] = []
## Les gestes à contrôler.
var gestes: Array[StringName] = []

# Les corrections du bras du héros (les mêmes que dans le jeu).
var _bras_arme: BrasArme = null
var _lame_basse: TenueDeLame = null
# Le corps en capsules (partagé avec le jeu).
var _corps: CorpsEnCapsules = null


## Prépare une scène de créature (un .tscn de `scenes/ennemis`).
## Répond null si la scène n'a pas de squelette ou pas d'arme.
static func depuis_une_creature(chemin: String, parent: Node) -> SujetDeControle:
	var sujet: SujetDeControle = SujetDeControle.new()
	sujet.nom = chemin.get_file().get_basename()
	# Les bras qui tiennent une arme sont un réglage de la créature (voir
	# `creature.gd`) : on le lit avant de retirer les scripts.
	var bras_armes: Array = _lire_un_reglage(chemin, &"bras_armes", ["R"])
	var geste_de_tenue: StringName = _lire_un_reglage(chemin, &"geste_de_tenue", &"repos")
	sujet.racine = _instancier_sans_scripts(chemin)
	if sujet.racine == null:
		return null
	var squelettes: Array[Node] = sujet.racine.find_children("*", "Skeleton3D", true, false)
	var joueurs: Array[Node] = sujet.racine.find_children("*", "AnimationPlayer", true, false)
	if squelettes.is_empty() or joueurs.is_empty():
		sujet.racine.free()
		return null
	parent.add_child(sujet.racine)
	sujet.squelette = squelettes[0]
	sujet.joueur = joueurs[0]
	sujet._corps = CorpsEnCapsules.mesurer(sujet.squelette)
	sujet.capsules = sujet._corps.capsules
	sujet.lames = sujet._corps.armes_peintes
	if not sans_garde:
		GardeDeLame.installer_sur_une_creature(sujet.squelette, bras_armes)
	if sujet.lames.is_empty():
		sujet.racine.queue_free()
		return null
	# Les allures de course, fabriquées comme dans le jeu (`deplacement_anime.gd`).
	if sujet.joueur.has_animation(&"repos") and sujet.squelette.find_bone(&"DEF-hips") >= 0:
		DeplacementAnime.installer(sujet.joueur, bras_armes, geste_de_tenue, false,
				_lire_un_reglage(chemin, &"gestes_propres", {}))
	# Le boss a aussi ses gestes de cinématique (voir `gestes_de_la_cinematique.gd`).
	if sujet.nom == "chevalier_neant":
		GestesDeLaCinematique.ajouter(sujet.racine)
	for geste: StringName in sujet.joueur.get_animation_list():
		sujet.gestes.append(geste)
	sujet._passer_en_mode_manuel()
	return sujet


## Prépare le héros, avec l'épée en main et ses gestes du jeu.
## `tous_les_gestes` : aussi les gestes que le jeu ne joue jamais épée en main.
static func depuis_le_heros(parent: Node, tous_les_gestes: bool) -> SujetDeControle:
	var sujet: SujetDeControle = SujetDeControle.new()
	sujet.nom = "heros"
	sujet.est_le_heros = true
	sujet.racine = _instancier_sans_scripts("res://scenes/heros/heros.tscn")
	# La caméra du héros prendrait la place de celle du contrôle.
	sujet.racine.get_node(^"PivotCamera").free()
	parent.add_child(sujet.racine)
	var modele: Node3D = sujet.racine.get_node(^"Modele/Visuel/HerosGlb")
	sujet.squelette = modele.find_children("*", "Skeleton3D", true, false)[0]

	# Comme `animation_heros.gd` : un os « Root », et les packs de gestes.
	if sujet.squelette.find_bone(&"Root") < 0:
		var racine_os: int = sujet.squelette.add_bone(&"Root")
		sujet.squelette.set_bone_parent(sujet.squelette.find_bone(&"Hips"), racine_os)
	sujet.joueur = AnimationPlayer.new()
	modele.add_child(sujet.joueur)
	sujet.joueur.root_motion_track = AnimationHeros.PISTE_RACINE
	for pack: Array in [[AnimationHeros.PACK_1, AnimationHeros.NOM_PACK_1],
			[AnimationHeros.PACK_2, AnimationHeros.NOM_PACK_2],
			[AnimationHeros.PACK_CHEVALIER, AnimationHeros.NOM_PACK_CHEVALIER]]:
		var scene_du_pack: Node = (pack[0] as PackedScene).instantiate()
		var joueur_du_pack: AnimationPlayer = scene_du_pack.find_children("*", "AnimationPlayer", true, false)[0]
		sujet.joueur.add_animation_library(pack[1], joueur_du_pack.get_animation_library(&""))
		scene_du_pack.free()

	sujet._corps = CorpsEnCapsules.mesurer(sujet.squelette)
	sujet.capsules = sujet._corps.capsules
	var epee: Node3D = sujet.racine.get_node(^"Modele/Visuel/Armes/MainDroite/Epee")

	# Les deux corrections du bras, faites comme dans `animation_heros.gd`.
	sujet._bras_arme = BrasArme.new()
	sujet.squelette.add_child(sujet._bras_arme)
	sujet._bras_arme.apprendre_la_pose(sujet.joueur.get_animation(&"Sword_Idle"),
			AnimationHeros.OS_DU_BRAS_ARME)
	sujet._lame_basse = TenueDeLame.new()
	sujet._lame_basse.os_de_la_main = sujet.squelette.find_bone(&"RightHand")
	sujet._lame_basse.lame_dans_la_main = epee.transform.basis.y.normalized()
	sujet._lame_basse.direction = AnimationHeros.DIRECTION_LAME_BASSE
	sujet.squelette.add_child(sujet._lame_basse)

	# L'épée dans la main droite, et la garde de lame : les mêmes que dans le jeu
	# (`animation_heros.gd`). La garde est posée après les autres corrections.
	var garde: GardeDeLame = GardeDeLame.installer_sur_le_heros(sujet.squelette, epee, PART_DU_MANCHE_HEROS)
	sujet.lames = garde.lames()
	if sans_garde:
		garde.active = false

	sujet.gestes = _gestes_du_heros(sujet.joueur, tous_les_gestes)
	sujet._passer_en_mode_manuel()
	return sujet


## Pose le personnage à l'instant `temps` du geste `geste`. La pose n'est
## vraiment calculée qu'à la prochaine image : mesurer pendant le signal
## `skeleton_updated` du squelette (les corrections du bras y sont faites).
## `delta` : le temps passé depuis la pose d'avant (la garde de lame s'en sert).
func poser(geste: StringName, temps: float, delta: float = 0.0) -> void:
	if est_le_heros:
		# Les mêmes règles que dans `animation_heros.gd` (bras tenu en marche,
		# lame basse au repos), à pleine force.
		_bras_arme.influence = 1.0 if AnimationHeros.GESTES_BRAS_ARME.has(geste) else 0.0
		_lame_basse.influence = 1.0 if geste == &"Idle" else 0.0
	if joueur.current_animation != geste:
		joueur.play(geste)
	joueur.seek(temps, true)
	squelette.advance(delta)


## Pose le personnage `temps` secondes après le début d'un fondu : il finissait
## le geste `depart`, et il passe au geste `arrivee` (comme dans le jeu).
## On fait le mélange nous-mêmes, os par os : au début du fondu, 100 % de la
## pose de départ ; à la fin, 100 % du nouveau geste.
func poser_un_fondu(depart: StringName, arrivee: StringName, temps: float, delta: float = 0.0) -> void:
	poser(depart, joueur.get_animation(depart).length)
	var poses_de_depart: Array[Transform3D] = []
	for os: int in squelette.get_bone_count():
		poses_de_depart.append(squelette.get_bone_pose(os))
	poser(arrivee, temps, delta)
	var duree: float = DeplacementAnime.duree_du_fondu(depart, arrivee)
	var part: float = clampf(temps / duree, 0.0, 1.0) if duree > 0.0 else 1.0
	for os: int in squelette.get_bone_count():
		var a: Transform3D = poses_de_depart[os]
		var b: Transform3D = squelette.get_bone_pose(os)
		squelette.set_bone_pose_position(os, a.origin.lerp(b.origin, part))
		squelette.set_bone_pose_rotation(os, a.basis.get_rotation_quaternion().slerp(
				b.basis.get_rotation_quaternion(), part))


## Un nouveau geste commence : la garde de lame oublie le précédent.
func oublier_la_garde() -> void:
	var garde: GardeDeLame = squelette.get_node_or_null(^"GardeDeLame") as GardeDeLame
	if garde != null:
		garde.oublier()


## Mesure la pose actuelle. Répond une ligne par capsule touchée par une lame :
## { os, lame, profondeur, point }, en mètres et dans le monde. `point` est le
## point de la lame le plus enfoncé (pour le dessin).
func mesurer() -> Array[Dictionary]:
	var resultats: Array[Dictionary] = []
	var vers_le_monde: Transform3D = squelette.global_transform
	var taille: float = absf(vers_le_monde.basis.get_scale().x)
	for lame: Dictionary in lames:
		for traversee: Dictionary in _corps.traversees(squelette, lame):
			resultats.append({
				"os": traversee["capsule"]["nom"], "lame": lame["nom"],
				"profondeur": traversee["profondeur"] * taille,
				"point": vers_le_monde * (traversee["point"] as Vector3),
			})
	return resultats


## Les deux bouts d'une capsule, dans le monde, pour la pose actuelle.
func position_de_la_capsule(capsule: Dictionary) -> Array[Vector3]:
	var os: Transform3D = squelette.global_transform * squelette.get_bone_global_pose(capsule["os"])
	return [os * (capsule["bas"] as Vector3), os * (capsule["haut"] as Vector3)]


## L'épaisseur d'une capsule dans le monde (le boss est agrandi 1,8 fois).
func rayon_de_la_capsule(capsule: Dictionary) -> float:
	var os: Transform3D = squelette.global_transform * squelette.get_bone_global_pose(capsule["os"])
	return capsule["rayon"] * absf(os.basis.get_scale().x)


## Les deux bouts d'une lame, dans le monde, pour la pose actuelle.
func position_de_la_lame(lame: Dictionary) -> Array[Vector3]:
	var main: Transform3D = squelette.global_transform * squelette.get_bone_global_pose(lame["os"])
	return [main * (lame["pied"] as Vector3), main * (lame["pointe"] as Vector3)]


## Pour le mode visuel : le squelette refait ses corrections à chaque image.
func passer_en_mode_affichage() -> void:
	squelette.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE


# --- Préparation -------------------------------------------------------------

# Charge une scène et retire tous ses scripts : on veut le corps et ses
# gestes, pas l'intelligence du personnage (il ne doit ni marcher ni attaquer).
static func _instancier_sans_scripts(chemin: String) -> Node3D:
	var scene: PackedScene = load(chemin) as PackedScene
	if scene == null:
		return null
	var racine: Node = scene.instantiate()
	if not racine is Node3D:
		racine.free()
		return null
	for noeud: Node in [racine] + racine.find_children("*", "", true, false):
		noeud.set_script(null)
	return racine


# La valeur d'un réglage (une variable exportée) d'une scène, ou `defaut`.
static func _lire_un_reglage(chemin: String, reglage: StringName, defaut: Variant) -> Variant:
	var noeud: Node = (load(chemin) as PackedScene).instantiate()
	var valeur: Variant = noeud.get(reglage)
	noeud.free()
	return defaut if valeur == null else valeur


# Le contrôle avance les gestes lui-même, image par image.
func _passer_en_mode_manuel() -> void:
	joueur.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	squelette.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL


# Les gestes que le jeu fait jouer au héros, épée en main.
static func _gestes_du_heros(lecteur: AnimationPlayer, tous_les_gestes: bool) -> Array[StringName]:
	var liste: Array[StringName] = []
	if tous_les_gestes:
		for geste: StringName in lecteur.get_animation_list():
			liste.append(geste)
		return liste
	# Se déplacer et réagir (voir `animation_heros.gd`).
	for geste: StringName in AnimationHeros.EN_BOUCLE + AnimationHeros.GESTES_BRAS_ARME + [
			AnimationHeros.ROULADE, AnimationHeros.PAS_GAUCHE, AnimationHeros.PAS_DROITE,
			AnimationHeros.PAS_ARRIERE, &"Hit_Head", &"Hit_Chest", &"ual2/Hit_Knockback_RM",
			&"ual2/LayToIdle", &"Spell_Simple_Shoot", &"ual2/Consume", &"Death01"]:
		if not liste.has(geste):
			liste.append(geste)
	# Les coups de l'épée et leurs retours en garde (voir `armes.gd`).
	for arme: Arme in Armes.creer_toutes():
		if arme.part_du_manche <= 0.0:
			continue  # Les poings : pas de lame.
		for coup: CoupArme in arme.coups:
			for geste: StringName in [coup.animation, coup.animation_retour]:
				if geste != &"" and not liste.has(geste):
					liste.append(geste)
	return liste.filter(func(geste: StringName) -> bool: return lecteur.has_animation(geste))
