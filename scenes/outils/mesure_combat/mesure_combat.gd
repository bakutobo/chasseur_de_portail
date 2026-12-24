extends Node
## MesureCombat : mesure le combat tel qu'il est, sans que personne ne joue.
##
## Pourquoi : « le combat est injuste », « les coups ne s'arrêtent pas »...
## Ce sont des impressions de joueur. Pour savoir si un réglage les corrige,
## il faut des chiffres, mesurés AVANT et APRÈS, toujours de la même façon.
##
## Ce qu'il fait, dans la salle de test (mannequins, portails et fruits enlevés) :
##   1. il recopie les fiches : les temps de chaque coup du héros, et ceux de
##      chaque créature (avertissement, coup, pause, équilibre) ;
##   2. des duels : le héros (épée en main) frappe sans arrêt, sans esquiver
##      ni parer ; puis il frappe une seule fois, juste quand la créature
##      commence à prévenir (peut-on couper son attaque ?) ;
##   3. des groupes (salle 4 du château, puis un groupe avec deux mages) :
##      le héros reste immobile, puis il frappe sans arrêt ;
##   4. il compte les arrêts sur image.
## Le héros ne bouge pas : ce sont les créatures qui viennent à lui.
##
## LANCER LA MESURE, dans un terminal, depuis le dossier du jeu (sans son) :
##     godot --headless --audio-driver Dummy --path . res://scenes/outils/mesure_combat/mesure_combat.tscn
## Le rapport est écrit dans `captures/mesures/combat_<date>.md` (et affiché).
## Option, après `--` :
##     --sortie=C:/chemin/rapport.md   écrire le rapport ailleurs

const SALLE: String = "res://scenes/zones/salle_test/salle_test.tscn"
const CREATURES: Dictionary = {
	"rodeur": "res://scenes/ennemis/rodeur/rodeur.tscn",
	"garde_maudite": "res://scenes/ennemis/garde_maudite/garde_maudite.tscn",
	"ombre_rapide": "res://scenes/ennemis/ombre_rapide/ombre_rapide.tscn",
	"colosse": "res://scenes/ennemis/colosse/colosse.tscn",
	"mage_neant": "res://scenes/ennemis/mage_neant/mage_neant.tscn",
}
const BOSS: String = "res://scenes/ennemis/chevalier_neant/chevalier_neant.tscn"
const DOSSIER_DU_RAPPORT: String = "res://captures/mesures/"
## Ce qu'enlève la mesure dans la salle de test.
const A_ENLEVER: Array[String] = ["Mannequins", "PortailArene", "PortailDonjon", "Fruits"]
## Une image de physique (60 par seconde).
const IMAGE: float = 1.0 / 60.0
## Un essai s'arrête au plus tard au bout de ce temps de jeu.
const DUREE_MAX_D_UN_ESSAI: float = 25.0
## « Frapper sans arrêt » : un appui tous les tant de secondes.
const ECART_ENTRE_APPUIS: float = 0.12
## La salle 4 du château (rang 3) : + 20 % de PV et + 7 % de dégâts par salle
## (voir `salle_chateau.gd`).
const RANG_SALLE_4: int = 3
const VIE_EN_PLUS_PAR_SALLE: float = 0.2
const DEGATS_EN_PLUS_PAR_SALLE: float = 0.07
## « Au signal » : les créatures ont ce multiple de leurs PV, pour survivre à
## plusieurs essais (sinon le premier coup les tue et on ne mesure rien).
const SOLIDITE_AU_SIGNAL: float = 4.0
## « Au signal » : le héros appuie ce temps après le début de l'avertissement,
## le temps qu'il faut à un joueur pour voir le signe et réagir.
const TEMPS_DE_REACTION: float = 0.25

var _heros: Heros
var _combat: CombatHeros
var _zone: Node3D
var _rapport: PackedStringArray = []
var _sortie: String = ""
var _seulement: String = ""   # « au_signal » : ne mesurer que ces duels.

