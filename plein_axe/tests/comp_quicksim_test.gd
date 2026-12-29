extends "comp_util.gd"
## Distribution de quick_sim sur 20 000 matchs et vitesse.

const QuickSim := preload("res://competitions/quick_sim.gd")
const Squad := preload("res://competitions/squad.gd")


func run_tests() -> void:
	Link.fresh()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var clubs: Array = db().clubs()
	var by_league := {}
	for t: TeamData in clubs:
		if not by_league.has(t.league_id):
			by_league[t.league_id] = []
		by_league[t.league_id].append(t)
	var lists: Array = by_league.values()
	var n := 20000
	var goals := 0
	var draws := 0
	var home := 0
	var away := 0
	var yellow := 0
	var red := 0
	var hurt := 0
	var assisted := 0
	var by_pos := {}
	var histogram := {}
	var bad := 0
	var rating_sum := 0.0
	var rating_n := 0
	var usec := 0
	var worst := 0
	for i in n:
		var list: Array = lists[i % lists.size()]
		var a: int = rng.randi_range(0, list.size() - 1)
		var b: int = (a + rng.randi_range(1, list.size() - 1)) % list.size()
		var t0 := Time.get_ticks_usec()
		var r := QuickSim.simulate(list[a], list[b], {"rng": rng})
		var dt := Time.get_ticks_usec() - t0
		usec += dt
		worst = maxi(worst, dt)
		var total := r.score[0] + r.score[1]
		goals += total
		histogram[mini(total, 7)] = int(histogram.get(mini(total, 7), 0)) + 1
		if r.score[0] == r.score[1]:
			draws += 1
		elif r.score[0] > r.score[1]:
			home += 1
		else:
			away += 1
		var counted := [0, 0]
		for g: Dictionary in r.goals:
			counted[g.team] += 1
			if not r.ratings.has(g.player_id):
				bad += 1
			if g.assist_id >= 0:
				assisted += 1
			if not g.own_goal:
				var p := Link.player(g.player_id)
				by_pos[p.pos] = int(by_pos.get(p.pos, 0)) + 1
		if counted[0] != r.score[0] or counted[1] != r.score[1]:
			bad += 1
		for c: Dictionary in r.cards:
			if c.red:
				red += 1
			else:
				yellow += 1
		hurt += r.injuries.size()
		for v: float in r.ratings.values():
			rating_sum += v
			rating_n += 1
		if r.ratings.size() < 22 or r.ratings.size() > 32:
			bad += 1
	var per := usec / 1000.0 / n
	print("20 000 matchs de championnat : %.2f buts, %.1f %% nuls, %.1f %% domicile, %.1f %% extérieur" %
		[goals / float(n), draws * 100.0 / n, home * 100.0 / n, away * 100.0 / n])
	print("Par match : %.2f jaunes, %.3f rouges, %.2f blessures ; %.0f %% des buts avec passe ; note moyenne %.2f" %
		[yellow / float(n), red / float(n), hurt / float(n), assisted * 100.0 / goals, rating_sum / rating_n])
	var keys: Array = histogram.keys()
	keys.sort()
	print("Buts par match (0..7+) : ", keys.map(func(k: int) -> String: return "%d:%.1f%%" % [k, histogram[k] * 100.0 / n]))
	var att := int(by_pos.get(MT.Pos.ST, 0)) + int(by_pos.get(MT.Pos.CF, 0)) + int(by_pos.get(MT.Pos.RW, 0)) + int(by_pos.get(MT.Pos.LW, 0))
	var back := int(by_pos.get(MT.Pos.CB, 0)) + int(by_pos.get(MT.Pos.RB, 0)) + int(by_pos.get(MT.Pos.LB, 0))
	print("Buteurs : attaquants %.0f %%, défenseurs %.0f %%, gardiens %d" % [att * 100.0 / goals, back * 100.0 / goals, int(by_pos.get(MT.Pos.GK, 0))])
	print("Durée : %.3f ms par match en moyenne, pire %.2f ms" % [per, worst / 1000.0])
	check(bad == 0, "résultats incohérents : %d" % bad)
	check(goals / float(n) > 2.4 and goals / float(n) < 3.0, "moyenne de buts hors cible")
	check(draws / float(n) > 0.21 and draws / float(n) < 0.29, "taux de nuls hors cible")
	check(home > away * 1.2, "avantage du terrain trop faible")
	check(per < 1.0, "quick_sim trop lent")

	# La force compte, sans tout décider.
	var strong: TeamData = lists[0][0]
	var weak: TeamData = lists[0][lists[0].size() - 1]
	var w := 0
	var l := 0
	for i in 2000:
		var r := QuickSim.simulate(strong, weak, {"rng": rng, "neutral": true})
		if r.score[0] > r.score[1]:
			w += 1
		elif r.score[1] > r.score[0]:
			l += 1
	print("%s contre %s (terrain neutre) : %.0f %% victoires, %.0f %% nuls, %.0f %% défaites" %
		[strong.name, weak.name, w / 20.0, (2000 - w - l) / 20.0, l / 20.0])
	check(w > l * 4 and l > 20, "écart de force mal rendu")

	# Fraîcheur, moral et forme pèsent sur le résultat.
	var twin: TeamData = lists[0][1]
	var other: TeamData = lists[0][2]
	var fresh_wins := _wins(twin, other, rng, {})
	for p in twin.players:
		p.fitness = 0.6
		p.morale = 0.2
	var tired_wins := _wins(twin, other, rng, {"form": [-1.0, 1.0]})
	print("Victoires de %s : %d %% en forme, %d %% fatigué et au moral bas" % [twin.name, fresh_wins, tired_wins])
	check(tired_wins < fresh_wins - 8, "fatigue sans effet")

	# Prolongation et tirs au but : jamais de nul au bout.
	var undecided := 0
	var extra := 0
	var pens := 0
	for i in 2000:
		var r := QuickSim.simulate(lists[0][3], lists[0][4], {"rng": rng, "extra_time": true, "shootout": true})
		if r.winner() < 0:
			undecided += 1
		extra += int(r.after_extra)
		pens += int(r.shootout_score[0] >= 0)
	print("Éliminatoires : %.0f %% en prolongation, %.0f %% aux tirs au but" % [extra / 20.0, pens / 20.0])
	check(undecided == 0, "match à élimination sans vainqueur")
	check(pens > 0 and pens < extra, "tirs au but incohérents")

	# Même graine, même match.
	var one := QuickSim.simulate(lists[0][5], lists[0][6], {"seed": 99})
	var two := QuickSim.simulate(lists[0][5], lists[0][6], {"seed": 99})
	check(one.goals == two.goals and one.ratings == two.ratings and one.cards == two.cards, "graine non reproductible")


func _wins(a: TeamData, b: TeamData, rng: RandomNumberGenerator, opts: Dictionary) -> int:
	var w := 0
	var o := opts.duplicate()
	o.rng = rng
	o.neutral = true
	for i in 3000:
		var r := QuickSim.simulate(a, b, o)
		if r.score[0] > r.score[1]:
			w += 1
	return w / 30
