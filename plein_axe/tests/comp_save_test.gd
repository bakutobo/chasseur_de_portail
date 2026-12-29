extends "comp_util.gd"
## Sauvegarde puis chargement identique, reprise à l'identique, fichiers abîmés.

const Career := preload("res://competitions/career.gd")
const Season := preload("res://competitions/season_mode.gd")
const Cup := preload("res://competitions/cup_mode.gd")
const Tournament := preload("res://competitions/tournament_mode.gd")

const DIR := "user://test_saves"

var saver: Node


func run_tests() -> void:
	saver = root.get_node("SaveGame")
	saver.directory = DIR
	_wipe()
	_career()
	_other_modes()
	_damaged()
	_wipe()


func _wipe() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR + "/" + file)
		DirAccess.remove_absolute(DIR)


func _picture(mode) -> PackedByteArray:
	return var_to_bytes([mode.prepare_save(), Link.snapshot()])


func _advance(mode, days: int) -> void:
	for i in days:
		mode.advance_day()


func _career() -> void:
	Link.fresh()
	var c = Career.create(db().clubs()[3].id, "Sam", 9)
	c.autosave_enabled = false
	c.stop_on_offers = false
	# Deux saisons entamées : joueurs transférés, jeunes, retraités, prêts.
	_advance(c, 420)
	var club: TeamData = c.user_team()
	for p: PlayerData in club.players.duplicate():
		if c.loan_out(p.id).ok:
			break
	club.tactics["pressing"] = 0.91
	c.set_lineup(club.lineup.duplicate(), club.bench.duplicate())
	c.set_training("technical", 2)
	var before := _picture(c)
	var t0 := Time.get_ticks_usec()
	check(saver.save_game("Carrière 1", c), "sauvegarde : " + saver.last_error)
	var save_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var size := FileAccess.open(saver.path_of("Carrière 1"), FileAccess.READ).get_length()
	_advance(c, 90)
	var later := _picture(c)
	t0 = Time.get_ticks_usec()
	var d = saver.load_game("Carrière 1")
	var load_ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("Carrière (saison 2) : fichier %.0f Ko, écriture %.0f ms, lecture %.0f ms" % [size / 1024.0, save_ms, load_ms])
	if not check(d != null, "chargement : " + saver.last_error):
		return
	d.autosave_enabled = false
	d.stop_on_offers = false
	check(_picture(d) == before, "état rechargé différent de l'état enregistré")
	for l: Dictionary in db().leagues():
		check(Array(l.team_ids) == d.league_teams(l.id), "Db.leagues() suit les montées après chargement")
	check(d.user_team().tactic("pressing") == 0.91 and d.state.training.focus == "technical", "réglages conservés")
	for p: PlayerData in d.youth_players() + d.free_agents() + d.squad():
		check(p != null and p.attrs.size() >= 25, "joueur incomplet après chargement")
	for p: PlayerData in db().clubs()[10].players:
		check(db().player(p.id) == p and db().team_of(p.id) == db().clubs()[10], "Db cohérente")
	check(db().free_agents().size() == d.state.free_agents.size(), "liste des libres de Db")
	_advance(d, 90)
	check(_picture(d) == later, "la partie rechargée ne se déroule pas à l'identique")
	var list: Array = saver.list_saves()
	check(list.size() == 1 and list[0].club == d.user_team().name and list[0].season == "2028-2029"
		and list[0].kind == "career" and list[0].date != "", "liste des sauvegardes : " + str(list))
	# Sauvegarde automatique après un match.
	d.autosave_enabled = true
	d.next_match_config()
	check(d.sim_next_match() != null and saver.has_save("auto"), "sauvegarde automatique")
	check(saver.list_saves().size() == 2, "deux emplacements")
	saver.delete_save("auto")
	check(not saver.has_save("auto"), "suppression")


func _other_modes() -> void:
	var makers := {
		"saison": func(): return Season.create("kel1", db().leagues()[2].team_ids[2], 4),
		"coupe": func(): return Cup.create(range(1, 17), 3, "Coupe d'essai", 4),
		"tournoi": func(): return Tournament.create(db().nations()[2].id, 4),
	}
	for kind: String in makers:
		var m = makers[kind].call()
		m.autosave_enabled = false
		m.sim_next_match()
		m.sim_next_match()
		var before := _picture(m)
		check(saver.save_game(kind, m), "sauvegarde " + kind)
		m.simulate_to_end()
		var champion: int = m.champion()
		var d = saver.load_game(kind)
		if not check(d != null, "chargement " + kind):
			continue
		d.autosave_enabled = false
		check(_picture(d) == before, kind + " : état différent")
		d.simulate_to_end()
		check(d.champion() == champion, kind + " : autre champion après rechargement")


func _damaged() -> void:
	Link.fresh()
	var m = Cup.create(range(1, 9), 1, "Coupe", 8)
	m.autosave_enabled = false
	saver.delete_save("abime")
	check(saver.save_game("abime", m), "première écriture")
	m.sim_next_match()
	check(saver.save_game("abime", m), "seconde écriture")
	var path: String = saver.path_of("abime")
	check(FileAccess.file_exists(path + ".bak") and not FileAccess.file_exists(path + ".tmp"), "copie de secours")
	var good := FileAccess.get_file_as_bytes(path)
	var broken := good.duplicate()
	broken[broken.size() - 5] ^= 0xff
	_write(path, broken)
	var d = saver.load_game("abime")
	check(d != null and not d.cup().fixtures[0].played, "secours après un octet abîmé : la version d'avant")
	_write(path, good.slice(0, good.size() / 2))
	check(saver.load_game("abime") != null, "secours après un fichier tronqué")
	_write(path, good)
	# Une sauvegarde abîmée ne doit pas devenir la copie de secours.
	_write(path, "n'importe quoi".to_utf8_buffer())
	check(saver.save_game("abime", m), "réécriture par-dessus un fichier abîmé")
	check(saver._read(path + ".bak").size() > 0 and saver._read(path).size() > 0, "les deux copies sont saines")
	saver.delete_save("abime")
	check(not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"), "suppression complète")
	check(saver.load_game("abime") == null and saver.last_error != "", "emplacement vide")
	_write(path, "PAXE".to_utf8_buffer())
	check(saver.load_game("abime") == null, "fichier minuscule")
	var future := good.duplicate()
	future.encode_u32(4, 99)
	_write(path, future)
	check(saver.load_game("abime") == null, "version plus récente refusée")
	saver.delete_save("abime")
	check(saver.path_of("../../évasion?").get_base_dir() == DIR, "nom d'emplacement nettoyé : " + saver.path_of("../../évasion?"))
	# Aucun objet (donc aucun script) ne peut sortir d'un fichier.
	print("(L'erreur « ERR_UNAUTHORIZED » qui suit est voulue : un objet glissé dans des données est refusé.)")
	var evil := RefCounted.new()
	var decoded: Variant = bytes_to_var(var_to_bytes_with_objects({"state": evil}))
	check(decoded == null or not decoded.get("state") is RefCounted, "décodage sans objets")


func _write(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