# Les compteurs d'un essai (remis à zéro au début de chaque essai).
var _coups_portes: int = 0
var _degats_portes: int = 0
var _blessures: int = 0
var _degats_recus: int = 0
var _morts_heros: int = 0
var _attaques_heros: int = 0
var _attaques_heros_coupees: int = 0
# Les arrêts sur image, pour toute la mesure.
var _gel_reel: float = 0.0
var _gels: int = 0
var _etait_fige: bool = false
var _gel_local_reel: float = 0.0
var _gels_locaux: int = 0
var _heros_etait_fige: bool = false
var _instant: int = 0


func _ready() -> void:
	Heros.renait_tout_seul = true   # sans l'écran de défaite
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--sortie="):
			_sortie = argument.get_slice("=", 1)
		if argument.begins_with("--seulement="):
			_seulement = argument.get_slice("=", 1)
	var jeu: Node = (load("res://scenes/principal/principal.tscn") as PackedScene).instantiate()
	add_child(jeu)
	await _attendre(2.0)
	Partie.changer_zone(SALLE)
	await _attendre(2.0)
	_zone = Partie.zone_actuelle
	for nom: String in A_ENLEVER:
		var noeud: Node = _zone.get_node_or_null(nom)
		if noeud != null:
			noeud.queue_free()
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	_combat = _heros.combat()
	_combat.equiper(1)
	Evenements.coup_porte.connect(_on_coup_porte)
	Evenements.heros_blesse.connect(_on_heros_blesse)
	Evenements.heros_mort.connect(_on_heros_mort)
	_combat.attaque_commencee.connect(_on_attaque_commencee)
	await _attendre(1.0)

	_titre("Mesure du combat (" + Time.get_datetime_string_from_system() + ")")
	_ligne("Héros : niveau %d, Force %d, palier de l'épée %d, %d PV." % [
			Partie.niveau, _combat.force, Partie.palier_epee, _heros.points_de_vie_max])
	if _seulement == "boss":
		await _mesurer_le_boss()
		_ecrire_le_rapport()
		get_tree().quit()
		return
	if _seulement != "au_signal":
		await _mesurer_les_fiches_et_les_duels()
	_titre("Duels : le héros frappe 0,25 s après le début de l'avertissement, le temps de réagir (créatures 4 fois plus solides, pour durer)")
	_entete_duel()
	for nom: String in ["rodeur", "ombre_rapide", "garde_maudite", "colosse"]:
		await _duel(nom, "au_signal", 0, SOLIDITE_AU_SIGNAL)
	if _seulement != "au_signal":
		await _mesurer_les_groupes()
	if _seulement == "" or _seulement == "boss":
		await _mesurer_le_boss()
	_ecrire_le_rapport()
	get_tree().quit()


func _mesurer_les_fiches_et_les_duels() -> void:
	_fiches()
	_titre("Duels : le héros frappe sans arrêt, sans esquiver ni parer")
	_entete_duel()
	for nom: String in ["rodeur", "garde_maudite", "ombre_rapide", "colosse"]:
		await _duel(nom, "frappe", 0)
	for nom: String in ["rodeur", "garde_maudite", "colosse"]:
		await _duel(nom, "frappe", RANG_SALLE_4)


