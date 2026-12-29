extends Node
## Autoload AudioHub : musiques, foule, bruitages du terrain et sons de l'interface.
## Voir audio/README.md. Les fichiers viennent de tools/audio/build.py.

const DIR := "res://assets/audio/"
const BUSES := { "Musique": "vol_music", "Foule": "vol_crowd", "Effets": "vol_sfx", "Voix": "vol_voice" }
const SILENT := -80.0
const UI_NAMES := ["move", "select", "back", "error", "whoosh", "coin"]
const HOME := 0

## Derniers sons lancés (pour les essais et le débogage).
var recent: Array[String] = []

var _cache: Dictionary = {}
var _last_ms: Dictionary = {}
var _rng := RandomNumberGenerator.new()

var _music: Array[AudioStreamPlayer] = []
var _music_goal: Array[float] = [0.0, 0.0]
var _music_gain: Array[float] = [0.0, 0.0]
var _music_current := 0
var _mood := "none"
var _menu_track := 1
var _duck_db := 0.0

var _loops: Array[AudioStreamPlayer] = []
var _rain: AudioStreamPlayer
var _chant: AudioStreamPlayer
var _react: Array[AudioStreamPlayer] = []
var _flat: Array[AudioStreamPlayer] = []
var _ui: Array[AudioStreamPlayer] = []
var _spatial: Array[AudioStreamPlayer3D] = []

var _in_match := false
var _raining := false
var _size := 0.7
var _level := 0.25
var _shown := 0.25
var _boost := 0.0
var _fade := 0.0
var _team := HOME
var _chant_wait := 8.0
var _chant_last := -1
var _listener := Vector3.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_setup_buses()
	for i in 2:
		_music.append(_new_player("Musique"))
		_music[i].finished.connect(_on_music_finished.bind(i))
	for n in ["calm", "attentive", "excited"]:
		var p := _new_player("Foule")
		p.stream = _stream("crowd/loop_" + n, true)
		_loops.append(p)
	_rain = _new_player("Foule")
	_rain.stream = _stream("crowd/rain", true)
	_chant = _new_player("Foule")
	for i in 8:
		_react.append(_new_player("Foule"))
	for i in 4:
		_flat.append(_new_player("Effets"))
		_ui.append(_new_player("Effets"))
	for i in 16:
		var s := AudioStreamPlayer3D.new()
		s.bus = "Effets"
		# Le volume selon la distance est calculé ici à partir de l'auditeur donné par le match ;
		# la caméra ne sert qu'au placement gauche / droite.
		s.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		add_child(s)
		_spatial.append(s)
	var settings := get_node_or_null("/root/Settings")
	if settings != null:
		settings.changed.connect(_on_setting_changed)
	_apply_volumes()


func _exit_tree() -> void:
	stop_all()


## Coupe tout immédiatement (fermeture, essais).
func stop_all() -> void:
	_in_match = false
	_mood = "none"
	_fade = 0.0
	_music_goal = [0.0, 0.0]
	_music_gain = [0.0, 0.0]
	for p in get_children():
		p.stop()


# --- API des contrats ---------------------------------------------------------

func play_ui(sound: String) -> void:
	if not UI_NAMES.has(sound):
		push_warning("AudioHub : son d'interface inconnu « %s »" % sound)
		return
	if not _allow("ui_" + sound, 40):
		return
	var pitch := 1.0 + (_rng.randf_range(-0.04, 0.04) if sound == "move" else 0.0)
	_start(_free(_ui), "ui/" + sound, 0.0, pitch)


func play_music(mood: String) -> void:
	if mood == _mood:
		return
	var file := ""
	match mood:
		"menu":
			_menu_track = 1 + _rng.randi() % 2
			file = "music/menu_%d" % _menu_track
		"prematch":
			file = "music/prematch"
		"celebration":
			file = "music/celebration"
		"none":
			pass
		_:
			push_warning("AudioHub : ambiance musicale inconnue « %s »" % mood)
			return
	_mood = mood
	_music_goal = [0.0, 0.0]
	if file.is_empty():
		return
	_music_current = 1 - _music_current
	_play_track(_music_current, file, mood != "menu")


## `size` : importance du stade de 0 à 1 (une capacité en places est aussi acceptée).
func start_match_ambience(home: TeamData, away: TeamData, size: float) -> void:
	_in_match = true
	_size = clampf(size / 60000.0 if size > 1.0 else size, 0.0, 1.0)
	_level = 0.3
	_shown = 0.3
	_boost = 0.0
	_team = HOME
	_chant_wait = 6.0
	for p in _loops:
		if not p.playing:
			# Départ à un endroit différent à chaque match.
			p.volume_db = SILENT
			p.play(_rng.randf() * p.stream.get_length() * 0.9)
	var game := get_node_or_null("/root/Game")
	_raining = game != null and game.pending != null and game.pending.weather == MT.Weather.RAIN
	if _raining:
		_rain.volume_db = SILENT
		_rain.play()
	var names := [home.name if home != null else "?", away.name if away != null else "?"]
	_note("ambiance %s - %s" % names)


