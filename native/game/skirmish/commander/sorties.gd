extends RefCounted
## A flight has one public destination and one takeoff. Renew orders only
## after the aircraft are home, armed, and through another warning.
const Navy = preload("navy.gd")
const Pads = preload("../jobs/pads.gd")
const Strategy = preload("strategy.gd")
const Terrain = preload("res://game/terrain.gd")
const NOTICE := 20
const RADIUS := 680.0


static func valid(a: Dictionary) -> bool:
	for key in ["launched", "raids", "recon", "check"]:
		if not a.get(key, 0) is int:
			return false
	if not a.get("positions", {}) is Dictionary or not a.get("losses", []) is Array:
		return false
	for id in a.get("positions", {}):
		if not id is int or not a.positions[id] is Vector2 or not Terrain.inside(a.positions[id]):
			return false
	for loss in a.get("losses", []):
		if not loss is Dictionary or not loss.get("pos") is Vector2 or not Terrain.inside(loss.pos) \
				or not loss.get("at") is int or not loss.get("closed") is bool:
			return false
	if not a.has("flight"):
		return true
	var f: Variant = a.flight
	if not f is Dictionary or not f.get("target") is int or not f.get("pos") is Vector2 or not Terrain.inside(f.pos) \
			or not f.get("ids") is Array or not f.ids or not f.get("in") is int or f["in"] < 0 or f["in"] > NOTICE:
		return false
	for id in f.ids:
		if not id is int or id <= 0 or f.ids.count(id) != 1:
			return false
	return true


static func reading(a: Dictionary) -> Dictionary:
	var f: Dictionary = a.flight
	return {"size": f.ids.size(), "by": "air", "target": f.target, "pos": f.pos, "in": f["in"]}


static func _near(p: Vector2, start: Vector2, end: Vector2, radius: float) -> bool:
	var nearest := Geometry2D.get_closest_point_to_segment(p * Terrain.GROUND, start * Terrain.GROUND, end * Terrain.GROUND)
	return nearest.distance_to(p * Terrain.GROUND) < radius


static func _closed(a: Dictionary, start: Vector2, end: Vector2) -> bool:
	for loss in a.get("losses", []):
		if loss.closed and _near(loss.pos, start, end, RADIUS):
			return true
	return false


# Sample our own flights often enough to locate a loss to within 155
# units even at jet speed. Never inspect the shot or its unseen owner.
static func track(s, a: Dictionary) -> void:
	var positions := {}
	for u in s.aircraft:
		if u.flight in ["flying", "rolling", "parked"]:
			positions[u.id] = u.pos
	for id in a.get("positions", {}):
		if positions.has(id) or s.aircraft.any(func(u): return u.id == id):
			continue
		var pos: Vector2 = a.positions[id]
		if not a.has("losses"):
			a.losses = []
		var near := false
		for loss in a.losses:
			if Terrain.distance(loss.pos, pos) < RADIUS:
				loss.closed = true
				loss.at = s.game.tick
				near = true
				break
		if not near:
			a.losses.append({"pos": pos, "at": s.game.tick, "closed": false})
	a.positions = positions
	if not a.get("losses"):
		return
	for u in s.aircraft:
		if u.flight == "flying" and u.order.type != "home" and _closed(a, u.pos, u.order.pos):
			s.home([u.id])


static func _revisit(s, state: Dictionary, guns: Array) -> void:
	var a: Dictionary = state.air
	for loss in a.get("losses", []).duplicate():
		if s.game.tick - loss.at < 3600:
			continue
		if not loss.closed:
			# Keep the first loss long enough to recognise a repeat raid.
			if s.game.tick - loss.at >= 18000:
				a.losses.erase(loss)
			continue
		if s.sees(loss.pos) and not guns.any(func(b): return Terrain.distance(loss.pos, b.pos) <= b.stats.range + 180):
			a.losses.erase(loss)
		elif not s.sees(loss.pos) and s.game.tick >= a.get("check", 0):
			for u in s.units:
				if u.kind == "scout" and not u.retreating and u.id not in state.wave and u.id not in state.raid:
					s.move([u.id], loss.pos)
					a.check = s.game.tick + 3600
					return


static func _patrol(s, state: Dictionary, u: Dictionary, guns: Array) -> void:
	var a: Dictionary = state.air
	if u.flight == "parked" and (_closed(a, u.pos, u.pos) or _risk(guns, u.pos, u.pos) >= 10):
		if u.order.type == "patrol":
			s.hold([u.id])
		return
	if u.order.type == "patrol" and s.game.tick < a.get("recon", 0) and not _closed(a, u.order.pos, u.order.to):
		return
	var home: Vector2 = state.plan.apron
	var end: Vector2 = s.scouted.get(state.goal, {}).get("pos", home)
	if end == home and state.objectives:
		end = state.objectives[state.cursor % state.objectives.size()]
	# Watch from the edge of the defended area. Recon has 700 sight.
	if a.get("losses"):
		# Stay on our side of the site where a patrol was shot down.
		for loss in a.losses:
			if _near(loss.pos, home, end, RADIUS):
				var back: Vector2 = ((home - loss.pos) * Terrain.GROUND).normalized()
				end = (loss.pos + back * 780 / Terrain.GROUND).clamp(Vector2.ZERO, Terrain.WORLD)
	var start := end.lerp(home, 0.25)
	for i in 11:
		if not _closed(a, home, end) and not guns.any(func(b): return _near(b.pos, home, end, b.stats.range + 140)):
			break
		end = end.lerp(home, 0.24)
		start = home
	if Terrain.distance(start, end) < 100:
		end = state.plan.sites[0].pos
		start = home
	if s.patrol([u.id], start, end) == "":
		a.recon = s.game.tick + 1800


