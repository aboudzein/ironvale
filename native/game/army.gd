extends RefCounted
## Friendly vehicles use the same ground metric and detours as Vanguard.
## They defend the HQ against the enemy column in combat, and move in either phase.
const Sides = preload("res://game/factions/sides.gd")
const Terrain = preload("res://game/terrain.gd")
const Targets = preload("res://game/spatial/targets.gd")
const Routes = preload("res://game/navigation.gd")
const IDLE := Vector2(-1, -1)
const SPACING := 100.0
const MAX_LEVEL := 3
const REFIT_SECONDS := [4, 6]
const TYPES := {
	"scout": {"speed": 300.0, "sight": 760.0, "range": 225.0, "damage": 10, "interval": 0.5, "splash": 0.0},
	"tank": {"speed": 185.0, "sight": 500.0, "range": 310.0, "damage": 38, "interval": 0.8, "splash": 0.0},
	"siege": {"speed": 112.0, "sight": 580.0, "range": 450.0, "damage": 92, "interval": 1.9, "splash": 120.0},
}

var units: Array[Dictionary] = []
var foreign_sites: Array = []
var _claimed: Array


func _init(claimed: Array = []) -> void:
	_claimed = claimed


func _covers_supply(pos: Vector2) -> bool:
	for i in Terrain.SUPPLIES.size():
		if i not in _claimed and Terrain.distance(pos, Terrain.SUPPLIES[i]) < 78.0:
			return true
	return false


# Vanguard owns -1. The column targets HQ, so player vehicles keep their
# production order and a stable ID for the lifetime of the skirmish.
func get_unit(id: int) -> Dictionary:
	if id > -2 or id < -1 - units.size():
		return {}
	return units[-2 - id]


static func stats(kind: String, level: int) -> Dictionary:
	if not TYPES.has(kind) or level < 1 or level > MAX_LEVEL:
		return {}
	var result: Dictionary = TYPES[kind].duplicate()
	# Scale the base specification each time so rounding and reloads don't stack.
	result.damage = roundi(result.damage * (1.0 + 0.30 * (level - 1)))
	result.range *= 1.0 + 0.10 * (level - 1)
	return result


static func _make(kind: String, index: int, pos: Vector2, angle: float, level := 1) -> Dictionary:
	var unit := stats(kind, level)
	unit.merge({
		"id": -2 - index, "kind": kind, "pos": pos, "angle": angle, "cooldown": 0.0,
		"moving": false, "path": [], "destination": IDLE,
		"level": level, "refitting": false, "refit_progress": 0.0,
	})
	return unit


func obstructs(pos: Vector2, radius: float) -> bool:
	for unit in units:
		if Terrain.distance(unit.pos, pos) < radius + Routes.TANK_RADIUS:
			return true
	return false


static func _clear(pos: Vector2, buildings: Array) -> bool:
	if Terrain.blocked(pos, Routes.TANK_RADIUS):
		return false
	for b: Dictionary in buildings:
		if Terrain.distance(pos, b.pos) < b.radius + Routes.TANK_RADIUS:
			return false
	return true


func spawn(kind: String, site: Vector2, buildings: Array, tank: Vector2, events: Array) -> bool:
	if not TYPES.has(kind) or not Terrain.inside(site):
		return false
	if not foreign_sites.is_empty():
		buildings = buildings + foreign_sites
	var planner := Routes.new(buildings, Routes.TANK_RADIUS)
	# Try the apron first, then both sides of the factory. A blocked exit
	# keeps the completed vehicle in the queue instead of teleporting it.
	for i in 30:
		var turn := ceili(i / 2.0) * (-1 if i % 2 else 1)
		var heading := PI * 0.5 + 0.47 + turn * TAU / 30.0
		var pos := site + Vector2.from_angle(heading) * 161.0 / Terrain.GROUND
		if Terrain.distance(pos, tank) < 92 or not _clear(pos, buildings):
			continue
		if obstructs(pos, 52.0) or _covers_supply(pos):
			continue
		var reserved := false
		for unit in units:
			if unit.moving and Terrain.distance(unit.destination, pos) < 92:
				reserved = true
				break
		if reserved:
			continue
		# In a dense neighborhood a clear parking spot can be a landlocked pocket.
		# Roll out only on a side connected to the rest of the battlefield.
		if not _has_exit(planner, pos):
			continue
		var vehicle := _make(kind, units.size(), pos, site.angle_to_point(pos))
		if not foreign_sites.is_empty():
			vehicle.owner = Sides.PLAYER
		units.append(vehicle)
		events.append({"type": "trained", "id": vehicle.id, "kind": kind, "pos": pos, "site": site})
		return true
	return false


static func _has_exit(planner: Routes, point: Vector2) -> bool:
	for approach in Terrain.FRONTS:
		if not planner.route(point, approach).is_empty():
			return true
	return false


func order(ids: Array, target: Vector2, buildings: Array, tank := Vector2.INF) -> String:
	if not Terrain.inside(target):
		return "Outside the map"
	var selected := {}
	for id in ids:
		if id is int and not get_unit(id).is_empty():
			selected[id] = true
	if selected.is_empty():
		return "Select a vehicle first"
	var reserved: Array[Vector2] = [tank]
	var group: Array[Dictionary] = []
	for unit in units:
		if selected.has(unit.id):
			if unit.refitting:
				return "Wait for the refit or select ready vehicles"
			group.append(unit)
		else:
			reserved.append(unit.destination if unit.moving else unit.pos)

	# Reserve a formation from the centre out. Space and reachability are
	# checked before changing anyone's orders, including any previous paths.
	var planner := Routes.new(buildings, Routes.TANK_RADIUS)
	var routes := {}
	var rings := ceili(sqrt(float(group.size()))) + 3
	for ring in rings:
		var count := maxi(1, 6 * ring)
		for i in count:
			var direction := Vector2.from_angle(TAU * i / count)
			var point := target + direction * (SPACING * ring) / Terrain.GROUND
			if not _available(point, reserved):
				continue
			var path := planner.route(group[0].pos, point)
			if path.is_empty():
				continue
			routes[group[0].id] = path
			group.pop_front()
			if group.is_empty():
				for id in routes:
					_follow(get_unit(id), routes[id])
				return ""
	return "No room for this formation. Try open ground."


