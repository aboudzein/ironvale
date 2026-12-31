extends "res://game/navigation.gd"
## Each truck shuttles along a reversible route between two working positions.
## All radial offsets use ground distance, including on imported maps.
const RADIUS := 30.0
const MINE_RADIUS := 96.0
const DOCK_OFFSET := 42.0
const SAMPLES := 16
const NEW_TRUCK := Vector2(-1, -1)

var _docks: Dictionary[Vector2, float] = {}
var _pickups: Dictionary[Vector2, Vector2] = {}


func _init(buildings: Array) -> void:
	super(buildings, RADIUS)
	for b: Dictionary in buildings:
		_docks[b.pos] = b.radius + DOCK_OFFSET


func open(pos: Vector2) -> bool:
	return _open(pos)


func plan(home: Vector2, deposits: Array, origin := NEW_TRUCK) -> Dictionary:
	_pickups.erase(home)
	if not _docks.has(home) or (origin != NEW_TRUCK and not open(origin)):
		return {}
	var nearby := deposits.duplicate()
	nearby.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return Terrain.distance(home, a) < Terrain.distance(home, b))
	for ore: Vector2 in nearby:
		var dock := _dock_side(home, ore)
		# Most routes are clear, with no need to prepare the grid.
		var mine := _mine_side(ore, dock)
		var result := _connect(ore, dock, mine, origin)
		if not result.is_empty():
			_pickups[home] = mine
			return result
		# A wall can split the rim of a site into disconnected approaches.
		var faces := _approaches(ore, mine)
		for berth in _approaches(home, dock):
			for face in faces:
				if berth == dock and face == mine:
					continue
				result = _connect(ore, berth, face, origin)
				if not result.is_empty():
					_pickups[home] = face
					return result
	return {}


func _dock_side(home: Vector2, ore: Vector2) -> Vector2:
	# Put the unloading bay on the foreground side of the refinery. Approach
	# close seams tangentially so the two machines have room to manoeuvre.
	var delta := (ore - home) * Terrain.GROUND
	var radius := _docks[home]
	var clearance := radius - DOCK_OFFSET + RADIUS + 2.0
	var turn := acos(clearance / radius) + acos(minf(1.0, clearance / delta.length()))
	turn = minf(turn, PI * 0.5)
	if delta.x < 0:
		turn = -turn
	return home + delta.normalized().rotated(turn) * radius / Terrain.GROUND


# Refineries plan in layout order. Spread loading positions around a shared
# seam when possible, allowing reuse if every clear face is occupied.
func _mine_side(ore: Vector2, dock: Vector2) -> Vector2:
	var rim := ((dock - ore) * Terrain.GROUND).normalized() * MINE_RADIUS
	for step in [0, 1, -1, 2, -2, 3, -3, 4]:
		var point := ore + rim.rotated(step * PI / 4.0) / Terrain.GROUND
		if not open(point):
			continue
		var clear := true
		for pickup in _pickups.values():
			if Terrain.distance(point, pickup) < 2.0 * RADIUS + 8.0:
				clear = false
				break
		if clear:
			return point
	return ore + rim / Terrain.GROUND


# One endpoint per connected arc avoids repeating an unreachable grid search
# for every free point around the same deposit. Prefer the original bearing.
func _approaches(center: Vector2, preferred: Vector2) -> Array[Vector2]:
	var rim := (preferred - center) * Terrain.GROUND
	var points: Array[Vector2] = []
	var first := -1
	for i in SAMPLES:
		var point := preferred if i == 0 else center + rim.rotated(TAU * i / SAMPLES) / Terrain.GROUND
		points.append(point if open(point) else NEW_TRUCK)
		if points[i] == NEW_TRUCK:
			first = i
	var options: Array[Vector2] = []
	var best := NEW_TRUCK
	var previous := NEW_TRUCK
	for i in SAMPLES + 1:
		var point := points[(first + 1 + i) % SAMPLES] if i < SAMPLES else NEW_TRUCK
		if previous != NEW_TRUCK and (point == NEW_TRUCK or not _visible(previous, point)):
			options.append(best)
			best = NEW_TRUCK
		if point != NEW_TRUCK and (best == NEW_TRUCK or Terrain.distance(point, preferred) < Terrain.distance(best, preferred)):
			best = point
		previous = point
	options.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return Terrain.distance(a, preferred) < Terrain.distance(b, preferred))
	return options


func _connect(ore: Vector2, dock: Vector2, mine: Vector2, origin: Vector2) -> Dictionary:
	var path := route(dock, mine)
	if path.is_empty():
		return {}
	var to_mine: Array[Vector2] = []
	var to_dock: Array[Vector2] = []
	if origin == NEW_TRUCK or origin == dock:
		to_mine = path.duplicate()
	else:
		to_dock = route(origin, dock)
		if to_dock.is_empty():
			return {}
		if origin != mine:
			to_mine = route(origin, mine)
			if to_mine.is_empty():
				return {}
	path.push_front(dock)
	return {"ore": ore, "dock": dock, "mine": mine, "path": path, "to_mine": to_mine, "to_dock": to_dock}
