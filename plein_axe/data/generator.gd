extends RefCounted
## Fabrique toute la base à partir d'une graine fixe : même monde à chaque démarrage.

const Names := preload("res://data/names.gd")
const Defs := preload("res://data/club_defs.gd")
const Ratings := preload("res://data/ratings.gd")
const Lineup := preload("res://data/lineup.gd")
const Kits := preload("res://data/kits.gd")

const SEED := 20261229
const NATION_ID := 101
const FREE_AGENTS := 110
const P := MT.Pos

const ATTRS := ["pace", "accel", "stamina", "strength", "jump", "agility", "short_pass", "long_pass", "vision", "crossing",
	"finishing", "shot_power", "long_shots", "curve", "dribbling", "control", "heading", "composure",
	"marking", "interceptions", "tackling", "sliding", "aggression", "reactions", "positioning",
	"gk_diving", "gk_reflexes", "gk_handling", "gk_kicking", "gk_positioning"]

## Effectif type : les 11 premiers sont les titulaires (numéro logique en regard).
const SQUAD := [P.GK, P.RB, P.CB, P.CB, P.LB, P.CDM, P.RW, P.CM, P.ST, P.CAM, P.LW,
	P.GK, P.CB, P.CB, P.RB, P.LB, P.CDM, P.CM, P.CM, P.RM, P.LM, P.GK, P.ST,
	P.ST, P.CF]
const NUMBERS := [1, 2, 4, 5, 3, 6, 7, 8, 9, 10, 11]
const NATION_SQUAD := [P.GK, P.RB, P.CB, P.CB, P.LB, P.CDM, P.RW, P.CM, P.ST, P.CAM, P.LW,
	P.GK, P.CB, P.CB, P.RB, P.LB, P.CDM, P.CM, P.CM, P.RM, P.LM, P.ST, P.GK]

## Archétypes : écarts à la note de base.
const ARCH := {
	"keeper_line": {"gk_reflexes": 6, "gk_diving": 4, "gk_kicking": -12},
	"keeper_sweeper": {"gk_kicking": 9, "gk_positioning": 3, "short_pass": 16, "accel": 8, "gk_handling": -3},
	"fullback_attack": {"pace": 7, "crossing": 6, "dribbling": 4, "marking": -6, "strength": -5},
	"fullback_stopper": {"marking": 6, "tackling": 5, "strength": 5, "crossing": -9, "pace": -3},
	"stopper": {"tackling": 4, "marking": 4, "strength": 8, "aggression": 10, "short_pass": -10, "pace": -5},
	"ball_playing": {"short_pass": 9, "long_pass": 11, "composure": 7, "vision": 8, "aggression": -6, "strength": -3},
	"quick": {"pace": 12, "accel": 9, "heading": -5, "strength": -4},
	"sentinel": {"interceptions": 7, "marking": 5, "strength": 6, "dribbling": -8, "finishing": -12},
	"box2box": {"stamina": 12, "aggression": 6, "long_shots": 3, "curve": -5},
	"regista": {"long_pass": 10, "vision": 8, "curve": 7, "pace": -9, "tackling": -5},
	"playmaker": {"vision": 9, "short_pass": 6, "curve": 6, "strength": -9, "tackling": -9},
	"shadow": {"finishing": 8, "positioning": 8, "long_shots": 5, "long_pass": -6},
	"speedster": {"pace": 12, "accel": 11, "agility": 4, "vision": -7, "short_pass": -4},
	"dribbler": {"dribbling": 8, "agility": 10, "control": 4, "curve": 5, "pace": -3, "strength": -9},
	"crosser": {"crossing": 10, "curve": 8, "long_pass": 5, "finishing": -7},
	"poacher": {"finishing": 7, "positioning": 9, "accel": 4, "short_pass": -8, "dribbling": -5},
	"target": {"heading": 14, "strength": 14, "jump": 8, "pace": -10, "agility": -10},
	"runner": {"pace": 11, "accel": 8, "stamina": 6, "heading": -8, "control": -3},
	"complete": {"finishing": 3, "control": 4, "heading": 3, "dribbling": 4},
}
const POS_ARCH := {P.GK: ["keeper_line", "keeper_sweeper"], P.RB: ["fullback_attack", "fullback_stopper"],
	P.LB: ["fullback_attack", "fullback_stopper"], P.RWB: ["fullback_attack"], P.LWB: ["fullback_attack"],
	P.CB: ["stopper", "stopper", "ball_playing", "quick"], P.CDM: ["sentinel", "box2box", "regista"],
	P.CM: ["box2box", "playmaker", "regista"], P.CAM: ["playmaker", "shadow"],
	P.RM: ["crosser", "speedster"], P.LM: ["crosser", "speedster"], P.RW: ["speedster", "dribbler", "crosser"],
	P.LW: ["speedster", "dribbler", "crosser"], P.CF: ["shadow", "complete"],
	P.ST: ["poacher", "target", "runner", "complete"]}