# Le boss : le héros frappe sans arrêt (sans parer ni esquiver) pendant 25 s.
# Combien de fois sa jauge d'équilibre le met-elle à genoux ?
func _mesurer_le_boss() -> void:
	_titre("Boss : le héros frappe sans arrêt pendant 25 s, sans parer ni esquiver")
	_remettre_a_zero()
	_heros.points_de_vie_max = 100000
	_heros.soigner(100000)
	var boss: Boss = (load(BOSS) as PackedScene).instantiate() as Boss
	_zone.add_child(boss)
	boss.global_position = Vector3(0.0, 0.0, -4.0)
	boss.commencer_le_combat()
	var a_genoux: int = 0
	var etait_a_genoux: bool = false
	var t: float = 0.0
	var prochain_appui: float = 0.0
	while t < DUREE_MAX_D_UN_ESSAI and is_instance_valid(boss) and not boss.est_mort:
		await get_tree().physics_frame
		t += IMAGE
		var est_a_genoux: bool = boss.moment == Boss.Moment.A_GENOUX
		if est_a_genoux and not etait_a_genoux:
			a_genoux += 1
		etait_a_genoux = est_a_genoux
		if t >= prochain_appui:
			prochain_appui = t + ECART_ENTRE_APPUIS
			_appuyer()
	_ligne("- %d coups portés (%d PV), %d fois à genoux (contre parfait exclu, le héros ne pare pas), %d coups reçus (%d PV)." % [
			_coups_portes, _degats_portes, a_genoux, _blessures, _degats_recus])
	_heros.points_de_vie_max = 100
	await _nettoyer()


func _mesurer_les_groupes() -> void:
	_titre("Groupes, renforcés comme dans la salle 4")
	_ligne("| Groupe | Héros | Durée | Coups portés | Attaques lancées | Une attaque toutes les | Au plus en même temps | Coupées | Coups reçus | PV perdus | Première chute | Tuées |")
	_ligne("|---|---|---|---|---|---|---|---|---|---|---|---|")
	var salle_4: Array[String] = ["rodeur", "rodeur", "garde_maudite", "garde_maudite", "ombre_rapide"]
	var avec_mages: Array[String] = ["rodeur", "rodeur", "garde_maudite", "mage_neant", "mage_neant"]
	await _groupe("Salle 4", salle_4, "immobile")
	await _groupe("Salle 4", salle_4, "frappe")
	await _groupe("Avec 2 mages", avec_mages, "immobile")
	await _groupe("Avec 2 mages", avec_mages, "frappe")

	_titre("Arrêts sur image")
	_ligne("- Le jeu entier figé (`Engine.time_scale = 0`) : %d fois, %.0f ms en moyenne." % [
			_gels, 1000.0 * _gel_reel / maxf(1.0, _gels)])
	_ligne("- Le héros figé avec la créature touchée, le reste du jeu continue (`GelDeCoup`) : %d fois, %.0f ms en moyenne." % [
			_gels_locaux, 1000.0 * _gel_local_reel / maxf(1.0, _gels_locaux)])


func _process(_delta: float) -> void:
	# On mesure les gels du jeu entier avec la vraie horloge (le temps du jeu,
	# lui, est arrêté pendant un gel).
	var maintenant: int = Time.get_ticks_usec()
	var fige: bool = Engine.time_scale == 0.0
	if fige and _etait_fige:
		_gel_reel += (maintenant - _instant) / 1000000.0
	if fige and not _etait_fige:
		_gels += 1
	_etait_fige = fige
	# Les gels du héros seul (voir `GelDeCoup`) : le reste du jeu continue.
	var heros_fige: bool = _heros != null and GelDeCoup.est_fige(_heros)
	if heros_fige and _heros_etait_fige:
		_gel_local_reel += (maintenant - _instant) / 1000000.0
	if heros_fige and not _heros_etait_fige:
		_gels_locaux += 1
	_heros_etait_fige = heros_fige
	_instant = maintenant


# --- Les fiches ---------------------------------------------------------------

