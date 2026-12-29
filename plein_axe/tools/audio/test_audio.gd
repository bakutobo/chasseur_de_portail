extends SceneTree
## Essai sans écran et muet :
## Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tools/audio/test_audio.gd
## Ne modifie pas les réglages du joueur : les volumes sont changés en mémoire seulement.

var _errors := 0
var _capture: AudioEffectCapture
var _peak := 0.0
var _sum := 0.0
var _count := 0


func _init() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_errors += 1
		printerr("ÉCHEC : ", what)


## Attend `seconds` en lisant ce qui sort réellement du bus Master (le pilote muet mixe quand même).
func _listen(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
		for v in _capture.get_buffer(_capture.get_frames_available()):
			_peak = maxf(_peak, maxf(absf(v.x), absf(v.y)))
			_sum += (v.x * v.x + v.y * v.y) * 0.5
			_count += 1


func _measure(label: String, seconds: float) -> float:
	_capture.clear_buffer()
	_peak = 0.0
	_sum = 0.0
	_count = 0
	await _listen(seconds)
	var rms := linear_to_db(sqrt(_sum / maxi(_count, 1)) + 1e-9)
	print("%-28s crête %6.1f dB   RMS %6.1f dB   (%d échantillons)" % [label, linear_to_db(_peak + 1e-9), rms, _count])
	_check(_peak < 1.0, "saturation : " + label)
	return rms


func _run() -> void:
	await process_frame
	var hub: Node = root.get_node("AudioHub")
	var settings: Node = root.get_node("Settings")
	var db_node: Node = root.get_node("Db")
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 2.0
	AudioServer.add_bus_effect(0, _capture)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 18, 40)
	camera.rotation.x = -0.4
	root.add_child(camera)
	camera.make_current()

	for bus: String in ["Musique", "Foule", "Effets", "Voix"]:
		_check(AudioServer.get_bus_index(bus) > 0, "bus " + bus)

	# Tous les fichiers se chargent, les boucles ont une durée.
	var files := 0
	for folder: String in ["sfx", "ui", "crowd", "music"]:
		for f in DirAccess.get_files_at("res://assets/audio/" + folder):
			if f.ends_with(".ogg.import"):
				var s: AudioStream = load("res://assets/audio/%s/%s" % [folder, f.trim_suffix(".import")])
				_check(s != null and s.get_length() > 0.05, "chargement " + f)
				files += 1
	print("fichiers chargés : ", files)

	for n: String in ["move", "select", "back", "error", "whoosh", "coin"]:
		hub.recent.clear()
		hub.play_ui(n)
		_check(hub.recent.has("ui/" + n), "play_ui " + n)
	await _measure("interface", 0.6)

	for mood: String in ["menu", "prematch", "celebration", "none", "menu"]:
		hub.play_music(mood)
		await _listen(0.3)
	await _measure("musique de menu", 3.0)

	# Enchaînement des deux morceaux du menu.
	var slot: int = hub._music_current
	var before: String = hub._music[slot].stream.resource_path
	hub._music[slot].seek(hub._music[slot].stream.get_length() - 0.3)
	await _listen(1.0)
	_check(hub._music[slot].playing and hub._music[slot].stream.resource_path != before, "enchaînement du menu")
	hub.play_music("none")

	var teams: Array = db_node.clubs()
	var home: TeamData = teams[0] if teams.size() > 1 else TeamData.new()
	var away: TeamData = teams[1] if teams.size() > 1 else TeamData.new()
	hub.start_match_ambience(home, away, 45000.0)
	hub.set_excitement(0.0, -1)
	await _listen(2.0)
	var calm: float = await _measure("foule calme", 3.0)
	hub.set_excitement(1.0, 0)
	await _listen(1.5)
	var hot: float = await _measure("foule excitée", 3.0)
	_check(hot > calm + 4.0, "l'excitation doit monter le niveau (%.1f -> %.1f)" % [calm, hot])

	# Bouclage réel dans Godot : on saute près de la fin, le lecteur doit continuer.
	for p: AudioStreamPlayer in hub._loops:
		p.seek(p.stream.get_length() - 0.2)
	await _listen(0.8)
	for p: AudioStreamPlayer in hub._loops:
		_check(p.playing and p.get_playback_position() < 3.0, "bouclage " + p.stream.resource_path)

	hub._chant_wait = 0.0
	hub._boost = 0.0
	await _listen(0.3)
	_check(hub._chant.playing, "chant lancé")

	var datas := {
		MT.Ev.WHISTLE: [{ "kind": "short" }, { "kind": "long" }, { "kind": "end" }],
		MT.Ev.BALL_KICK: [{ "power": 0.1, "kind": 0 }, { "power": 0.5 }, { "power": 1.0 }],
		MT.Ev.BALL_BOUNCE: [{ "speed": 9.0 }, { "speed": 0.2 }],
		MT.Ev.POST: [{ "speed": 20.0 }],
		MT.Ev.SHOT: [{ "xg": 0.4, "on_target": true, "dist": 12.0, "speed": 25.0, "header": false }],
		MT.Ev.SAVE: [{ "held": true, "hard": true }],
		MT.Ev.GOAL: [{ "scorer": 9, "assist": -1, "own_goal": false, "penalty": false, "minute": 12 }],
		MT.Ev.FOUL: [{ "victim": 3, "severity": 0.9, "free_kick_dist": 20.0 }, { "victim": 15 }],
		MT.Ev.YELLOW: [{ "second": false }], MT.Ev.RED: [{ "second": true }],
		MT.Ev.SHOOTOUT_KICK: [{ "scored": true }, { "scored": false }],
		MT.Ev.OFFSIDE: [{ "line_x": 20.0 }], MT.Ev.ADDED_TIME: [{ "minutes": 3 }],
		MT.Ev.PERIOD_START: [{ "period": 1 }], MT.Ev.PASS: [{ "kind": 1, "to": 4, "dist": 12.0 }],
		MT.Ev.SUBSTITUTION: [{ "out": null, "in": null }],
	}
	var events := 0
	for type: int in MT.Ev.values():
		for data: Dictionary in datas.get(type, [{}]):
			for team in [0, 1]:
				hub._last_ms.clear()
				hub.on_event({ "type": type, "tick": 0, "clock": 0.0, "team": team, "player": 3,
					"pos": Vector3(20, 0, 5), "data": data }, Vector3.ZERO)
				events += 1
		await process_frame
	print("événements envoyés : ", events, " sur ", MT.Ev.size(), " types")

	# Limite de répétition.
	hub.stop_all()
	await _listen(0.2)
	hub._last_ms.clear()
	hub.recent.clear()
	for i in 30:
		hub.footstep(Vector3(i, 0, 0), 6.0)
	_check(hub.recent.size() == 1, "limite des pas (%d)" % hub.recent.size())
	hub.footstep(Vector3.ZERO, 0.1)

	# Pire cas : réglages au maximum, but, musique, frappes et sifflet ensemble.
	for k: String in ["vol_master", "vol_music", "vol_crowd", "vol_sfx", "vol_voice"]:
		settings.values[k] = 1.0
		settings.changed.emit(k)
	hub.stop_all()
	hub.start_match_ambience(home, away, 1.0)
	hub.play_music("celebration")
	hub.set_excitement(1.0, 0)
	await _listen(1.5)
	hub._last_ms.clear()
	for type: int in [MT.Ev.GOAL, MT.Ev.BALL_NET, MT.Ev.BALL_KICK, MT.Ev.WHISTLE, MT.Ev.POST]:
		hub.on_event({ "type": type, "team": 0, "pos": Vector3(50, 0, 0), "data": { "power": 1.0, "kind": "long" } }, Vector3(40, 0, 0))
	await _measure("pire cas (tout ensemble)", 4.0)

	# Sons placés seuls : ils sortent bien (caméra présente).
	hub.stop_all()
	await _listen(0.3)
	hub._last_ms.clear()
	hub.on_event({ "type": MT.Ev.BALL_KICK, "pos": Vector3(0, 0, 0), "data": { "power": 1.0 } }, Vector3.ZERO)
	var kick: float = await _measure("frappe seule en 3D", 0.5)
	_check(kick > -60.0, "le son 3D doit sortir")

	hub.start_match_ambience(home, away, 0.5)
	hub.stop_match_ambience()
	await _listen(2.2)
	for p: AudioStreamPlayer in hub._loops:
		_check(not p.playing, "arrêt de l'ambiance")
	await _measure("après arrêt", 0.4)
	hub.stop_all()
	await _listen(0.3)
	print("RÉSULTAT : ", "tout passe" if _errors == 0 else "%d échec(s)" % _errors)
	quit(1 if _errors > 0 else 0)
