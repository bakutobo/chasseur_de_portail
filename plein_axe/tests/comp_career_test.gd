extends "comp_util.gd"
## Dix saisons de carrière enchaînées, sans erreur ni dérive ; puis les actions de l'entraîneur.
## Arguments facultatifs : -- <saisons> <rang du club dans la base, 0 à 63> <graine>

const Career := preload("res://competitions/career.gd")
const Squad := preload("res://competitions/squad.gd")

const DAY_CLUBS := ["val1", "val2", "kel1", "sol1"]


func run_tests() -> void:
	_seasons()
	_actions()


func _stats(c) -> Dictionary:
	var levels: Array = []
	var ages := 0.0
	var count := 0
	var smallest := 99
	var largest := 0
	var keepers := 99
	var budget := 0.0
	var wages := 0.0
	var value := 0.0
	var oldest := 0
	for t: TeamData in db().clubs():
		levels.append(Career.level_of(t))
		smallest = mini(smallest, t.players.size())
		largest = maxi(largest, t.players.size())
		var gk := 0
		for p: PlayerData in t.players:
			gk += int(p.pos == MT.Pos.GK)
			ages += p.age
			count += 1
			value += p.value
			wages += p.wage
			oldest = maxi(oldest, p.age)
		keepers = mini(keepers, gk)
		budget += t.budget
	var mean := 0.0
	for v: float in levels:
		mean += v
	levels.sort()
	return {"level": mean / levels.size(), "top": levels[-1], "low": levels[0], "age": ages / count, "players": count,
		"min": smallest, "max": largest, "gk": keepers, "budget": budget / 64.0 / 1e6, "wage": wages / count,
		"value": value / count / 1e6, "free": c.state.free_agents.size(), "oldest": oldest}


func _line(label: String, s: Dictionary) -> String:
	return "%-11s niveau %.1f (%.1f à %.1f) | âge %.1f (max %d) | effectifs %d-%d, gardiens ≥ %d | budget %.1f M | salaire %.0f | valeur %.2f M | libres %d" % [
		label, s.level, s.low, s.top, s.age, s.oldest, s.min, s.max, s.gk, s.budget, s.wage, s.value, s.free]