func _fiches() -> void:
	_titre("Les coups du héros, en secondes et en images (à 60 par seconde)")
	_ligne("| Arme | Coup | La lame touche à | Lame active | Fini à | Récupération après la lame | Coup suivant possible à | Geste de l'animateur | Arrêt sur image | Poids sur l'équilibre |")
	_ligne("|---|---|---|---|---|---|---|---|---|---|")
	var joueur: AnimationPlayer = _heros.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for arme: Arme in Armes.creer_toutes():
		for i: int in arme.coups.size():
			var coup: CoupArme = arme.coups[i]
			var longueur: float = joueur.get_animation(coup.animation).length \
					if joueur.has_animation(coup.animation) else -1.0
			var est_final: bool = i == arme.coups.size() - 1
			var suivant: float = coup.duree * (1.0 if est_final else CombatHeros.PART_DU_GESTE_AVANT_LE_SUIVANT)
			_ligne("| %s | %s | %s | %s à %s | %s | %s | %s | %s | %d ms | %.0f |" % [
					arme.nom, coup.nom, _s(coup.moment_touche), _s(coup.debut_frappe), _s(coup.fin_frappe),
					_s(coup.duree), _s(coup.duree - coup.fin_frappe), _s(suivant), _s(longueur),
					roundi(coup.arret_image * 1000.0), coup.force_recul])
	_ligne("")
	_ligne("Esquive : %s, intouchable %s dès la 1re image, recharge %s. Parade : fenêtre %s, recharge %s. Après un coup reçu : intouchable %s ; coup de %d PV ou plus : à terre %s." % [
			_s(Heros.DUREE_ESQUIVE), _s(Heros.DUREE_INTOUCHABLE), _s(Heros.RECHARGE_ESQUIVE),
			_s(CombatHeros.DUREE_GARDE), _s(CombatHeros.RECHARGE_GARDE),
			_s(Heros.DUREE_INTOUCHABLE_BLESSE), Heros.DEGATS_COUP_LOURD, _s(Heros.DUREE_SONNE)])

	_titre("Les créatures")
	_ligne("| Créature | PV | Dégâts | Prévient pendant | Touche ensuite à | Geste « attaque » | Pause entre deux attaques | Équilibre | Recul subi | Gestes (préparation / attaque / touché / étourdi) |")
	_ligne("|---|---|---|---|---|---|---|---|---|---|")
	for nom: String in CREATURES:
		var creature: Creature = (load(CREATURES[nom]) as PackedScene).instantiate() as Creature
		var anim: AnimationPlayer = creature.get_node("Modele/Glb/AnimationPlayer") as AnimationPlayer
		var longueurs: PackedStringArray = []
		for geste: StringName in [&"preparation", &"attaque", &"touche", &"etourdi"]:
			if not anim.has_animation(geste):
				longueurs.append("—")
				continue
			var animation: Animation = anim.get_animation(geste)
			var boucle: String = " en boucle" if animation.loop_mode != Animation.LOOP_NONE else ""
			longueurs.append(_s(animation.length) + boucle)
		_ligne("| %s | %d | %d | %s | %s | %s | %s à %s | %.0f | %.1f | %s |" % [
				nom, creature.points_de_vie_max, creature.degats, _s(creature.duree_avertissement),
				_s(creature.moment_de_la_touche), _s(creature.duree_attaque),
				_s(Creature.PAUSE_MIN), _s(Creature.PAUSE_MAX), creature.equilibre,
				creature.facteur_recul, " / ".join(longueurs)])
		creature.free()


# --- Les essais -----------------------------------------------------------------

func _entete_duel() -> void:
	_ligne("| Créature | Durée | Coups du héros portés | Attaques de la créature | Coupées par nos coups | Étourdie | Coups reçus | PV perdus | Coups du héros annulés | Issue |")
	_ligne("|---|---|---|---|---|---|---|---|---|---|")


func _duel(nom: String, mode: String, rang: int, solidite: float = 1.0) -> void:
	_remettre_a_zero()
	var creature: Creature = _poser(nom, Vector3(0.0, 0.0, -6.0), rang)
	if solidite != 1.0:
		creature.renforcer(solidite, 1.0)
	var stats: Dictionary = await _jouer([creature], mode)
	var issue: String = "créature tuée" if not is_instance_valid(creature) or creature.est_mort \
			else "créature vivante"
	if _morts_heros > 0:
		issue = "HÉROS À TERRE (%s)" % _s(stats.premiere_chute)
	_ligne("| %s%s | %s | %d (%d PV) | %d | %d | %d | %d | %d | %d sur %d | %s |" % [
			nom, " (salle 4)" if rang > 0 else ("" if solidite == 1.0 else " (solide)"), _s(stats.duree), _coups_portes, _degats_portes,
			stats.attaques, stats.coupees, stats.etourdies, _blessures, _degats_recus,
			_attaques_heros_coupees, _attaques_heros, issue])
	await _nettoyer()


