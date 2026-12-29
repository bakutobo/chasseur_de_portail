extends RefCounted
## Championnat, coupe à élimination directe et poules + tableau, en données simples
## (dictionnaires) pour pouvoir être sauvegardés tels quels.

const Cal := preload("cal.gd")
const Link := preload("db_link.gd")

const LEAGUE_ORDER := ["pts", "gd", "gf", "h2h_pts", "h2h_gd", "wins", "fair"]
const GROUP_ORDER := ["pts", "h2h_pts", "h2h_gd", "h2h_gf", "gd", "gf", "wins", "fair"]


static func _blank(id: String, type: String, comp_name: String, teams: Array) -> Dictionary:
	return {"id": id, "type": type, "name": comp_name, "teams": teams.duplicate(), "rounds": [], "fixtures": [],
		"champion": -1, "runner_up": -1, "stats": {}, "sheets": {}, "fair": {}, "phase": "", "neutral": false,
		"groups": [], "alive": [], "bracket": false, "ko_days": [], "qualify": 2, "best_thirds": 0, "next_id": 1}


static func _add_round(c: Dictionary, round_name: String, day: int, ko: bool) -> int:
	c.rounds.append({"name": round_name, "day": day, "ko": ko})
	return c.rounds.size() - 1


static func _add_fixture(c: Dictionary, r: int, home: int, away: int, group := -1, neutral := false) -> Dictionary:
	var f := {"id": c.next_id, "comp": c.id, "round": r, "day": c.rounds[r].day, "home": home, "away": away,
		"played": false, "score": [0, 0], "pens": [-1, -1], "extra": false, "neutral": neutral or c.neutral,
		"ko": c.rounds[r].ko, "group": group}
	c.next_id += 1
	c.fixtures.append(f)
	return f


static func make_league(id: String, comp_name: String, teams: Array, days: Array, rng: RandomNumberGenerator) -> Dictionary:
	var c := _blank(id, "league", comp_name, teams)
	c.phase = "league"
	var schedule := Cal.round_robin(teams, rng)
	for i in schedule.size():
		var r := _add_round(c, "%s journée" % ("1re" if i == 0 else "%de" % (i + 1)), days[i], false)
		for m: Array in schedule[i]:
			_add_fixture(c, r, m[0], m[1])
	return c


static func ko_name(teams: int) -> String:
	match teams:
		2: return "Finale"
		4: return "Demi-finales"
		8: return "Quarts de finale"
		16: return "Huitièmes de finale"
		32: return "Seizièmes de finale"
		64: return "Trente-deuxièmes de finale"
	return "Tour préliminaire"


static func ko_rounds_needed(teams: int) -> int:
	var n := 0
	while (1 << n) < teams:
		n += 1
	return n


## `days` : au moins un jour par tour, les derniers sont utilisés.
static func make_cup(id: String, comp_name: String, teams: Array, days: Array, rng: RandomNumberGenerator, neutral := false) -> Dictionary:
	var c := _blank(id, "cup", comp_name, teams)
	c.neutral = neutral
	c.phase = "ko"
	c.alive = Cal.shuffled(teams, rng)
	c.ko_days = days.slice(days.size() - ko_rounds_needed(teams.size()))
	_draw(c, rng)
	return c


static func make_groups(id: String, comp_name: String, groups: Array, group_days: Array, ko_days: Array,
		double: bool, best_thirds: int, rng: RandomNumberGenerator, neutral := false) -> Dictionary:
	var all: Array = []
	for g: Array in groups:
		all.append_array(g)
	var c := _blank(id, "groups", comp_name, all)
	c.neutral = neutral
	c.phase = "groups"
	c.groups = groups.duplicate(true)
	c.ko_days = ko_days.duplicate()
	c.best_thirds = best_thirds
	var schedules: Array = []
	for g: Array in groups:
		schedules.append(Cal.round_robin(g, rng, double))
	for i in schedules[0].size():
		var r := _add_round(c, "Poules, %s journée" % ("1re" if i == 0 else "%de" % (i + 1)), group_days[i], false)
		for g in groups.size():
			for m: Array in schedules[g][i]:
				_add_fixture(c, r, m[0], m[1], g)
	return c


