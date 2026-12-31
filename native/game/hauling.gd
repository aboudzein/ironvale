extends RefCounted
## One independent ore shuttle per refinery. Trips use mission ticks, including
## during combat. Planning happens only on construction or new discoveries.
const Sides = preload("res://game/factions/sides.gd")
const Terrain = preload("res://game/terrain.gd")
const Routes = preload("res://game/navigation.gd")
const Planner = preload("res://game/haul_routes.gd")
const NONE := Planner.NEW_TRUCK
const LOAD := 174
const UNLOAD := 108
const SPEED := 73.0
const REWARDS := [[55, 2], [75, 3], [100, 4]]

var trucks: Dictionary[Vector2, Dictionary] = {}
var totals := {"deliveries": 0, "credits": 0, "alloy": 0}
var revision := 0
var _sight := -1
var _deposits: Array[Vector2] = []


func reward(level: int) -> Dictionary:
	var amounts: Array = REWARDS[level - 1]
	return {"credits": amounts[0], "alloy": amounts[1]}


func _discover(intel) -> bool:
	_sight = intel.revision
	var seen: Array[Vector2] = []
	for ore in Terrain.ORE:
		if intel.known(ore):
			seen.append(ore)
	if _deposits == seen:
		return false
	_deposits = seen
	return true


func _new_truck(home: Vector2) -> Dictionary:
	return {
		"home": home, "pos": NONE, "level": 1, "angle": 0.0, "deliveries": 0,
		"ore": NONE, "dock": NONE, "mine": NONE, "path": [], "leg": [], "length": 0.0,
		"state": "idle", "work": 0, "progress": 0.0, "cargo": 0.0,
	}


func rebuild(buildings: Array, intel) -> void:
	_discover(intel)
	var planner := Planner.new(buildings)
	var fleet: Dictionary[Vector2, Dictionary] = {}
	for b: Dictionary in buildings:
		if b.sprite != "refinery" or not Sides.local(b):
			continue
		var t: Dictionary = trucks[b.pos] if trucks.has(b.pos) else _new_truck(b.pos)
		t.level = b.level
		var free := _clear_site(t.pos, planner, buildings)
		if free != t.pos:
			t.pos = free
			t.path = []
		_assign(t, planner, b.radius)
		fleet[b.pos] = t
	trucks = fleet
	revision += 1


# Trucks yield to construction. If a footprint covers a truck, move it to
# the nearest free edge of that footprint without losing or cashing its load.
func _clear_site(pos: Vector2, planner: Planner, buildings: Array) -> Vector2:
	if pos == NONE or planner.open(pos):
		return pos
	for b: Dictionary in buildings:
		var delta: Vector2 = (pos - b.pos) * Terrain.GROUND
		if delta.length() < b.radius + Planner.RADIUS:
			return _park(b.pos, b.radius, planner, delta.angle())
	return NONE


func _park(home: Vector2, radius: float, planner: Planner, angle := PI * 0.5) -> Vector2:
	for i in 16:
		var turn := ceilf(i * 0.5) * (1 if i % 2 else -1) * TAU / 16
		var at := home + Vector2.from_angle(angle + turn) * (radius + Planner.DOCK_OFFSET) / Terrain.GROUND
		if planner.open(at):
			return at
	return NONE


func _assign(t: Dictionary, planner: Planner, radius: float) -> void:
	var route := planner.plan(t.home, _deposits, t.pos)
	if route.is_empty():
		if t.pos == NONE:
			t.pos = _park(t.home, radius, planner)
		t.state = "idle" if _deposits.is_empty() else "blocked"
		t.ore = NONE
		t.dock = NONE
		t.mine = NONE
		t.path = []
		t.leg = []
		t.length = 0.0
		t.progress = 0.0
		return
	if route.path == t.path and route.ore == t.ore and planner.valid_path(t.pos, t.leg):
		return
	for key in ["ore", "dock", "mine", "path"]:
		t[key] = route[key]
	if t.pos == NONE:
		t.pos = t.dock
		t.angle = _bearing(t.dock, t.path[1])
	_depart(t, route.to_dock if t.work >= LOAD else route.to_mine)


func _bearing(a: Vector2, b: Vector2) -> float:
	return ((b - a) * Terrain.GROUND).angle()


func _depart(t: Dictionary, waypoints: Array) -> void:
	t.state = "returning" if t.work >= LOAD else "outbound"
	t.leg = waypoints
	t.length = Routes.length_from(t.pos, t.leg)
	t.progress = 0.0
	if t.leg.is_empty():
		_arrive(t)


func _arrive(t: Dictionary) -> void:
	t.state = "unloading" if t.work >= LOAD else "loading"
	t.progress = float(t.work - LOAD) / UNLOAD if t.work >= LOAD else float(t.work) / LOAD


## Ease the steering into the receiving bay. Its grate sits alongside
## the plant so a short shuttle can reverse without spinning on the spot.
static func dock_heading(t: Dictionary) -> float:
	var road: float = ((t.path[1] - t.dock) * Terrain.GROUND).angle()
	var away: float = ((t.dock - t.home) * Terrain.GROUND).angle()
	return rotate_toward(road, away, 0.67)