func _groupe(titre: String, noms: Array[String], mode: String) -> void:
	_remettre_a_zero()
	var places: Array[Vector3] = [Vector3(-3, 0, -6), Vector3(3, 0, -6), Vector3(-5, 0, -2),
			Vector3(5, 0, -2), Vector3(0, 0, -9)]
	var creatures: Array[Creature] = []
	for i: int in noms.size():
		creatures.append(_poser(noms[i], places[i], RANG_SALLE_4))
	var stats: Dictionary = await _jouer(creatures, mode)
	var tuees: int = 0
	for creature: Creature in creatures:
		if not is_instance_valid(creature) or creature.est_mort:
			tuees += 1
	var ecart: String = _s(stats.duree / stats.attaques) if stats.attaques > 0 else "—"
	_ligne("| %s | %s | %s | %d | %d | %s | %d | %d | %d | %d | %s | %d sur %d |" % [
			titre, "immobile" if mode == "immobile" else "frappe sans arrêt", _s(stats.duree),
			_coups_portes, stats.attaques, ecart, stats.en_meme_temps, stats.coupees, _blessures,
			_degats_recus, _s(stats.premiere_chute) if _morts_heros > 0 else "aucune",
			tuees, creatures.size()])
	await _nettoyer()


# Fait vivre l'essai jusqu'à ce que les créatures soient mortes, que le héros
# tombe, ou que `DUREE_MAX_D_UN_ESSAI` soit passée. Le temps est compté en
# images de physique : un arrêt sur image ne compte donc pas.
func _jouer(creatures: Array[Creature], mode: String) -> Dictionary:
	var etats: Dictionary = {}
	var attaques: int = 0
	var coupees: int = 0
	var etourdies: int = 0
	var en_meme_temps: int = 0
	var t: float = 0.0
	var prochain_appui: float = 0.0
	var premiere_chute: float = -1.0
	var appuis_prevus: Array[float] = []   # « Au signal » : quand appuyer.
	while t < DUREE_MAX_D_UN_ESSAI:
		await get_tree().physics_frame
		t += IMAGE
		if _morts_heros > 0:
			premiere_chute = t
			break
		var vivantes: int = 0
		var occupees: int = 0   # Celles qui préviennent ou frappent à cette image.
		for creature: Creature in creatures:
			if not is_instance_valid(creature) or creature.est_mort:
				continue
			vivantes += 1
			var avant: int = etats.get(creature, -1)
			var maintenant: int = creature.etat
			if maintenant == Creature.Etat.PREPARATION or maintenant == Creature.Etat.ATTAQUE:
				occupees += 1
			if maintenant != avant:
				if maintenant == Creature.Etat.ATTAQUE:
					attaques += 1
				if maintenant == Creature.Etat.ETOURDIE:
					etourdies += 1
				# Une attaque coupée : elle prévenait, et elle repart sans avoir frappé.
				if avant == Creature.Etat.PREPARATION and maintenant != Creature.Etat.ATTAQUE:
					coupees += 1
				if maintenant == Creature.Etat.PREPARATION and mode == "au_signal":
					appuis_prevus.append(t + TEMPS_DE_REACTION)
				etats[creature] = maintenant
		en_meme_temps = maxi(en_meme_temps, occupees)
		if vivantes == 0:
			break
		if not appuis_prevus.is_empty() and t >= appuis_prevus[0]:
			appuis_prevus.pop_front()
			_appuyer()
		if mode == "frappe" and t >= prochain_appui:
			prochain_appui = t + ECART_ENTRE_APPUIS
			_appuyer()
	return {"duree": t, "attaques": attaques, "coupees": coupees, "etourdies": etourdies,
			"en_meme_temps": en_meme_temps, "premiere_chute": premiere_chute}