func stop_match_ambience() -> void:
	_in_match = false
	_chant.stop()


## Niveau 0..1 voulu par le match ; `team` : équipe qui crée le danger (-1 = personne).
func set_excitement(level: float, team: int) -> void:
	_team = team if team >= 0 else HOME
	# Le public est surtout local : l'excitation des visiteurs s'entend moins.
	_level = clampf(level, 0.0, 1.0) * (0.65 if team == 1 else 1.0)


func on_event(ev: Dictionary, listener: Vector3) -> void:
	_listener = listener
	var type: int = ev.get("type", -1)
	var team: int = ev.get("team", -1)
	var pos: Vector3 = ev.get("pos", Vector3.ZERO)
	var data: Dictionary = ev.get("data", {})
	var home := team == HOME
	match type:
		MT.Ev.WHISTLE:
			var kind: String = data.get("kind", "short")
			if kind != "long" and kind != "end":
				kind = "short"
			if _allow("whistle_" + kind, 250):
				_start(_free(_flat), "sfx/whistle_" + kind, -3.0, 1.0)
		MT.Ev.BALL_KICK:
			var power := clampf(data.get("power", 0.5), 0.0, 1.0)
			var force := "light" if power < 0.35 else ("medium" if power < 0.72 else "strong")
			_at("kick_" + force, 3, pos, lerpf(-3.0, 1.0, power), 60)
		MT.Ev.BALL_BOUNCE:
			var speed: float = data.get("speed", 5.0)
			if speed > 1.5:
				_at("bounce", 3, pos, clampf(linear_to_db(speed / 14.0), -18.0, 0.0), 90)
		MT.Ev.BALL_NET:
			_at("net", 2, pos, 0.0, 400)
		MT.Ev.POST:
			_at("post", 2, pos, 0.0, 200)
			_crowd("aww", 2, 0.0)
			_excite(0.8)
		MT.Ev.HEADER:
			_at("impact", 3, pos, -6.0, 120)
		MT.Ev.SHOT:
			var xg: float = data.get("xg", 0.0)
			if data.get("on_target", false) or xg > 0.08:
				_crowd("rise", 2, -5.0 if home else -11.0, 1500)
				_excite(clampf(0.55 + xg, 0.0, 0.95) * (1.0 if home else 0.7))
		MT.Ev.SHOT_BLOCKED:
			_at("impact", 3, pos, -2.0, 120)
			_crowd("murmur", 2, -3.0, 1200)
		MT.Ev.SAVE:
			_at("gloves", 2, pos, 0.0, 150)
			if data.get("hard", false):
				# Arrêt du gardien local : bravo ; arrêt du visiteur : déception.
				if home:
					_crowd("cheer", 2, -2.0, 1500)
				else:
					_crowd("aww", 2, -1.0, 1500)
				_excite(0.7)
		MT.Ev.KEEPER_CLAIM:
			_at("gloves", 2, pos, -4.0, 150)
		MT.Ev.NEAR_MISS:
			_crowd("aww", 2, -1.0 if home else -8.0, 1500)
			_excite(0.65)
		MT.Ev.GOAL:
			_on_goal(team)
		MT.Ev.GOAL_DISALLOWED:
			_boost = 0.0
			_crowd("boo", 2, 0.0, 2000)
		MT.Ev.FOUL:
			_at("impact", 3, pos, 0.0, 120)
			var victim: int = data.get("victim", -1)
			# Faute sur un joueur local : le stade proteste.
			if victim >= 0 and victim < 11:
				_crowd("boo", 2, lerpf(-9.0, 0.0, data.get("severity", 0.5)), 3000)
			else:
				_crowd("murmur", 2, -3.0, 2000)
		MT.Ev.TACKLE_WON:
			_at("slide", 2, pos, -5.0, 200)
			_at("impact", 3, pos, -5.0, 120)
			if home:
				_crowd("murmur", 2, -5.0, 4000)
		MT.Ev.TACKLE_MISSED:
			_at("slide", 2, pos, -8.0, 200)
		MT.Ev.PASS_INTERCEPTED:
			_at("control", 2, pos, -3.0, 80)
			_excite(0.4)
		MT.Ev.PASS_COMPLETE:
			_at("control", 2, pos, -5.0, 80)
		MT.Ev.SKILL_USED:
			if home:
				_crowd("murmur", 2, -6.0, 5000)
		MT.Ev.OFFSIDE:
			_crowd("boo" if home else "murmur", 2, -8.0, 3000)
		MT.Ev.CORNER:
			_excite(0.65 if home else 0.45)
		MT.Ev.FREE_KICK, MT.Ev.PENALTY_AWARDED:
			_excite(0.9 if type == MT.Ev.PENALTY_AWARDED else 0.55)
			if type == MT.Ev.PENALTY_AWARDED:
				_crowd("cheer" if home else "boo", 2, 0.0, 2000)
		MT.Ev.YELLOW, MT.Ev.RED:
			var red := type == MT.Ev.RED
			# `team` est l'équipe du joueur sanctionné.
			_crowd("boo" if home else "cheer", 2, 0.0 if red else -6.0, 2000)
		MT.Ev.INJURY:
			_crowd("murmur", 2, -4.0, 3000)
		MT.Ev.SUBSTITUTION:
			_crowd("applause", 2, -6.0, 3000)
		MT.Ev.CELEBRATION:
			_crowd("applause", 2, -4.0, 6000)
		MT.Ev.HALF_TIME, MT.Ev.FULL_TIME, MT.Ev.MATCH_OVER:
			_chant.stop()
			_excite(0.5)
			_crowd("applause", 2, -2.0, 5000)
		MT.Ev.SHOOTOUT_KICK:
			var scored: bool = data.get("scored", false)
			if scored == home:
				_crowd("cheer", 2, 0.0, 800)
			else:
				_crowd("aww", 2, 0.0, 800)
			_excite(0.8)
		MT.Ev.KICKOFF, MT.Ev.PERIOD_START, MT.Ev.ADDED_TIME:
			_excite(0.45)