const ALTS := {P.RB: [P.RWB, P.CB, P.LB], P.LB: [P.LWB, P.CB, P.RB], P.CB: [P.CDM, P.RB, P.LB],
	P.CDM: [P.CM, P.CB], P.CM: [P.CDM, P.CAM], P.CAM: [P.CM, P.CF], P.RM: [P.RW, P.LM, P.RWB],
	P.LM: [P.LW, P.RM, P.LWB], P.RW: [P.RM, P.LW, P.ST], P.LW: [P.LM, P.RW, P.ST], P.CF: [P.ST, P.CAM],
	P.ST: [P.CF, P.RW, P.LW]}

## Teintes de peau probables (0-5) et couleurs de cheveux (0-7) par culture.
const SKINS := {"valdore": [0, 1, 1, 2, 3, 4], "kelm": [0, 0, 1, 1, 2, 4], "solvar": [1, 1, 2, 2, 3],
	"nordh": [0, 0, 0, 1, 1], "ostrov": [0, 1, 1, 2], "anglic": [0, 1, 1, 2, 3, 4], "ibral": [1, 2, 3, 3, 4, 5],
	"zahiri": [2, 2, 3, 3], "kwabe": [4, 4, 5, 5], "tama": [3, 3, 4], "kaishi": [1, 1, 2],
	"helia": [1, 2, 2, 3], "yald": [1, 2, 2, 3]}
const BOOTS := ["111111", "f5f5f5", "e63946", "1d4ed8", "ffd60a", "39ff14", "ff6b00", "ff2e97", "00e5ff", "7b2cbf", "c9a227"]
const STYLES := {
	"possession": [0.6, 0.65, 0.55, 0.4, 0.2, 0.45, 2], "pressing": [0.75, 0.55, 0.85, 0.7, 0.4, 0.6, 3],
	"counter": [0.35, 0.5, 0.35, 0.75, 0.7, 0.55, 2], "direct": [0.5, 0.45, 0.55, 0.7, 0.85, 0.55, 2],
	"wings": [0.55, 0.85, 0.5, 0.6, 0.45, 0.55, 3], "defensive": [0.25, 0.35, 0.3, 0.4, 0.55, 0.25, 1]}

var rng := RandomNumberGenerator.new()
var clubs: Array[TeamData] = []
var nations: Array[TeamData] = []
var free_agents: Array[PlayerData] = []
var leagues: Array[Dictionary] = []
var nation_names := {}

var _next_id := 1
var _used_names := {}
var _cultures := {}      # culture -> [prénoms, radicaux, finales]
var _culture_of := {}    # code -> culture
var _strength := {}      # code -> force
var _codes: Array[String] = []


func build() -> void:
	rng.seed = SEED
	for c in Names.CULTURES:
		var raw: Array = Names.CULTURES[c]
		_cultures[c] = [raw[0].split(" "), raw[1].split(" "), raw[2].split(" ")]
	for line: String in Defs.NATIONS:
		var f := line.split("|")
		_codes.append(f[0])
		nation_names[f[0]] = f[1]
		_culture_of[f[0]] = f[2]
		_strength[f[0]] = int(f[3])
	_build_clubs()
	_build_free_agents()
	_build_nations()