func _seasons() -> void:
	var args := OS.get_cmdline_user_args()
	var seasons := int(args[0]) if not args.is_empty() else 10
	Link.fresh()
	var mine: int = db().clubs()[int(args[1]) if args.size() > 1 else 5].id
	var c = Career.create(mine, "Camille Testard", int(args[2]) if args.size() > 2 else 4242)
	c.autosave_enabled = false
	c.stop_on_offers = false
	var start := _stats(c)
	print(_line("Départ", start))
	var day_times: Array[int] = []
	var end_times: Array[int] = []
	var sacks := 0
	var jobs := 0
	var bids := 0
	var transfers := 0
	for season in seasons:
		var before := {}
		for lid: String in DAY_CLUBS:
			before[lid] = c.league_teams(lid).duplicate()
		var t0 := Time.get_ticks_msec()
		var year: int = c.state.year
		var matches := 0
		var checked_calendar := false
		var guard := 0
		while c.state.year == year and guard < 500:
			guard += 1
			if c.state.sacked and not c.state.job_offers.is_empty():
				sacks += 1
				check(c.accept_job(c.state.job_offers[0].team).ok, "reprise d'un poste")
				jobs += 1
			# L'entraîneur répond aux offres et ne garde pas des contrats expirants.
			for o: Dictionary in c.offers().duplicate():
				bids += 1
				if bids % 2 == 0:
					c.accept_offer(o.id)
				else:
					c.reject_offer(o.id)
			if c.today() % 30 == 0 and c.user_team_id() >= 0 and c.squad().size() < 24:
				var me: TeamData = c.user_team()
				for row: Dictionary in c.search_players({"free_only": true, "max_age": 31, "limit": 40}):
					var q: Dictionary = c.quote(row.player_id)
					if q.interested and c.sign_free_agent(row.player_id, q.wage_demand, 3).ok and me.players.size() >= 24:
						break
			if c.today() % 90 == 0:
				for p: PlayerData in c.squad().duplicate():
					if p.contract_years <= 1 and p.age < 33:
						c.renew_contract(p.id, c.quote(p.id).wage_demand, 3)
			var due: bool = c.match_today()
			var u0 := Time.get_ticks_usec()
			var had_matches := false
			for comp: Dictionary in c.competitions():
				for f: Dictionary in comp.fixtures:
					if f.day == c.today() and not f.played:
						had_matches = true
						break
			c.advance_day()
			if c.state.year != year:
				end_times.append(Time.get_ticks_usec() - u0)
			elif had_matches:
				day_times.append(Time.get_ticks_usec() - u0)
			matches += int(due)
			if not checked_calendar and c.state.year == year and c.today() > Cal.day_of(year + 1, 5, 25):
				checked_calendar = true
				_check_season(c, season)
		transfers += c.state.transfers.size()
		var report: Dictionary = c.state.season_report
		check(report.season == Cal.season_name(year), "bilan de saison")
		_check_promotions(c, before, report)
		var s := _stats(c)
		var champs: Array = report.champions.keys().filter(func(k: String) -> bool: return k == "league:val1" or k == "continental")
		print(_line(report.season, s))
		print("            %d matchs joués par l'entraîneur, rang %d, confiance %.0f | %s | retraités %d | %.1f s" % [matches, report.user_rank,
			report.get("confidence", c.board().confidence),
			", ".join(champs.map(func(k: String) -> String: return "%s : %s" % [k.get_slice(":", k.get_slice_count(":") - 1), Link.team(report.champions[k]).short_name])),
			report.retired.size(), (Time.get_ticks_msec() - t0) / 1000.0])
		check(s.min >= 18 and s.max <= 34, "saison %d : effectifs hors limites (%d-%d)" % [season, s.min, s.max])
		check(s.gk >= 2, "saison %d : un club a moins de deux gardiens" % season)
		check(absf(s.level - start.level) < 4.0, "saison %d : dérive du niveau moyen (%.1f contre %.1f)" % [season, s.level, start.level])
		check(s.top < start.top + 6.0 and s.low > start.low - 7.0, "saison %d : dérive des extrêmes" % season)
		check(s.age > 22.0 and s.age < 29.0, "saison %d : âge moyen %.1f" % [season, s.age])
		check(s.budget > 0.3 and s.budget < start.budget * 4.0, "saison %d : budgets %.1f M" % [season, s.budget])
		check(s.wage > start.wage * 0.5 and s.wage < start.wage * 1.8, "saison %d : salaires %.0f" % [season, s.wage])
		check(s.value > start.value * 0.4 and s.value < start.value * 2.2, "saison %d : valeurs %.2f M" % [season, s.value])
		check(s.players < start.players * 1.25, "saison %d : effectif total" % season)
		check(c.wage_bill() <= c.state.wage_cap * 1.35, "saison %d : masse salariale de l'entraîneur hors de contrôle" % season)
		check(c.inbox().size() <= 150, "messagerie bornée")
		_check_index()
	day_times.sort()
	var total := 0
	for v: int in day_times:
		total += v
	print("%d journées avec matchs : %.1f ms en moyenne, médiane %.1f ms, 95e centile %.1f ms, pire %.1f ms" % [
		day_times.size(), total / 1000.0 / day_times.size(), day_times[day_times.size() / 2] / 1000.0,
		day_times[day_times.size() * 95 / 100] / 1000.0, day_times[-1] / 1000.0])
	end_times.sort()
	print("Passage à la saison suivante : %.0f ms au pire" % (end_times[-1] / 1000.0))
	print("Licenciements %d, offres reçues %d, transferts (400 derniers au plus par saison) %d, trophées %d" %
		[sacks, bids, transfers, c.state.trophies.size()])
	check(day_times[day_times.size() * 95 / 100] < 100_000, "journée trop lente")
	check(c.state.season == seasons + 1, "%d saisons enchaînées" % seasons)


func _check_season(c, season: int) -> void:
	check_calendar(c.competitions(), "saison %d" % season)
	for comp: Dictionary in c.competitions():
		if comp.type == "league":
			for row: Dictionary in Comps.table(comp):
				check(row.played == 2 * (comp.teams.size() - 1), "saison %d : championnat incomplet" % season)
		elif c.today() > Cal.day_of(c.state.year + 1, 6, 5):
			check(comp.phase == "done", "coupe non terminée : " + comp.name)


