extends RefCounted
## Vie des joueurs en carrière : progression, déclin, valeur, salaire, création de jeunes.

const Link := preload("db_link.gd")
const Squad := preload("squad.gd")

const LINE_KEYS := [
	["gk_diving", "gk_reflexes", "gk_handling", "gk_kicking", "gk_positioning", "reactions", "composure", "jump"],
	["marking", "tackling", "interceptions", "sliding", "strength", "heading", "pace", "accel", "reactions",
		"positioning", "short_pass", "aggression", "jump", "composure"],
	["short_pass", "long_pass", "vision", "control", "dribbling", "stamina", "composure", "reactions", "positioning",
		"interceptions", "agility", "long_shots", "tackling", "curve"],
	["finishing", "shot_power", "pace", "accel", "dribbling", "control", "positioning", "composure", "reactions",
		"agility", "long_shots", "heading", "curve", "crossing"],
]
const PHYSICAL := ["pace", "accel", "stamina", "agility", "jump"]
const FOCUS := {
	"balanced": [],
	"attacking": ["finishing", "shot_power", "dribbling", "positioning"],
	"defending": ["marking", "tackling", "interceptions", "sliding"],
	"physical": ["pace", "accel", "stamina", "strength"],
	"technical": ["short_pass", "control", "crossing", "curve"],
	"tactical": ["vision", "positioning", "composure", "reactions"],
	"youth": [],
	"recovery": [],
}


static func age_value_factor(age: int) -> float:
	if age <= 21:
		return 1.3
	if age <= 25:
		return 1.15
	if age <= 29:
		return 1.0
	if age <= 31:
		return 0.7
	if age <= 33:
		return 0.45
	return 0.25


## Un joueur à fort potentiel se paie plus cher.
static func promise_factor(potential: int, rating: float) -> float:
	return 1.0 + maxf(potential - rating, 0.0) * 0.03


## Ajuste les courbes de valeur et de salaire sur les joueurs de la base.
static func fit_model(clubs: Array) -> Dictionary:
	var n := 0
	var sx := 0.0
	var sxx := 0.0
	var sv := 0.0
	var sxv := 0.0
	var sw := 0.0
	var sxw := 0.0
	for t: TeamData in clubs:
		for p: PlayerData in t.players:
			var x := Link.rating(p)
			var v := log(maxf(1000.0, p.value / age_value_factor(p.age) / promise_factor(p.potential, x)))
			var w := log(maxf(100.0, float(p.wage)))
			n += 1
			sx += x
			sxx += x * x
			sv += v
			sxv += x * v
			sw += w
			sxw += x * w
	var den := n * sxx - sx * sx
	var vb := (n * sxv - sx * sv) / den if den > 0.001 else 0.12
	var wb := (n * sxw - sx * sw) / den if den > 0.001 else 0.09
	vb = clampf(vb, 0.05, 0.25)
	wb = clampf(wb, 0.03, 0.2)
	var model := {"vb": vb, "va": (sv - vb * sx) / maxi(1, n), "wb": wb, "wa": (sw - wb * sx) / maxi(1, n)}
	# Recale les courbes pour que la masse totale des valeurs et des salaires soit celle de la base.
	var real_v := 0.0
	var real_w := 0.0
	var fit_v := 0.0
	var fit_w := 0.0
	for t: TeamData in clubs:
		for p: PlayerData in t.players:
			real_v += p.value
			real_w += p.wage
			fit_v += exp(model.va + vb * Link.rating(p)) * age_value_factor(p.age) * promise_factor(p.potential, Link.rating(p))
			fit_w += exp(model.wa + wb * Link.rating(p))
	if fit_v > 0.0 and fit_w > 0.0 and real_v > 0.0 and real_w > 0.0:
		model.va += log(real_v / fit_v)
		model.wa += log(real_w / fit_w)
	return model


static func _rounded(v: float) -> int:
	var step := pow(10.0, maxf(0.0, floorf(log(maxf(v, 1.0)) / log(10.0)) - 2.0))
	return int(roundf(v / step) * step)


static func market_value(model: Dictionary, rating: float, age: int, potential := 0) -> int:
	return maxi(10_000, _rounded(exp(model.va + model.vb * rating) * age_value_factor(age) * promise_factor(potential, rating)))


## Valeur du marché recalculée d'après le niveau, l'âge et le potentiel du moment.
static func revalue(model: Dictionary, p: PlayerData) -> void:
	p.value = market_value(model, Link.rating(p), p.age, p.potential)


static func market_wage(model: Dictionary, rating: float) -> int:
	return maxi(100, _rounded(exp(model.wa + model.wb * rating)))


## Change le niveau d'un joueur d'environ `delta` points et fait suivre sa valeur.
static func bump(model: Dictionary, p: PlayerData, delta: int, focus: Array = []) -> void:
	var keys: Array = LINE_KEYS[Squad.line_of(p.pos)]
	for k: String in keys:
		var d := delta
		# Avec l'âge, ce sont les jambes qui partent d'abord.
		if delta < 0 and p.age >= 31 and PHYSICAL.has(k):
			d -= 1
		p.attrs[k] = clampi(int(p.attrs.get(k, 50)) + d, 1, 99)
	if delta > 0:
		for k: String in focus:
			if not keys.has(k):
				p.attrs[k] = clampi(int(p.attrs.get(k, 50)) + 1, 1, 99)
	Link.forget_rating(p.id)
	revalue(model, p)


