extends "mode.gd"
## Carrière d'entraîneur : saisons enchaînées, conseil, finances, marché, formation, messagerie.

const People := preload("people.gd")
const Market := preload("market.gd")

const CONTINENTAL_NAME := "Ligue des Sommets"
const TIER_INCOME := [1.0, 0.65, 0.45]

signal mail_received(message: Dictionary)
signal season_ended(report: Dictionary)

var stop_on_offers := true   ## advance_to_next_match s'arrête quand une offre arrive


static func create(team_id: int, manager_name := "Entraîneur", seed_value := 0, year := 2027) -> RefCounted:
	Link.fresh()
	var c := (load("res://competitions/career.gd") as GDScript).new() as RefCounted
	c._setup(team_id, manager_name, seed_value, year)
	return c


func _setup(team_id: int, manager_name: String, seed_value: int, year: int) -> void:
	_begin("career", team_id, seed_value, Cal.season_start(year))
	state.merge({"manager": manager_name, "year": year, "season": 1, "inbox": [], "next_mail": 1, "offers": [],
		"next_offer": 1, "new_offer": false, "loans": [], "youth": [], "listed": [], "transfers": [], "history": [],
		"trophies": [], "job_offers": [], "missions": [], "reports": [], "next_report": 1, "sacked": false,
		"season_report": {}, "report_pending": false, "training": {"focus": "balanced", "intensity": 1},
		"board": {"confidence": 60.0, "objectives": [], "target_rank": 8, "warned": false},
		"money": {"balance": 0, "history": [], "season": {}}, "wage_cap": 0, "season_income": {},
		"league_info": {}, "league_members": {}, "free_agents": [], "qualified": []})
	for l: Dictionary in Link.leagues():
		state.league_info[l.id] = {"name": l.name, "country": l.get("country_code", l.country), "tier": int(l.tier),
			"color": l.get("color", Color.WHITE), "trophy": str(l.get("trophy", ""))}
		state.league_members[l.id] = Array(l.team_ids).duplicate()
	state.model = People.fit_model(Link.clubs())
	state.pools = People.build_pools(Link.clubs())
	state.levels = {}
	state.sizes = {}
	state.revenue = {}
	state.tier0 = {}
	for t: TeamData in Link.clubs():
		state.levels[t.id] = level_of(t)
		state.sizes[t.id] = clampi(t.players.size(), 22, 28)
		var bill := 0
		for p: PlayerData in t.players:
			bill += p.wage
		state.revenue[t.id] = maxi(bill * 52, 1_000_000)
		state.tier0[t.id] = tier_of(t.id)
		t.budget = clampi(t.budget, int(state.revenue[t.id] * 0.08), int(state.revenue[t.id] * 0.9))
	for p: PlayerData in Link.db().free_agents():
		state.free_agents.append(p.id)
	if state.user_team >= 0:
		state.money.balance = int(state.revenue[team_id] * 0.1)
		_remember_lineup(user_team())
	_new_season(true)


# --- Lecture pour les écrans -------------------------------------------------

## Moyenne des seize meilleurs.
static func level_of(t: TeamData) -> float:
	var list: Array = t.players.map(func(p: PlayerData) -> float: return Link.rating(p))
	list.sort()
	list.reverse()
	var n := mini(16, list.size())
	var total := 0.0
	for i in n:
		total += list[i]
	return total / maxi(1, n)


func league_of(tid: int) -> String:
	for lid: String in state.league_members:
		if state.league_members[lid].has(tid):
			return lid
	return ""


func tier_of(tid: int) -> int:
	var lid := league_of(tid)
	return state.league_info[lid].tier if lid != "" else 1


func league_teams(lid: String) -> Array:
	return state.league_members.get(lid, [])


func user_league_comp() -> String:
	return "league:" + league_of(state.user_team) if state.user_team >= 0 else ""


func squad() -> Array:
	var t := user_team()
	return t.players if t else []


func youth_players() -> Array:
	return state.youth.map(func(pid: int) -> PlayerData: return Link.player(pid))


func free_agents() -> Array:
	return state.free_agents.map(func(pid: int) -> PlayerData: return Link.player(pid))


func on_loan(pid: int) -> bool:
	for loan: Dictionary in state.loans:
		if loan.player == pid:
			return true
	return false


func wage_bill() -> int:
	var total := 0
	for p: PlayerData in squad():
		total += p.wage
	for p: PlayerData in youth_players():
		total += p.wage
	return total


func finances() -> Dictionary:
	var t := user_team()
	return {"balance": state.money.balance, "transfer_budget": t.budget if t else 0, "wage_bill": wage_bill(),
		"wage_cap": state.wage_cap, "season": state.money.season, "history": state.money.history}


func board() -> Dictionary:
	return state.board


func inbox() -> Array:
	return state.inbox


func unread_count() -> int:
	return state.inbox.filter(func(m: Dictionary) -> bool: return not m.read).size()


func mark_read(mail_id: int) -> void:
	for m: Dictionary in state.inbox:
		if m.id == mail_id:
			m.read = true


func offers() -> Array:
	return state.offers


## filters : pos, line, name, min_rating, max_age, max_value, free_only, league_id, sort, limit.
func search_players(filters: Dictionary = {}) -> Array:
	var out: Array = []
	var free_only: bool = filters.get("free_only", false)
	var wanted := str(filters.get("name", "")).to_lower()
	var pool: Array = []
	if not free_only:
		for t: TeamData in Link.clubs():
			if t.id != state.user_team and (not filters.has("league_id") or league_of(t.id) == filters.league_id):
				for p: PlayerData in t.players:
					pool.append([p, t.id])
	for p: PlayerData in free_agents():
		pool.append([p, -1])
	for e: Array in pool:
		var p: PlayerData = e[0]
		if filters.has("pos") and p.pos != filters.pos and not p.alt_pos.has(filters.pos):
			continue
		if filters.has("line") and Squad.line_of(p.pos) != filters.line:
			continue
		var level := Link.rating(p)
		if level < filters.get("min_rating", 0) or p.age > filters.get("max_age", 99) or p.value > filters.get("max_value", 1 << 50):
			continue
		if wanted != "" and not p.full_name().to_lower().contains(wanted):
			continue
		out.append({"player_id": p.id, "team_id": e[1], "name": p.full_name(), "pos": p.pos, "age": p.age,
			"rating": roundi(level), "value": p.value, "wage": p.wage})
	var key := str(filters.get("sort", "rating"))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a[key] > b[key] if a[key] != b[key] else a.player_id < b.player_id)
	return out.slice(0, int(filters.get("limit", 100)))


