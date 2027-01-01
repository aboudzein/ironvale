extends "res://contracts/map_definition.gd"
## One active battlefield. Landmarks are authored in map space, where a
## ground circle projects to an ellipse. Trees are scenery, never obstacles.
const ORE_RANGE := 225.0
const ORE_BONUS := 55
const SUPPLY_VALUE := 100
const DEFAULT := preload(DEFAULT_PATH)
const BUCKET := 256
const PADDING := 128.0

static var current: Dictionary
static var revision := 0
static var WORLD: Vector2
static var START: Array[Vector2]
static var TANK_START: Vector2
static var FRONTS: Array[Vector2]
static var ORE: Array[Vector2]
static var SUPPLIES: Array[Vector2]
static var GROVES: Array[Vector3]
static var ROCKS: Array[Vector3]
static var CAMPS: Array[Vector2]
static var EDGES: Array[Vector4]
static var LAKES: Array[int]
static var ROADS: Array
static var coastal := false
static var DEPOSITS: Array[Vector2] = []
static var _coast: Coast
static var _columns := 0
static var _shapes: Array[Vector4] = []
static var _buckets: Array = []


static func _static_init() -> void:
	# Fallback for headless simulations and pre-map cities. The app chooses its opening map.
	use_map(decode(DEFAULT.data))


static func use_map(data: Dictionary) -> void:
	if current.get("digest") == data.digest:
		return
	current = data.duplicate()
	current.make_read_only()
	WORLD = data.world
	START = data.start
	TANK_START = data.tank_start
	FRONTS = data.fronts
	ORE = data.ore
	SUPPLIES = data.supplies
	GROVES = data.groves
	ROCKS = data.rocks
	CAMPS = data.camps
	EDGES = data.edges
	LAKES = data.lakes
	ROADS = data.roads
	coastal = data.has("sea")
	_coast = Coast.new(data, GROUND) if coastal else null
	DEPOSITS = data.deposits if coastal else _points([])
	_prepare()
	revision += 1


# Assign each ellipse to only the cells it intersects. Padding covers every
# standard footprint, with a full scan available for larger custom queries.
static func _prepare() -> void:
	_shapes = obstacles(current)
	_columns = ceili(WORLD.x / BUCKET)
	var rows := ceili(WORLD.y / BUCKET)
	_buckets.clear()
	for i in _columns * rows:
		_buckets.append([])
	for shape: Vector4 in _shapes:
		var center := Vector2(shape.x, shape.y)
		var pad := Vector2(shape.z + PADDING, shape.w + PADDING * ASPECT)
		var lo := Vector2i(((center - pad) / BUCKET).floor()).max(Vector2i.ZERO)
		var hi := Vector2i(((center + pad) / BUCKET).floor()).min(Vector2i(_columns - 1, rows - 1))
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				_buckets[y * _columns + x].append(shape)


## Scale the starting view and survey radius gradually on larger maps.
static func regional_scale() -> float:
	return clampf(minf(WORLD.x / 3840.0, WORLD.y / 2560.0), 1.0, 3.0)


static func inside(pos: Vector2) -> bool:
	return pos.is_finite() and pos.x >= 0 and pos.y >= 0 and pos.x <= WORLD.x and pos.y <= WORLD.y


static func blocked(pos: Vector2, radius: float) -> bool:
	if not inside(pos) or pos.x == WORLD.x or pos.y == WORLD.y:
		return true
	if coastal and not _coast.fits(pos, radius, false):
		return true
	var index := floori(pos.x / BUCKET) + _columns * floori(pos.y / BUCKET)
	return intersects(pos, radius, WORLD, _buckets[index] if radius <= PADDING else _shapes)


static func water(pos: Vector2) -> bool:
	return coastal and inside(pos) and _coast.water(pos)


static func afloat(pos: Vector2, radius: float) -> bool:
	if not coastal or not inside(pos) or pos.x == WORLD.x or pos.y == WORLD.y or not _coast.fits(pos, radius, true):
		return false
	var index := floori(pos.x / BUCKET) + _columns * floori(pos.y / BUCKET)
	return not intersects(pos, radius, WORLD, _buckets[index] if radius <= PADDING else _shapes)


static func shore(pos: Vector2) -> Dictionary:
	return _coast.shore(pos) if coastal and inside(pos) else {}


static func ore_bonus(pos: Vector2) -> int:
	for seam: Vector2 in ORE:
		if distance(pos, seam) <= ORE_RANGE:
			return ORE_BONUS
	return 0
