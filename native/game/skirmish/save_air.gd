extends RefCounted
## A saved route is a convenience. Reconcile each queue and aircraft against
## the installed pads in id order, retaining exact positions on valid flights.
const Check = preload("save_checks.gd")
const Rules = preload("res://game/rules.gd")
const Terrain = preload("res://game/terrain.gd")
const Approach = preload("jobs/approach.gd")
const Pads = preload("jobs/pads.gd")
const AIR := ["home", "pad", "flight", "arms", "height", "left", "run", "heard_at"]
const ORDERS := ["hold", "home", "move", "guard", "patrol", "attack", "strike"]


static func site_keys(b: Dictionary) -> Array:
	if b.jobs.has("pads"):
		return ["pads", "booked"]
	if b.stats.has("rounds"):
		return ["rounds"]
	if b.stats.get("look") == "flak":
		return ["bursts"]
	return []


static func site(row: Dictionary, b: Dictionary) -> bool:
	if b.stats.has("rounds"):
		return Check.integer(row.get("rounds"), 0, b.stats.rounds)
	if b.stats.get("look") == "flak":
		return Check.integer(row.get("bursts"))
	if not b.jobs.has("pads"):
		return true
	return row.get("pads") is Array and row.pads.size() <= 6 and row.pads.all(func(id): return Check.integer(id)) \
			and row.get("booked") is Array and row.booked.size() <= 5 and row.booked.all(func(i): return i is int)


static func unit_keys(u: Dictionary) -> Array:
	if u.layer == "air":
		return AIR
	return ["bursts"] if u.weapon == "flak" else []


static func aircraft(row: Dictionary, u: Dictionary, next_id: int) -> bool:
	if row.level != 1 or row.inside or row.refitting or row.breach or not Check.integer(row.hp, 1, u.max_hp) \
			or not Check.number(row.cooldown, 0, u.interval) or not Check.number(row.slow, 0, 0.85) \
			or not Check.number(row.aim, -INF) or not Check.number(row.refit_progress, 0, 0) or not Check.point(row.post):
		return false
	if not Check.integer(row.home, 0, next_id - 1) or not Check.integer(row.left, 0, Pads.FUEL) \
			or not Check.number(row.arms, 0, 1) or not Check.number(row.height, 0, 1) \
			or row.flight not in ["parked", "rolling", "flying", "landing", "circling"]:
		return false
	if row.order.get("type") not in ORDERS or not Check.point(row.order.get("pos")) \
			or not Check.integer(row.order.get("target"), 0, next_id - 1) \
			or (row.order.type == "attack") != (row.order.target > 0) \
			or (row.order.type == "patrol" and not Check.point(row.order.get("to"))):
		return false
	if not row.order.get("watch", false) is bool or not row.order.get("mark", false) is bool:
		return false
	if row.order.has("curve") and (not row.order.curve is Vector3 or not row.order.curve.is_finite()):
		return false
	for key in ["start", "impact"]:
		if row.order.has(key) and not Check.point(row.order[key]):
			return false
	if row.order.has("start") != row.order.has("impact") or not Check.integer(row.order.get("wing", 0), 0, next_id - 1) \
			or not Check.integer(row.order.get("depart", 0)) or not row.order.get("formed", false) is bool:
		return false
	if row.path.size() > 4096 or not row.path.all(Check.point) or (row.destination != Rules.IDLE and not Check.point(row.destination)):
		return false
	if row.run and (not Check.point(row.run.get("from")) or not Check.point(row.run.get("to")) \
			or not row.run.get("dropped") is int or row.run.size() != 3):
		return false
	return true


static func restore(g) -> bool:
	for b in g.structures:
		if not b.jobs.has("pads"):
			continue
		for id in b.pads:
			if id and not g.find(id):
				return false
		b.pads = []
		for i in (b.stats.pads if b.ready else 0):
			b.pads.append(0)
		var bookings: Array = b.booked
		b.booked = []
		for i in b.queue.size():
			var pad: int = bookings[i] if i < bookings.size() else -1
			if pad < 0 or pad >= b.pads.size() or pad in b.booked:
				pad = Pads.available(b)
			if pad < 0:
				return false
			b.booked.append(pad)
	var displaced := []
	for u in g.units:
		if u.layer != "air":
			continue
		u.armor = "light" if u.flight in ["parked", "rolling"] else "air"
		var b: Dictionary = g.find(u.home)
		if u.home and not b:
			return false
		if not b and u.flight == "circling" and u.left:
			u.pad = -1
			u.run = {}
			continue
		if b.get("owner") != u.owner or not b.get("ready", false) or not b.has("pads") \
				or u.pad < 0 or u.pad >= b.pads.size() or b.pads[u.pad] or u.pad in b.booked:
			displaced.append(u)
			continue
		Pads.bind(u, b, u.pad)
		var misplaced: bool = u.flight in ["parked", "landing"] and u.pos != Pads.spot(b, u.pad)
		if u.flight == "rolling" and Terrain.distance(b.pos, u.pos) > b.radius:
			misplaced = true
		if misplaced or u.flight == "circling" or not _pass_valid(u):
			u.run = {}
			u.retreating = true
			u.armor = "air"
			u.flight = "flying"
			u.moving = true
	for u in displaced:
		var center: Vector2 = g.find(u.home).get("pos", u.post)
		u.armor = "air"
		Pads.orphan(g, g.side(u.owner), u, center)
	return true


static func _pass_valid(u: Dictionary) -> bool:
	if u.order.has("curve"):
		var curve: Vector3 = u.order.curve
		if u.kind != "jet" or not u.order.has("start") or absf(curve.x) > TAU + 0.001 or absf(curve.z) > TAU + 0.001 \
				or curve.y < 0 or curve.y * u.turn > Terrain.WORLD.length() + 2 * u.turn \
				or Terrain.distance(u.pos, Approach.position(u, u.order, curve)) > 1:
			u.order.erase("curve")
	if not u.run:
		if not u.order.has("start"):
			return true
		if absf(Terrain.distance(u.order.start, u.order.impact) - 500) > 1:
			u.order.erase("start")
			u.order.erase("impact")
			return false
		return true
	if u.kind != "jet" or u.flight != "flying" or not Check.integer(u.run.dropped, 0, 5):
		return false
	var axis: Vector2 = (u.run.to - u.run.from) * Terrain.GROUND
	var delta: Vector2 = (u.pos - u.run.from) * Terrain.GROUND
	return absf(axis.length() - 500) <= 1 and absf(axis.normalized().cross(delta)) <= 1 \
			and axis.normalized().dot(delta) >= -1 and delta.length() <= 581
