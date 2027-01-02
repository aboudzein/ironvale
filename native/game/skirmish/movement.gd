extends RefCounted
const Damage = preload("damage.gd")
const Hack = preload("jobs/hack.gd")
const Door = preload("jobs/door.gd")
const Routes = preload("routes.gd")
const Terrain = preload("res://game/terrain.gd")
const Rules = preload("res://game/rules.gd")
const UNREACHABLE := "Cannot reach that target"
const LEASH := 250.0
const WAITING := "Waiting for room to fire"
const SPOTTER := "Needs a spotter"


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
	if live and live.owner != side.id and side.shows(live):
		return live
	return {}


static func order(g, side, ids: Array, type: String, pos: Vector2, target := 0, to := Rules.IDLE) -> String:
	if g.finished():
		return "Match complete"
	var selected := {}
	for id in ids:
		if not id is int:
			return "Select your own units"
		var u: Dictionary = g.find(id)
		if u.get("owner") != side.id or not u.has("order") or u.inside or u.refitting:
			return "Choose available units of your own"
		if u.layer == "sea" and u.retreating and g.Pads.below_line(side, u):
			return u.why if u.why else "Below the retreat line"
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
		var planners := {"selected": selected, "destinations": {}} if Terrain.coastal or side.ships or victim.armor == "ship" else {}
		for id in group:
			var u: Dictionary = selected[id]
			if not u.damage:
				return "Select armed units"
			if not Damage.aims_at(u.aims, victim):
				return "Weapon cannot target that layer"
			routes[id] = assault(g, u, victim, planners, group.size() > 3)
			if not routes[id]:
				return "Out of reach from the water" if u.layer == "sea" else UNREACHABLE
			if _needs_firing_position(u, victim):
				planners.destinations[id] = routes[id].path.back() if routes[id].path else u.pos
	elif type != "hold":
		if not Terrain.inside(pos):
			return "Outside the map"
		var ships := group.filter(func(id): return selected[id].layer == "sea") if side.ships else []
		if ships:
			if not Terrain.water(pos) or (type == "patrol" and not Terrain.water(to)):
				return "Choose open water"
			routes = _formation(g, side, selected, ships, pos, true)
			if not routes:
				return "No sea route for this formation"
			if type == "patrol":
				for id in ships:
					var u: Dictionary = selected[id]
					var start: Vector2 = routes[id].path.back()
					var end: Vector2 = to + (start - pos)
					if not g.planner(side.id, u.radius, 0, true).route(start, end):
						return "No sea route for this patrol"
					routes[id].to = end
		if ships.size() < group.size():
			var land := group.filter(func(id): return selected[id].layer == "ground") if ships else group
			routes.merge(_formation(g, side, selected, land, pos))
		if routes.size() != group.size():
			if group.any(func(id): return _shut_in(g, side, selected[id])):
				return "No road leads away from where they stand"
			return "No room for this formation. Try open ground."
	for id in group:
		var u: Dictionary = selected[id]
		if u.layer == "sea" and u.retreating:
			g.Dock.leave(g, u)
		var plan: Dictionary = routes.get(id, {})
		follow(u, plan.get("path", []))
		u.breach = plan.get("breach", 0)
		u.post = u.destination if u.moving else u.pos
		u.order = {"type": type, "target": target, "pos": u.pos if type == "hold" else pos}
		u.why = plan.get("why", "")
		if u.layer == "sea":
			if type == "patrol":
				u.order.pos = u.post
				u.order.to = plan.to
		u.chasing = false
		u.retreating = false
		u.route_revision = g.layout_revision
	if side.hackers:
		Hack.sync(g)
	return ""


# Something has closed the gap around a unit, so no place will do.
static func _shut_in(g, side, u: Dictionary) -> bool:
	if u.layer != "ground":
		return false
	var planner: Routes = g.planner(side.id, u.radius)
	var land := planner.land(u.pos)
	return land == Door.NONE or planner.room(land) < Door.ROOM and planner.legs(u.pos, Door.ROOM).is_empty()


