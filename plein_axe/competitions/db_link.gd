extends RefCounted
## Accès à la base de données (autoload Db, ou une fausse base dans les tests),
## index des joueurs, mouvements d'effectif et photo de l'état modifié.

## Les tests remplacent la base ici.
static var override: Object = null

static var _players: Dictionary = {}   ## id -> PlayerData
static var _teams: Dictionary = {}     ## id -> TeamData
static var _owner: Dictionary = {}     ## id joueur -> id du club (ou de la sélection)
static var _ratings: Dictionary = {}   ## cache des notes générales
static var _next_id := 1
static var _fields: Dictionary = {}


static func db() -> Object:
	if override != null:
		return override
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Db") if tree else null


## Remet la base d'origine et reconstruit les index.
static func fresh() -> void:
	db().reset()
	reindex()


static func reindex() -> void:
	_players.clear()
	_teams.clear()
	_owner.clear()
	_ratings.clear()
	_next_id = 1
	for t: TeamData in all_teams():
		_teams[t.id] = t
		for p: PlayerData in t.players:
			_players[p.id] = p
			_next_id = maxi(_next_id, p.id + 1)
			# Les clubs sont lus d'abord : un joueur appelé en sélection reste rattaché à son club.
			if not _owner.has(p.id):
				_owner[p.id] = t.id
	for p: PlayerData in db().free_agents():
		_players[p.id] = p
		_next_id = maxi(_next_id, p.id + 1)


static func all_teams() -> Array:
	var out: Array = []
	out.append_array(db().clubs())
	out.append_array(db().nations())
	return out


static func clubs() -> Array:
	return db().clubs()


static func nations() -> Array:
	return db().nations()


static func leagues() -> Array:
	return db().leagues()


static func team(id: int) -> TeamData:
	if _teams.is_empty():
		reindex()
	return _teams.get(id)


static func player(id: int) -> PlayerData:
	if _teams.is_empty():
		reindex()
	return _players.get(id)


static func owner_of(pid: int) -> int:
	return int(_owner.get(pid, -1))


static func rating(p: PlayerData) -> float:
	var v: Variant = _ratings.get(p.id)
	if v == null:
		v = float(db().overall(p))
		_ratings[p.id] = v
	return v


static func forget_rating(pid: int) -> void:
	_ratings.erase(pid)


static func clear_ratings() -> void:
	_ratings.clear()


static func new_id() -> int:
	_next_id += 1
	return _next_id - 1


## Fait connaître un joueur sans club (centre de formation).
static func register(p: PlayerData) -> void:
	_players[p.id] = p
	_next_id = maxi(_next_id, p.id + 1)


## Ajoute un joueur (neuf ou libre) à un club.
static func attach(p: PlayerData, tid: int) -> void:
	var t: TeamData = team(tid)
	_free_number(p, t)
	t.players.append(p)
	_players[p.id] = p
	_owner[p.id] = tid
	_next_id = maxi(_next_id, p.id + 1)
	if db().has_method("register_player"):
		db().register_player(p, tid)


## Retire un joueur de son club (il reste connu : libre, prêté ou retraité).
static func detach(p: PlayerData) -> void:
	var tid := owner_of(p.id)
	var t: TeamData = _teams.get(tid)
	if t:
		t.players.erase(p)
		t.lineup.erase(p.id)
		t.bench.erase(p.id)
		for k: String in t.takers.keys():
			if int(t.takers[k]) == p.id:
				t.takers[k] = -1
	_owner.erase(p.id)
	if db().has_method("unregister_player"):
		db().unregister_player(p.id)


static func move(p: PlayerData, tid: int) -> void:
	detach(p)
	attach(p, tid)


## La liste des joueurs libres de la base suit celle de la carrière.
static func set_free(ids: Array) -> void:
	var list: Array = db().free_agents()
	list.clear()
	for pid: int in ids:
		var p: PlayerData = _players.get(pid)
		if p:
			list.append(p)


## Oublie définitivement un joueur (retraite), pour que la sauvegarde ne grossisse pas.
static func forget(pid: int) -> void:
	_players.erase(pid)
	_ratings.erase(pid)


static func _free_number(p: PlayerData, t: TeamData) -> void:
	var used := {}
	for q: PlayerData in t.players:
		used[q.number] = true
	if p.number > 0 and not used.has(p.number):
		return
	for n in range(2, 100):
		if not used.has(n):
			p.number = n
			return


static func fields_of(o: Resource) -> Array:
	var key: Script = o.get_script()
	if not _fields.has(key):
		var list: Array = []
		for d: Dictionary in o.get_property_list():
			if d.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				list.append(String(d.name))
		_fields[key] = list
	return _fields[key]


static func pack(o: Resource, skip := "") -> Dictionary:
	var out := {}
	for f: String in fields_of(o):
		if f == skip:
			continue
		var v: Variant = o.get(f)
		if v is Array or v is Dictionary:
			v = v.duplicate(true)
		out[f] = v
	return out


static func unpack(o: Resource, data: Dictionary) -> void:
	for f: String in fields_of(o):
		if not data.has(f):
			continue
		var v: Variant = data[f]
		var cur: Variant = o.get(f)
		if cur is Array:
			if v is Array:
				(cur as Array).assign(v)
		elif cur is Dictionary:
			if v is Dictionary:
				o.set(f, (v as Dictionary).duplicate(true))
		elif typeof(cur) == typeof(v):
			o.set(f, v)


## Tout ce qui a pu changer : équipes, joueurs (y compris libres et prêtés).
static func snapshot() -> Dictionary:
	if _teams.is_empty():
		reindex()
	var players := {}
	for pid: int in _players:
		players[pid] = pack(_players[pid])
	var teams := {}
	for t: TeamData in all_teams():
		var d := pack(t, "players")
		var ids := PackedInt32Array()
		for p: PlayerData in t.players:
			ids.append(p.id)
		d["player_ids"] = ids
		teams[t.id] = d
	return {"players": players, "teams": teams, "next_id": _next_id}


## Recharge la base puis réapplique une photo.
static func restore(snap: Dictionary) -> void:
	fresh()
	var players: Dictionary = snap.get("players", {})
	var next := {}
	for pid: int in players:
		var p: PlayerData = _players.get(pid)
		if p == null:
			p = PlayerData.new()
		unpack(p, players[pid])
		next[pid] = p
		_next_id = maxi(_next_id, pid + 1)
	_players = next
	_next_id = maxi(_next_id, int(snap.get("next_id", 1)))
	_owner.clear()
	var teams: Dictionary = snap.get("teams", {})
	for t: TeamData in all_teams():
		if teams.has(t.id):
			unpack(t, teams[t.id])
			t.players.clear()
			for pid: int in teams[t.id].get("player_ids", PackedInt32Array()):
				var p: PlayerData = _players.get(pid)
				if p == null:
					continue
				t.players.append(p)
				if not _owner.has(pid):
					_owner[pid] = t.id
					if db().has_method("register_player"):
						db().register_player(p, t.id)
	_ratings.clear()