## { asking, wage_demand, value, interested }
func quote(pid: int) -> Dictionary:
	var p := Link.player(pid)
	var me := user_team()
	if p == null or me == null:
		return {}
	return {"asking": Market.asking_price(self, p), "wage_demand": Market.wage_demand(self, p, me),
		"value": p.value, "interested": not Market.refuses_club(self, p, me)}


# --- Actions de l'entraîneur ------------------------------------------------

func make_offer(pid: int, fee: int, wage: int, years := 3) -> Dictionary:
	return Market.user_offer(self, pid, fee, wage, years)


func sign_free_agent(pid: int, wage: int, years := 2) -> Dictionary:
	if not state.free_agents.has(pid):
		return {"ok": false, "status": "rejected", "message": "Ce joueur n'est plus libre."}
	return Market.user_offer(self, pid, 0, wage, years)


func request_loan(pid: int) -> Dictionary:
	return Market.request_loan(self, pid)


func loan_out(pid: int) -> Dictionary:
	return Market.loan_out(self, pid)


func set_transfer_listed(pid: int, on: bool) -> void:
	if Link.owner_of(pid) != state.user_team or on_loan(pid):
		return
	if on and not state.listed.has(pid):
		state.listed.append(pid)
	elif not on:
		state.listed.erase(pid)


func accept_offer(offer_id: int) -> Dictionary:
	return Market.accept_offer(self, offer_id)


func reject_offer(offer_id: int) -> void:
	Market.reject_offer(self, offer_id)


func counter_offer(offer_id: int, fee: int) -> Dictionary:
	return Market.counter_offer(self, offer_id, fee)


func renew_contract(pid: int, wage: int, years: int) -> Dictionary:
	var p := Link.player(pid)
	var me := user_team()
	if p == null or me == null or Link.owner_of(pid) != me.id or on_loan(pid):
		return {"ok": false, "status": "rejected", "message": "Ce joueur n'est pas sous contrat avec vous."}
	var demand := Market.wage_demand(self, p, me)
	if p.morale < 0.22:
		return {"ok": false, "status": "refused", "message": "%s ne veut pas parler de prolongation pour le moment." % p.full_name()}
	if wage < demand * 0.95:
		return {"ok": false, "status": "counter", "wage_demand": demand,
			"message": "%s demande %s par semaine." % [p.full_name(), Market.money(demand)]}
	if wage_bill() - p.wage + wage > state.wage_cap:
		return {"ok": false, "status": "funds", "message": "Ce salaire dépasse l'enveloppe salariale."}
	p.wage = wage
	p.contract_years = clampi(years, 1, 5) + 1
	p.morale = minf(1.0, p.morale + 0.15)
	mail("Secrétariat", "Prolongation de %s" % p.full_name(),
		"%s a signé son nouveau contrat. Il reste au club encore %d saison(s) après celle-ci." % [p.full_name(), p.contract_years - 1])
	return {"ok": true, "status": "accepted", "message": "Contrat prolongé."}


func release_player(pid: int) -> Dictionary:
	var p := Link.player(pid)
	var me := user_team()
	if p == null or me == null or Link.owner_of(pid) != me.id or on_loan(pid):
		return {"ok": false, "message": "Ce joueur ne peut pas être libéré."}
	if not Market.can_lose(me, p):
		return {"ok": false, "message": "Votre effectif serait trop court."}
	var cost := int(p.wage * 26.0 * maxi(1, p.contract_years))
	cash(-cost, "Rupture de contrat : %s" % p.full_name())
	_free(p)
	return {"ok": true, "cost": cost, "message": "%s est libéré (indemnité : %s)." % [p.full_name(), Market.money(cost)]}


func promote_youth(pid: int) -> Dictionary:
	var p := Link.player(pid)
	if not state.youth.has(pid) or user_team() == null:
		return {"ok": false, "message": "Ce joueur n'est pas au centre de formation."}
	if squad().size() >= Market.MAX_SQUAD:
		return {"ok": false, "message": "Votre effectif est complet."}
	state.youth.erase(pid)
	Link.attach(p, state.user_team)
	p.contract_years = maxi(p.contract_years, 3)
	return {"ok": true, "message": "%s rejoint l'équipe première." % p.full_name()}


func release_youth(pid: int) -> void:
	if state.youth.has(pid):
		state.youth.erase(pid)
		Link.forget(pid)


## focus : balanced, attacking, defending, physical, technical, tactical, youth, recovery.
## intensity : 0 légère, 1 normale, 2 soutenue (plus de progrès, plus de fatigue et de blessures).
func set_training(focus: String, intensity: int) -> void:
	state.training = {"focus": focus if People.FOCUS.has(focus) else "balanced", "intensity": clampi(intensity, 0, 2)}


func scout_cost() -> int:
	return int(state.revenue.get(state.user_team, 10_000_000) * 0.006)


## Envoie un recruteur ; le rapport arrive environ trois semaines plus tard.
func send_scout(nation: String, pos: int) -> Dictionary:
	if state.user_team < 0:
		return {"ok": false, "message": "Vous n'avez pas de club."}
	if state.missions.size() >= 3:
		return {"ok": false, "message": "Vos trois recruteurs sont déjà en mission."}
	cash(-scout_cost(), "Mission de recrutement")
	state.missions.append({"nation": nation, "pos": pos, "due": state.day + 21})
	return {"ok": true, "message": "Le recruteur part en mission. Rapport attendu dans trois semaines."}


func reports() -> Array:
	return state.reports


func sign_prospect(report_id: int, index: int) -> Dictionary:
	for report: Dictionary in state.reports:
		if report.id != report_id or index < 0 or index >= report.players.size():
			continue
		var prospect: Dictionary = report.players[index]
		if prospect.signed:
			return {"ok": false, "message": "Il est déjà au club."}
		var t := user_team()
		if t == null or t.budget < prospect.fee:
			return {"ok": false, "message": "Budget insuffisant."}
		var p := PlayerData.new()
		Link.unpack(p, prospect.data)
		t.budget -= prospect.fee
		cash(-prospect.fee, "Recrutement : %s" % p.full_name())
		prospect.signed = true
		_join_academy(p)
		return {"ok": true, "message": "%s intègre le centre de formation." % p.full_name()}
	return {"ok": false, "message": "Rapport introuvable."}