func _pick(a: Array) -> Variant:
	return a[rng.randi_range(0, a.size() - 1)]


func _kit(text: String) -> Dictionary:
	var f := text.split(" ")
	var c1 := Color(f[1])
	return {"pattern": f[0], "c1": c1, "c2": Color(f[2]), "shorts": Color(f[3]), "socks": Color(f[4]),
		"number": Color("111111") if c1.get_luminance() > 0.55 else Color("ffffff")}


func _keeper_kit(t: TeamData) -> Dictionary:
	var best := Color("39ff14")
	var best_score := -1.0
	var start := rng.randi_range(0, 7)
	var palette := ["39ff14", "ff6b00", "ffe600", "00e5ff", "ff2e97", "7b2cbf", "2b2b2b", "8d99ae"]
	for i in palette.size():
		var c := Color(palette[(start + i) % palette.size()])
		var kit := {"pattern": "plain", "c1": c, "c2": c}
		var s := minf(Kits.contrast(kit, t.kit_home), Kits.contrast(kit, t.kit_away))
		if s >= 0.35:
			best = c
			break
		if s > best_score:
			best_score = s
			best = c
	var dark := best.darkened(0.55)
	return {"pattern": "plain" if rng.randf() < 0.6 else "sleeves", "c1": best, "c2": dark, "shorts": dark,
		"socks": best, "number": Color("111111") if best.get_luminance() > 0.55 else Color("ffffff")}


func _tactics(style: String) -> Dictionary:
	var s: Array = STYLES[style]
	return {"line_height": s[0], "width": s[1], "pressing": s[2], "tempo": s[3], "directness": s[4],
		"risk": s[5], "mentality": s[6], "style": style}


func _crest(text: String, kit: Dictionary) -> Dictionary:
	var f := text.split(" ")
	return {"shape": f[0], "symbol": f[1], "c1": kit["c1"], "c2": kit["c2"], "c3": Color(f[2])}


func _build_clubs() -> void:
	var id := 1
	for info in Defs.LEAGUES:
		var ids: Array[int] = []
		var rank := 0
		for line: String in Defs.CLUBS[info["id"]]:
			var f := line.split("|")
			var t := TeamData.new()
			t.id = id
			t.name = f[0]
			t.city = f[1]
			t.short_name = f[2]
			t.league_id = info["id"]
			t.kit_home = _kit(f[3])
			t.kit_away = _kit(f[4])
			t.kit_keeper = _keeper_kit(t)
			t.crest = _crest(f[5], t.kit_home)
			t.stadium_id = f[6]
			t.stadium_name = f[7]
			t.reputation = int(f[8])
			t.budget = int(f[9]) * 1_000_000
			t.tactics = _tactics(f[10])
			t.formation = f[11]
			_fill_squad(t, info["country_code"])
			Lineup.apply(t)
			clubs.append(t)
			ids.append(id)
			id += 1
			rank += 1
		leagues.append({"id": info["id"], "name": info["name"], "country": nation_names[info["country_code"]],
			"country_code": info["country_code"], "tier": info["tier"], "team_ids": ids,
			"color": Color(info["color"]), "trophy": info["trophy"]})
	for pair in Defs.RIVALS:
		var a := _by_short(pair[0])
		var b := _by_short(pair[1])
		a.rival_id = b.id
		b.rival_id = a.id


func _by_short(code: String) -> TeamData:
	for t in clubs:
		if t.short_name == code:
			return t
	return null


## Nationalité : surtout locale, les forts joueurs étrangers venant plutôt des fortes nations.
func _nationality(home: String, target: float) -> String:
	if rng.randf() < 0.55:
		return home
	var total := 0.0
	var weights: Array[float] = []
	for c in _codes:
		var w := exp((float(_strength[c]) - 70.0) * (0.02 + maxf(target - 65.0, 0.0) * 0.004))
		weights.append(w)
		total += w
	var roll := rng.randf() * total
	for i in _codes.size():
		roll -= weights[i]
		if roll <= 0.0:
			return _codes[i]
	return home


