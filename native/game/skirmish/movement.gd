extends RefCounted
const Hack = preload("jobs/hack.gd")
const Routes = preload("routes.gd")
const Terrain = preload("res://game/terrain.gd")
const Rules = preload("res://game/rules.gd")
const UNREACHABLE := "Cannot reach that target"
const LEASH := 250.0


static func follow(u: Dictionary, path: Array) -> void:
	u.path = path
	u.moving = not path.is_empty()
	u.destination = path.back() if u.moving else Rules.IDLE


# Until we can see the site again, a remembered building is the same
# target whether it is still standing or has been sold under fog.
static func _known(g, side, id: int) -> Dictionary:
	var memory: Dictionary = side.scouted.get(id, {})
	if memory and not side.sees(memory.pos):
		return memory
	var live: Dictionary = g.find(id)
	if live and live.owner != side.id and not live.get("inside", 0) and side.sees(live.pos):
		return live
	return {}


static func order(g, side, ids: Array, type: String, pos: Vector2, target := 0) -> String:
	if g.finished():
		return "Match complete"
	var selected := {}
	for id in ids:
		if not id is int:
			return "Select your own units"
		var u: Dictionary = g.find(id)
		if u.get("owner") != side.id or not u.has("order") or u.inside or u.refitting:
			return "Choose available units of your own"
		selected[id] = u
	if selected.is_empty():
		return "Select units first"
	var group := selected.keys()
	group.sort()
	var routes := {}
	if type == "attack":
		var victim := _known(g, side, target)
		if g.phase != "combat":
			return "Declare war first"
		if not victim:
			return "Scout an enemy target first"
		pos = victim.pos
		var planners := {}
		for id in group:
			var u: Dictionary = selected[id]
			if not u.damage:
				return "Select armed units"
			if ("air" if victim.armor == "air" else "ground") not in u.aims:
				return "Weapon cannot target that layer"
			routes[id] = assault(g, u, victim, planners, group.size() > 3)
			if not routes[id]:
				return UNREACHABLE
	elif type != "hold":
		if not Terrain.inside(pos):
			return "Outside the map"
		routes = _formation(g, side, selected, group, pos)
		if routes.size() != group.size():
			return "No room for this formation. Try open ground."
	for id in group:
		var u: Dictionary = selected[id]
		var plan: Dictionary = routes.get(id, {})
		follow(u, plan.get("path", []))
		u.breach = plan.get("breach", 0)
		u.post = u.destination if u.moving else u.pos
		u.order = {"type": type, "target": target, "pos": u.pos if type == "hold" else pos}
		u.chasing = false
		u.retreating = false
		u.route_revision = g.layout_revision
	if side.hackers:
		Hack.sync(g)
	return ""


static func _formation(g, side, selected: Dictionary, group: Array, pos: Vector2) -> Dictionary:
	var reserved := []
	for u in side.units:
		if u.layer == "ground" and not selected.has(u.id):
			reserved.append(u.destination if u.moving else u.pos)
	var routes := {}
	var planners := {}
	var guides := {}
	for ring in ceili(sqrt(float(group.size()))) + 3:
		var count := maxi(1, 6 * ring)
		for i in count:
			var u: Dictionary = selected[group[routes.size()]]
			var p := pos + Vector2.from_angle(TAU * i / count) * (100 * ring) / Terrain.GROUND
			if reserved.any(func(q): return Terrain.distance(p, q) < 90):
				continue
			if not planners.has(u.radius):
				planners[u.radius] = g.planner(side.id, u.radius)
			var planner: Routes = planners[u.radius]
			var path: Array = planner.formation(u.pos, p, guides) if group.size() > 3 else planner.route(u.pos, p)
			if path.is_empty():
				continue
			routes[u.id] = {"path": path}
			reserved.append(p)
			if routes.size() == group.size():
				return routes
	return {}


static func _footprint(target: Dictionary) -> int:
	if target.has("ready"):
		return target.id
	if target.get("layer") == "air" and target.armor == "light":
		return target.home
	return 0


static func assault(g, u: Dictionary, target: Dictionary, planners := {}, grouped := false) -> Dictionary:
	var reach: float = u.range - 2.0
	var ignore := _footprint(target)
	var planner: Routes = g.planner(u.owner, u.radius, ignore)
	var path: Array = planner.formation(u.pos, target.pos, planners) if grouped else planner.route(u.pos, target.pos)
	if not path.is_empty():
		return {"path": Routes.approach(u.pos, path, target.pos, reach), "breach": 0}
	# All units moving in this phase see the same structure health.
	# Share the weighted grid until a shot or capture can change it.
	var key := Vector2(u.radius, 0 if u.owner == "player" else 1)
	if not planners.has(key) or planners[key]._focus != ignore:
		planners[key] = g.assault_planner(u.owner, u.radius, ignore)
	return planners[key].breach(u.pos, target.pos, reach)


static func _replan(g, u: Dictionary, target: Dictionary, changed: bool) -> bool:
	if not changed:
		return not u.breach and u.order.pos != target.pos and (g.tick + u.id) % 15 == 0
	if u.breach or u.order.pos != target.pos:
		return true
	if not u.moving:
		return Terrain.distance(u.pos, target.pos) > u.range
	var ignore := _footprint(target)
	return not g.planner(u.owner, u.radius, ignore).valid_path(u.pos, u.path)


