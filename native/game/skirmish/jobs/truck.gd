extends "res://game/hauling.gd"
## The old shuttle uses a dock position as its home. Keep that geometry
## on the rig and expose a permanent refinery id on the combat record.
const Paths = preload("../routes.gd")
const Research = preload("research.gd")
const Income = preload("income.gd")
const Trade = preload("trade.gd")
const Power = preload("power.gd")
const REPLACEMENT := 250
var dirty := true
var known := {}
var freight_tick := -1
var markets := {}


# Keep Haul's berth selection and cargo rules. Detours share the same
# prepared obstacle mask and reachability check as unit movement.
class Shuttle extends Planner:
	var routes: Paths

	func route(origin: Vector2, goal: Vector2) -> Array[Vector2]:
		return routes.route(origin, goal)


	# A layout revision may be on the other side of the map. If berth
	# selection and the path are unchanged, there is no need to run two
	# more searches from the moving truck back to its endpoints.
	func retain(rig: Dictionary, deposits: Array) -> bool:
		if not rig.path or rig.ore not in deposits:
			return false
		var nearest: Vector2 = deposits.front()
		for p in deposits:
			if Terrain.distance(rig.home, p) < Terrain.distance(rig.home, nearest):
				nearest = p
		if rig.ore != nearest or rig.dock != _dock_side(rig.home, nearest) or rig.mine != _mine_side(nearest, rig.dock):
			return false
		var path := routes.route(rig.dock, rig.mine)
		path.push_front(rig.dock)
		if path != rig.path or not routes.valid_path(rig.pos, rig.leg):
			return false
		_pickups[rig.home] = rig.mine
		return true


func _sync(t: Dictionary) -> void:
	for key in ["pos", "angle", "state", "progress", "cargo", "dock", "ore", "mine"]:
		t[key] = t.rig[key]


func discover(g) -> void:
	for side in g.sides:
		if known.get(side.id) == side.intel.revision:
			continue
		known[side.id] = side.intel.revision
		var seen := []
		for p in Terrain.ORE:
			if side.intel.known(p):
				seen.append(p)
		if seen != side.deposits:
			side.deposits = seen
			dirty = true


# A replacement should be able to leave its dock and reach the mine.
# Use firing range, including the blind spot of an indirect weapon. The
# message discloses no hidden enemy position or identity.
func _danger(g, owner: String, path: Array) -> bool:
	if g.phase != "combat":
		return false
	var threats: Array = g.shooters
	var aircraft: Array = g.enemy(owner).aircraft
	if aircraft:
		threats = threats + aircraft.filter(func(u):
			return u.range and u.arms and u.flight == "flying" and not u.retreating)
	for u in threats:
		if "ground" not in u.get("stats", u).aims or g.weapon_owner(u) == owner or u.hp <= 0 or u.get("refitting", false) or not u.get("working", true):
			continue
		var stats: Dictionary = u.get("stats", u)
		var reach: float = stats.range
		if u.get("inside", 0):
			var bunker: Dictionary = g.find(u.inside)
			if not bunker.get("working", false):
				continue
			reach += bunker.stats.bonus
		var center: Vector2 = u.pos * Terrain.GROUND
		var minimum: float = stats.get("minimum", 0)
		for i in range(1, path.size()):
			var a: Vector2 = path[i - 1] * Terrain.GROUND
			var b: Vector2 = path[i] * Terrain.GROUND
			var closest := Geometry2D.get_closest_point_to_segment(center, a, b)
			if center.distance_to(closest) <= reach and maxf(center.distance_to(a), center.distance_to(b)) >= minimum:
				return true
	return false