static func _formation(g, side, selected: Dictionary, group: Array, pos: Vector2, sea := false) -> Dictionary:
	var spacing := 120 if sea else 100
	var reserved := []
	for u in side.units:
		if u.layer == ("sea" if sea else "ground") and not selected.has(u.id):
			reserved.append(u.destination if u.moving else u.pos)
	var routes := {}
	var planners := {}
	var guides := {}
	var ways_out := {}
	for ring in ceili(sqrt(float(group.size()))) + 3:
		var count := maxi(1, 6 * ring)
		for i in count:
			var u: Dictionary = selected[group[routes.size()]]
			var p := pos + Vector2.from_angle(TAU * i / count) * (spacing * ring) / Terrain.GROUND
			if reserved.any(func(q): return Terrain.distance(p, q) < spacing - (4 if sea else 10)):
				continue
			if not planners.has(u.radius):
				planners[u.radius] = g.planner(side.id, u.radius, 0, sea)
			var planner: Routes = planners[u.radius]
			var path: Array = planner.formation(u.pos, p, guides) if group.size() > 3 else planner.route(u.pos, p)
			if path.is_empty() and not sea:
				path = planner.squeeze(u.pos, p, Door.ROOM, ways_out)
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


# A dock straddles the waterline. Even its land-facing side cannot
# be attacked by routing to its center. A small coastal site can also
# stand closer to the water than a large attacker's clearance allows.
static func _needs_firing_position(u: Dictionary, target: Dictionary) -> bool:
	return u.layer == "sea" or target.get("armor") == "ship" or (Terrain.coastal and target.has("ready") \
			and (target.has("dock") or (target.radius < u.radius and Terrain.blocked(target.pos, u.radius))))


static func assault(g, u: Dictionary, target: Dictionary, planners := {}, grouped := false) -> Dictionary:
	var reach: float = u.range - 2.0
	var ignore := _footprint(target)
	var across := _needs_firing_position(u, target)
	if across:
		var plan := _coast(g, u, target, planners, reach)
		if plan or u.layer == "sea" or not ignore:
			return plan
	else:
		var planner: Routes = g.planner(u.owner, u.radius, ignore)
		var path: Array = planner.formation(u.pos, target.pos, planners) if grouped else planner.route(u.pos, target.pos)
		if not path.is_empty():
			return {"path": Routes.approach(u.pos, path, target.pos, reach), "breach": 0}
	# All units moving in this phase see the same structure health.
	# Share the weighted grid until a shot or capture can change it.
	var key := Vector2(u.radius, 0 if u.owner == "player" else 1)
	if not planners.has(key) or planners[key]._focus != ignore:
		planners[key] = g.assault_planner(u.owner, u.radius, ignore)
	if across:
		return planners[key].breach_shore(u.pos, target.pos, reach)
	var plan: Dictionary = planners[key].breach(u.pos, target.pos, reach)
	if plan:
		return plan
	var planner: Routes = g.planner(u.owner, u.radius, ignore)
	var escape := planner.pocket(u.pos, target.pos, planners)
	if escape:
		return {"path": Routes.approach(u.pos, escape, target.pos, reach), "breach": 0}
	# Leave the gap first, and go on from there as anybody else would.
	var way := planner.leave(u.pos, Door.ROOM, planners)
	if not way:
		return {}
	var rest := planner.route(way.back(), target.pos)
	if rest:
		return {"path": Routes.approach(u.pos, way + Array(rest), target.pos, reach), "breach": 0}
	plan = planners[key].breach(way.back(), target.pos, reach)
	if plan:
		plan.path = way + Array(plan.path)
	return plan


# The command plans the whole selection before applying any order. On
# subsequent ticks the units' own destinations are the reservations, so
# ships joining later or resuming from a save see the same occupied places.
static func _taken(side, u: Dictionary, p: Vector2, plans := {}) -> bool:
	var selected: Dictionary = plans.get("selected", {})
	var destinations: Dictionary = plans.get("destinations", {})
	for other in side.ships if u.layer == "sea" else side.units:
		if other.id == u.id or other.layer != u.layer or other.inside:
			continue
		var q: Vector2 = other.destination if other.moving else other.pos
		if selected.has(other.id):
			if not destinations.has(other.id):
				continue
			q = destinations[other.id]
		if u.layer == "sea" and other.chasing and Terrain.distance(p, other.post) < u.radius + other.radius + 4:
			return true
		if Terrain.distance(p, q) < u.radius + other.radius + 4:
			return true
	return false