func accept_job(team_id: int) -> Dictionary:
	if not state.job_offers.any(func(o: Dictionary) -> bool: return o.team == team_id):
		return {"ok": false, "message": "Ce club ne vous a rien proposé."}
	if state.user_team >= 0:
		_leave_club("départ")
	state.user_team = team_id
	state.sacked = false
	state.job_offers = []
	state.preferred = {}
	state.erase("written")
	state.money = {"balance": int(state.revenue[team_id] * 0.08), "history": [], "season": {}}
	state.board = {"confidence": 60.0, "objectives": [], "target_rank": 8, "warned": false}
	_remember_lineup(user_team())
	_set_wage_cap()
	_set_objectives()
	_youth_intake_user(3)
	mail("Le président", "Bienvenue chez nous",
		"Merci d'avoir accepté notre proposition. " + _objectives_text())
	return {"ok": true, "message": "Vous prenez les commandes de %s." % user_team().name}


func mail(from: String, subject: String, body: String, action: Dictionary = {}) -> void:
	var message := {"id": state.next_mail, "day": state.day, "from": from, "subject": subject, "body": body,
		"read": false, "action": action}
	state.next_mail += 1
	state.inbox.append(message)
	while state.inbox.size() > 150:
		state.inbox.pop_front()
	mail_received.emit(message)


## Mouvement d'argent du club de l'entraîneur.
func cash(amount: int, label: String) -> void:
	state.money.balance += amount
	var category := label.get_slice(" : ", 0)
	state.money.season[category] = int(state.money.season.get(category, 0)) + amount
	state.money.history.append({"day": state.day, "label": label, "amount": amount})
	if state.money.history.size() > 120:
		state.money.history.pop_front()


func _income(tid: int, amount: float, label: String) -> void:
	var v := int(amount)
	state.season_income[tid] = int(state.season_income.get(tid, 0)) + v
	if tid == state.user_team:
		cash(v, label)


func _tier_factor(tid: int) -> float:
	return TIER_INCOME[clampi(tier_of(tid) - 1, 0, 2)] / TIER_INCOME[clampi(state.tier0[tid] - 1, 0, 2)]


# --- Déroulement ---------------------------------------------------------------

func is_over() -> bool:
	return false


func _stop_reason() -> String:
	if state.report_pending:
		state.report_pending = false
		return "season_end"
	if state.sacked:
		return "sacked"
	if state.new_offer and stop_on_offers:
		state.new_offer = false
		return "offer"
	return ""


func _new_season(first := false) -> void:
	var year: int = state.year
	state.day = Cal.season_start(year)
	state.comps = []
	state.form = {}
	state.season_income = {}
	state.money.season = {}
	Link.clear_ratings()
	for t: TeamData in Link.clubs():
		for p: PlayerData in t.players:
			p.fitness = 1.0
			p.injured_matches = 0
			p.suspended_matches = 0
			p.season_stats = {}
	var countries := {}
	var lids: Array = state.league_info.keys()
	for lid: String in lids:
		var teams: Array = state.league_members[lid]
		var dates := Cal.season_dates(year, 2 * (teams.size() - 1))
		var info: Dictionary = state.league_info[lid]
		state.comps.append(Comps.make_league("league:" + lid, info.name, teams, dates.league, rng))
		if not countries.has(info.country):
			countries[info.country] = []
		countries[info.country].append_array(teams)
	var dates := Cal.season_dates(year)
	for country: String in countries:
		var cup := Comps.make_cup("cup:" + country, "Coupe nationale · %s" % Link.db().nation_name(country),
			countries[country], dates.cup, rng)
		state.comps.append(cup)
	_make_continental(dates)
	if state.user_team >= 0:
		_set_wage_cap()
		_set_objectives()
		if first:
			_youth_intake_user(4)
			mail("Le président", "Bienvenue chez nous",
				"%s, toute la maison est heureuse de vous confier l'équipe. %s" % [state.manager, _objectives_text()])
		else:
			mail("Le président", "Objectifs de la saison %s" % Cal.season_name(year), _objectives_text())
		mail("Directeur sportif", "La fenêtre d'été est ouverte",
			"Vous avez jusqu'au 31 août pour recruter. Budget des transferts : %s. Enveloppe salariale : %s par semaine (%s utilisés)." %
			[Market.money(user_team().budget), Market.money(state.wage_cap), Market.money(wage_bill())])
		if state.qualified.has(state.user_team):
			mail("Fédération continentale", "Vous disputez la %s" % CONTINENTAL_NAME,
				"Seize clubs sont engagés. La phase de poules commence à la mi-septembre.")


func _make_continental(dates: Dictionary) -> void:
	var firsts: Array = []
	for lid: String in state.league_info:
		if state.league_info[lid].tier == 1:
			var total := 0.0
			for tid: int in state.league_members[lid]:
				total += Link.team(tid).reputation
			firsts.append([total / state.league_members[lid].size(), lid])
	firsts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	if state.qualified.is_empty():
		state.qualified = _continental_slots(firsts, func(lid: String) -> Array:
			var list: Array = state.league_members[lid].duplicate()
			list.sort_custom(func(a: int, b: int) -> bool: return Link.team(a).reputation > Link.team(b).reputation)
			return list)
	if state.qualified.size() < 16:
		return
	var seeds: Array = state.qualified.duplicate()
	seeds.sort_custom(func(a: int, b: int) -> bool:
		return Link.team(a).reputation > Link.team(b).reputation if Link.team(a).reputation != Link.team(b).reputation else a < b)
	# Un club par chapeau et, autant que possible, des pays différents.
	var groups: Array = [[], [], [], []]
	for pot in 4:
		var drawn := Cal.shuffled(seeds.slice(pot * 4, pot * 4 + 4), rng)
		for g in 4:
			var pick := 0
			for i in drawn.size():
				if not groups[g].any(func(t: int) -> bool: return league_of(t) == league_of(drawn[i])):
					pick = i
					break
			groups[g].append(drawn[pick])
			drawn.remove_at(pick)
	state.comps.append(Comps.make_groups("continental", CONTINENTAL_NAME, groups, dates.continental_groups,
		dates.continental_ko, true, 0, rng))