static func step(g, u: Dictionary, breaches: Dictionary) -> void:
	var side = g.side(u.owner)
	var invalid: bool = u.route_revision == -1
	var changed: bool = g.layout_revision != u.route_revision
	u.route_revision = g.layout_revision
	if u.order.type == "attack":
		var target := _known(g, side, u.order.target)
		if not target and not side.sees(u.order.pos):
			# A mobile contact can disappear between observations.
			target = {"id": u.order.target, "pos": u.order.pos}
		if not target or ("air" if target.get("armor") == "air" else "ground") not in u.aims:
			var post: Vector2 = u.order.pos
			stop(u)
			order(g, side, [u.id], "guard", post)
		elif invalid or _replan(g, u, target, changed):
			var plan := assault(g, u, target, breaches)
			u.order.pos = target.pos
			u.breach = plan.get("breach", 0)
			follow(u, plan.get("path", []))
	elif changed and u.moving:
		var planner: Routes = g.planner(u.owner, u.radius)
		if not planner.valid_path(u.pos, u.path):
			var path: Array = planner.route(u.pos, u.destination)
			if not path and u.order.type in ["move", "guard"]:
				path = planner.nearby(u.pos, u.destination)
				if not path:
					stop(u)
					g.event(side, "blocked", g.describe(u))
					g.alert("blocked", u)
				elif not u.chasing:
					u.post = path.back()
			follow(u, path)
	if u.moving:
		var before: Vector2 = u.pos
		Routes.advance(u, u.path, u.speed * g.TICK * (0.6 if u.slow > 0 else 1.0))
		side.field.moved(before, u.pos)
		if u.path.is_empty():
			follow(u, [])
			if u.order.type == "move":
				u.order.type = "hold"
		if not u.can.is_empty():
			_collect(g, side, u)
	u.slow = maxf(0.0, u.slow - g.TICK)


static func chase(g, u: Dictionary, target: Dictionary, planners: Dictionary) -> void:
	var goal: Vector2 = u.post
	if target:
		var delta: Vector2 = (target.pos - u.post) * Terrain.GROUND
		goal += delta.limit_length(LEASH) / Terrain.GROUND
	elif not u.chasing:
		return
	if not planners.has(u.radius):
		planners[u.radius] = g.planner(u.owner, u.radius)
	var path: Array = planners[u.radius].route(u.pos, goal)
	if target:
		path = Routes.approach(u.pos, path, target.pos, u.range - 2.0)
	if not path.is_empty() and path.all(func(p): return Terrain.distance(p, u.post) <= LEASH + 0.1):
		follow(u, path)
		u.chasing = not target.is_empty()


static func _collect(g, side, u: Dictionary) -> void:
	if "collect" in u.can:
		for i in Terrain.SUPPLIES.size():
			var p: Vector2 = Terrain.SUPPLIES[i]
			if i not in g.claimed and Terrain.distance(u.pos, p) <= 60:
				g.claimed.append(i)
				side.credits += Terrain.SUPPLY_VALUE
				g.event(side, "pickup", {"pos": p, "id": u.id, "amount": Terrain.SUPPLY_VALUE})
	if "lookout" in u.can:
		for i in Terrain.CAMPS.size():
			var p: Vector2 = Terrain.CAMPS[i]
			if i not in side.outposts and Terrain.distance(u.pos, p) <= 157:
				var enemy = g.enemy(side.id)
				if i in enemy.outposts:
					enemy.outposts.erase(i)
					enemy.intel.reset(enemy)
				side.outposts.append(i)
				side.intel.reset(side)
				g.event(side, "capture", {"pos": p, "site": i, "id": u.id})


## Reserve paths for the whole selection before detaching anyone from a
## previous job. Service orders end at the edge, never inside a footprint.
static func approach(g, side, ids: Array, target: Dictionary, type: String, capability := "") -> String:
	if g.finished() or ids.is_empty():
		return "Select available units"
	var paths := {}
	for id in ids:
		if not id is int or id == target.id:
			return "Invalid unit"
		var u: Dictionary = g.find(id)
		if u.get("owner") != side.id or not u.has("order") or u.inside or u.refitting:
			return "Choose available units of your own"
		if u.layer != "ground" or (capability and capability not in u.can):
			return "Choose a squad that can do this"
		var path := contact_path(g, u, target)
		if path.is_empty():
			return "Cannot reach that site"
		paths[id] = path
	var selected := paths.keys()
	selected.sort()
	for id in selected:
		var u: Dictionary = g.find(id)
		u.order = {"type": type, "target": target.id, "pos": target.pos}
		u.route_revision = g.layout_revision
		u.breach = 0
		u.chasing = false
		u.retreating = type == "repair"
		follow(u, paths[id])
	if side.hackers:
		Hack.sync(g)
	return ""


static func contact_path(g, u: Dictionary, target: Dictionary) -> Array:
	var touch: float = u.radius + target.radius + 12
	if Terrain.distance(u.pos, target.pos) <= touch:
		return [u.pos]
	var planner: Routes = g.planner(u.owner, u.radius)
	var direction: Vector2 = ((u.pos - target.pos) * Terrain.GROUND).normalized()
	for turn in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6]:
		var p: Vector2 = target.pos + direction.rotated(turn * PI / 6) * touch / Terrain.GROUND
		var path := planner.route(u.pos, p)
		if path:
			return path
	return []


static func stop(u: Dictionary) -> void:
	follow(u, [])
	u.order = {"type": "hold", "target": 0, "pos": u.pos}
	u.post = u.pos
	u.retreating = false
	u.chasing = false
	u.breach = 0