# A magazine-backed anti-air battery can make several passes
# through the same airspace unsafe, regardless of its catalog name.
static func guided(b: Dictionary) -> bool:
	return b.jobs.has("weapon") and "air" in b.stats.aims and b.stats.has("rounds")


static func _risk(guns: Array, home: Vector2, point: Vector2) -> int:
	var risk := 0
	for b in guns:
		if _near(b.pos, home, point, b.stats.range):
			risk += 10 if guided(b) else 2
	return risk


static func _target(s, state: Dictionary, guns: Array) -> Dictionary:
	var a: Dictionary = state.air
	var home: Vector2 = state.plan.apron
	var raids: int = a.get("raids", 0)
	var best := 1000
	var chosen := {}
	if Strategy.finish(s, state):
		var hq: Dictionary = s.scouted[state.goal]
		if not _closed(a, home, hq.pos) and _risk(guns, home, hq.pos) < 10:
			return hq
	var gun := Strategy.obstacle(s, state)
	if gun and state.wave and not _closed(a, home, gun.pos) and _risk(guns, home, gun.pos) < 10:
		return gun
	var silo: Dictionary = s.scouted.get(Strategy.hostile_silo(s), {})
	if silo and not _closed(a, home, silo.pos) and _risk(guns, home, silo.pos) < 10:
		return silo
	if raids < 2 and state.truck and s.game.tick - state.truck.at < 60 and state.truck.id \
			and not _closed(a, home, state.truck.pos) and _risk(guns, home, state.truck.pos) == 0:
		return state.truck
	for b in s.scouted.values():
		if b.fort or _closed(a, home, b.pos):
			continue
		var score := 6
		if b.kind == "hq":
			score = -5 if state.wave or raids >= 3 else 4
		elif b.kind == "power":
			score = 1
		elif b.jobs.has("weapon"):
			if s.weapon_owner(b) == s.id:
				continue
			score = 0
		elif b.jobs.has("truck"):
			score = 3
		var risk := _risk(guns, home, b.pos)
		if risk >= 10:
			continue
		if score + risk < best:
			chosen = b
			best = score + risk
	return chosen


static func _ready(s, solo := false) -> Array:
	var jets := []
	var escorts := []
	for u in s.aircraft:
		if u.kind == "drone" or not Pads.eligible(s, u) or s.armed_in(u) != 0:
			continue
		if u.kind == "jet":
			jets.append(u.id)
		else:
			escorts.append(u.id)
	if solo:
		return jets.slice(0, 1)
	return jets.slice(0, 2) + escorts if jets.size() >= 2 else []


static func _launch(s, f: Dictionary) -> bool:
	# Strike selects a pair itself. Order a lone Jet directly, even
	# if another is parked on an inherited runway.
	if f.ids.size() >= 2 and s.scouted.has(f.target) and s.sees(f.pos) and s.strike_ready() == "" and s.strike(f.pos) == "":
		var ships: Array = f.ids.filter(func(id): return s.game.find(id).kind == "gunship")
		if ships:
			s.attack(ships, f.target)
		f.ids = s.aircraft.filter(func(u): return u.order.type in ["attack", "strike"]).map(func(u): return u.id)
		return true
	return s.attack(f.ids, f.target) == ""


static func step(s, state: Dictionary) -> void:
	var a: Dictionary = state.get("air", {})
	if not a.has("ready"):
		return
	var guns: Array = s.hostile_guns().filter(func(b): return "air" in b.stats.aims)
	_revisit(s, state, guns)
	var active := []
	for u in s.aircraft:
		if u.kind == "drone":
			_patrol(s, state, u, guns)
		elif u.order.type in ["attack", "strike"]:
			if not u.run and (u.retreating or not u.arms or s.game.tick - a.get("launched", 0) > 3300):
				s.home([u.id])
			else:
				active.append(u.id)
		elif u.order.type == "guard":
			s.home([u.id])
	if a.has("flight") and not a.flight["in"]:
		if active:
			a.flight.ids = active
			return
		a.erase("flight")
	if s.game.phase != "combat" or Strategy.reserved(state, s.game.tick) or Navy.pending(state) or state.has("countdown") or state.launched == s.game.tick \
			or s.game.tick < a.ready + (60 - NOTICE) * 60:
		return
	var ids := _ready(s, state.limit == 8)
	if ids and ids.any(func(id): return _closed(a, s.game.find(id).pos, state.plan.apron)):
		a.erase("flight")
		return
	if a.has("flight"):
		var f: Dictionary = a.flight
		var target: Dictionary = s.scouted.get(f.target, {})
		if not target and state.truck.get("id") == f.target and s.game.tick - state.truck.at < 60:
			target = state.truck
		if not target or not f.ids.all(func(id): return id in ids) or _closed(a, state.plan.apron, f.pos) \
				or _risk(guns, state.plan.apron, f.pos) >= 10:
			a.erase("flight")
			return
		f.pos = target.pos
		f["in"] -= 1
		if not f["in"]:
			if _launch(s, f):
				a.launched = s.game.tick
				a.raids = a.get("raids", 0) + 1
			else:
				a.erase("flight")
		return
	if not ids:
		return
	var target := _target(s, state, guns)
	if target:
		a.flight = {"target": target.id, "pos": target.pos, "in": NOTICE, "ids": ids}