static func _continental_slots(leagues_by_strength: Array, ranked: Callable) -> Array:
	var quota := [6, 5, 5]
	var out: Array = []
	var lists: Array = []
	for i in leagues_by_strength.size():
		var list: Array = ranked.call(leagues_by_strength[i][1])
		lists.append(list)
		out.append_array(list.slice(0, quota[i] if i < 3 else 0))
	# Moins de trois grands championnats : on complète à tour de rôle.
	var depth := 0
	while out.size() < 16 and depth < 16:
		for list: Array in lists:
			if out.size() < 16 and depth < list.size() and not out.has(list[depth]):
				out.append(list[depth])
		depth += 1
	return out.slice(0, 16)


func _set_wage_cap() -> void:
	var tid: int = state.user_team
	state.wage_cap = maxi(int(wage_bill() * 1.08), int(state.revenue[tid] * _tier_factor(tid) * 1.06 / 52.0))


func strength_rank(tid: int) -> int:
	var lid := league_of(tid)
	var mine := level_of(Link.team(tid))
	var rank := 1
	for other: int in state.league_members.get(lid, []):
		if other != tid and level_of(Link.team(other)) > mine:
			rank += 1
	return rank


func _set_objectives() -> void:
	var tid: int = state.user_team
	var size: int = state.league_members[league_of(tid)].size()
	var rank := strength_rank(tid)
	var tier := tier_of(tid)
	var target := clampi(rank + 2, 1, size - 3)
	var text := "Finir dans les %d premiers du championnat" % target
	if rank == 1 and tier == 1:
		target = 2
		text = "Lutter pour le titre : finir 1er ou 2e"
	elif tier > 1 and rank <= 4:
		target = 3
		text = "Obtenir la montée (finir dans les 3 premiers)"
	elif rank >= size - 4:
		target = size - 3
		text = "Se maintenir (finir au-dessus des trois derniers)"
	var objectives: Array = [{"type": "rank", "target": target, "text": text, "weight": 2.0, "met": null}]
	# Dans un pays à seize clubs, les huitièmes sont le premier tour : on vise au moins les quarts.
	var cup_target := 8 if rank <= 6 or comp("cup:" + _country_of(tid)).teams.size() <= 16 else 16
	objectives.append({"type": "cup", "target": cup_target, "weight": 1.0, "met": null,
		"text": "Atteindre les %s de finale de la coupe nationale" % ("quarts" if cup_target == 8 else "huitièmes")})
	if state.qualified.has(tid):
		objectives.append({"type": "continental", "target": 8, "weight": 1.0, "met": null,
			"text": "Sortir des poules de la %s" % CONTINENTAL_NAME})
	objectives.append({"type": "money", "target": 0, "weight": 0.5, "met": null, "text": "Ne pas finir la saison dans le rouge"})
	objectives.append({"type": "youth", "target": 1, "weight": 0.5, "met": null,
		"text": "Faire jouer au moins 8 matchs à un joueur de 21 ans ou moins"})
	state.board.objectives = objectives
	state.board.target_rank = target
	state.board.warned = false


func _objectives_text() -> String:
	var lines: Array = state.board.objectives.map(func(o: Dictionary) -> String: return "• " + o.text)
	return "Voici ce que le conseil attend de vous cette saison :\n" + "\n".join(lines)


func _next_day() -> void:
	state.day += 1
	_recover()
	if state.day >= Cal.season_end(state.year):
		_end_season()
		return
	var date := Cal.date_of(state.day)
	if date.weekday == 1:
		_weekly()
	if date.day == 1:
		_monthly(date.month)
	if Cal.window_at(state.day) != "":
		if state.day % 3 == 0:
			Market.ai_round(self)
		if state.day % 2 == 0:
			Market.offers_for_user(self)
	if state.user_team >= 0:
		if date.month == 1 and date.day == 1:
			mail("Directeur sportif", "La fenêtre d'hiver est ouverte", "Vous avez jusqu'au 31 janvier pour ajuster l'effectif.")
		elif (date.month == 8 and date.day == 30) or (date.month == 1 and date.day == 30):
			mail("Directeur sportif", "Plus que deux jours", "La fenêtre des transferts ferme demain soir. Réglez les derniers dossiers.")
	Market.expire_offers(self)
	_scouting()


func _growth_gap() -> float:
	var total := 0.0
	for t: TeamData in Link.clubs():
		total += state.levels[t.id] - level_of(t)
	return total / maxi(1, state.levels.size())


func _weekly() -> void:
	var tid: int = state.user_team
	if tid >= 0:
		cash(-wage_bill(), "Salaires")
	var gap := _growth_gap()
	var scale := clampf(1.0 + gap * 0.3, 0.25, 2.2)
	var model: Dictionary = state.model
	var focus: String = state.training.focus
	var intensity: int = state.training.intensity
	for t: TeamData in Link.clubs():
		var mine := t.id == tid
		var progressed: Array = []
		for p: PlayerData in t.players:
			if People.train(model, p, intensity if mine else 1, focus if mine else "balanced", scale, rng) > 0 and mine:
				progressed.append(p.full_name())
			p.morale = clampf(p.morale + (0.6 - p.morale) * 0.04, 0.05, 1.0)
			if not mine:
				continue
			if focus == "recovery":
				p.fitness = minf(1.0, p.fitness + 0.1)
				p.morale = minf(1.0, p.morale + 0.01)
			elif intensity == 2:
				p.fitness = maxf(0.5, p.fitness - 0.045)
				if p.injured_matches == 0 and rng.randf() < 0.004:
					p.injured_matches = rng.randi_range(1, 3)
					mail("Service médical", "%s se blesse à l'entraînement" % p.full_name(),
						"La charge de travail était élevée. Il manquera %d match(s)." % p.injured_matches)
			if p.morale < 0.3 and rng.randf() < 0.12:
				mail(p.full_name(), "Je voudrais plus de temps de jeu",
					"Coach, je ne me sens pas à ma place en ce moment. J'aimerais jouer davantage, sinon je devrai penser à mon avenir.",
					{"type": "player", "player": p.id})
				p.morale = 0.3
		if mine and progressed.size() > 0 and rng.randf() < 0.35:
			mail("Entraîneur adjoint", "Des progrès à l'entraînement",
				"%s ressort%s nettement du travail de la semaine." % [", ".join(progressed.slice(0, 4)), "ent" if progressed.size() > 1 else ""])
		if not mine and t.players.size() < 19:
			ensure_squad(t, 20)
	for p: PlayerData in youth_players():
		People.train(model, p, 2, "youth", scale * 1.2, rng)
	if tid >= 0:
		ensure_squad(user_team(), Market.MIN_SQUAD)