func _fill_squad(t: TeamData, country: String) -> void:
	var level := 36.0 + t.reputation * 0.50
	var size := rng.randi_range(23, 25)
	# Une ou deux vedettes parmi les titulaires de champ ; les grands clubs ont une star.
	var stars := {}
	var main_star: int = _pick([6, 8, 9, 10])
	stars[main_star] = rng.randf_range(5.0, 8.0) + (3.0 if t.reputation >= 85 else 0.0)
	if rng.randf() < 0.6:
		var second: int = _pick([0, 2, 5, 7])
		stars[second] = rng.randf_range(3.0, 6.0)
	var prospects := {}
	while prospects.size() < 3:
		prospects[rng.randi_range(12, size - 1)] = true
	var used_numbers := {}
	for i in size:
		var target := level + rng.randfn(0.0, 1.8)
		var age := clampi(roundi(rng.randfn(26.0, 3.8)), 19, 35)
		if i >= 11:
			target = level - 6.0 + rng.randfn(0.0, 2.5)
			age = clampi(roundi(rng.randfn(25.0, 4.5)), 18, 35)
		if i >= 23:
			target -= 3.0
		if stars.has(i):
			target = level + float(stars[i])
			age = clampi(age, 22, 31)
		if prospects.has(i):
			target = level - 11.0 + rng.randfn(0.0, 2.0)
			age = rng.randi_range(17, 19)
		var p := _make_player(SQUAD[i], clampf(target, 34.0, 93.0), age, _nationality(country, target))
		if prospects.has(i):
			p.potential = mini(94, Ratings.overall(p) + rng.randi_range(14, 24))
			_money(p)
		p.number = NUMBERS[i] if i < 11 else _free_number(i, used_numbers)
		used_numbers[p.number] = true
		t.players.append(p)


func _free_number(index: int, used: Dictionary) -> int:
	var n := (16 if index == 11 else (30 if index == 22 else index))
	while n < 12 or used.has(n):
		n += 1
	return n


func _make_name(code: String, p: PlayerData) -> void:
	var c: Array = _cultures[_culture_of[code]]
	for attempt in 50:
		var first: String = c[0][rng.randi_range(0, c[0].size() - 1)]
		var last: String = c[1][rng.randi_range(0, c[1].size() - 1)] + c[2][rng.randi_range(0, c[2].size() - 1)]
		var full := first + " " + last
		if not _used_names.has(full):
			_used_names[full] = true
			p.first_name = first
			p.last_name = last
			return


func _make_player(pos: int, target: float, age: int, nation: String) -> PlayerData:
	var p := PlayerData.new()
	p.id = _next_id
	_next_id += 1
	p.pos = pos as MT.Pos
	p.age = age
	p.nation = nation
	_make_name(nation, p)
	var arch: String = _pick(POS_ARCH[pos])
	p.archetype = arch
	_make_attrs(p, arch, target)
	p.left_footed = rng.randf() < (0.85 if pos in [P.LB, P.LWB, P.LM] else (0.45 if pos == P.LW else 0.16))
	p.weak_foot = clampi(roundi(rng.randfn(2.9, 0.8)), 1, 5)
	p.skill_stars = 1 if pos == P.GK else clampi(roundi((p.attr("dribbling") - 30.0) / 13.0 + rng.randfn(0.0, 0.5)), 1, 5)
	var alts: Array = ALTS.get(pos, [])
	if not alts.is_empty():
		var roll := rng.randf()
		if roll < 0.7:
			p.alt_pos.append(_pick(alts))
		if roll < 0.2:
			var other: int = _pick(alts)
			if not p.alt_pos.has(other):
				p.alt_pos.append(other)
	_make_body(p, arch)
	p.potential = _potential(target, age)
	p.contract_years = rng.randi_range(1, 5)
	p.morale = 0.6
	p.season_stats = {"apps": 0, "goals": 0, "assists": 0, "yellow": 0, "red": 0, "rating_sum": 0.0}
	_money(p)
	return p