func _drive(t: Dictionary, dt: float) -> void:
	# On a short haul the loader reverses into the receiving bay, keeping its
	# cutter forward. On long runs drive nose-first until the last approach.
	var reverse: bool = t.state == "returning" and t.length * (1.0 - t.progress) < 245.0
	var heading := _bearing(t.pos, t.leg[0]) + (PI if reverse else 0.0)
	if reverse and t.leg.size() == 1:
		heading = lerp_angle(heading, dock_heading(t), 1.0 - smoothstep(0.0, 65.0, Terrain.distance(t.pos, t.dock)))
	var facing := rotate_toward(t.angle, heading, dt * 4.6)
	var speed := SPEED * (0.90 if t.state == "returning" else 1.0)
	var stride := speed * dt * clampf(1.0 - absf(angle_difference(facing, heading)) / 1.6, 0.0, 1.0)
	Routes.advance(t, t.leg, stride)
	t.angle = facing
	t.progress = minf(1.0, t.progress + stride / maxf(t.length, 0.001))
	if t.leg.is_empty():
		_arrive(t)


func refresh(buildings: Array, intel) -> void:
	if _sight != intel.revision and _discover(intel):
		rebuild(buildings, intel)


func step(g, dt: float) -> void:
	if _sight != g.intel.revision:
		refresh(g.player_obstacles(), g.intel)
	for home in trucks:
		var t := trucks[home]
		match t.state:
			"outbound", "returning":
				_drive(t, dt)
			"loading":
				t.angle = rotate_toward(t.angle, _bearing(t.pos, t.ore), dt * 4.6)
				t.work += 1
				t.progress = float(t.work) / LOAD
				t.cargo = t.progress
				if t.work == LOAD:
					var back: Array = t.path.slice(0, -1)
					back.reverse()
					_depart(t, back)
			"unloading":
				t.angle = rotate_toward(t.angle, dock_heading(t), dt * 4.6)
				t.work += 1
				t.progress = float(t.work - LOAD) / UNLOAD
				t.cargo = 1.0 - smoothstep(0.22, 0.80, t.progress)
				if t.work == LOAD + UNLOAD:
					_deliver(g, t)


func _deliver(g, t: Dictionary) -> void:
	var payment := reward(t.level)
	g.credits += payment.credits
	g.industry.alloy += payment.alloy
	totals.credits += payment.credits
	totals.alloy += payment.alloy
	totals.deliveries += 1
	t.deliveries += 1
	g.events.append({"type": "delivery", "pos": t.dock, "home": t.home,
		"amount": payment.credits, "alloy": payment.alloy})
	t.work = 0
	t.cargo = 0.0
	_depart(t, t.path.slice(1))


func snapshot() -> Dictionary:
	var records := {}
	for home in trucks:
		var t := trucks[home]
		records[home] = {
			"pos": t.pos, "angle": t.angle, "work": t.work, "deliveries": t.deliveries,
			"state": t.state, "leg": t.leg.duplicate(), "length": t.length, "progress": t.progress,
		}
	return {"totals": totals.duplicate(), "trucks": records}


func restore(data: Variant, buildings: Array, intel) -> bool:
	if not data is Dictionary or not data.get("trucks") is Dictionary or not data.get("totals") is Dictionary:
		return false
	for key in totals:
		var value: Variant = data.totals.get(key)
		if not value is int or value < 0 or value > 2147483647:
			return false
		totals[key] = value
	_discover(intel)
	trucks.clear()
	var planner := Planner.new(buildings)
	var active_deliveries := 0
	for b: Dictionary in buildings:
		if b.sprite != "refinery" or not Sides.local(b):
			continue
		var t := _new_truck(b.pos)
		t.level = b.level
		if not _restore_truck(t, data.trucks.get(b.pos), planner, b.radius):
			return false
		trucks[b.pos] = t
		active_deliveries += t.deliveries
	revision += 1
	return data.trucks.size() == trucks.size() and active_deliveries <= totals.deliveries


func _restore_truck(t: Dictionary, row: Variant, planner: Planner, radius: float) -> bool:
	if not row is Dictionary or not row.get("pos") is Vector2 or not row.get("state") is String:
		return false
	if row.pos != NONE and not planner.open(row.pos):
		return false
	if not row.get("work") is int or row.work < 0 or row.work >= LOAD + UNLOAD:
		return false
	if not row.get("deliveries") is int or row.deliveries < 0 or row.deliveries > totals.deliveries:
		return false
	for key in ["angle", "progress", "length"]:
		if not row.get(key) is float or not is_finite(row[key]):
			return false
	if row.progress < 0 or row.progress > 1 or row.length < 0 or not row.get("leg") is Array or row.leg.size() > 2048:
		return false
	t.pos = row.pos
	t.work = row.work
	t.deliveries = row.deliveries
	t.cargo = float(t.work) / LOAD if t.work < LOAD else 1.0 - smoothstep(0.22, 0.80, float(t.work - LOAD) / UNLOAD)
	_assign(t, planner, radius)
	# Rebuild the endpoints from authored ore and current buildings. Retain
	# only a checked remainder of a detour so saving cannot redirect a truck.
	if t.state != row.state or t.pos != row.pos:
		return false
	if t.state in ["outbound", "returning"]:
		var goal: Vector2 = t.dock if t.state == "returning" else t.mine
		if row.leg.is_empty() or row.leg.back() != goal or not planner.valid_path(t.pos, row.leg):
			return false
		t.leg.assign(row.leg)
	elif not row.leg.is_empty() or row.progress != t.progress:
		return false
	t.angle = row.angle
	t.length = row.length
	t.progress = row.progress
	return true