func _monthly(month: int) -> void:
	for t: TeamData in Link.clubs():
		_income(t.id, state.revenue[t.id] * _tier_factor(t.id) * 0.62 / 11.0, "Droits de diffusion et partenaires")
	if state.sacked and state.job_offers.is_empty():
		_make_job_offers(false)
	var tid: int = state.user_team
	if tid < 0:
		return
	if month != 7:
		var f := finances()
		mail("Service financier", "Point du mois", "Trésorerie : %s. Budget des transferts : %s. Salaires : %s par semaine sur %s autorisés." %
			[Market.money(f.balance), Market.money(f.transfer_budget), Market.money(f.wage_bill), Market.money(f.wage_cap)])
	if month >= 7 and month <= 9:
		return
	var lid := league_of(tid)
	var rows := Comps.table(comp("league:" + lid))
	for row: Dictionary in rows:
		if row.team == tid and row.played >= 5:
			_confidence(clampf((state.board.target_rank - row.rank) * 1.3, -7.0, 5.0))
			_check_board(row.played)
	if month == 3:
		var leaving: Array = squad().filter(func(p: PlayerData) -> bool: return p.contract_years <= 1 and not on_loan(p.id))
		if not leaving.is_empty():
			mail("Secrétariat", "Contrats qui se terminent", "Sans prolongation, ces joueurs partiront libres en fin de saison : %s." %
				", ".join(leaving.map(func(p: PlayerData) -> String: return p.full_name())))


func _confidence(delta: float) -> void:
	state.board.confidence = clampf(state.board.confidence + delta, 0.0, 100.0)


func _check_board(games: int) -> void:
	var value: float = state.board.confidence
	if value < 12.0 and games >= 10:
		_sack()
	elif value < 28.0 and not state.board.warned:
		state.board.warned = true
		mail("Le président", "Les résultats nous inquiètent",
			"Le conseil attendait mieux. Il faut redresser la barre rapidement, sans quoi nous devrons prendre une décision.")


func _leave_club(reason: String) -> void:
	var t := user_team()
	state.history.append({"season": Cal.season_name(state.year), "club": t.name, "team": t.id, "note": reason})
	for pid: int in state.youth:
		Link.forget(pid)
	state.youth = []
	state.offers = []
	state.listed = []
	state.missions = []
	state.reports = []
	state.user_team = -1


func _sack() -> void:
	var t := user_team()
	mail("Le président", "Fin de notre collaboration",
		"%s, le conseil de %s a décidé de mettre fin à votre contrat. Nous vous remercions pour votre travail et vous souhaitons bonne route." %
		[state.manager, t.name])
	var reputation := t.reputation
	_leave_club("licencié")
	state.sacked = true
	_make_job_offers(false, reputation)


func _make_job_offers(upward: bool, reputation := -1) -> void:
	var ref := reputation
	if ref < 0:
		ref = user_team().reputation if state.user_team >= 0 else 60
	var list: Array = Link.clubs().filter(func(t: TeamData) -> bool:
		if t.id == state.user_team:
			return false
		return t.reputation > ref + 2 and t.reputation < ref + 18 if upward else t.reputation <= ref - 3)
	if list.is_empty() and not upward:
		list = Link.clubs().duplicate()
		list.sort_custom(func(a: TeamData, b: TeamData) -> bool: return a.reputation < b.reputation)
		list = list.slice(0, 6)
	list = Cal.shuffled(list, rng).slice(0, 2 if upward else 3)
	state.job_offers = list.map(func(t: TeamData) -> Dictionary: return {"team": t.id, "day": state.day})
	for t: TeamData in list:
		mail("Direction de %s" % t.name, "Proposition de poste",
			"Notre club cherche un entraîneur et votre profil nous plaît. Souhaitez-vous prendre la suite ?",
			{"type": "job", "team": t.id})


func _after_match(c: Dictionary, f: Dictionary, r: MatchResult) -> void:
	var cup: bool = c.id.begins_with("cup:")
	if not f.neutral:
		var gate: float = state.revenue[f.home] * _tier_factor(f.home) * 0.45 / 17.0
		_income(f.home, gate * rng.randf_range(0.8, 1.2) * (0.6 if cup else 1.0), "Billetterie")
	var winner := Comps.winner_of(f)
	if cup and winner >= 0:
		_income(winner, state.revenue[winner] * 0.012, "Prime de coupe")
	elif c.id == "continental":
		var unit: float = state.revenue[f.home] * 0.5 + state.revenue[f.away] * 0.5
		if f.ko:
			_income(winner, unit * 0.05, "Prime continentale")
		else:
			for i in 2:
				var tid: int = f.home if i == 0 else f.away
				_income(tid, unit * (0.015 if winner == tid else (0.005 if winner < 0 else 0.0)), "Prime continentale")
	var me: int = state.user_team
	if me < 0 or (f.home != me and f.away != me):
		return
	var side := 0 if f.home == me else 1
	var other := Link.team(f.away if side == 0 else f.home)
	var mine: int = r.score[side]
	var theirs: int = r.score[1 - side]
	var strong := other.reputation > user_team().reputation + 6
	if winner == me:
		_confidence(1.8 if strong else 0.9)
	elif winner == other.id:
		_confidence(-0.6 if strong else -1.3)
	for hurt: Dictionary in r.injuries:
		if hurt.team == side:
			var p := Link.player(hurt.player_id)
			mail("Service médical", "Blessure : %s" % p.full_name(),
				"%s s'est blessé contre %s. Il manquera environ %d match(s)." % [p.full_name(), other.name, hurt.matches])
	for card: Dictionary in r.cards:
		if card.team == side:
			var p := Link.player(card.player_id)
			if p and p.suspended_matches > 0 and card.red:
				mail("Secrétariat", "Suspension : %s" % p.full_name(),
					"Après son exclusion, %s est suspendu pour %d match(s)." % [p.full_name(), p.suspended_matches])
	if mine - theirs >= 4:
		mail("Les supporters", "Quelle soirée !", "Un %d-%d contre %s : le public ne parle que de ça." % [mine, theirs, other.name])
	elif theirs - mine >= 4:
		mail("La Gazette du ballon", "Lourde défaite", "Le %d-%d subi contre %s fait grincer des dents. Une réaction est attendue." % [mine, theirs, other.name])


