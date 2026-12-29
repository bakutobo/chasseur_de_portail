extends Node
## Autoload Settings : options du joueur, enregistrees dans user://options.cfg.

signal changed(key: String)

const PATH := "user://options.cfg"
const DEFAULTS := {
	"window_mode": "fullscreen",   ## fullscreen, windowed
	"vsync": true,
	"fps_limit": 0,
	"quality": "high",             ## low, medium, high, ultra
	"render_scale": 1.0,
	"camera": "tele",              ## tele, coop, dynamic, end_to_end, pro
	"camera_height": 0.5,
	"camera_zoom": 0.5,
	"vol_master": 0.8, "vol_music": 0.5, "vol_crowd": 0.8, "vol_sfx": 0.8, "vol_voice": 0.9,
	"half_minutes": 4.0,
	"difficulty": 2,
	"pass_assist": 0.8,            ## 0 = manuel, 1 = tres assiste
	"shot_assist": 0.6,
	"auto_switch": true,
	"radar": true,
	"player_names": true,
	"commentary": true,
	"replays": true,
	"vibration": true,
	"high_contrast": false,
	"colorblind_markers": false,
	"game_speed": 1.0,
	"bindings": {},
}

var values: Dictionary = DEFAULTS.duplicate(true)


func _ready() -> void:
	load_file()
	apply_display()


func get_v(key: String) -> Variant:
	return values.get(key, DEFAULTS.get(key))


func set_v(key: String, value: Variant) -> void:
	values[key] = value
	if key in ["window_mode", "vsync", "fps_limit", "render_scale", "quality"]:
		apply_display()
	changed.emit(key)
	save_file()


func reset() -> void:
	values = DEFAULTS.duplicate(true)
	apply_display()
	save_file()
	for k: String in values:
		changed.emit(k)


func apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Les outils de test gardent la petite fenetre demandee en ligne de commande.
	if not OS.get_cmdline_user_args().has("--test"):
		var full: bool = get_v("window_mode") == "fullscreen"
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if get_v("vsync") else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(get_v("fps_limit"))
	get_viewport().scaling_3d_scale = float(get_v("render_scale"))


func save_file() -> void:
	var f := ConfigFile.new()
	for k: String in values:
		f.set_value("options", k, values[k])
	f.save(PATH)


func load_file() -> void:
	var f := ConfigFile.new()
	if f.load(PATH) != OK:
		return
	for k: String in DEFAULTS:
		values[k] = f.get_value("options", k, DEFAULTS[k])