func _make_attrs(p: PlayerData, arch: String, target: float) -> void:
	var w: Dictionary = Ratings.WEIGHTS[p.pos]
	var offsets: Dictionary = ARCH[arch]
	var keeper := p.pos == P.GK
	var a := {}
	for k: String in ATTRS:
		var base := target
		if k.begins_with("gk_"):
			if not keeper:
				base = 11.0
		elif not w.has(k):
			base = target - (30.0 if keeper else 14.0)
			if k in ["stamina", "strength", "jump", "agility", "reactions", "composure"]:
				base = target - 6.0
		var v := base + float(offsets.get(k, 0)) + rng.randfn(0.0, 3.5 if keeper or not k.begins_with("gk_") else 2.0)
		if k in ["pace", "accel", "stamina"] and p.age > 30:
			v -= (p.age - 30) * 2.0
		if k in ["composure", "positioning"]:
			v += clampf((p.age - 26) * 0.8, -6.0, 5.0)
		a[k] = clampi(roundi(v), 5, 99)
	# Recale les notes pondérées pour tomber sur la note visée.
	for pass_index in 4:
		var delta := roundi(target - Ratings.raw(a, p.pos))
		if delta == 0:
			break
		for k in w:
			a[k] = clampi(int(a[k]) + delta, 5, 99)
	p.attrs = a


func _make_body(p: PlayerData, arch: String) -> void:
	var height := 180.0
	match p.pos:
		P.GK: height = 190.0
		P.CB: height = 187.0
		P.ST, P.CDM: height = 182.0
		P.RW, P.LW, P.CAM, P.RM, P.LM: height = 176.0
		P.RB, P.LB: height = 178.0
	if arch == "target":
		height += 8.0
	elif arch in ["dribbler", "speedster"]:
		height -= 2.0
	p.height_cm = clampi(roundi(rng.randfn(height, 4.5)), 164, 202)
	p.weight_kg = clampi(roundi((p.height_cm - 100) * 0.93 + (p.attr("strength") - 60.0) * 0.18 + rng.randfn(0.0, 2.5)), 58, 100)
	var culture: String = _culture_of[p.nation]
	var hair_color := rng.randi_range(0, 2)
	if culture in ["nordh", "kelm", "anglic", "ostrov", "valdore"] and rng.randf() < 0.5:
		hair_color = rng.randi_range(2, 6)
	if rng.randf() < 0.04:
		hair_color = 7
	var build := 1
	var bmi := p.weight_kg / pow(p.height_cm / 100.0, 2.0)
	if bmi < 22.2:
		build = 0
	elif bmi > 24.0:
		build = 2
	p.look = {"skin": _pick(SKINS[culture]), "hair": rng.randi_range(0, 11), "hair_color": hair_color,
		"beard": rng.randi_range(1, 4) if rng.randf() < clampf((p.age - 18) * 0.05, 0.05, 0.55) else 0,
		"face": rng.randi_range(0, 7), "boots": Color(_pick(BOOTS)), "build": build,
		"sleeves_long": rng.randf() < 0.18}


func _potential(rating: float, age: int) -> int:
	var margin := 0
	if age <= 20:
		margin = rng.randi_range(6, 18)
	elif age <= 23:
		margin = rng.randi_range(3, 10)
	elif age <= 27:
		margin = rng.randi_range(0, 4)
	return clampi(roundi(rating) + margin, roundi(rating), 95)