func _check_promotions(c, before: Dictionary, report: Dictionary) -> void:
	for lid: String in DAY_CLUBS:
		check(c.league_teams(lid).size() == 16, "%s : 16 clubs" % lid)
		var seen := {}
		for t: int in c.league_teams(lid):
			seen[t] = true
			check(Link.team(t).league_id == lid, "league_id à jour")
		check(seen.size() == 16, "%s : doublon" % lid)
	var down: Array = report.tables["league:val1"].slice(13)
	var up: Array = report.tables["league:val2"].slice(0, 3)
	for t: int in down:
		check(c.league_teams("val2").has(t), "relégation non appliquée")
	for t: int in up:
		check(c.league_teams("val1").has(t), "montée non appliquée")
	check(report.promoted.size() == 3 and report.relegated.size() == 3, "trois montées, trois descentes")
	for lid: String in ["kel1", "sol1"]:
		var now: Array = c.league_teams(lid).duplicate()
		var then: Array = before[lid].duplicate()
		now.sort()
		then.sort()
		check(now == then, "%s ne change pas" % lid)


## Aucun joueur en double, aucun perdu.
func _check_index() -> void:
	var seen := {}
	for t: TeamData in db().clubs():
		for p: PlayerData in t.players:
			check(not seen.has(p.id), "joueur dans deux clubs : " + p.full_name())
			seen[p.id] = true
	for p: PlayerData in db().free_agents():
		check(not seen.has(p.id), "joueur libre et sous contrat : " + p.full_name())