func plan(g) -> void:
	dirty = false
	var planners := {}
	var loads := {}
	var replacements := []
	for b in g.structures:
		if b.ready and b.jobs.has("trade"):
			if b.replacements:
				replacements.append(b)
			else:
				Trade.provision(g, b)
		if not b.ready or not b.jobs.has("truck"):
			continue
		var side = g.side(b.owner)
		if b.lost and (not b.working or side.credits < REPLACEMENT):
			b.wait = "Need 250 credits for a truck"
			b.why = Power.reason(b, side)
			continue
		if not planners.has(b.owner):
			var obstacles := Paths.obstacles(g, b.owner)
			var shuttle := Shuttle.new(obstacles)
			shuttle.routes = g.planner(b.owner, Planner.RADIUS)
			planners[b.owner] = [shuttle, obstacles]
		var pair: Array = planners[b.owner]
		_deposits.clear()
		for p in side.deposits:
			if loads.get(p, 0) < 2:
				_deposits.append(p)
		var t: Dictionary = g.find(b.truck)
		var rig: Dictionary = t.rig if t else _new_truck(b.pos)
		var free := _clear_site(rig.pos, pair[0], pair[1])
		if free != rig.pos:
			rig.pos = free
			rig.path = []
		if not pair[0].retain(rig, _deposits):
			_assign(rig, pair[0], b.radius)
		if b.lost:
			if not rig.path or _danger(g, b.owner, rig.path):
				b.wait = "Truck replacement held: route under fire" if rig.path else "No open route to ore"
				b.why = Power.reason(b, side)
				pair[0]._pickups.erase(b.pos)
				continue
			# A lost truck may spend the standing order reserve to restart ore income.
			side.credits -= REPLACEMENT
			b.lost = false
		if not t:
			t = {"kind": "truck", "home": b.id, "rig": rig, "hp": 150,
				"max_hp": 150, "radius": Planner.RADIUS, "armor": "light", "slow": 0.0}
			Research.vehicle(side, t, 150)
			g.register(side, t, g.trucks, side.trucks)
			b.truck = t.id
		t.level = b.level
		_sync(t)
		if t.ore != NONE:
			loads[t.ore] = loads.get(t.ore, 0) + 1
		b.wait = ""
		if t.state == "idle":
			b.wait = "Scout another ore field"
		elif t.state == "blocked":
			b.wait = "Truck route blocked"
		b.why = Power.reason(b, side)
	# One road search can spend the tick's budget even if the road is
	# under fire. Rotate first choice on the once-a-second retry pulse.
	for i in replacements.size():
		Trade.provision(g, replacements[(floori(g.tick / 60.0) + i) % replacements.size()])
	for side in g.sides:
		g.index_field(side)


func advance(g) -> void:
	discover(g)
	if dirty:
		plan(g)
	for t in g.trucks:
		if t.kind == "freight":
			Trade.step(g, t)
			continue
		var b: Dictionary = g.find(t.home)
		if not b.working:
			continue
		var rig: Dictionary = t.rig
		match rig.state:
			"outbound", "returning":
				_drive(rig, g.TICK * (0.6 if t.slow > 0 else 1.0))
				g.side(t.owner).field.moved(t.pos, rig.pos)
			"loading":
				rig.angle = rotate_toward(rig.angle, _bearing(rig.pos, rig.ore), g.TICK * 4.6)
				rig.work += 1
				rig.progress = float(rig.work) / LOAD
				rig.cargo = rig.progress
				if rig.work == LOAD:
					var back: Array = rig.path.slice(0, -1)
					back.reverse()
					_depart(rig, back)
			"unloading":
				rig.angle = rotate_toward(rig.angle, dock_heading(rig), g.TICK * 4.6)
				rig.work += 1
				rig.progress = float(rig.work - LOAD) / UNLOAD
				rig.cargo = 1.0 - smoothstep(0.22, 0.80, rig.progress)
				if rig.work == LOAD + UNLOAD:
					Income.pay(g, g.side(t.owner), "delivery", b.stats.load, b.stats.alloy,
							{"home": b.id, "id": t.id, "pos": rig.dock})
					rig.work = 0
					rig.cargo = 0.0
					rig.deliveries += 1
					_depart(rig, rig.path.slice(1))
		t.slow = maxf(0.0, t.slow - g.TICK)
		_sync(t)