static func _coast(g, u: Dictionary, target: Dictionary, plans: Dictionary, reach: float) -> Dictionary:
	var side = g.side(u.owner)
	var firing: Routes = g.planner(u.owner, u.radius, 0, u.layer == "sea")
	var blind: bool = u.kind == "frigate" and not side.detected(target.pos)
	var distance := Terrain.distance(u.pos, target.pos)
	if not blind and distance <= reach and not _taken(side, u, u.pos, plans):
		return {"path": [], "breach": 0}
	var key := [firing, target.id, reach, blind]
	# At the end of a run, keep a good berth. A waiting ship moves
	# again only for an actual opening in the firing line.
	var settled: bool = not plans.has("selected") and not u.moving and u.order.type == "attack" and u.order.target == target.id \
			and not _taken(side, u, u.pos, plans)
	var path := []
	if not plans.has(key):
		if blind:
			# Aim past the rounded fog boundary, or right up to the bank.
			if Terrain.water(target.pos) or Terrain.shore(target.pos).distance + u.radius <= u.sight - 40:
				path = firing.firing_path(u.pos, target.pos, u.sight - 40)
			if not path:
				path = firing.firing_path(u.pos, target.pos, reach, true)
		else:
			path = firing.firing_path(u.pos, target.pos, reach)
			if path:
				path = Routes.approach(u.pos, path, target.pos, reach)
		if not path:
			if distance > reach:
				return {}
			path = [u.pos]
		var guides := {}
		if path.size() > 1 and Terrain.distance(u.pos, path.back()) > 1500:
			guides[u.radius] = [u.pos] + path
		plans[key] = {"center": path.back(), "guides": guides}
		if _taken(side, u, path.back(), plans):
			path = []
	if not path:
		var group: Dictionary = plans[key]
		if not group.has("places"):
			group.places = firing.firing_places(group.center, target.pos, reach)
		while group.places:
			var point: Vector2 = group.places.back()
			if settled and Terrain.distance(point, target.pos) > reach:
				break
			group.places.pop_back()
			if _taken(side, u, point, plans):
				continue
			path = firing.formation(u.pos, point, group.guides)
			if path:
				break
	if settled and (not path or Terrain.distance(path.back(), target.pos) >= distance - 0.1):
		return {"path": [], "breach": 0, "why": WAITING if distance > u.range else (SPOTTER if blind else "")}
	if not path:
		return {}
	if path.back().is_equal_approx(u.pos):
		return {"path": [], "breach": 0, "why": SPOTTER if blind else ""}
	return {"path": path, "breach": 0}


static func _replan(g, u: Dictionary, target: Dictionary, changed: bool) -> bool:
	if not changed:
		return not u.breach and u.order.pos != target.pos and (g.tick + u.id) % 15 == 0
	if u.breach or u.order.pos != target.pos:
		return true
	if not u.moving:
		return Terrain.distance(u.pos, target.pos) > u.range
	var ignore := _footprint(target)
	return not g.planner(u.owner, u.radius, ignore, u.layer == "sea").valid_path(u.pos, u.path)


# Whether anything is left for a frigate, which fires at what only radar shows.
static func _echo(g, side, id: int) -> bool:
	var live: Dictionary = g.find(id)
	return live and live.owner != side.id and not live.get("hidden", false) and not live.get("inside", 0) and side.detected(live.pos)


static func _adjust_coast(g, side, u: Dictionary, target: Dictionary, changed: bool) -> bool:
	if u.breach or not _needs_firing_position(u, target):
		return false
	if u.moving:
		return u.path.size() == 1 and Terrain.distance(u.destination, u.pos) <= u.speed * g.TICK and _taken(side, u, u.destination)
	if Terrain.distance(u.pos, target.pos) > u.range:
		return (g.tick + target.id) % 120 == 0
	return u.kind == "frigate" and (not u.why or changed)