func _on_comp_event(c: Dictionary, event: Dictionary) -> void:
	var me: int = state.user_team
	if event.type == "draw":
		for f: Dictionary in event.fixtures:
			if me >= 0 and (f.home == me or f.away == me):
				var other := Link.team(f.away if f.home == me else f.home)
				mail("Secrétariat", "%s : %s" % [c.name, event.round],
					"Le tirage nous oppose à %s %s, le %s." % [other.name,
					"à domicile" if f.home == me else "à l'extérieur", Cal.text(f.day)])
		return
	var winner: int = event.team
	if c.id == "continental":
		_income(winner, state.revenue[winner] * 0.12, "Prime continentale")
	elif c.id.begins_with("cup:"):
		_income(winner, state.revenue[winner] * 0.05, "Prime de coupe")
	if winner == me:
		state.trophies.append({"season": Cal.season_name(state.year), "name": c.name, "club": user_team().name})
		_confidence(15.0)
		mail("Le président", "Champions !", "Vous offrez au club la %s. Toute la ville est dans la rue. Merci !" % c.name)
	elif c.id == "continental" or c.id == "league:" + league_of(me):
		mail("La Gazette du ballon", "%s : %s au sommet" % [c.name, Link.team(winner).name],
			"%s remporte la %s." % [Link.team(winner).name, c.name])


func _scouting() -> void:
	for mission: Dictionary in state.missions.duplicate():
		if mission.due > state.day or state.user_team < 0:
			continue
		state.missions.erase(mission)
		var players: Array = []
		var level: float = state.levels[state.user_team]
		for i in 3:
			var potential := clampi(roundi(level + rng.randfn(4.0, 6.0)), 40, 95)
			var p := People.create(state.model, state.pools, mission.pos, rng.randi_range(16, 20),
				potential - rng.randf_range(8.0, 18.0), potential, mission.nation, rng)
			var guess := int(rng.randfn(0.0, 3.0))
			players.append({"data": Link.pack(p), "name": p.full_name(), "age": p.age, "pos": p.pos,
				"rating": roundi(Link.rating(p)), "potential_min": clampi(p.potential + guess - 4, 1, 99),
				"potential_max": clampi(p.potential + guess + 4, 1, 99), "fee": int(p.value * 0.8), "signed": false})
			Link.forget_rating(p.id)
		var report := {"id": state.next_report, "day": state.day, "nation": mission.nation, "pos": mission.pos, "players": players}
		state.next_report += 1
		state.reports.append(report)
		if state.reports.size() > 8:
			state.reports.pop_front()
		mail("Cellule de recrutement", "Rapport : %s" % Link.db().nation_name(mission.nation),
			"Trois jeunes ont retenu notre attention. Le détail vous attend dans les rapports.",
			{"type": "report", "report": report.id})


# --- Effectifs -------------------------------------------------------------------

func _free(p: PlayerData) -> void:
	Link.detach(p)
	state.listed.erase(p.id)
	p.contract_years = 0
	p.number = 0
	state.free_agents.append(p.id)
	Link.db().free_agents().append(p)


func take_free(p: PlayerData) -> void:
	state.free_agents.erase(p.id)
	Link.db().free_agents().erase(p)


func _country_of(tid: int) -> String:
	var lid := league_of(tid)
	return state.league_info[lid].country if lid != "" else ""


func _youngster(t: TeamData, pos: int, gap: float) -> PlayerData:
	var promise: float = state.levels[t.id] + rng.randfn(2.5, 5.5) + clampf(gap * 1.6, -6.0, 9.0)
	# De loin en loin, une pépite : sans elles les vedettes finiraient par disparaître.
	if rng.randf() < 0.05:
		promise += rng.randf_range(6.0, 13.0)
	var potential := clampi(roundi(promise), 35, 96)
	var nation := _country_of(t.id)
	if rng.randf() < 0.25:
		nation = state.pools.first.keys()[rng.randi_range(0, state.pools.first.size() - 1)]
	return People.create(state.model, state.pools, pos, rng.randi_range(16, 19),
		potential - rng.randf_range(7.0, 15.0), potential, nation, rng)


## Poste le plus dégarni par rapport à un effectif type.
func _needed_pos(t: TeamData) -> int:
	const WANTED := {MT.Pos.GK: 3, MT.Pos.CB: 4, MT.Pos.RB: 2, MT.Pos.LB: 2, MT.Pos.CDM: 2, MT.Pos.CM: 4,
		MT.Pos.CAM: 2, MT.Pos.RW: 2, MT.Pos.LW: 2, MT.Pos.ST: 3}
	var have := {}
	for p: PlayerData in t.players:
		have[p.pos] = int(have.get(p.pos, 0)) + 1
	if int(have.get(MT.Pos.GK, 0)) < Market.MIN_GK:
		return MT.Pos.GK
	var best: int = MT.Pos.CM
	var worst := -100.0
	for pos: int in WANTED:
		var lack: float = (WANTED[pos] - int(have.get(pos, 0))) / float(WANTED[pos])
		if lack > worst:
			worst = lack
			best = pos
	return best


