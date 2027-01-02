extends RefCounted
## The fleet shares the warning channel with the army and the wing.
## Local patrols are defensive. Every ordered attack reserves specific
## hulls, and a lost target cancels the sortie instead of redirecting it.
const Escort = preload("escort.gd")
const Landing = preload("landing.gd")
const Ports = preload("ports.gd")
const Strategy = preload("strategy.gd")
const Terrain = preload("res://game/terrain.gd")
const Siege = preload("siege.gd")
const NOTICE := 20


static func valid(sea: Dictionary) -> bool:
	for key in ["launched", "retry"]:
		if not sea.get(key, 0) is int:
			return false
	if not sea.has("mission"):
		return Landing.valid(sea) and Escort.valid(sea)
	var m: Variant = sea.mission
	if not m is Dictionary or not m.get("ids") is Array or not m.ids \
			or not m.get("target") is int or m.target <= 0 or not m.get("pos") is Vector2 or not Terrain.inside(m.pos) \
			or not m.get("in") is int or m["in"] < 0 or m["in"] > NOTICE:
		return false
	if not m["in"] and not sea.has("launched"):
		return false
	for id in m.ids:
		if not id is int or id <= 0 or m.ids.count(id) != 1:
			return false
	return Landing.valid(sea) and Escort.valid(sea)


static func pending(state: Dictionary) -> bool:
	return state.get("sea", {}).get("mission", {}).get("in", 0) > 0


static func reading(m: Dictionary) -> Dictionary:
	return {"by": "sea", "in": m["in"], "target": m.target, "pos": m.pos, "size": m.ids.size()}


static func _ready(s, u: Dictionary) -> bool:
	return not u.retreating and u.order.type not in ["attack", "repair"] and u.hp * 2 >= u.max_hp \
			and (u.kind != "frigate" or Escort.ready(s, u))


static func _objective(s, ship: Dictionary) -> Dictionary:
	var start: Vector2 = ship.pos
	var best := INF
	var target := {}
	var guns := Escort.batteries(s) if ship.kind == "frigate" else []
	for b in s.scouted.values():
		var score := Terrain.distance(start, b.pos)
		if ship.kind == "submarine":
			if not b.jobs.has("rig"):
				continue
		else:
			if b.fort or not s.detected(b.pos) or not Escort.reachable(ship, b.pos):
				continue
			if not Escort.safe(b.pos, guns):
				continue
			if b.kind == "silo":
				score -= 9000
			elif b.jobs.has("weapon") and s.weapon_owner(b) != s.id:
				score -= 4000
			elif b.kind == "hq":
				score -= 3000
			elif b.kind in ["shipyard", "power"] or b.jobs.has("rig"):
				score -= 1500
			else:
				continue
		if score < best:
			best = score
			target = b
	if not target:
		for c in s.contacts():
			if c.id and c.kind in Ports.HULLS and Terrain.distance(c.pos, start) < best and Escort.safe(c.pos, guns):
				best = Terrain.distance(c.pos, start)
				target = c
	return target


static func _contact(s, id: int) -> Dictionary:
	if s.scouted.has(id):
		return s.scouted[id]
	# An old ship id is not a licence to follow a submerged contact.
	for c in s.contacts():
		if c.id == id and c.kind in Ports.HULLS:
			return c
	return {}


static func step(s, state: Dictionary) -> void:
	var sea: Dictionary = state.sea
	var now: int = s.game.tick
	if s.game.time < Siege.clock(state, Siege.MOBILIZE) or state.get("limit", 8) == 8:
		Landing.prepare(s, state)
	if Escort.step(s, sea):
		return
	if sea.has("loaded") and not sea.has("ashore") and sea.has("mission") and not sea.mission.has("beach") and not sea.mission["in"]:
		# End the previous bombardment before warning of a new crossing.
		for ship in s.ships:
			if ship.id in sea.mission.ids and ship.order.type == "attack":
				Escort.home(s, sea, ship)
		sea.erase("mission")
	if sea.has("mission"):
		var m: Dictionary = sea.mission
		if not m["in"]:
			if m.has("beach"):
				return
			for ship in s.ships:
				if ship.id in m.ids and ship.kind == "frigate" and ship.order.type == "attack":
					var target := _contact(s, m.target)
					if not target or not s.detected(target.pos) or not Escort.safe(target.pos, Escort.batteries(s)) or not Escort.ready(s, ship):
						Escort.home(s, sea, ship)
			m.ids = m.ids.filter(func(id): return s.ships.any(func(u):
				return u.id == id and u.order.type == "attack" and u.order.target == m.target))
			if m.ids:
				return
			sea.erase("mission")
			return
		var contact := _contact(s, m.target)
		var ready: Array = s.ships.filter(func(u): return u.id in m.ids and _ready(s, u))
		if not contact or ready.size() != m.ids.size() or (not m.has("beach") and ready.any(func(u):
				return u.kind == "frigate" and (not s.detected(contact.pos) or not Escort.safe(contact.pos, Escort.batteries(s))))):
			sea.erase("mission")
			return
		m.pos = contact.pos
		m["in"] -= 1
		if not m["in"]:
			var result: String = Escort.depart(s, sea, m) if m.has("beach") else s.attack(m.ids, m.target)
			if result == "":
				sea.launched = now
				if m.has("beach"):
					sea.landings = sea.get("landings", 0) + 1
			else:
				sea.erase("mission")
			sea.retry = now + 1800
		return
	if not s.ships or s.game.phase != "combat" or Strategy.reserved(state, s.game.tick) or now < sea.get("retry", 0) or state.has("countdown") \
			or state.launched == now or state.air.get("launched") == now or state.air.get("flight", {}).get("in", 0):
		return
	if Landing.ready(s, state):
		var goal: Dictionary = s.scouted[state.goal]
		sea.mission = {"ids": [sea.craft], "target": goal.id, "pos": goal.pos, "in": NOTICE,
			"beach": Landing.beach(s, goal.pos)}
		for ship in s.ships:
			if ship.kind == "frigate" and _ready(s, ship) and Escort.station(sea.mission.beach, ship, Escort.batteries(s)).is_finite():
				Escort.muster(s, sea, ship, sea.mission.beach)
				sea.mission.ids.append(ship.id)
				break
		return
	if sea.has("loaded") and not sea.has("ashore"):
		return
	for u in s.ships:
		if u.kind not in ["submarine", "frigate"] or not _ready(s, u):
			continue
		var target := _objective(s, u)
		if target:
			sea.mission = {"ids": [u.id], "target": target.id, "pos": target.pos, "in": NOTICE}
			return
