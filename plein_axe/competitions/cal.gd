extends RefCounted
## Dates (numéro de jour depuis le 1er janvier 1970), calendrier de saison et tirage aller-retour.

const WEEKDAYS := ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"]
const MONTHS := ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août",
	"septembre", "octobre", "novembre", "décembre"]


static func day_of(y: int, m: int, d: int) -> int:
	var yy := y - (1 if m <= 2 else 0)
	var era := int(floorf(yy / 400.0))
	var yoe := yy - era * 400
	var mp := (m + 9) % 12
	var doy := (153 * mp + 2) / 5 + d - 1
	var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy
	return era * 146097 + doe - 719468


## { year, month, day, weekday (0 = dimanche) }
static func date_of(n: int) -> Dictionary:
	var z := n + 719468
	var era := int(floorf(z / 146097.0))
	var doe := z - era * 146097
	var yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
	var doy := doe - (365 * yoe + yoe / 4 - yoe / 100)
	var mp := (5 * doy + 2) / 153
	var d := doy - (153 * mp + 2) / 5 + 1
	var m := mp + 3 if mp < 10 else mp - 9
	var y := yoe + era * 400 + (1 if m <= 2 else 0)
	return {"year": y, "month": m, "day": d, "weekday": posmod(n + 4, 7)}


static func text(n: int, with_weekday := true) -> String:
	var d := date_of(n)
	var num := "1er" if d.day == 1 else str(d.day)
	var s := "%s %s %d" % [num, MONTHS[d.month - 1], d.year]
	return "%s %s" % [WEEKDAYS[d.weekday], s] if with_weekday else s


static func season_name(year: int) -> String:
	return "%d-%d" % [year, year + 1]


## Premier jour de la semaine voulue (0 = dimanche) à partir de la date donnée.
static func next_weekday(n: int, weekday: int) -> int:
	return n + posmod(weekday - posmod(n + 4, 7), 7)


## Fenêtre des transferts ouverte ce jour-là : "été", "hiver" ou "".
static func window_at(n: int) -> String:
	var m: int = date_of(n).month
	if m == 7 or m == 8:
		return "été"
	if m == 1:
		return "hiver"
	return ""


static func season_start(year: int) -> int:
	return day_of(year, 7, 1)


static func season_end(year: int) -> int:
	return day_of(year + 1, 6, 15)


## Dates de la saison `year` / `year + 1`. `league_rounds` : journées du championnat.
static func season_dates(year: int, league_rounds := 30) -> Dictionary:
	var breaks: Array = [
		next_weekday(day_of(year, 9, 8), 6), next_weekday(day_of(year, 10, 8), 6),
		next_weekday(day_of(year, 11, 15), 6), next_weekday(day_of(year + 1, 3, 25), 6)]
	var free: Array[int] = []
	var sat := next_weekday(day_of(year, 8, 12), 6)
	var winter_from := day_of(year, 12, 23)
	var winter_to := day_of(year + 1, 1, 7)
	while sat <= day_of(year + 1, 5, 20):
		if not breaks.has(sat) and (sat < winter_from or sat > winter_to):
			free.append(sat)
		sat += 7
	var league: Array[int] = []
	if league_rounds <= free.size():
		for i in league_rounds:
			league.append(free[roundi(i * (free.size() - 1) / float(maxi(1, league_rounds - 1)))])
	else:
		# Trop de journées pour les week-ends : on complète avec des lundis.
		league.append_array(free)
		var extra := league_rounds - free.size()
		for i in extra:
			league.append(free[(i * 2 + 2) % free.size()] + 2)
		league.sort()
	var last: int = league[-1]
	var tuesday := func(m: int, d: int, y: int) -> int: return next_weekday(day_of(y, m, d), 2)
	var wednesday := func(m: int, d: int, y: int) -> int: return next_weekday(day_of(y, m, d), 3)
	return {
		"start": season_start(year),
		"end": season_end(year),
		"league": league,
		"cup": [wednesday.call(9, 21, year), wednesday.call(10, 26, year), wednesday.call(1, 11, year + 1),
			wednesday.call(2, 15, year + 1), last + 7],
		"continental_groups": [tuesday.call(9, 13, year), tuesday.call(10, 4, year), tuesday.call(10, 18, year),
			tuesday.call(11, 1, year), tuesday.call(11, 22, year), tuesday.call(12, 6, year)],
		"continental_ko": [tuesday.call(3, 6, year + 1), tuesday.call(4, 10, year + 1), last + 14],
		"breaks": breaks,
		"winter": [winter_from, winter_to],
	}


static func shuffled(a: Array, rng: RandomNumberGenerator) -> Array:
	var out := a.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = out[i]
		out[i] = out[j]
		out[j] = t
	return out


## Journées [[domicile, extérieur], ...] d'un championnat à l'italienne (tables de Berger).
## `double` ajoute les matchs retour, terrains inversés.
static func round_robin(teams: Array, rng: RandomNumberGenerator, double := true) -> Array:
	var t := shuffled(teams, rng)
	if t.size() % 2 == 1:
		t.append(-1)
	var n := t.size()
	var m := n - 1
	var first: Array = []
	for r in m:
		var day: Array = []
		var pivot: int = (r * (n / 2)) % m
		var pair: Array = [t[pivot], t[m]] if r % 2 == 0 else [t[m], t[pivot]]
		day.append(pair)
		for k in range(1, n / 2):
			var a: int = (pivot + k) % m
			var b: int = posmod(pivot - k, m)
			day.append([t[a], t[b]] if k % 2 == 1 else [t[b], t[a]])
		first.append(day.filter(func(x: Array) -> bool: return x[0] != -1 and x[1] != -1))
	if not double:
		return first
	var out: Array = first.duplicate()
	# Retour décalé de deux journées : ni longue série au même endroit à la mi-saison, ni revanche immédiate.
	for r in m:
		var src: Array = first[(r + 2) % m]
		out.append(src.map(func(x: Array) -> Array: return [x[1], x[0]]))
	return out