static func _available(pos: Vector2, reserved: Array[Vector2]) -> bool:
	for point in reserved:
		if Terrain.distance(pos, point) < 92.0:
			return false
	return true


static func _follow(unit: Dictionary, path: Array) -> void:
	unit.path = path
	unit.moving = not path.is_empty()
	unit.destination = path.back() if unit.moving else IDLE


func reroute(buildings: Array) -> void:
	var planner := Routes.new(buildings, Routes.TANK_RADIUS)
	for unit in units:
		if unit.moving:
			_follow(unit, planner.route(unit.pos, unit.destination))


func begin_refit(unit: Dictionary, events: Array) -> void:
	_follow(unit, [])
	unit.refitting = true
	unit.refit_progress = 0.0
	events.append({"type": "refit", "id": unit.id, "kind": unit.kind, "pos": unit.pos, "level": unit.level + 1})


static func _advance_refit(unit: Dictionary, dt: float, events: Array) -> void:
	unit.refit_progress += dt / REFIT_SECONDS[unit.level - 1]
	if unit.refit_progress < 1.0 - 1e-10:
		return
	unit.refitting = false
	unit.refit_progress = 0.0
	unit.level += 1
	unit.merge(stats(unit.kind, unit.level), true)
	events.append({"type": "refitted", "id": unit.id, "kind": unit.kind, "pos": unit.pos, "level": unit.level})


func step(dt: float, combat: bool, enemies: Array, events: Array, priority := {}) -> void:
	var targets := Targets.new(enemies) if combat else null
	for unit in units:
		unit.cooldown = maxf(0.0, unit.cooldown - dt)
		if unit.refitting:
			_advance_refit(unit, dt, events)
			continue
		if unit.moving:
			Routes.advance(unit, unit.path, dt * unit.speed)
			if unit.path.is_empty():
				unit.moving = false
				unit.destination = IDLE
		if not combat or unit.cooldown > 1e-10:
			continue
		if not priority.is_empty() and Terrain.distance(unit.pos, priority.pos) <= unit.range:
			continue
		var enemy := targets.first(unit.pos, unit.range)
		if not enemy.is_empty():
			_fire(unit, enemy, targets, events)


static func _fire(unit: Dictionary, target: Dictionary, targets: Targets, events: Array) -> void:
	unit.cooldown = unit.interval
	target.hp -= unit.damage
	if unit.splash > 0:
		for other: Dictionary in targets.candidates(target.pos, unit.splash):
			if not is_same(target, other) and Terrain.distance(target.pos, other.pos) <= unit.splash:
				other.hp -= roundi(unit.damage * 0.5)
	events.append({"type": "shot", "kind": "tank", "site": unit.id, "from": unit.pos, "to": target.pos})


# Only save player state. The new mission derives IDs, stats and paths again.
func snapshot() -> Array:
	var records := []
	for unit in units:
		var record := {
			"kind": unit.kind, "level": unit.level, "pos": unit.pos, "angle": unit.angle,
			"destination": unit.destination, "cooldown": unit.cooldown, "path": unit.path.duplicate(),
		}
		# Presence means paid and in progress, even on the initial tick at 0%.
		if unit.refitting:
			record.refit_progress = unit.refit_progress
		records.append(record)
	return records


func restore(data: Array, buildings: Array) -> bool:
	var planner := Routes.new(buildings, Routes.TANK_RADIUS)
	var restored: Array[Dictionary] = []
	for item in data:
		if not item is Dictionary or not item.get("kind") is String or not TYPES.has(item.kind):
			return false
		if not item.get("pos") is Vector2 or not _clear(item.pos, buildings):
			return false
		if not item.get("angle") is float or not is_finite(item.angle):
			return false
		if not item.get("cooldown") is float or not is_finite(item.cooldown):
			return false
		if item.cooldown < 0 or item.cooldown > TYPES[item.kind].interval:
			return false
		if not item.get("destination") is Vector2:
			return false
		# Cities saved before vehicle refits contain only Mk 1 units.
		var level: Variant = item.get("level", 1)
		if not level is int or level < 1 or level > MAX_LEVEL:
			return false
		var unit := _make(item.kind, restored.size(), item.pos, item.angle, level)
		if not foreign_sites.is_empty():
			unit.owner = Sides.PLAYER
		unit.cooldown = item.cooldown
		if item.has("path"):
			if not item.path is Array or item.path.size() > 4096 or item.path.is_empty() != (item.destination == IDLE):
				return false
			if not item.path.is_empty() and (item.path.back() != item.destination or not planner.valid_path(item.pos, item.path)):
				return false
		if item.has("refit_progress"):
			if level == MAX_LEVEL or item.destination != IDLE:
				return false
			if not item.refit_progress is float or not is_finite(item.refit_progress) or item.refit_progress < 0.0 or item.refit_progress >= 1.0:
				return false
			unit.refitting = true
			unit.refit_progress = item.refit_progress
		elif item.destination != IDLE:
			if not Terrain.inside(item.destination):
				return false
			_follow(unit, item.path.duplicate() if item.has("path") else planner.route(unit.pos, item.destination))
		restored.append(unit)
	units = restored
	return true