func _actions() -> void:
	Link.fresh()
	var me: int = db().clubs()[0].id
	var c = Career.create(me, "Alex", 77)
	c.autosave_enabled = false
	check(c.inbox().size() >= 3 and c.unread_count() == c.inbox().size(), "courriers d'arrivée")
	c.mark_read(c.inbox()[0].id)
	check(c.unread_count() == c.inbox().size() - 1, "courrier lu")
	check(c.board().objectives.size() >= 4, "objectifs du conseil")
	check(c.youth_players().size() == 4, "centre de formation")
	var club: TeamData = c.user_team()

	# Joueur libre.
	var free: Array = c.search_players({"free_only": true, "sort": "rating", "limit": 5})
	check(free.size() == 5 and free[0].rating >= free[4].rating, "recherche de libres")
	var target := Link.player(free[0].player_id)
	var quote: Dictionary = c.quote(target.id)
	c.state.wage_cap += quote.wage_demand * 3
	var answer: Dictionary = c.sign_free_agent(target.id, int(quote.wage_demand * 0.5), 2)
	check(answer.status in ["counter", "refused"], "salaire trop bas : " + answer.status)
	answer = c.sign_free_agent(target.id, quote.wage_demand, 2)
	if check(answer.ok or answer.status == "refused", "signature d'un libre : " + answer.message) and answer.ok:
		check(club.player_by_id(target.id) != null and not c.state.free_agents.has(target.id), "libre dans l'effectif")

	# Achat : refus, contre-proposition puis accord.
	club.budget = 500_000_000
	c.state.wage_cap = 50_000_000
	var bought := false
	for row: Dictionary in c.search_players({"min_rating": 55, "max_age": 30, "limit": 500}):
		if row.team_id < 0:
			continue
		var p := Link.player(row.player_id)
		var q: Dictionary = c.quote(p.id)
		if not q.interested or not Link.team(row.team_id).players.size() > 20:
			continue
		var low: Dictionary = c.make_offer(p.id, int(q.asking * 0.4), q.wage_demand, 3)
		if low.status == "rejected" and low.message.contains("ne peut pas"):
			continue
		check(low.status == "rejected", "offre dérisoire refusée : " + low.message)
		var mid: Dictionary = c.make_offer(p.id, int(q.asking * 0.9), q.wage_demand, 3)
		check(mid.status == "counter" and mid.counter_fee == q.asking, "contre-proposition : " + mid.message)
		var before := club.budget
		var seller := Link.team(row.team_id)
		var seller_before := seller.budget
		var deal: Dictionary = c.make_offer(p.id, mid.counter_fee, mid.wage_demand, 3)
		check(deal.ok, "transfert conclu : " + deal.message)
		check(club.budget == before - q.asking and seller.budget == seller_before + q.asking, "argent transféré")
		check(seller.player_by_id(p.id) == null and club.player_by_id(p.id) != null and db().team_of(p.id) == club, "joueur transféré")
		bought = true
		break
	check(bought, "aucun achat possible")

	# Prêts dans les deux sens.
	var lent := false
	for p: PlayerData in c.squad().duplicate():
		if c.loan_out(p.id).ok:
			check(club.player_by_id(p.id) == null and c.on_loan(p.id), "prêt sortant")
			lent = true
			break
	check(lent, "prêt sortant impossible")
	var borrowed := -1
	for row: Dictionary in c.search_players({"sort": "rating", "limit": 2000}).filter(func(r: Dictionary) -> bool: return r.team_id > 0):
		if c.request_loan(row.player_id).ok:
			borrowed = row.player_id
			break
	check(borrowed >= 0 and club.player_by_id(borrowed) != null, "prêt entrant")
	check(not c.release_player(borrowed).ok, "un joueur prêté ne se libère pas")

	# Prolongation, liste des transferts, libération, formation, entraînement, recruteur.
	var last: PlayerData = c.squad()[-1]
	for p: PlayerData in c.squad():
		if not c.on_loan(p.id):
			last = p
	var renew: Dictionary = c.renew_contract(last.id, c.quote(last.id).wage_demand, 4)
	check(renew.ok and last.contract_years == 5, "prolongation : " + renew.message)
	c.set_transfer_listed(last.id, true)
	check(c.state.listed.has(last.id), "liste des transferts")
	c.set_transfer_listed(last.id, false)
	var released: Dictionary = c.release_player(last.id)
	check(released.ok and c.state.free_agents.has(last.id) and db().team_of(last.id) == null, "libération")
	var kid: PlayerData = c.youth_players()[0]
	check(c.promote_youth(kid.id).ok and club.player_by_id(kid.id) != null and db().player(kid.id) == kid, "promotion d'un jeune")
	c.set_training("physical", 2)
	check(c.state.training.focus == "physical" and c.state.training.intensity == 2, "entraînement")
	check(c.send_scout(club.players[0].nation, MT.Pos.ST).ok, "envoi d'un recruteur")

	# Offre reçue pendant la fenêtre.
	for p: PlayerData in c.squad():
		if not c.on_loan(p.id):
			c.set_transfer_listed(p.id, true)
	var guard := 0
	while c.offers().is_empty() and guard < 30:
		guard += 1
		c.advance_day()
	if check(not c.offers().is_empty(), "aucune offre pour des joueurs en vente"):
		var o: Dictionary = c.offers()[0]
		var p := Link.player(o.player)
		var countered: Dictionary = c.counter_offer(o.id, int(p.value * 1.6))
		check(countered.status in ["counter", "rejected", "accepted"], "négociation de vente")
		if countered.status == "counter":
			var money := club.budget
			var sale: Dictionary = c.accept_offer(o.id)
			check(sale.ok and club.budget == money + countered.counter_fee, "vente : " + sale.message)
	while c.reports().is_empty() and guard < 90:
		guard += 1
		c.advance_day()
	if check(not c.reports().is_empty(), "rapport du recruteur"):
		var report: Dictionary = c.reports()[0]
		club.budget = 500_000_000
		check(report.players.size() == 3 and c.sign_prospect(report.id, 0).ok, "recrue du centre")
		check(not c.sign_prospect(report.id, 0).ok, "pas deux fois")
	while Cal.window_at(c.today()) != "":
		c.advance_day()
	var other: int = db().clubs()[1].players[0].id
	check(c.make_offer(other, 1, 1).status == "closed" and c.request_loan(other).status == "closed", "hors fenêtre")

	# Le match suivant se joue avec sa configuration, puis on le simule.
	var config: MatchConfig = c.next_match_config()
	check(config != null and (config.home.id == me or config.away.id == me), "prochain match")
	var result: MatchResult = c.sim_next_match()
	check(result != null and result.context.comp != "", "simulation de son match")
	check(c.table("league:val1").size() == 16, "classement")

	# Licenciement, puis reprise.
	c.state.board.confidence = 1.0
	guard = 0
	while not c.state.sacked and guard < 200:
		guard += 1
		c.state.board.confidence = 1.0
		c.advance_day()
	if check(c.state.sacked and c.user_team_id() == -1, "licenciement"):
		var day: int = c.today()
		check(c.next_match_config() == null and c.sim_next_match() == null and c.today() == day, "pas de match sans club, le temps ne file pas")
		check(not c.state.job_offers.is_empty(), "propositions après licenciement")
		check(c.accept_job(c.state.job_offers[0].team).ok and c.next_match_config() != null, "nouveau club")