## Garantit un effectif jouable : libres abordables d'abord, sinon jeunes du cru.
func ensure_squad(t: TeamData, minimum: int) -> void:
	var added: Array = []
	while t.players.size() < minimum or Market.keepers(t) < Market.MIN_GK:
		var pos := _needed_pos(t)
		var chosen: PlayerData = null
		for pid: int in state.free_agents:
			var p := Link.player(pid)
			if Squad.line_of(p.pos) == Squad.line_of(pos) and p.age < 33 and Link.rating(p) <= state.levels[t.id] + 4.0 \
					and Link.rating(p) >= state.levels[t.id] - 14.0 and (chosen == null or Link.rating(p) > Link.rating(chosen)):
				chosen = p
		if chosen:
			take_free(chosen)
		else:
			chosen = _youngster(t, pos, 0.0)
		Link.attach(chosen, t.id)
		chosen.contract_years = 2
		chosen.wage = maxi(100, int(People.market_wage(state.model, Link.rating(chosen)) * 0.8))
		added.append(chosen.full_name())
	if t.id == state.user_team and not added.is_empty():
		mail("Secrétariat", "Renforts d'urgence", "L'effectif était trop court. Nous avons engagé : %s." % ", ".join(added))


func _join_academy(p: PlayerData) -> void:
	Link.register(p)
	p.contract_years = 3
	state.youth.append(p.id)


func _promote_if_short(minimum: int) -> void:
	var kids: Array = youth_players()
	kids.sort_custom(func(a: PlayerData, b: PlayerData) -> bool: return Link.rating(a) > Link.rating(b))
	var names: Array = []
	while squad().size() < minimum and not kids.is_empty():
		var p: PlayerData = kids.pop_front()
		promote_youth(p.id)
		names.append(p.full_name())
	if not names.is_empty():
		mail("Entraîneur adjoint", "Des jeunes montent en équipe première",
			"L'effectif était un peu court. J'ai fait monter : %s." % ", ".join(names))


func _youth_intake_user(count: int, gap := 0.0) -> void:
	var t := user_team()
	var names: Array = []
	for i in count:
		var pos: int = _needed_pos(t) if i == 0 else [MT.Pos.GK, MT.Pos.CB, MT.Pos.RB, MT.Pos.LB, MT.Pos.CDM,
			MT.Pos.CM, MT.Pos.CM, MT.Pos.CAM, MT.Pos.RW, MT.Pos.LW, MT.Pos.ST, MT.Pos.ST][rng.randi_range(0, 11)]
		var p := _youngster(t, pos, gap)
		_join_academy(p)
		names.append("%s (%d ans)" % [p.full_name(), p.age])
	mail("Centre de formation", "La nouvelle promotion", "Voici les jeunes qui rejoignent le centre : %s." % ", ".join(names))


# --- Fin de saison ----------------------------------------------------------------

func _end_season() -> void:
	var me: int = state.user_team
	var report := {"season": Cal.season_name(state.year), "champions": {}, "tables": {}, "promoted": [],
		"relegated": [], "retired": [], "top_scorers": {}, "user_rank": 0, "objectives": [], "club": me}
	for c: Dictionary in state.comps:
		if c.champion >= 0:
			report.champions[c.id] = c.champion
		if c.type == "league":
			var rows := Comps.table(c)
			report.tables[c.id] = rows.map(func(row: Dictionary) -> int: return row.team)
			var best := Comps.leaders(c, "goals", 1)
			if not best.is_empty() and Link.player(best[0].player_id):
				report.top_scorers[c.id] = {"name": Link.player(best[0].player_id).full_name(), "goals": best[0].goals}
			# Primes de classement.
			for row: Dictionary in rows:
				_income(row.team, state.revenue[row.team] * _tier_factor(row.team) * 0.15 * (1.0 - (row.rank - 1) / float(rows.size())),
					"Prime de classement")
	if me >= 0:
		_judge_season(report)
	_promotions(report)
	_qualify_next(report)
	Market.return_loans(self)
	_age_everyone(report)
	_budgets()
	state.year += 1
	state.season += 1
	state.season_report = report
	state.report_pending = true
	state.offers = []
	_new_season()
	if state.user_team >= 0:
		var lines: Array = report.objectives.map(func(o: Dictionary) -> String:
			return "• %s : %s" % [o.text, "réussi" if o.met else "manqué"])
		mail("Le président", "Bilan de la saison %s" % report.season,
			"Vous terminez %d%s du championnat.\n%s" % [report.user_rank, "er" if report.user_rank == 1 else "e", "\n".join(lines)])
	season_ended.emit(report)


func _judge_season(report: Dictionary) -> void:
	var me: int = state.user_team
	var lid := league_of(me)
	report.user_rank = report.tables["league:" + lid].find(me) + 1
	var country := _country_of(me)
	for o: Dictionary in state.board.objectives:
		match o.type:
			"rank":
				o.met = report.user_rank <= o.target
			"cup":
				o.met = _reached(comp("cup:" + country), me, o.target)
			"continental":
				o.met = _reached(comp("continental"), me, o.target)
			"money":
				o.met = state.money.balance >= 0
			"youth":
				o.met = squad().any(func(p: PlayerData) -> bool: return p.age <= 21 and int(p.season_stats.get("apps", 0)) >= 8)
		_confidence((7.0 if o.met else -9.0) * o.weight)
	report.objectives = state.board.objectives.duplicate(true)
	report.confidence = state.board.confidence
	var t := user_team()
	state.history.append({"season": report.season, "club": t.name, "team": me, "rank": report.user_rank, "league": lid,
		"note": "champion" if report.user_rank == 1 else ""})
	var great: bool = report.user_rank < state.board.target_rank and state.board.confidence >= 70.0
	if state.board.confidence < 22.0:
		_sack()
	elif great and rng.randf() < 0.6:
		_make_job_offers(true)


## L'équipe a-t-elle atteint le tour à `size` équipes ?
func _reached(c: Dictionary, tid: int, size: int) -> bool:
	if c.is_empty():
		return false
	var rounds_left := Comps.ko_rounds_needed(size)
	var total: int = c.rounds.size()
	for f: Dictionary in c.fixtures:
		if f.ko and f.round >= total - rounds_left and (f.home == tid or f.away == tid):
			return true
	return false


