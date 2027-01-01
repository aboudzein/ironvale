extends RefCounted
## A queue owns one repair crew. Reserve distinct positions along the
## quay or farther out, keeping the straight launch lane clear.
const Terrain = preload("res://game/terrain.gd")
const Units = preload("res://game/catalogs/units.gd")
const Movement = preload("../movement.gd")
const Routes = preload("../routes.gd")
const Pads = preload("pads.gd")
const Harbor = preload("harbor.gd")
const WAIT := "Waiting for the repair slip"
const NO_YARD := "Requires a reachable Shipyard"


static func leave(g, u: Dictionary) -> void:
	if u.order.type != "repair":
		return
	var b: Dictionary = g.find(u.order.target)
	if b.get("dock") is Array:
		b.dock.erase(u.id)
	u.mending = false
	u.why = ""
	Movement.stop(u)


static func close(g, b: Dictionary) -> void:
	for id in b.dock.duplicate():
		var u: Dictionary = g.find(id)
		leave(g, u)
		u.why = "Shipyard lost"


static func _berth(g, b: Dictionary, u: Dictionary, first: bool) -> Array:
	var sea = g.planner(u.owner, u.radius, 0, true)
	var normal := Vector2.from_angle(b.angle)
	var slip := Harbor.slip(b.pos, b.angle)
	var occupied := []
	for id in b.dock:
		var other: Dictionary = g.find(id)
		if id != u.id:
			occupied.append(other.destination if other.moving else other.pos)
	# Two service points beside the slip. Waiting hulls stay beyond
	# the launch fan. No trial mutates the queue or the previous order.
	for i in range(0 if first else 1, 1 if first else b.dock.size() + 5):
		for signum in [1, -1]:
			var p: Vector2 = slip + (normal.orthogonal() * 145 * signum + normal * (130 * i - 60)) / Terrain.GROUND
			if not sea._open(p) or occupied.any(func(q): return Terrain.distance(p, q) < 120):
				continue
			var path: Array = sea.route(u.pos, p)
			if path:
				return path
	return []


static func _sail(g, b: Dictionary, u: Dictionary, path: Array, automatic: bool) -> void:
	var post: Vector2 = u.post
	Movement.stop(u)
	u.post = post
	u.retreating = true
	u.why = ""
	u.order = {"type": "repair", "target": b.id, "pos": path.back(), "automatic": automatic}
	u.route_revision = g.layout_revision
	Movement.follow(u, path)


static func dispatch(g, s, u: Dictionary, automatic := false) -> String:
	if u.order.type == "repair":
		return ""
	var yards: Array = s.buildings.filter(func(b): return b.has("dock") and Pads.operating(b))
	yards.sort_custom(func(a, b): return Terrain.distance(a.pos, u.pos) < Terrain.distance(b.pos, u.pos))
	for b in yards:
		var path := _berth(g, b, u, b.dock.is_empty())
		if path:
			# Keep the ramp order when the passengers are closer to land
			# than the ship is to its assigned berth. Compare the actual
			# legs around islands. A manual recall always takes priority.
			if automatic and u.order.type == "unload" and u.aboard and Routes.length_from(u.pos, u.path) < Routes.length_from(u.pos, path):
				return ""
			_sail(g, b, u, path, automatic)
			b.dock.append(u.id)
			return ""
	return NO_YARD


static func _service(g, s, b: Dictionary) -> void:
	var u: Dictionary = g.find(b.dock[0])
	for i in range(1, b.dock.size()):
		var waiting: Dictionary = g.find(b.dock[i])
		waiting.why = "" if waiting.moving else WAIT
	if not Pads.operating(b):
		u.why = b.why
		return
	if u.moving:
		u.why = ""
		return
	var automatic: bool = u.order.get("automatic", false)
	if Terrain.distance(u.pos, b.pos) > 220:
		var path := _berth(g, b, u, true)
		if not path:
			u.why = "Repair slip blocked"
			return
		_sail(g, b, u, path, automatic)
		return
	var amount: int = g.Mend._pad_pulse(g.tick, b.stats.repair)
	g.Mend._heal(g, s, u, amount, automatic)
	if u.hp == u.max_hp:
		var post: Vector2 = u.post
		leave(g, u)
		if automatic and Terrain.distance(u.pos, post) > 1:
			u.why = s.guard([u.id], post)
		elif not automatic:
			# Use the ordinary formation reservations to clear the quay
			# without sending a manually repaired ship back into combat.
			var clear := Vector2.from_angle(b.angle) * 260 / Terrain.GROUND
			u.why = s.move([u.id], u.pos + clear)
	elif u.mending:
		u.why = "Under repair"
	else:
		var price: int = Units.spec(u.kind).price
		var cash: int = g.Mend._fee(u, mini(amount, u.max_hp - u.hp), price, s.credits, s.orders.reserve if automatic else 0)
		u.why = "Repairs wait for credits" if cash < 0 else "Repairs wait for alloy"


static func pulse(g, s) -> void:
	for b in s.buildings:
		if b.has("dock") and b.dock:
			_service(g, s, b)
	for u in s.ships:
		if u.retreating or not Pads.below_line(s, u):
			continue
		if (floori(g.tick / float(g.Mend.PULSE)) + u.id) % 5 == 0:
			var issue := dispatch(g, s, u, true)
			if issue:
				u.why = issue


# Queue order matters. Retain it where both references agree and
# reconstruct missing links in permanent ID order.
static func restore(g) -> void:
	for b in g.structures:
		if b.get("dock") is Array:
			b.dock = b.dock.filter(func(id):
				var u: Dictionary = g.find(id)
				return u.get("layer") == "sea" and u.owner == b.owner and u.order.type == "repair" and u.order.target == b.id)
	for s in g.sides:
		for u in s.ships:
			if u.order.type != "repair":
				continue
			var b: Dictionary = g.find(u.order.target)
			if not b.get("dock") is Array or b.owner != s.id:
				leave(g, u)
				u.why = "Shipyard lost"
			elif u.id not in b.dock:
				b.dock.append(u.id)
