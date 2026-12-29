extends RefCounted
## Marché des transferts : offres dans les deux sens, achats de l'IA, prêts, joueurs libres.
## `c` est la carrière (career.gd).

const Link := preload("db_link.gd")
const Cal := preload("cal.gd")
const Squad := preload("squad.gd")
const People := preload("people.gd")

const MIN_SQUAD := 18
const MIN_GK := 2
const MAX_SQUAD := 32


static func money(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out + " cr."


static func keepers(t: TeamData) -> int:
	var n := 0
	for p: PlayerData in t.players:
		if p.pos == MT.Pos.GK:
			n += 1
	return n


static func can_lose(t: TeamData, p: PlayerData) -> bool:
	return t.players.size() > MIN_SQUAD and (p.pos != MT.Pos.GK or keepers(t) > MIN_GK)


## Rang du joueur dans son club (0 = le meilleur).
static func squad_rank(t: TeamData, p: PlayerData) -> int:
	var level := Link.rating(p)
	var n := 0
	for q: PlayerData in t.players:
		if Link.rating(q) > level:
			n += 1
	return n


static func asking_price(c, p: PlayerData) -> int:
	var tid := Link.owner_of(p.id)
	if tid < 0 or c.state.free_agents.has(p.id):
		return 0
	var t := Link.team(tid)
	var rank := squad_rank(t, p)
	var factor := 1.45 if rank < 3 else (1.25 if rank < 11 else 1.05)
	factor += 0.07 * clampi(p.contract_years - 1, 0, 3)
	if tid == c.state.user_team and c.state.listed.has(p.id):
		factor = 0.95
	return People._rounded(p.value * factor)


static func wage_demand(c, p: PlayerData, buyer: TeamData) -> int:
	var market := People.market_wage(c.state.model, Link.rating(p))
	var base := maxf(market, p.wage * 1.05)
	var tid := Link.owner_of(p.id)
	if tid >= 0 and tid != buyer.id:
		base *= 1.0 + clampf((Link.team(tid).reputation - buyer.reputation) * 0.012, -0.05, 0.4)
	return People._rounded(base)


static func refuses_club(c, p: PlayerData, buyer: TeamData) -> bool:
	var tid := Link.owner_of(p.id)
	if tid < 0 or c.state.free_agents.has(p.id):
		return Link.rating(p) > c.state.levels.get(buyer.id, 60.0) + 14.0
	var seller := Link.team(tid)
	var ambition := 14.0 if squad_rank(seller, p) >= 14 else 7.0
	return buyer.reputation < seller.reputation - ambition


## Exécute un transfert (ou une signature libre si le vendeur est -1).
static func execute(c, p: PlayerData, to: int, fee: int, wage: int, years: int) -> void:
	var from := Link.owner_of(p.id)
	var buyer := Link.team(to)
	var free: bool = c.state.free_agents.has(p.id)
	if free:
		c.take_free(p)
		from = -1
	if from >= 0:
		var seller := Link.team(from)
		seller.budget += fee
		if from == c.state.user_team:
			c.cash(fee, "Vente : %s" % p.full_name())
	buyer.budget -= fee
	if to == c.state.user_team and fee > 0:
		c.cash(-fee, "Achat : %s" % p.full_name())
	Link.move(p, to)
	p.wage = wage
	p.contract_years = clampi(years, 1, 5)
	p.morale = 0.75
	c.state.listed.erase(p.id)
	c.state.offers = c.state.offers.filter(func(o: Dictionary) -> bool: return o.player != p.id)
	c.state.transfers.append({"day": c.state.day, "player": p.id, "name": p.full_name(), "from": from, "to": to, "fee": fee})
	if c.state.transfers.size() > 400:
		c.state.transfers = c.state.transfers.slice(-300)


static func _answer(status: String, message: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"ok": status == "accepted", "status": status, "message": message}
	out.merge(extra)
	return out


## Offre du joueur humain. Réponse immédiate : accepted, counter, rejected, refused, closed, funds.
static func user_offer(c, pid: int, fee: int, wage: int, years: int) -> Dictionary:
	var p := Link.player(pid)
	var me: TeamData = c.user_team()
	if p == null or me == null:
		return _answer("rejected", "Joueur introuvable.")
	var from := Link.owner_of(pid)
	var free: bool = c.state.free_agents.has(pid)
	if from == me.id:
		return _answer("rejected", "Ce joueur est déjà chez vous.")
	if not free:
		if Cal.window_at(c.state.day) == "":
			return _answer("closed", "La fenêtre des transferts est fermée.")
		if c.on_loan(pid):
			return _answer("rejected", "Ce joueur est prêté : il ne peut pas être vendu.")
	if me.players.size() >= MAX_SQUAD:
		return _answer("rejected", "Votre effectif est complet (%d joueurs au plus)." % MAX_SQUAD)
	if refuses_club(c, p, me):
		return _answer("refused", "%s ne souhaite pas rejoindre votre club." % p.full_name())
	var asked := asking_price(c, p)
	var demand := wage_demand(c, p, me)
	var extra := {"asking": asked, "wage_demand": demand}
	if not free:
		var seller := Link.team(from)
		if not can_lose(seller, p):
			return _answer("rejected", "%s ne peut pas se séparer de ce joueur." % seller.name, extra)
		if fee < asked * 0.8:
			return _answer("rejected", "%s refuse cette offre, très loin de ses attentes." % seller.name, extra)
		if fee < asked:
			extra.counter_fee = asked
			return _answer("counter", "%s demande %s." % [seller.name, money(asked)], extra)
	if wage < demand * 0.95:
		return _answer("counter", "%s demande un salaire de %s par semaine." % [p.full_name(), money(demand)], extra)
	if not free and fee > me.budget:
		return _answer("funds", "Votre budget de transferts ne suffit pas (%s)." % money(me.budget), extra)
	if c.wage_bill() + wage > c.state.wage_cap:
		return _answer("funds", "Ce salaire dépasse l'enveloppe salariale fixée par le conseil.", extra)
	execute(c, p, me.id, 0 if free else fee, wage, years)
	c.mail("Secrétariat", "Signature de %s" % p.full_name(),
		"Le contrat est signé : %s rejoint le club pour %d an(s), à %s par semaine.%s Il est à votre disposition dès aujourd'hui." %
		[p.full_name(), p.contract_years, money(wage), "" if free else " Indemnité versée : %s." % money(fee)])
	return _answer("accepted", "%s signe chez vous." % p.full_name(), extra)


static func request_loan(c, pid: int) -> Dictionary:
	var p := Link.player(pid)
	var me: TeamData = c.user_team()
	var from := Link.owner_of(pid)
	if p == null or me == null or from < 0 or from == me.id or c.state.free_agents.has(pid):
		return _answer("rejected", "Ce joueur ne peut pas être prêté.")
	if Cal.window_at(c.state.day) == "":
		return _answer("closed", "La fenêtre des transferts est fermée.")
	var seller := Link.team(from)
	if c.on_loan(pid) or not can_lose(seller, p) or squad_rank(seller, p) < 14:
		return _answer("rejected", "%s compte sur ce joueur et refuse le prêt." % seller.name)
	if me.players.size() >= MAX_SQUAD or c.wage_bill() + p.wage > c.state.wage_cap:
		return _answer("funds", "L'effectif ou l'enveloppe salariale ne le permet pas.")
	_lend(c, p, me.id)
	c.mail("Secrétariat", "Arrivée en prêt : %s" % p.full_name(),
		"%s nous prête %s jusqu'à la fin de la saison. Nous prenons son salaire en charge (%s par semaine)." %
		[seller.name, p.full_name(), money(p.wage)])
	return _answer("accepted", "%s arrive en prêt." % p.full_name())


static func loan_out(c, pid: int) -> Dictionary:
	var p := Link.player(pid)
	var me: TeamData = c.user_team()
	if p == null or me == null or Link.owner_of(pid) != me.id or c.on_loan(pid):
		return _answer("rejected", "Ce joueur ne peut pas être prêté.")
	if Cal.window_at(c.state.day) == "":
		return _answer("closed", "La fenêtre des transferts est fermée.")
	if not can_lose(me, p):
		return _answer("rejected", "Votre effectif serait trop court.")
	var best: TeamData = null
	for tries in 40:
		var clubs: Array = Link.clubs()
		var t: TeamData = clubs[c.rng.randi_range(0, clubs.size() - 1)]
		if t.id != me.id and t.players.size() < 30 and Link.rating(p) >= c.state.levels.get(t.id, 60.0) - 9.0 \
				and (best == null or t.reputation > best.reputation) and Link.rating(p) <= c.state.levels.get(t.id, 60.0) + 8.0:
			best = t
	if best == null:
		return _answer("rejected", "Aucun club n'est intéressé par un prêt pour le moment.")
	_lend(c, p, best.id)
	c.mail("Secrétariat", "Prêt de %s à %s" % [p.full_name(), best.name],
		"%s jouera à %s jusqu'à la fin de la saison. Il devrait y gagner du temps de jeu." % [p.full_name(), best.name])
	return _answer("accepted", "%s est prêté à %s." % [p.full_name(), best.name])


static func _lend(c, p: PlayerData, to: int) -> void:
	c.state.loans.append({"player": p.id, "owner": Link.owner_of(p.id), "borrower": to})
	c.state.listed.erase(p.id)
	Link.move(p, to)
	p.morale = 0.7


static func return_loans(c) -> void:
	for loan: Dictionary in c.state.loans:
		var p := Link.player(loan.player)
		if p and Link.owner_of(p.id) == loan.borrower:
			Link.move(p, loan.owner)
	c.state.loans = []


# --- Offres reçues ---------------------------------------------------------

static func make_incoming(c, p: PlayerData, buyer: TeamData, fee: int) -> void:
	for o: Dictionary in c.state.offers:
		if o.player == p.id:
			return
	var id: int = c.state.next_offer
	c.state.next_offer += 1
	c.state.offers.append({"id": id, "player": p.id, "club": buyer.id, "fee": fee, "day": c.state.day,
		"expires": c.state.day + 10, "countered": false})
	c.state.new_offer = true
	c.mail("Directeur sportif", "Offre de %s pour %s" % [buyer.name, p.full_name()],
		"%s propose %s pour %s (valeur estimée : %s). L'offre reste valable dix jours : vous pouvez l'accepter, la refuser ou demander davantage." %
		[buyer.name, money(fee), p.full_name(), money(p.value)], {"type": "offer", "offer": id})


static func find_offer(c, id: int) -> Dictionary:
	for o: Dictionary in c.state.offers:
		if o.id == id:
			return o
	return {}


static func accept_offer(c, id: int) -> Dictionary:
	var o := find_offer(c, id)
	if o.is_empty():
		return _answer("rejected", "Cette offre n'existe plus.")
	var p := Link.player(o.player)
	var me: TeamData = c.user_team()
	if Cal.window_at(c.state.day) == "":
		return _answer("closed", "La fenêtre des transferts est fermée.")
	if p == null or me == null or Link.owner_of(p.id) != me.id or not can_lose(me, p):
		return _answer("rejected", "Impossible : votre effectif serait trop court.")
	var buyer := Link.team(o.club)
	var fee: int = o.fee
	if buyer.budget < fee:
		c.state.offers.erase(o)
		return _answer("rejected", "%s n'a plus les moyens et retire son offre." % buyer.name)
	execute(c, p, buyer.id, fee, wage_demand(c, p, buyer), c.rng.randi_range(2, 4))
	c.mail("Directeur sportif", "%s quitte le club" % p.full_name(),
		"La vente à %s est conclue pour %s. La somme est ajoutée au budget des transferts." % [buyer.name, money(fee)])
	return _answer("accepted", "%s est vendu à %s." % [p.full_name(), buyer.name])


static func reject_offer(c, id: int) -> void:
	var o := find_offer(c, id)
	if o.is_empty():
		return
	var p := Link.player(o.player)
	# Un joueur qui rêvait de partir le prend mal.
	if p and Link.team(o.club).reputation > c.user_team().reputation + 8:
		p.morale = maxf(0.05, p.morale - 0.15)
	c.state.offers.erase(o)


static func counter_offer(c, id: int, fee: int) -> Dictionary:
	var o := find_offer(c, id)
	if o.is_empty():
		return _answer("rejected", "Cette offre n'existe plus.")
	var p := Link.player(o.player)
	var buyer := Link.team(o.club)
	var ceiling := int(minf(p.value * 1.45, buyer.budget))
	if fee <= ceiling and not o.countered:
		o.fee = fee
		return accept_offer(c, id)
	if o.countered or fee > ceiling * 1.3:
		c.state.offers.erase(o)
		return _answer("rejected", "%s se retire de la négociation." % buyer.name)
	o.countered = true
	o.fee = maxi(o.fee, int((o.fee + ceiling) * 0.5))
	return _answer("counter", "%s monte à %s, c'est son dernier mot." % [buyer.name, money(o.fee)], {"counter_fee": o.fee})


static func expire_offers(c) -> void:
	c.state.offers = c.state.offers.filter(func(o: Dictionary) -> bool:
		return o.expires >= c.state.day and Cal.window_at(c.state.day) != "")


# --- Marché de l'IA ----------------------------------------------------------

## Offres spontanées ou sur les joueurs mis en vente.
static func offers_for_user(c) -> void:
	var me: TeamData = c.user_team()
	if me == null or c.state.offers.size() >= 4:
		return
	var targets: Array = []
	for p: PlayerData in me.players:
		if c.on_loan(p.id):
			continue
		if c.state.listed.has(p.id) and c.rng.randf() < 0.45:
			targets.append(p)
		elif c.rng.randf() < 0.006 and squad_rank(me, p) < 14:
			targets.append(p)
	for p: PlayerData in targets.slice(0, 2):
		if not can_lose(me, p):
			continue
		var clubs: Array = Link.clubs()
		for tries in 25:
			var t: TeamData = clubs[c.rng.randi_range(0, clubs.size() - 1)]
			var fee := People._rounded(p.value * c.rng.randf_range(0.85, 1.25))
			if t.id != me.id and t.budget >= fee and Link.rating(p) >= c.state.levels.get(t.id, 60.0) - 4.0 \
					and Link.rating(p) <= c.state.levels.get(t.id, 60.0) + 10.0:
				make_incoming(c, p, t, fee)
				break


## Une vague d'achats : quelques clubs cherchent à renforcer leur poste le plus faible.
static func ai_round(c, deals := 7) -> void:
	var clubs: Array = Link.clubs()
	for n in deals:
		var buyer: TeamData = clubs[c.rng.randi_range(0, clubs.size() - 1)]
		if buyer.id == c.state.user_team or buyer.players.size() >= 29:
			continue
		var sel := Squad.pick(buyer)
		var weak: PlayerData = null
		for p: PlayerData in sel.starters:
			if weak == null or Link.rating(p) < Link.rating(weak):
				weak = p
		if weak == null:
			continue
		var line := Squad.line_of(weak.pos)
		var floor_level := Link.rating(weak) + 1.5
		var cap: float = c.state.levels.get(buyer.id, 60.0) + 9.0
		# Les libres d'abord : ils ne coûtent que leur salaire.
		var signed := false
		for pid: int in c.state.free_agents:
			var p := Link.player(pid)
			if Squad.line_of(p.pos) == line and Link.rating(p) >= floor_level and Link.rating(p) <= cap and p.age < 34:
				execute(c, p, buyer.id, 0, People.market_wage(c.state.model, Link.rating(p)), c.rng.randi_range(1, 3))
				signed = true
				break
		if signed:
			continue
		for tries in 30:
			var seller: TeamData = clubs[c.rng.randi_range(0, clubs.size() - 1)]
			if seller.id == buyer.id or seller.players.is_empty():
				continue
			var p: PlayerData = seller.players[c.rng.randi_range(0, seller.players.size() - 1)]
			if Squad.line_of(p.pos) != line or p.age > 32 or c.on_loan(p.id):
				continue
			var level := Link.rating(p)
			if level < floor_level or level > cap or refuses_club(c, p, buyer):
				continue
			var fee := People._rounded(p.value * c.rng.randf_range(1.05, 1.4))
			if fee > buyer.budget:
				continue
			if seller.id == c.state.user_team:
				if can_lose(seller, p):
					make_incoming(c, p, buyer, fee)
					break
				continue
			if seller.players.size() <= 21 or (p.pos == MT.Pos.GK and keepers(seller) <= MIN_GK):
				continue
			execute(c, p, buyer.id, fee, wage_demand(c, p, buyer), c.rng.randi_range(2, 5))
			if c.state.user_team >= 0 and level >= c.state.levels.get(c.state.user_team, 60.0) + 6.0:
				c.mail("La Gazette du ballon", "Gros transfert : %s signe à %s" % [p.full_name(), buyer.name],
					"%s quitte %s pour %s, contre %s." % [p.full_name(), seller.name, buyer.name, money(fee)])
			break
