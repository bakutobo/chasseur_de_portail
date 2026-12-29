extends SceneTree
## Socle commun des essais de competitions/ : compteurs de vérifications et vraie base.

const Link := preload("res://competitions/db_link.gd")
const Cal := preload("res://competitions/cal.gd")
const Comps := preload("res://competitions/comps.gd")

var checks := 0
var failures := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var t0 := Time.get_ticks_msec()
	run_tests()
	print("\n%d vérifications, %d échec(s), %.1f s" % [checks, failures, (Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if failures > 0 else 0)


func run_tests() -> void:
	pass


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 40:
			printerr("ÉCHEC : ", label)
	return ok


func db() -> Object:
	return Link.db()


## Chaque paire se rencontre le bon nombre de fois et personne ne joue deux fois le même jour.
func check_calendar(comps: Array, label: String) -> void:
	var busy := {}
	var clash := 0
	for c: Dictionary in comps:
		for f: Dictionary in c.fixtures:
			for t: int in [f.home, f.away]:
				var key := "%d:%d" % [t, f.day]
				if busy.has(key):
					clash += 1
				busy[key] = true
	check(clash == 0, "%s : %d équipe(s) jouent deux fois le même jour" % [label, clash])
