extends SceneTree
## Tests sans écran de la base : -s res://tests/data_test.gd

const Kits := preload("res://data/kits.gd")
const Ratings := preload("res://data/ratings.gd")

## Noms de famille célèbres (et quelques noms complets) à ne jamais produire.
const FAMOUS := "messi ronaldo mbappé mbappe haaland neymar salah benzema modric modrić kane lewandowski griezmann zidane maradona pelé pele cruyff beckham ronaldinho xavi iniesta ramos neuer buffon maldini baresi totti pirlo henry vieira ribéry hazard bruyne suárez suarez agüero aguero ibrahimović ibrahimovic müller muller kroos casillas puyol bellingham vinicius vinícius pedri gavi yamal rodri foden saka rashford sterling mané mane drogba eto'o etoo weah kanté kante pogba dembélé dembele giroud lloris courtois oblak alisson ederson hakimi ziyech son kvaratskhelia osimhen lautaro dybala lukaku rooney gerrard lampard shearer bergkamp gullit basten rijkaard kaká kaka rivaldo romário romario platini beckenbauer puskás puskas eusébio eusebio yashin stoichkov hagi shevchenko nedved nedvěd figo cantona papin kopa fontaine nakata honda kagawa okocha yaya touré toure mahrez bounou amrabat olmo musiala wirtz palmer rice stones walker dias cancelo silva fernandes jota leão felix costa santos souza oliveira pereira gomez garcia martinez lopez gonzalez rodriguez hernandez perez sanchez torres villa alonso busquets isco asensio morata ferran nico williams kubo tomiyasu mitoma"

var _fails := 0


func _init() -> void:
	_run()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_fails += 1
		if _fails <= 30:
			print("ÉCHEC : ", message)


func _run() -> void:
	await process_frame
	var db: Node = root.get_node("Db")
	var t0 := Time.get_ticks_usec()
	db.reset()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("Chargement : %.0f ms" % ms)
	_check(ms < 500.0, "chargement trop lent")

	var clubs: Array = db.clubs()
	var nations: Array = db.nations()
	var teams: Array = clubs + nations
	_check(clubs.size() == 64, "64 clubs attendus")
	_check(nations.size() == 24, "24 nations attendues")
	_check(db.leagues().size() == 4, "4 divisions attendues")
	for l in db.leagues():
		_check(l["team_ids"].size() == 16, "16 clubs dans " + l["name"])

	var famous := {}
	for n in FAMOUS.split(" "):
		famous[n] = true
	var ids := {}
	var codes := {}
	var team_names := {}
	var club_names := {}
	var everyone: Array = db.free_agents().duplicate()
	for t: TeamData in teams:
		_check(not ids.has("t%d" % t.id), "id d'équipe en double %d" % t.id)
		ids["t%d" % t.id] = true
		_check(t.short_name.length() == 3, "sigle de " + t.name)
		_check(t.name != "" and t.city != "" and t.stadium_name != "", "nom vide " + t.name)
		_check(not team_names.has(t.name), "nom d'équipe en double " + t.name)
		team_names[t.name] = true
		if not t.is_national:
			_check(not codes.has(t.short_name), "sigle en double " + t.short_name)
			codes[t.short_name] = true
			_check(t.players.size() >= 23 and t.players.size() <= 25, "effectif " + t.name)
			_check(t.players.filter(func(p): return p.pos == MT.Pos.GK).size() == 3, "3 gardiens " + t.name)
		_check(t.stadium_id in ["arena", "bowl", "park", "coast"], "stade " + t.name)
		_check(Formations.LIST.has(t.formation), "formation " + t.name)
		var numbers := {}
		for p: PlayerData in t.players:
			everyone.append(p)
			_check(p.number >= 1 and p.number <= 99 and not numbers.has(p.number), "numéro %d en double %s" % [p.number, t.name])
			numbers[p.number] = true
			_check(db.team_of(p.id) == t, "team_of")
		_check_lineup(db, t)
	for p: PlayerData in everyone:
		_check(not ids.has(p.id), "id de joueur en double %d" % p.id)
		ids[p.id] = true
		_check(db.player(p.id) == p, "player(id)")
		_check(p.first_name != "" and p.last_name != "", "nom vide id %d" % p.id)
		_check(not famous.has(p.last_name.to_lower()), "nom célèbre : " + p.full_name())
		_check(p.attrs.size() == 30, "notes manquantes")
		for v in p.attrs.values():
			_check(v >= 1 and v <= 99, "note hors bornes")
		_check(p.potential >= db.overall(p) - 1 and p.value > 0 and p.wage > 0, "potentiel/valeur " + p.full_name())
		_check(p.height_cm >= 160 and p.height_cm <= 205, "taille")
		if not p.has_meta("source_id"):
			_check(not club_names.has(p.full_name()), "homonymes : " + p.full_name())
			club_names[p.full_name()] = true

	_report(db)
	_check_kits(teams)
	_check_mutation(db)
	print("%d joueurs, %d agents libres" % [everyone.size(), db.free_agents().size()])
	print("OK" if _fails == 0 else "%d échecs" % _fails)
	quit(0 if _fails == 0 else 1)


