extends "comp_util.gd"
## Calendriers valides, dates, départages, coupes et tournoi des nations complet.

const Season := preload("res://competitions/season_mode.gd")
const Cup := preload("res://competitions/cup_mode.gd")
const Tournament := preload("res://competitions/tournament_mode.gd")


func run_tests() -> void:
	_dates()
	_round_robin()
	_tie_breaks()
	_season()
	_cups()
	_nations()
	_user_match()


func _dates() -> void:
	var bad := 0
	for n in range(Cal.day_of(2026, 1, 1), Cal.day_of(2045, 1, 1)):
		var d := Cal.date_of(n)
		if Cal.day_of(d.year, d.month, d.day) != n or d.weekday != Time.get_date_dict_from_unix_time(n * 86400).weekday:
			bad += 1
	check(bad == 0, "conversion de dates : %d erreurs" % bad)
	check(Cal.text(Cal.day_of(2027, 8, 14)) == "samedi 14 août 2027", "date en français : " + Cal.text(Cal.day_of(2027, 8, 14)))
	check(Cal.window_at(Cal.day_of(2027, 8, 31)) == "été" and Cal.window_at(Cal.day_of(2028, 1, 15)) == "hiver"
		and Cal.window_at(Cal.day_of(2027, 9, 1)) == "", "fenêtres de transfert")
	for year in range(2027, 2042):
		var dates := Cal.season_dates(year)
		var league: Array = dates.league
		check(league.size() == 30, "%d : 30 journées attendues" % year)
		var midweek: Array = dates.continental_groups + dates.continental_ko + dates.cup
		var seen := {}
		for n: int in league + midweek:
			check(not seen.has(n), "%d : deux rendez-vous le %s" % [year, Cal.text(n)])
			seen[n] = true
			check(n > dates.start and n < dates.end, "%d : date hors saison %s" % [year, Cal.text(n)])
		for n: int in league:
			check(not dates.breaks.has(n), "%d : journée pendant une trêve" % year)
			check(n < dates.winter[0] or n > dates.winter[1], "%d : journée pendant la trêve d'hiver" % year)
		# Un même club ne doit jamais avoir à la fois coupe et match continental la même semaine.
		for a: int in dates.cup.slice(0, 4):
			for b: int in dates.continental_groups + dates.continental_ko.slice(0, 2):
				check(absi(a - b) >= 5, "%d : coupe et continentale trop proches (%s)" % [year, Cal.text(a)])


func _round_robin() -> void:
	var rng := RandomNumberGenerator.new()
	var worst_streak := 0
	for trial in 200:
		rng.seed = trial
		var n: int = [4, 6, 16, 18, 20][trial % 5]
		var teams: Array = range(1, n + 1)
		var rounds := Cal.round_robin(teams, rng)
		check(rounds.size() == 2 * (n - 1), "nombre de journées")
		var pairs := {}
		var venue := {}
		for t: int in teams:
			venue[t] = ""
		for r: Array in rounds:
			var seen := {}
			for m: Array in r:
				seen[m[0]] = true
				seen[m[1]] = true
				var key := "%d-%d" % [m[0], m[1]]
				pairs[key] = int(pairs.get(key, 0)) + 1
				venue[m[0]] += "D"
				venue[m[1]] += "E"
			check(seen.size() == n, "une équipe joue deux fois ou pas du tout dans la journée")
		check(pairs.size() == n * (n - 1), "chaque paire deux fois, une à domicile chacune")
		for t: int in teams:
			check(venue[t].count("D") == n - 1, "autant de matchs à domicile qu'à l'extérieur")
			var streak := 1
			for i in range(1, venue[t].length()):
				streak = streak + 1 if venue[t][i] == venue[t][i - 1] else 1
				worst_streak = maxi(worst_streak, streak)
	print("Plus longue série au même endroit : %d" % worst_streak)
	check(worst_streak <= 3, "alternance domicile/extérieur")