func footstep(pos: Vector3, speed: float) -> void:
	if speed < 0.8:
		return
	_at("step", 4, pos, lerpf(-14.0, -3.0, clampf(speed / 8.0, 0.0, 1.0)), 55)


# --- Foule et musique ---------------------------------------------------------

func _on_goal(team: int) -> void:
	_chant.stop()
	_chant_wait = 11.0
	for p in _react:
		p.stop()
	if team == HOME:
		_crowd("goal_home", 0, 0.0)
		_excite(1.0)
	else:
		# Le petit parcage explose, le reste du stade accuse le coup.
		_crowd("goal_away", 0, -1.0)
		_crowd("aww", 2, -5.0)
		_boost = 0.0
		_shown = minf(_shown, 0.2)
		_level = 0.2


func _excite(amount: float) -> void:
	_boost = maxf(_boost, amount)


func _process(delta: float) -> void:
	_process_music(delta)
	_process_crowd(delta)


func _process_music(delta: float) -> void:
	var duck := 0.0
	if _in_match:
		duck = -3.0 if _mood == "celebration" else (-5.0 if _mood == "prematch" else -11.0)
	_duck_db = move_toward(_duck_db, duck, delta * 12.0)
	for i in 2:
		var p := _music[i]
		_music_gain[i] = move_toward(_music_gain[i], _music_goal[i], delta / 0.8)
		if _music_gain[i] <= 0.0:
			if p.playing and _music_goal[i] <= 0.0:
				p.stop()
			continue
		p.volume_db = linear_to_db(_music_gain[i]) + _duck_db


func _process_crowd(delta: float) -> void:
	_fade = move_toward(_fade, 1.0 if _in_match else 0.0, delta / 1.5)
	if _fade <= 0.0:
		for p in _loops:
			if p.playing:
				p.stop()
		if _rain.playing:
			_rain.stop()
		if not _in_match:
			for p in _react:
				p.stop()
		return
	_boost = move_toward(_boost, 0.0, delta * 0.11)
	var target := maxf(_level, _boost)
	# La foule s'enflamme vite et retombe lentement.
	_shown = move_toward(_shown, target, delta * (1.2 if target > _shown else 0.18))
	var x := clampf(_shown, 0.0, 1.0) * 2.0
	var gains: Array[float] = [
		cos(minf(x, 1.0) * PI / 2.0),
		sin(minf(x, 1.0) * PI / 2.0) if x <= 1.0 else cos((x - 1.0) * PI / 2.0),
		0.0 if x <= 1.0 else sin((x - 1.0) * PI / 2.0),
	]
	var base := lerpf(-8.0, 0.0, _size)
	for i in 3:
		_loops[i].volume_db = base + linear_to_db(maxf(gains[i] * _fade, 0.0001))
	if _rain.playing:
		_rain.volume_db = -4.0 + linear_to_db(maxf(_fade, 0.0001))
	_update_chant(delta, base)


