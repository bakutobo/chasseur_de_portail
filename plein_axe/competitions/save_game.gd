extends Node
## Autoload SaveGame : plusieurs emplacements, écriture sûre, sauvegarde automatique.
## Les fichiers ne contiennent que des données (var_to_bytes sans objets) : rien n'est exécuté à la lecture.

signal saved(slot: String)
signal load_failed(slot: String, reason: String)

const Link := preload("db_link.gd")

const MAGIC := 0x45584150    ## « PAXE »
const VERSION := 1
const EXT := ".pax"
const AUTO_SLOT := "auto"
const MAX_BYTES := 64 * 1024 * 1024
const MODES := {
	"season": "res://competitions/season_mode.gd",
	"cup": "res://competitions/cup_mode.gd",
	"tournament": "res://competitions/tournament_mode.gd",
	"career": "res://competitions/career.gd",
}

var directory := "user://saves"   ## les tests en changent
var autosave_on := true
var last_error := ""


## Nom d'emplacement réduit à des caractères sans danger pour un nom de fichier.
func path_of(slot: String) -> String:
	var clean := ""
	for ch in slot.to_lower().left(40):
		clean += ch if "abcdefghijklmnopqrstuvwxyz0123456789_-".contains(ch) else "_"
	return "%s/%s%s" % [directory, clean if clean != "" else "partie", EXT]


func autosave(mode: RefCounted) -> bool:
	return save_game(AUTO_SLOT, mode) if autosave_on else false


func save_game(slot: String, mode: RefCounted) -> bool:
	last_error = ""
	DirAccess.make_dir_recursive_absolute(directory)
	var summary: Dictionary = mode.summary()
	summary.saved_at = Time.get_datetime_string_from_system(false, true)
	var raw := var_to_bytes({"state": mode.prepare_save(), "world": Link.snapshot()})
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var head := JSON.stringify(summary).to_utf8_buffer()
	var path := path_of(slot)
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		last_error = "Impossible d'écrire la sauvegarde (%s)." % error_string(FileAccess.get_open_error())
		return false
	f.store_32(MAGIC)
	f.store_32(VERSION)
	f.store_32(head.size())
	f.store_buffer(head)
	f.store_32(raw.size())
	f.store_32(packed.size())
	f.store_buffer(_digest(packed))
	f.store_buffer(packed)
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	# Relire avant de remplacer : une écriture tronquée ne doit pas écraser la bonne.
	if not ok or _read(tmp).is_empty():
		DirAccess.remove_absolute(tmp)
		last_error = "La sauvegarde écrite est illisible ; l'ancienne est conservée."
		return false
	if FileAccess.file_exists(path):
		var backup := path + ".bak"
		if not _read(path).is_empty():
			DirAccess.remove_absolute(backup)
			DirAccess.rename_absolute(path, backup)
		else:
			DirAccess.remove_absolute(path)
	if DirAccess.rename_absolute(tmp, path) != OK:
		last_error = "Impossible de finaliser la sauvegarde."
		return false
	saved.emit(slot)
	return true


static func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish()


## En-tête seul : { version, summary, file } ou {}.
func _header(f: FileAccess) -> Dictionary:
	if f.get_length() < 12 or f.get_32() != MAGIC:
		return {}
	var version := f.get_32()
	var size := f.get_32()
	if version > VERSION or size > 65536 or size > f.get_length():
		return {}
	var summary: Variant = JSON.parse_string(f.get_buffer(size).get_string_from_utf8())
	if not summary is Dictionary:
		return {}
	return {"version": version, "summary": summary}


## Contenu complet vérifié, {} si le fichier est absent ou abîmé.
func _read(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var head := _header(f)
	if head.is_empty() or f.get_length() - f.get_position() < 40:
		return {}
	var raw_size := f.get_32()
	var size := f.get_32()
	var digest := f.get_buffer(32)
	if raw_size > MAX_BYTES or size != f.get_length() - f.get_position() or size == 0:
		return {}
	var packed := f.get_buffer(size)
	if _digest(packed) != digest:
		return {}
	var data: Variant = bytes_to_var(packed.decompress(raw_size, FileAccess.COMPRESSION_ZSTD))
	if not data is Dictionary or not data.get("state") is Dictionary or not data.get("world") is Dictionary:
		return {}
	data.version = head.version
	return data


## Rend le mode restauré (saison, coupe, tournoi ou carrière), ou null (voir last_error).
func load_game(slot: String) -> RefCounted:
	last_error = ""
	var path := path_of(slot)
	var data := _read(path)
	if data.is_empty():
		data = _read(path + ".bak")
	if data.is_empty():
		return _fail(slot, "Sauvegarde absente, abîmée ou d'une version plus récente du jeu.")
	var state: Dictionary = data.state
	var kind := str(state.get("kind", ""))
	if not MODES.has(kind):
		return _fail(slot, "Type de partie inconnu.")
	Link.restore(data.world)
	if state.has("free_agents"):
		Link.set_free(state.free_agents)
	var mode := (load(MODES[kind]) as GDScript).new() as RefCounted
	mode.restore_state(state)
	return mode


func _fail(slot: String, reason: String) -> RefCounted:
	last_error = reason
	load_failed.emit(slot, reason)
	return null


## [{ slot, kind, club, season, date, saved_at }], la plus récente d'abord.
func list_saves() -> Array:
	var out: Array = []
	var seen := {}
	for file in DirAccess.get_files_at(directory) if DirAccess.dir_exists_absolute(directory) else PackedStringArray():
		if not (file.ends_with(EXT) or file.ends_with(EXT + ".bak")):
			continue
		var slot := file.trim_suffix(".bak").trim_suffix(EXT)
		if seen.has(slot):
			continue
		var f := FileAccess.open(path_of(slot), FileAccess.READ)
		if f == null:
			f = FileAccess.open(path_of(slot) + ".bak", FileAccess.READ)
		var head := _header(f) if f else {}
		if head.is_empty():
			continue
		seen[slot] = true
		var row: Dictionary = head.summary
		row.slot = slot
		out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("saved_at", "")) > str(b.get("saved_at", "")))
	return out


func has_save(slot: String) -> bool:
	return FileAccess.file_exists(path_of(slot)) or FileAccess.file_exists(path_of(slot) + ".bak")


func delete_save(slot: String) -> void:
	var path := path_of(slot)
	for p in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