func _promotions(report: Dictionary) -> void:
	for low: String in state.league_info:
		var info: Dictionary = state.league_info[low]
		if info.tier < 2:
			continue
		for high: String in state.league_info:
			var up: Dictionary = state.league_info[high]
			if up.country != info.country or up.tier != info.tier - 1:
				continue
			var down: Array = report.tables["league:" + high].slice(-3)
			var rise: Array = report.tables["league:" + low].slice(0, 3)
			for i in 3:
				var a: Array = state.league_members[high]
				var b: Array = state.league_members[low]
				a[a.find(down[i])] = rise[i]
				b[b.find(rise[i])] = down[i]
				Link.team(rise[i]).league_id = high
				Link.team(down[i]).league_id = low
				Link.team(rise[i]).reputation = mini(99, Link.team(rise[i]).reputation + 3)
				Link.team(down[i]).reputation = maxi(1, Link.team(down[i]).reputation - 3)
			report.promoted.append_array(rise)
			report.relegated.append_array(down)
	_sync_leagues()
	if state.user_team >= 0:
		if report.promoted.has(state.user_team):
			mail("Le président", "Nous montons !", "La montée est acquise. Préparez-vous à un tout autre niveau.")
		elif report.relegated.has(state.user_team):
			mail("Le président", "La relégation", "C'est un coup dur. Il faudra remonter, avec des moyens plus modestes.")


## Les listes de la base suivent les montées, pour les écrans qui lisent Db.leagues().
func _sync_leagues() -> void:
	for l: Dictionary in Link.leagues():
		if state.league_members.has(l.id):
			(l.team_ids as Array).assign(state.league_members[l.id])


func restore_state(saved: Dictionary) -> void:
	super(saved)
	_sync_leagues()


func _qualify_next(report: Dictionary) -> void:
	var firsts: Array = []
	for lid: String in state.league_info:
		if state.league_info[lid].tier == 1:
			var total := 0.0
			for tid: int in report.tables["league:" + lid].slice(0, 6):
				total += Link.team(tid).reputation
			firsts.append([total, lid])
	firsts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	state.qualified = _continental_slots(firsts, func(lid: String) -> Array:
		# Un promu ne peut pas être qualifié : on lit le classement du championnat d'élite.
		return report.tables["league:" + lid].filter(func(t: int) -> bool: return state.league_members[lid].has(t)))


func _age_everyone(report: Dictionary) -> void:
	var gap := _growth_gap()
	var decline := clampf(1.0 - gap * 0.2, 0.3, 1.8)
	var me: int = state.user_team
	var model: Dictionary = state.model
	var mine_left: Array = []
	for t: TeamData in Link.clubs():
		for p: PlayerData in t.players.duplicate():
			p.season_stats = {}
			People.age_up(model, p, decline, rng)
			if People.retires(p, false, rng):
				if t.id == me:
					mail(p.full_name(), "Je raccroche les crampons",
						"Après toutes ces années, il est temps pour moi d'arrêter. Merci pour tout, coach.")
				report.retired.append(p.full_name())
				Link.detach(p)
				Link.forget(p.id)
				continue
			p.contract_years -= 1
			if p.contract_years > 0:
				continue
			if t.id == me:
				if Market.can_lose(t, p):
					mine_left.append(p.full_name())
					_free(p)
				else:
					p.contract_years = 1
			elif p.age < 24 or (Market.squad_rank(t, p) < 20 and rng.randf() < 0.88):
				p.contract_years = rng.randi_range(1, 4)
				var market := People.market_wage(model, Link.rating(p))
				p.wage = People._rounded(clampf(market * rng.randf_range(0.95, 1.12), p.wage * 0.75, p.wage * 1.3 + market * 0.2))
			else:
				_free(p)
	if not mine_left.is_empty():
		mail("Secrétariat", "Fins de contrat", "Ces joueurs sont partis libres : %s." % ", ".join(mine_left))
	for pid: int in state.free_agents.duplicate():
		var p := Link.player(pid)
		People.age_up(model, p, decline, rng)
		p.season_stats = {}
		if People.retires(p, true, rng):
			take_free(p)
			Link.forget(pid)
	for pid: int in state.youth.duplicate():
		var p := Link.player(pid)
		People.age_up(model, p, 1.0, rng)
		if p.age >= 21:
			release_youth(pid)
	# Relève : chaque club accueille des jeunes et se sépare de son surplus.
	for t: TeamData in Link.clubs():
		if t.id == me:
			continue
		var count := clampi(state.sizes[t.id] - t.players.size(), 2, 5)
		for i in count:
			var p := _youngster(t, _needed_pos(t), gap)
			Link.attach(p, t.id)
		var bill := 0
		for p: PlayerData in t.players:
			bill += p.wage
		var limit: float = state.revenue[t.id] * _tier_factor(t.id) * 1.1
		var surplus: Array = t.players.filter(func(p: PlayerData) -> bool: return p.age > 22 and not on_loan(p.id))
		surplus.sort_custom(func(a: PlayerData, b: PlayerData) -> bool: return Link.rating(a) < Link.rating(b))
		while not surplus.is_empty() and (t.players.size() > 28 or (bill * 52 > limit and t.players.size() > 22)):
			var p: PlayerData = surplus.pop_front()
			if not Market.can_lose(t, p):
				continue
			bill -= p.wage
			_free(p)
		ensure_squad(t, 21)
	if state.user_team >= 0:
		_youth_intake_user(rng.randi_range(3, 4), gap)
		_promote_if_short(22)
		ensure_squad(user_team(), Market.MIN_SQUAD + 2)
	if state.free_agents.size() > 120:
		var list: Array = state.free_agents.duplicate()
		list.sort_custom(func(a: int, b: int) -> bool: return Link.rating(Link.player(a)) > Link.rating(Link.player(b)))
		for pid: int in list.slice(120):
			take_free(Link.player(pid))
			Link.forget(pid)
	Link.clear_ratings()


func _budgets() -> void:
	for t: TeamData in Link.clubs():
		var base: float = state.revenue[t.id] * _tier_factor(t.id)
		var bill := 0
		for p: PlayerData in t.players:
			bill += p.wage
		var result := float(state.season_income.get(t.id, 0)) - bill * 52.0
		var budget := t.budget + result * 0.6 + base * 0.08
		if t.id == state.user_team:
			var kept := maxf(0.0, state.money.balance)
			budget = t.budget + kept * 0.4 + base * 0.08
			state.money.balance = clampi(int(state.money.balance - kept * 0.4), int(-base), int(base))
		t.budget = int(clampf(budget, base * 0.03, base * 0.9))