func _poser(nom: String, place: Vector3, rang: int) -> Creature:
	var creature: Creature = (load(CREATURES[nom]) as PackedScene).instantiate() as Creature
	_zone.add_child(creature)
	creature.global_position = place
	creature.rotation.y = atan2(place.x, place.z)  # Tournée vers le héros.
	if rang > 0:
		creature.renforcer(1.0 + VIE_EN_PLUS_PAR_SALLE * rang, 1.0 + DEGATS_EN_PLUS_PAR_SALLE * rang)
	return creature


func _remettre_a_zero() -> void:
	_heros.soigner(_heros.points_de_vie_max)
	_heros.teleporter(Vector3.ZERO, Vector3.FORWARD)
	_coups_portes = 0
	_degats_portes = 0
	_blessures = 0
	_degats_recus = 0
	_morts_heros = 0
	_attaques_heros = 0
	_attaques_heros_coupees = 0


func _nettoyer() -> void:
	for noeud: Node in _zone.get_children():
		if noeud is Ennemi or noeud is BouleNeant:
			noeud.queue_free()
	if _heros.est_mort:
		await Evenements.heros_renait
	await _attendre(1.5)


func _appuyer() -> void:
	for est_appuye: bool in [true, false]:
		var appui: InputEventAction = InputEventAction.new()
		appui.action = &"attaquer"
		appui.pressed = est_appuye
		Input.parse_input_event(appui)


# --- Les signaux ------------------------------------------------------------------

func _on_coup_porte(coup: Coup, _cible: Node3D) -> void:
	if coup.attaquant == _combat:
		_coups_portes += 1
		_degats_portes += coup.degats


func _on_heros_blesse(coup: Coup) -> void:
	_blessures += 1
	_degats_recus += coup.degats


func _on_heros_mort() -> void:
	_morts_heros += 1


func _on_attaque_commencee(_direction: Vector3) -> void:
	_attaques_heros += 1
	_surveiller_le_coup()


# Un coup du héros est « annulé » s'il s'arrête avant de toucher (le héros a
# été frappé pendant son geste).
func _surveiller_le_coup() -> void:
	var coup: CoupArme = _combat.coup_en_cours()
	var t: float = 0.0
	while coup != null and t < coup.moment_touche:
		await get_tree().physics_frame
		t += IMAGE
		if _combat.coup_en_cours() != coup:
			_attaques_heros_coupees += 1
			return


# --- Petits outils ----------------------------------------------------------------

func _ecrire_le_rapport() -> void:
	var texte: String = "\n".join(_rapport)
	print(texte)
	var chemin: String = _sortie
	if chemin == "":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER_DU_RAPPORT))
		chemin = DOSSIER_DU_RAPPORT + "combat_" \
				+ Time.get_datetime_string_from_system().replace(":", "-") + ".md"
	var fichier: FileAccess = FileAccess.open(chemin, FileAccess.WRITE)
	if fichier == null:
		push_error("Impossible d'écrire le rapport : " + chemin)
		return
	fichier.store_string(texte)
	fichier.close()


func _attendre(secondes: float) -> void:
	# Une vraie seconde, même pendant un ralenti ou un arrêt sur image.
	await get_tree().create_timer(secondes, true, false, true).timeout


func _titre(texte: String) -> void:
	_rapport.append("")
	_rapport.append("## " + texte)
	_rapport.append("")


func _ligne(texte: String) -> void:
	_rapport.append(texte)


func _s(secondes: float) -> String:
	if secondes < 0.0:
		return "—"
	return "%.2f s (%d i)" % [secondes, roundi(secondes * 60.0)]