## Progression d'une semaine d'entraînement. `scale` sert de garde-fou contre la dérive du niveau.
static func train(model: Dictionary, p: PlayerData, intensity: int, focus_name: String, scale: float,
		rng: RandomNumberGenerator) -> int:
	if p.injured_matches > 0 or p.age > 27:
		return 0
	var level := Link.rating(p)
	var gap := p.potential - level
	if gap <= 0.0:
		return 0
	var chance := clampf(gap * 0.0065, 0.0, 0.14)
	chance *= 1.35 if p.age <= 20 else (1.0 if p.age <= 23 else 0.4)
	chance *= [0.75, 1.0, 1.3][clampi(intensity, 0, 2)]
	chance *= 1.2 if int(p.season_stats.get("apps", 0)) >= 5 else 0.85
	if focus_name == "youth" and p.age <= 21:
		chance *= 1.35
	if rng.randf() >= chance * scale:
		return 0
	bump(model, p, 1, FOCUS.get(focus_name, []))
	return 1


## Vieillissement de fin de saison.
static func age_up(model: Dictionary, p: PlayerData, decline_scale: float, rng: RandomNumberGenerator) -> void:
	p.age += 1
	if p.age >= 31:
		var loss := rng.randi_range(0, 2) + (1 if p.age >= 33 else 0) + (1 if p.age >= 36 else 0)
		loss = roundi(loss * decline_scale)
		if loss > 0:
			bump(model, p, -loss)
	elif p.age >= 24 and p.age <= 29:
		var drift := rng.randi_range(-1, 1)
		if drift > 0 and Link.rating(p) >= p.potential:
			drift = 0
		if drift != 0:
			bump(model, p, drift)
	p.potential = maxi(p.potential, roundi(Link.rating(p))) if p.age < 27 else roundi(maxf(Link.rating(p), p.potential - 1))
	revalue(model, p)


static func retires(p: PlayerData, free: bool, rng: RandomNumberGenerator) -> bool:
	if p.age >= 39:
		return true
	var start := 31 if free else 33
	if p.pos == MT.Pos.GK:
		start += 2
	return p.age > start and rng.randf() < (p.age - start) * (0.3 if free else 0.22)


## Réservoirs de noms et de modèles tirés de la base : les jeunes ressemblent au monde du jeu.
static func build_pools(clubs: Array) -> Dictionary:
	var first := {}
	var last := {}
	var models: Array = [[], [], [], []]
	for t: TeamData in clubs:
		for p: PlayerData in t.players:
			if not first.has(p.nation):
				first[p.nation] = []
				last[p.nation] = []
			first[p.nation].append(p.first_name)
			last[p.nation].append(p.last_name)
			models[Squad.line_of(p.pos)].append(p.id)
	return {"first": first, "last": last, "models": models}


## Crée un joueur au poste voulu, au niveau visé.
static func create(model: Dictionary, pools: Dictionary, pos: int, age: int, target: float, potential: int,
		nation: String, rng: RandomNumberGenerator) -> PlayerData:
	var line := Squad.line_of(pos)
	var list: Array = pools.models[line]
	var template: PlayerData = null
	for attempt in 12:
		var q := Link.player(list[rng.randi_range(0, list.size() - 1)])
		if q != null:
			template = q
			if q.pos == pos:
				break
	var p := PlayerData.new()
	p.id = Link.new_id()
	if not pools.first.has(nation):
		nation = template.nation if template else pools.first.keys()[0]
	var firsts: Array = pools.first[nation]
	var lasts: Array = pools.last[nation]
	p.first_name = firsts[rng.randi_range(0, firsts.size() - 1)]
	p.last_name = lasts[rng.randi_range(0, lasts.size() - 1)]
	p.nation = nation
	p.age = age
	p.pos = pos as MT.Pos
	if template:
		p.left_footed = template.left_footed
		p.weak_foot = template.weak_foot
		p.skill_stars = template.skill_stars
		p.height_cm = template.height_cm
		p.weight_kg = template.weight_kg
		p.attrs = template.attrs.duplicate(true)
		p.look = template.look.duplicate(true)
		p.archetype = template.archetype
		if template.pos == pos:
			p.alt_pos = template.alt_pos.duplicate()
	for i in 3:
		var delta := roundi(target - Link.rating(p))
		Link.forget_rating(p.id)
		if delta == 0:
			break
		for k: String in p.attrs.keys():
			p.attrs[k] = clampi(int(p.attrs[k]) + delta, 1, 99)
		Link.forget_rating(p.id)
	p.potential = clampi(maxi(potential, roundi(Link.rating(p))), 1, 97)
	revalue(model, p)
	p.wage = maxi(100, int(market_wage(model, Link.rating(p)) * 0.8))
	p.contract_years = rng.randi_range(2, 4)
	p.fitness = 1.0
	p.morale = 0.7
	p.season_stats = {}
	return p