func _tie_breaks() -> void:
	var c := {"teams": [1, 2, 3, 4], "fixtures": [], "fair": {}, "groups": []}
	var add := func(h: int, a: int, hs: int, as_: int) -> void:
		c.fixtures.append({"id": c.fixtures.size(), "day": c.fixtures.size(), "home": h, "away": a, "score": [hs, as_],
			"played": true, "ko": false, "group": -1})
	add.call(1, 2, 0, 1)
	add.call(1, 3, 3, 0)
	add.call(2, 4, 0, 2)
	add.call(1, 4, 1, 0)
	add.call(2, 3, 1, 0)
	var rows := Comps.table(c)
	# 1 et 2 ont six points : la différence de buts place 1 devant malgré sa défaite contre 2.
	check(rows[0].team == 1 and rows[1].team == 2, "départage à la différence de buts")
	check(rows[0].pts == 6 and rows[0].gd == 3 and rows[0].played == 3 and rows[0].form == ["D", "V", "V"], "ligne du classement")
	var group: Array = Comps._rank(rows.duplicate(), Comps.GROUP_ORDER, 0, c.fixtures)
	check(group[0].team == 2 and group[1].team == 1, "en poule, la confrontation directe passe d'abord")


func _season() -> void:
	for lid: String in ["val1", "val2", "kel1", "sol1"]:
		Link.fresh()
		var league: Dictionary = db().leagues().filter(func(l: Dictionary) -> bool: return l.id == lid)[0]
		var m = Season.create(lid, league.team_ids[0], 11)
		m.autosave_enabled = false
		check_calendar(m.competitions(), lid)
		var played := 0
		while played < 40:
			if m.sim_next_match() == null:
				break
			played += 1
		m.simulate_to_end()
		check(played == 30, "%s : 30 matchs pour votre équipe, obtenu %d" % [lid, played])
		check(m.is_over() and m.champion() == m.table("league:" + lid)[0].team, "champion = premier")
		var rows: Array = m.table("league:" + lid)
		var total := 0
		var gf := 0
		var ga := 0
		for row: Dictionary in rows:
			check(row.played == 30, "30 matchs par équipe")
			check(row.pts == row.won * 3 + row.drawn, "points")
			total += row.pts
			gf += row.gf
			ga += row.ga
		check(gf == ga, "buts pour = buts contre")
		for row: Dictionary in m.best_ratings("league:" + lid, 5):
			check(Link.team(row.team_id).player_by_id(row.player_id) != null, "club du joueur dans les classements")
		var top: Array = m.scorers("league:" + lid, 3)
		var sheets: Array = m.clean_sheets("league:" + lid, 1)
		check(top.size() == 3 and m.assists("league:" + lid, 1).size() == 1 and sheets.size() == 1, "classements individuels")
		print("%s : champion %s (%d pts), dernier %d pts ; meilleur buteur %d buts, meilleur gardien %d matchs sans but encaissé ; forme %s" %
			[league.name, Link.team(rows[0].team).name, rows[0].pts, rows[-1].pts, top[0].goals, sheets[0].sheets, rows[0].form])


func _cups() -> void:
	for size: int in [8, 16, 20, 32]:
		Link.fresh()
		var ids: Array = db().clubs().slice(0, size).map(func(t: TeamData) -> int: return t.id)
		var m = Cup.create(ids, ids[2], "Coupe d'essai", 3 + size)
		m.autosave_enabled = false
		m.simulate_to_end()
		var c: Dictionary = m.cup()
		check(c.phase == "done" and c.champion >= 0, "coupe à %d terminée" % size)
		check(c.fixtures.size() == size - 1, "coupe à %d : %d matchs au lieu de %d" % [size, c.fixtures.size(), size - 1])
		check_calendar(m.competitions(), "coupe %d" % size)
		for f: Dictionary in c.fixtures:
			check(Comps.winner_of(f) >= 0, "chaque match à élimination a un vainqueur")