func _money(p: PlayerData) -> void:
	var o := float(Ratings.overall(p))
	var v := 40_000.0 * exp((o - 50.0) * 0.185)
	var factor := 1.0
	if p.age <= 21:
		factor = 1.35
	elif p.age <= 26:
		factor = 1.2
	elif p.age >= 34:
		factor = 0.25
	elif p.age >= 32:
		factor = 0.45
	elif p.age >= 30:
		factor = 0.7
	v *= factor * (1.0 + maxf(p.potential - o, 0.0) * 0.03)
	p.value = maxi(roundi(v / 10_000.0), 1) * 10_000
	p.wage = maxi(roundi((600.0 + 40_000.0 * exp((o - 50.0) * 0.185) * 0.0018) / 100.0), 5) * 100


func _build_free_agents() -> void:
	var order := [P.GK, P.RB, P.CB, P.CB, P.LB, P.CDM, P.CM, P.CM, P.CAM, P.RM, P.LM, P.RW, P.LW, P.ST, P.ST, P.CF]
	for i in FREE_AGENTS:
		var age := clampi(roundi(rng.randfn(27.0, 6.0)), 17, 37)
		var target := clampf(rng.randfn(61.0, 7.0), 45.0, 76.0)
		var p := _make_player(order[i % order.size()], target, age, _pick(_codes))
		p.contract_years = 0
		p.number = 0
		free_agents.append(p)


## Une sélection reprend des copies (autres identifiants) des meilleurs joueurs de sa nationalité.
func _build_nations() -> void:
	var pool := {}
	for code in _codes:
		pool[code] = []
	for t in clubs:
		for p in t.players:
			pool[p.nation].append(p)
	for p in free_agents:
		pool[p.nation].append(p)
	var id := NATION_ID
	for line: String in Defs.NATIONS:
		var f := line.split("|")
		var t := TeamData.new()
		t.id = id
		id += 1
		var code := f[0]
		t.name = f[1]
		t.city = f[1]
		t.short_name = code
		t.is_national = true
		t.reputation = int(f[3])
		t.budget = 0
		t.kit_home = _kit(f[4])
		t.kit_away = _kit(f[5])
		t.kit_keeper = _keeper_kit(t)
		t.crest = _crest(f[6], t.kit_home)
		t.tactics = _tactics(f[7])
		t.formation = f[8]
		t.stadium_id = _pick(["arena", "bowl", "coast"])
		t.stadium_name = "Stade national de " + t.name
		var available: Array = pool[code]
		available.sort_custom(func(a, b):
			var oa := Ratings.overall(a)
			var ob := Ratings.overall(b)
			return a.id < b.id if oa == ob else oa > ob)
		var taken := {}
		var used_numbers := {}
		for i in NATION_SQUAD.size():
			var pos: int = NATION_SQUAD[i]
			var found: PlayerData = null
			var best := 0
			for p: PlayerData in available:
				if taken.has(p.id) or (p.pos == P.GK) != (pos == P.GK):
					continue
				var s := Ratings.overall(p, pos)
				if s > best:
					best = s
					found = p
			# Vivier trop mince (ou trop faible) à ce poste : un joueur resté au pays.
			var floor_rating := 40.0 + t.reputation * 0.38
			var copy: PlayerData
			if found == null or best < floor_rating - 4.0:
				copy = _make_player(pos, floor_rating + rng.randfn(0.0, 2.0), rng.randi_range(19, 32), code)
			else:
				taken[found.id] = true
				copy = _copy(found)
			copy.number = NUMBERS[i] if i < 11 else _free_number(i, used_numbers)
			used_numbers[copy.number] = true
			t.players.append(copy)
		Lineup.apply(t)
		nations.append(t)


func _copy(src: PlayerData) -> PlayerData:
	var p := PlayerData.new()
	p.id = _next_id
	_next_id += 1
	for key in ["first_name", "last_name", "age", "nation", "pos", "left_footed", "weak_foot", "skill_stars",
			"height_cm", "weight_kg", "potential", "value", "wage", "contract_years", "morale"]:
		p.set(key, src.get(key))
	p.alt_pos = src.alt_pos.duplicate()
	p.attrs = src.attrs.duplicate()
	p.look = src.look.duplicate()
	p.season_stats = src.season_stats.duplicate()
	p.archetype = src.archetype
	p.source_id = src.id
	return p