static func _draw(c: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var n: int = c.alive.size()
	var p := 1
	while p * 2 <= n:
		p *= 2
	var matches := n - p if n > p else n / 2
	var list: Array = c.alive if c.bracket else Cal.shuffled(c.alive, rng)
	c.alive = list.duplicate()
	var day_index: int = c.ko_days.size() - ko_rounds_needed(n)
	var round_name := ko_name(n) if n == p else "Tour préliminaire"
	var r := _add_round(c, round_name, c.ko_days[day_index], true)
	var drawn: Array = []
	for i in matches:
		drawn.append(_add_fixture(c, r, list[i * 2], list[i * 2 + 1], -1, n == 2))
	return {"type": "draw", "comp": c.id, "round": round_name, "day": c.rounds[r].day, "fixtures": drawn}


static func winner_of(f: Dictionary) -> int:
	if f.score[0] != f.score[1]:
		return f.home if f.score[0] > f.score[1] else f.away
	if f.pens[0] != f.pens[1]:
		return f.home if f.pens[0] > f.pens[1] else f.away
	return -1


static func _round_done(c: Dictionary, r: int) -> bool:
	for f: Dictionary in c.fixtures:
		if f.round == r and not f.played:
			return false
	return true


static func _all_done(c: Dictionary) -> bool:
	for f: Dictionary in c.fixtures:
		if not f.played:
			return false
	return true


## Fait avancer la compétition ; rend les événements (tirage, champion).
static func progress(c: Dictionary, rng: RandomNumberGenerator) -> Array:
	var events: Array = []
	if c.phase == "done":
		return events
	if c.phase == "league":
		if _all_done(c):
			var rows := table(c)
			c.champion = rows[0].team
			c.runner_up = rows[1].team
			c.phase = "done"
			events.append({"type": "champion", "comp": c.id, "team": c.champion})
	elif c.phase == "groups":
		if _all_done(c):
			_qualify(c)
			c.phase = "ko"
			events.append(_draw(c, rng))
	elif _round_done(c, c.rounds.size() - 1):
		var last: int = c.rounds.size() - 1
		var out := {}
		var winners: Array = []
		var lost := -1
		for f: Dictionary in c.fixtures:
			if f.round == last:
				var w := winner_of(f)
				lost = f.away if w == f.home else f.home
				out[lost] = true
				winners.append(w)
		# L'ordre du tableau est conservé : le vainqueur prend la place du match.
		var next: Array = []
		var played := {}
		for f: Dictionary in c.fixtures:
			if f.round == last:
				played[f.home] = true
				played[f.away] = true
		next.append_array(winners)
		next.append_array(c.alive.filter(func(t: int) -> bool: return not played.has(t)))
		c.alive = next
		if c.alive.size() == 1:
			c.champion = c.alive[0]
			c.runner_up = lost
			c.phase = "done"
			events.append({"type": "champion", "comp": c.id, "team": c.champion})
		else:
			events.append(_draw(c, rng))
	return events


static func _qualify(c: Dictionary) -> void:
	var winners: Array = []
	var seconds: Array = []
	var thirds: Array = []
	for g in c.groups.size():
		var rows := table(c, g)
		for row: Dictionary in rows:
			row.group = g
		winners.append(rows[0])
		seconds.append(rows[1])
		if c.best_thirds > 0:
			thirds.append(rows[2])
	var better := func(a: Dictionary, b: Dictionary) -> bool:
		for k: String in ["pts", "gd", "gf", "won"]:
			if a[k] != b[k]:
				return a[k] > b[k]
		return a.team < b.team
	winners.sort_custom(better)
	seconds.sort_custom(better)
	thirds.sort_custom(better)
	var seeds: Array = winners + seconds + thirds.slice(0, c.best_thirds)
	var order: Array = [1, 8, 4, 5, 2, 7, 3, 6]
	if seeds.size() == 16:
		order = [1, 16, 8, 9, 4, 13, 5, 12, 2, 15, 7, 10, 3, 14, 6, 11]
	elif seeds.size() == 4:
		order = [1, 4, 2, 3]
	var slots: Array = order.map(func(s: int) -> Dictionary: return seeds[s - 1])
	# Pas deux équipes de la même poule dès le premier tour.
	for i in range(1, slots.size(), 2):
		if slots[i].group != slots[i - 1].group:
			continue
		for j in range(1, slots.size(), 2):
			if slots[j].group != slots[i - 1].group and slots[i].group != slots[j - 1].group:
				var t: Dictionary = slots[i]
				slots[i] = slots[j]
				slots[j] = t
				break
	c.bracket = true
	c.alive = slots.map(func(row: Dictionary) -> int: return row.team)


## Inscrit le résultat d'une rencontre et les statistiques des joueurs.
static func record(c: Dictionary, f: Dictionary, r: MatchResult, keepers: Array) -> void:
	f.played = true
	f.score = [r.score[0], r.score[1]]
	f.pens = [r.shootout_score[0], r.shootout_score[1]]
	f.extra = r.after_extra
	var side := [f.home, f.away]
	var teams_of := {}
	for i in r.ratings:
		var line := _line(c, i)
		line[2] += 1
		line[5] += r.ratings[i]
		line[6] = Link.owner_of(i)
	for g: Dictionary in r.goals:
		if g.own_goal:
			continue
		if g.player_id >= 0:
			_line(c, g.player_id)[0] += 1
			teams_of[g.player_id] = side[g.team]
		if g.assist_id >= 0:
			_line(c, g.assist_id)[1] += 1
			teams_of[g.assist_id] = side[g.team]
	for card: Dictionary in r.cards:
		_line(c, card.player_id)[4 if card.red else 3] += 1
		teams_of[card.player_id] = side[card.team]
		c.fair[side[card.team]] = int(c.fair.get(side[card.team], 0)) + (3 if card.red else 1)
	for pid: int in teams_of:
		_line(c, pid)[6] = teams_of[pid]
	for i in 2:
		var k: int = keepers[i]
		if k >= 0:
			_line(c, k)[6] = side[i]
			if r.score[1 - i] == 0:
				c.sheets[k] = int(c.sheets.get(k, 0)) + 1


## [buts, passes, matchs, jaunes, rouges, somme des notes, club]
static func _line(c: Dictionary, pid: int) -> Array:
	var v: Variant = c.stats.get(pid)
	if v == null:
		v = [0, 0, 0, 0, 0, 0.0, -1]
		c.stats[pid] = v
	return v


## Classement : lignes { rank, team, played, won, drawn, lost, gf, ga, gd, pts, form: ["V","N","D"] }.
static func table(c: Dictionary, group := -1) -> Array:
	var teams: Array = c.teams if group < 0 else c.groups[group]
	var rows := {}
	for t: int in teams:
		rows[t] = {"team": t, "played": 0, "won": 0, "drawn": 0, "lost": 0, "gf": 0, "ga": 0, "gd": 0,
			"pts": 0, "form": [], "fair": -int(c.fair.get(t, 0))}
	var games: Array = []
	for f: Dictionary in c.fixtures:
		if f.played and not f.ko and (group < 0 or f.group == group):
			games.append(f)
	games.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.day < b.day if a.day != b.day else a.id < b.id)
	for f: Dictionary in games:
		for i in 2:
			var row: Dictionary = rows[f.home if i == 0 else f.away]
			var mine: int = f.score[i]
			var theirs: int = f.score[1 - i]
			row.played += 1
			row.gf += mine
			row.ga += theirs
			row.gd = row.gf - row.ga
			var mark := "N"
			if mine > theirs:
				row.won += 1
				row.pts += 3
				mark = "V"
			elif mine < theirs:
				row.lost += 1
				mark = "D"
			else:
				row.drawn += 1
				row.pts += 1
			row.form.append(mark)
			if row.form.size() > 5:
				row.form.pop_front()
	for row: Dictionary in rows.values():
		row.wins = row.won
	var out := _rank(rows.values(), GROUP_ORDER if group >= 0 else LEAGUE_ORDER, 0, games)
	for i in out.size():
		out[i].rank = i + 1
	return out