func _update_chant(delta: float, base: float) -> void:
	if not _in_match or _chant.playing:
		return
	_chant_wait -= delta
	if _chant_wait > 0.0 or _boost > 0.75:
		return
	var away := _rng.randf() < (0.45 if _team == 1 else 0.2)
	var i := _rng.randi() % 4
	if i == _chant_last:
		i = (i + 1) % 4
	_chant_last = i
	_start(_chant, "crowd/chant_%s_%d" % ["away" if away else "home", i + 1], base - 5.0, 1.0)
	_chant_wait = _rng.randf_range(9.0, 24.0) * lerpf(1.3, 0.8, _size)


## Réaction non localisée ; `variants` = 0 pour un fichier unique.
func _crowd(sound: String, variants: int, volume: float, gap_ms := 900) -> void:
	if not _allow("crowd_" + sound, gap_ms):
		return
	var file := "crowd/" + sound
	if variants > 0:
		file += "_%d" % (1 + _rng.randi() % variants)
	_start(_free(_react), file, volume + lerpf(-6.0, 0.0, _size), _rng.randf_range(0.97, 1.03))


func _play_track(slot: int, file: String, looped: bool) -> void:
	var p := _music[slot]
	p.stop()
	p.stream = _stream(file, looped)
	_music_gain[slot] = 0.01
	_music_goal[slot] = 1.0
	p.volume_db = linear_to_db(0.01) + _duck_db
	p.play()
	_note(file)


func _on_music_finished(slot: int) -> void:
	# Au menu, les deux morceaux s'enchaînent.
	if _mood == "menu" and slot == _music_current:
		_menu_track = 3 - _menu_track
		_play_track(slot, "music/menu_%d" % _menu_track, false)


# --- Outils -------------------------------------------------------------------

func _at(sound: String, variants: int, pos: Vector3, volume: float, gap_ms: int) -> void:
	if not _allow(sound, gap_ms):
		return
	var p: AudioStreamPlayer3D = null
	for s in _spatial:
		if not s.playing:
			p = s
			break
	if p == null:
		# Réserve pleine : un pas ne vole la place de personne.
		if sound == "step":
			return
		p = _spatial[_rng.randi() % _spatial.size()]
	var file := "sfx/%s_%d" % [sound, 1 + _rng.randi() % variants]
	p.stream = _stream(file, false)
	p.position = pos
	p.volume_db = volume - clampf((pos.distance_to(_listener) - 12.0) * 0.16, 0.0, 12.0)
	p.pitch_scale = _rng.randf_range(0.94, 1.06)
	p.play()
	_note(file)


func _start(p: AudioStreamPlayer, file: String, volume: float, pitch: float) -> void:
	p.stream = _stream(file, false)
	p.volume_db = volume
	p.pitch_scale = pitch
	p.play()
	_note(file)


func _free(pool: Array[AudioStreamPlayer]) -> AudioStreamPlayer:
	var best := pool[0]
	for p in pool:
		if not p.playing:
			return p
		# Sinon on reprend celui qui joue depuis le plus longtemps.
		if p.get_playback_position() > best.get_playback_position():
			best = p
	return best


func _allow(key: String, gap_ms: int) -> bool:
	var now := Time.get_ticks_msec()
	if now - int(_last_ms.get(key, -1000000)) < gap_ms:
		return false
	_last_ms[key] = now
	return true


func _note(what: String) -> void:
	recent.append(what)
	if recent.size() > 64:
		recent.pop_front()


func _stream(file: String, looped: bool) -> AudioStream:
	var s: AudioStreamOggVorbis = _cache.get(file)
	if s == null:
		s = load(DIR + file + ".ogg") as AudioStreamOggVorbis
		if s == null:
			push_error("AudioHub : son introuvable " + file)
			return null
		_cache[file] = s
	s.loop = looped
	return s


func _new_player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _setup_buses() -> void:
	for bus: String in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")
	# Limiteur sur la sortie : un but par-dessus la musique ne doit pas saturer.
	if AudioServer.get_bus_effect_count(0) == 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -1.0
		AudioServer.add_bus_effect(0, limiter)


func _apply_volumes() -> void:
	var settings := get_node_or_null("/root/Settings")
	if settings == null:
		return
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(settings.get_v("vol_master")), 0.0001)))
	for bus: String in BUSES:
		var v := float(settings.get_v(BUSES[bus]))
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), linear_to_db(maxf(v, 0.0001)))


func _on_setting_changed(key: String) -> void:
	if key.begins_with("vol_"):
		_apply_volumes()