func _check_lineup(db: Node, t: TeamData) -> void:
	_check(t.lineup.size() == 11, "11 titulaires " + t.name)
	_check(t.bench.size() <= 9 and t.bench.size() >= 7, "banc %d %s" % [t.bench.size(), t.name])
	var seen := {}
	var roles := Formations.roles(t.formation)
	for i in t.lineup.size():
		var p := t.player_by_id(t.lineup[i])
		_check(p != null and not seen.has(t.lineup[i]), "titulaire invalide " + t.name)
		seen[t.lineup[i]] = true
		if p != null:
			_check((p.pos == MT.Pos.GK) == (roles[i] == MT.Pos.GK), "gardien mal placé " + t.name)
			_check(Ratings.penalty(p, roles[i]) <= 6, "joueur très hors poste %s %s : %s en %s" % [t.name, p.full_name(), db.pos_name(p.pos), db.pos_name(roles[i])])
	for pid in t.bench:
		_check(not seen.has(pid), "remplaçant déjà titulaire " + t.name)
		seen[pid] = true
	_check(t.bench.any(func(pid): return t.player_by_id(pid).pos == MT.Pos.GK), "gardien remplaçant " + t.name)
	for key in ["penalty", "free_kick", "corner_left", "corner_right", "captain"]:
		_check(t.lineup.has(t.takers.get(key, -1)), "tireur %s %s" % [key, t.name])


func _stats(values: Array) -> String:
	var total := 0.0
	for v in values:
		total += v
	return "min %d / moy %.1f / max %d" % [values.min(), total / values.size(), values.max()]


func _report(db: Node) -> void:
	for l in db.leagues():
		var all: Array = []
		var xi: Array = []
		var ratings: Array = []
		for id in l["team_ids"]:
			var t: TeamData = db.team(id)
			for p in t.players:
				all.append(db.overall(p))
			for pid in t.lineup:
				xi.append(db.overall(t.player_by_id(pid)))
			ratings.append(db.team_rating(t)["overall"])
		print("%s — joueurs %s ; titulaires %s ; équipes %s" % [l["name"], _stats(all), _stats(xi), _stats(ratings)])
	var nat: Array = []
	for t in db.nations():
		nat.append(db.team_rating(t)["overall"])
	print("Sélections — équipes ", _stats(nat))
	var fa: Array = []
	for p in db.free_agents():
		fa.append(db.overall(p))
	print("Agents libres — ", _stats(fa))
	var elite := 0
	var top: Array = []
	for t in db.clubs():
		for p in t.players:
			top.append([db.overall(p), p, t])
			if db.overall(p) >= 85:
				elite += 1
	top.sort_custom(func(a, b): return a[0] > b[0])
	print("Joueurs à 85 et plus : ", elite)
	for e in top.slice(0, 10):
		var p: PlayerData = e[1]
		print("  %d %s %s (%s, %s, %d ans, %d M, %d/sem.)" % [e[0], db.pos_name(p.pos), p.full_name(), e[2].name,
			db.nation_name(p.nation), p.age, p.value / 1_000_000, p.wage])
	var ranked: Array = db.clubs().duplicate()
	ranked.sort_custom(func(a, b): return db.team_rating(a)["overall"] > db.team_rating(b)["overall"])
	for t in ranked.slice(0, 8):
		print("  club ", t.name, " ", db.team_rating(t))


func _check_kits(teams: Array) -> void:
	var worst := 9.0
	var worst_pair := ""
	var swapped := 0
	for h: TeamData in teams:
		_check(Kits.contrast(h.kit_keeper, h.kit_home) >= Kits.MIN_CONTRAST
			and Kits.contrast(h.kit_keeper, h.kit_away) >= Kits.MIN_CONTRAST, "maillot gardien " + h.name)
		for a: TeamData in teams:
			if h == a:
				continue
			var k := Kits.kits_for(h, a)
			var c := Kits.contrast(h.get(k[0]), a.get(k[1]))
			if k[0] != "kit_home":
				swapped += 1
			if c < Kits.MIN_CONTRAST:
				print("  semblables %.2f : %s / %s" % [c, h.short_name, a.short_name])
			if c < worst:
				worst = c
				worst_pair = "%s / %s" % [h.name, a.name]
	print("Maillots : pire contraste %.2f (%s), domicile en maillot extérieur %d fois" % [worst, worst_pair, swapped])
	_check(worst >= Kits.MIN_CONTRAST, "maillots semblables")


func _check_mutation(db: Node) -> void:
	var a: TeamData = db.clubs()[0]
	var b: TeamData = db.clubs()[1]
	var hurt := a.player_by_id(a.lineup[9])
	var banned := a.player_by_id(a.lineup[8])
	hurt.injured_matches = 2
	banned.suspended_matches = 1
	db.auto_lineup(a)
	_check(not a.lineup.has(hurt.id) and not a.bench.has(hurt.id), "blessé aligné")
	_check(not a.lineup.has(banned.id) and not a.bench.has(banned.id), "suspendu aligné")
	a.players.erase(hurt)
	b.players.append(hurt)
	_check(db.team_of(hurt.id) == b, "transfert non suivi")
	var before: String = db.clubs()[0].players[0].full_name()
	db.clubs()[0].players[0].last_name = "Modifié"
	db.reset()
	_check(db.clubs()[0].players[0].full_name() == before, "reset ne restaure pas")
	_check(db.player(hurt.id).injured_matches == 0, "reset : blessure conservée")