static func step(g, u: Dictionary, breaches: Dictionary) -> void:
	var side = g.side(u.owner)
	var invalid: bool = u.route_revision == -1
	var changed: bool = g.layout_revision != u.route_revision
	u.route_revision = g.layout_revision
	if u.order.type == "attack":
		var target := _known(g, side, u.order.target)
		var ranged: bool = u.kind == "frigate"
		if not target and (ranged or not side.sees(u.order.pos)):
			# A mobile contact can disappear between observations.
			target = {"id": u.order.target, "pos": u.order.pos}
		if ranged and side.detected(target.pos) and not _echo(g, side, target.id):
			# It outranges its own sight, so nobody has to go there and look. And it
			# holds its distance instead of guarding the place where the target was.
			if side.scouted.has(target.id):
				side.intel.forget(side, target.id)
			stop(u)
			u.why = ""
			# The column may still be crossing on its way to the firing
			# line. Reserve a clear berth before the next ship stops.
			if _taken(side, u, u.pos):
				order(g, side, [u.id], "move", u.pos)
		elif not target or (target.has("armor") and not Damage.aims_at(u.aims, target)):
			var post: Vector2 = u.order.pos
			stop(u)
			if u.layer == "sea":
				u.why = ""
			order(g, side, [u.id], "guard", post)
		elif ranged and Terrain.distance(u.pos, target.pos) <= u.range and side.detected(target.pos) \
				and (not u.moving or not _taken(side, u, u.pos)):
			if u.moving:
				follow(u, [])
			u.order.pos = target.pos
			# On radar a ship may have left the range without leaving the screen.
			u.why = "" if Terrain.distance(u.pos, g.find(target.id).pos) <= u.range else SPOTTER
		elif invalid or _replan(g, u, target, changed) or _adjust_coast(g, side, u, target, changed):
			var plan := assault(g, u, target, breaches)
			if _needs_firing_position(u, target):
				u.why = plan.get("why", "") if plan else ("Out of reach from the water" if u.layer == "sea" else WAITING)
			u.order.pos = target.pos
			u.breach = plan.get("breach", 0)
			follow(u, plan.get("path", []))
	elif changed and u.moving:
		var planner: Routes = g.planner(u.owner, u.radius, 0, u.layer == "sea")
		if (invalid and u.layer == "sea") or not planner.valid_path(u.pos, u.path):
			var path: Array = planner.route(u.pos, u.destination)
			if not path and u.layer == "sea":
				if u.retreating:
					g.Dock.leave(g, u)
				stop(u)
				u.why = "No way through"
				g.event(side, "blocked", g.describe(u))
			elif not path and u.order.type in ["move", "guard"]:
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
		var heading: float = u.angle
		Routes.advance(u, u.path, u.speed * g.TICK * (0.6 if u.slow > 0 else 1.0))
		if u.layer == "sea":
			u.angle = rotate_toward(heading, u.angle, 1.6 * g.TICK)
		side.field.moved(before, u.pos)
		if u.path.is_empty():
			follow(u, [])
			if u.order.type == "attack" and not u.breach and _needs_firing_position(u, g.find(u.order.target)) and Terrain.distance(u.pos, u.order.pos) > u.range:
				u.why = WAITING
			if u.order.type == "patrol":
				u.chasing = not u.chasing
				var point: Vector2 = u.order.to if u.chasing else u.order.pos
				follow(u, g.planner(u.owner, u.radius, 0, true).route(u.pos, point))
				if not u.moving:
					stop(u)
					u.why = "No sea route for this patrol"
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
	var key: float = -u.radius if u.layer == "sea" else u.radius
	if not planners.has(key):
		planners[key] = g.planner(u.owner, u.radius, 0, u.layer == "sea")
	var path: Array = planners[key].route(u.pos, goal)
	if target:
		path = Routes.approach(u.pos, path, target.pos, u.range - 2.0)
	if u.layer == "sea" and path and _taken(g.side(u.owner), u, path.back()):
		return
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
		u.why = ""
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
	var turns := [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6]
	var ways_out := {}
	for turn in turns:
		var p: Vector2 = target.pos + direction.rotated(turn * PI / 6) * touch / Terrain.GROUND
		var path := planner.route(u.pos, p)
		if path:
			return path
	for turn in turns:
		var p: Vector2 = target.pos + direction.rotated(turn * PI / 6) * touch / Terrain.GROUND
		var path := planner.squeeze(u.pos, p, Door.ROOM, ways_out)
		if path:
			return path
	return []


static func stop(u: Dictionary) -> void:
	if u.layer == "ground":
		u.why = ""
	follow(u, [])
	u.order = {"type": "hold", "target": 0, "pos": u.pos}
	u.post = u.pos
	u.retreating = false
	u.chasing = false
	u.breach = 0
