extends RefCounted
## A grid guides long detours. Start, end and all movement stay in world space.

const Terrain = preload("res://game/terrain.gd")
const Spacing = preload("res://game/spatial/spacing.gd")
const TANK_RADIUS := 40.0
const UNIT_RADIUS := 28.0
const CELL := Vector2(32.0, 32.0 * Terrain.ASPECT)
const INVALID := Vector2i(-1, -1)

# Cache the static obstacle cells once per vehicle radius. Each planning pass
# gets its own building mask so a rejected placement never changes live routes.
static var _land: Dictionary = {}
static var _revision := -1
var _bounds := Rect2i(Vector2i.ZERO, Vector2i((Terrain.WORLD / CELL).ceil()))
var _grid: AStarGrid2D
var _obstacles: Array[Vector3] = []
var _radius: float
var _sea := false


func _init(buildings: Array, radius: float) -> void:
	_radius = radius
	for b: Dictionary in buildings:
		_obstacles.append(Vector3(b.pos.x, b.pos.y, b.radius + radius))


func _prepare_grid() -> void:
	_grid = AStarGrid2D.new()
	_grid.region = _bounds
	_grid.cell_size = CELL
	_grid.offset = CELL * 0.5
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	if _revision != Terrain.revision:
		_land.clear()
		_revision = Terrain.revision
	var key := -_radius if _sea else _radius
	if not _land.has(key):
		var solid: Array[Vector2i] = []
		for y in _bounds.size.y:
			for x in _bounds.size.x:
				var id := Vector2i(x, y)
				if _terrain_blocked(_grid.get_point_position(id), _radius + 5.0):
					solid.append(id)
		_land[key] = solid
	for id: Vector2i in _land[key]:
		_grid.set_point_solid(id)
	for b in _obstacles:
		var center := Vector2(b.x, b.y)
		var pad := Vector2(b.z + 5.0, (b.z + 5.0) * Terrain.ASPECT)
		var lo := Vector2i((center - pad) / CELL).max(Vector2i.ZERO)
		var hi := Vector2i((center + pad) / CELL).min(_bounds.size - Vector2i.ONE)
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var id := Vector2i(x, y)
				if Terrain.distance(_grid.get_point_position(id), center) < b.z + 5.0:
					_grid.set_point_solid(id)


func _terrain_blocked(p: Vector2, radius: float) -> bool:
	return not Terrain.afloat(p, radius) if _sea else Terrain.blocked(p, radius)


func _open(p: Vector2) -> bool:
	if _terrain_blocked(p, _radius):
		return false
	for b in _obstacles:
		if Terrain.distance(p, Vector2(b.x, b.y)) < b.z:
			return false
	return true


# Saved routes keep their exact waypoints. Validate the swept segments too,
# since clear endpoints alone could cut through a factory or a lake.
func valid_path(origin: Vector2, path: Array) -> bool:
	if not _open(origin):
		return false
	for point in path:
		if not point is Vector2 or not _open(point) or not _visible(origin, point):
			return false
		origin = point
	return true


func _visible(a: Vector2, b: Vector2) -> bool:
	var start := a * Terrain.GROUND
	var end := b * Terrain.GROUND
	for obstacle in _obstacles:
		var center := Vector2(obstacle.x, obstacle.y) * Terrain.GROUND
		var closest := Geometry2D.get_closest_point_to_segment(center, start, end)
		if center.distance_to(closest) < obstacle.z:
			return false
	var samples := ceili(start.distance_to(end) / 8.0)
	for i in range(1, samples):
		if _terrain_blocked(a.lerp(b, float(i) / samples), _radius + 0.5):
			return false
	return true


func _anchor(p: Vector2) -> Vector2i:
	var cell := Vector2i(p / CELL)
	var best := INVALID
	var shortest := INF
	for y in range(cell.y - 2, cell.y + 3):
		for x in range(cell.x - 2, cell.x + 3):
			var id := Vector2i(x, y)
			if not _bounds.has_point(id) or _grid.is_point_solid(id):
				continue
			var candidate := _grid.get_point_position(id)
			var length := Terrain.distance(p, candidate)
			if length < shortest and _visible(p, candidate):
				shortest = length
				best = id
	return best


func route(origin: Vector2, goal: Vector2) -> Array[Vector2]:
	if not _open(origin) or not _open(goal):
		return []
	if _visible(origin, goal):
		return [goal]
	if _grid == null:
		_prepare_grid()
	var first := _anchor(origin)
	var last := _anchor(goal)
	if first == INVALID or last == INVALID:
		return []
	var raw := _grid.get_point_path(first, last)
	if raw.is_empty():
		return []
	raw.append(goal)

	# Exponential probes followed by bisection skip whole straight runs.
	var path: Array[Vector2] = []
	var cursor := 0
	while cursor < raw.size():
		if not _visible(origin, raw[cursor]):
			return []
		var end := cursor
		var limit := raw.size()
		var skip := 1
		while cursor + skip < limit:
			if not _visible(origin, raw[cursor + skip]):
				limit = cursor + skip
				break
			end = cursor + skip
			skip *= 2
		while limit - end > 1:
			var mid := (end + limit) >> 1
			if _visible(origin, raw[mid]):
				end = mid
			else:
				limit = mid
		origin = raw[end]
		path.append(origin)
		cursor = end + 1
	return path


static func length_from(origin: Vector2, path: Array) -> float:
	var total := 0.0
	for p: Vector2 in path:
		total += Terrain.distance(origin, p)
		origin = p
	return total


static func advance(unit: Dictionary, path: Array, travel: float) -> void:
	while not path.is_empty() and travel > 0.0:
		var end: Vector2 = path[0]
		var origin: Vector2 = unit.pos
		var length := Terrain.distance(origin, end)
		if length > 0.0:
			unit.angle = origin.angle_to_point(end)
		if travel < length:
			unit.pos = origin.lerp(end, travel / length)
			return
		unit.pos = end
		path.pop_front()
		travel -= length


static func march(enemies: Array, dt: float) -> void:
	# Nearest to the breach has right of way. A shooter keeps its place
	# in the column until its finite attack finishes, even in a narrow pass.
	enemies.sort_custom(_closer)
	var grid := Spacing.new(enemies, dt) if enemies.size() >= Spacing.MIN_SIZE else null
	for i in enemies.size():
		var unit: Dictionary = enemies[i]
		var stride: float = unit.speed * dt * (0.6 if unit.slow > 0 else 1.0)
		unit.slow = maxf(0.0, unit.slow - dt)
		if unit.get("action", "advance") == "advance":
			if i > 0 and stride > 0.0:
				stride = grid.limit(unit, stride) if grid else Spacing.limit_group(unit, stride, enemies, i)
			advance(unit, unit.path, stride)
			unit.distance -= stride
		if grid:
			grid.insert(unit)


static func _closer(a: Dictionary, b: Dictionary) -> bool:
	return a.distance < b.distance or (a.distance == b.distance and a.id < b.id)