func _nations() -> void:
	var champions := {}
	var goals := 0
	var games := 0
	for trial in 16:
		Link.fresh()
		var me: int = db().nations()[(trial * 3) % 24].id
		var m = Tournament.create(me, 100 + trial)
		m.autosave_enabled = false
		var c: Dictionary = m.tournament()
		check(c.groups.size() == 6 and c.teams.size() == 24, "24 sélections en 6 poules")
		var mine := 0
		while true:
			var r: MatchResult = m.sim_next_match()
			if r == null:
				break
			mine += 1
		m.simulate_to_end()
		check(c.phase == "done" and c.champion >= 0, "tournoi terminé")
		check(c.fixtures.size() == 36 + 8 + 4 + 2 + 1, "51 matchs, obtenu %d" % c.fixtures.size())
		check(mine >= 3 and mine <= 7, "de 3 à 7 matchs pour votre sélection (%d)" % mine)
		check_calendar(m.competitions(), "tournoi")
		# Huitièmes : 12 premiers et deuxièmes, 4 troisièmes, jamais deux équipes d'une même poule.
		var last16: Array = c.fixtures.filter(func(f: Dictionary) -> bool: return f.round == 3)
		var ranks := {}
		var group_of := {}
		for g in 6:
			for row: Dictionary in m.table("nations", g):
				ranks[row.team] = row.rank
				group_of[row.team] = g
		var thirds := 0
		for f: Dictionary in last16:
			check(group_of[f.home] != group_of[f.away], "deux équipes d'une poule en huitièmes")
			for t: int in [f.home, f.away]:
				check(ranks[t] <= 3, "un quatrième qualifié")
				thirds += int(ranks[t] == 3)
		check(thirds == 4, "quatre meilleurs troisièmes (%d)" % thirds)
		champions[Link.team(c.champion).name] = true
		for f: Dictionary in c.fixtures:
			goals += f.score[0] + f.score[1]
			games += 1
	print("16 tournois : %.2f buts par match, champions : %s" % [goals / float(games), ", ".join(champions.keys())])
	check(champions.size() >= 3, "toujours le même champion")


## Le match joué : configuration complète, résultat rendu, effets sur les joueurs.
func _user_match() -> void:
	Link.fresh()
	var nation: TeamData = db().nations()[0]
	var m = Tournament.create(nation.id, 5)
	m.autosave_enabled = false
	nation = Link.team(nation.id)
	var config: MatchConfig = m.next_match_config()
	check(config != null and config.home.lineup.size() == 11 and config.away.lineup.size() == 11, "compositions de 11")
	check(config.home.bench.size() <= 9 and config.home.bench.size() >= 7, "banc")
	check(config.home_kit.begins_with("kit_") and config.away_kit.begins_with("kit_"), "maillots")
	check(config.competition.begins_with("Tournoi des Nations"), config.competition)
	var mine_side: int = 0 if config.home.id == nation.id else 1
	check(config.human_teams == [mine_side], "côté du joueur humain")
	var mine: TeamData = config.home if mine_side == 0 else config.away
	var scorer: PlayerData = mine.player_by_id(mine.lineup[10])
	var hurt: PlayerData = mine.player_by_id(mine.lineup[9])
	var sent: PlayerData = mine.player_by_id(mine.lineup[8])
	var r := MatchResult.new()
	r.home_id = config.home.id
	r.away_id = config.away.id
	r.context = config.context.duplicate()
	r.score.assign([1, 0] if mine_side == 0 else [0, 1])
	r.goals.assign([{"team": mine_side, "player_id": scorer.id, "assist_id": -1, "minute": 12, "own_goal": false, "penalty": false}])
	r.cards.assign([{"team": mine_side, "player_id": sent.id, "minute": 70, "red": true}])
	r.injuries.assign([{"team": mine_side, "player_id": hurt.id, "matches": 3}])
	for pid: int in mine.lineup:
		r.ratings[pid] = 7.0
		r.fitness[pid] = 0.7
	var day: int = m.today()
	var results: Array = m.apply_result(r)
	check(results.size() == 12, "toute la journée est jouée (%d)" % results.size())
	check(m.today() == day + 1, "jour suivant")
	check(scorer.season_stats.goals == 1 and hurt.injured_matches == 3 and sent.suspended_matches == 2, "effets du match")
	var original := Link.player(scorer.source_id) if scorer.source_id >= 0 else null
	if original:
		check(original.season_stats.goals == 1, "but reporté sur le joueur de club")
	if sent.source_id >= 0:
		check(Link.player(sent.source_id).suspended_matches == 2, "suspension reportée")
	var next: MatchConfig = m.next_match_config()
	var again: TeamData = next.home if next.home.id == nation.id else next.away
	check(not again.lineup.has(hurt.id) and not again.lineup.has(sent.id), "blessé et suspendu écartés")
	check(m.apply_result(r).is_empty(), "un résultat ne s'applique pas deux fois")
	r = MatchResult.new()
	r.abandoned = true
	check(m.apply_result(r).is_empty() and m.match_today(), "match abandonné : à rejouer")