static func _rank(list: Array, order: Array, step: int, games: Array) -> Array:
	if list.size() <= 1:
		return list
	if step >= order.size():
		# Tirage au sort reproductible.
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return hash(a.team * 7919) < hash(b.team * 7919))
		return list
	var key: String = order[step]
	var values := {}
	if key.begins_with("h2h_"):
		var inside := {}
		for row: Dictionary in list:
			inside[row.team] = true
			values[row.team] = 0
		for f: Dictionary in games:
			if inside.has(f.home) and inside.has(f.away):
				for i in 2:
					var t: int = f.home if i == 0 else f.away
					var mine: int = f.score[i]
					var theirs: int = f.score[1 - i]
					match key:
						"h2h_pts":
							values[t] += 3 if mine > theirs else (1 if mine == theirs else 0)
						"h2h_gd":
							values[t] += mine - theirs
						"h2h_gf":
							values[t] += mine
	else:
		for row: Dictionary in list:
			values[row.team] = row[key]
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return values[a.team] > values[b.team])
	var out: Array = []
	var start := 0
	for i in range(1, list.size() + 1):
		if i == list.size() or values[list[i].team] != values[list[start].team]:
			out.append_array(_rank(list.slice(start, i), order, step + 1, games))
			start = i
	return out


## Meilleurs joueurs d'une statistique : "goals", "assists" ou "rating".
static func leaders(c: Dictionary, key := "goals", count := 20) -> Array:
	var out: Array = []
	for pid: int in c.stats:
		var s: Array = c.stats[pid]
		var row := {"player_id": pid, "team_id": s[6], "goals": s[0], "assists": s[1], "apps": s[2],
			"yellow": s[3], "red": s[4], "rating": s[5] / maxi(1, s[2])}
		if key == "rating":
			if s[2] >= maxi(1, c.rounds.size() / 3):
				out.append(row)
		elif row[key] > 0:
			out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a[key] != b[key]:
			return a[key] > b[key]
		return a.apps < b.apps if a.apps != b.apps else a.player_id < b.player_id)
	return out.slice(0, count)


static func clean_sheets(c: Dictionary, count := 20) -> Array:
	var out: Array = []
	for pid: int in c.sheets:
		out.append({"player_id": pid, "team_id": c.stats[pid][6], "sheets": c.sheets[pid], "apps": c.stats[pid][2]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.sheets > b.sheets if a.sheets != b.sheets else a.player_id < b.player_id)
	return out.slice(0, count)
