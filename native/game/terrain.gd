extends RefCounted
## One active battlefield. Landmarks are authored in map space, where a
## ground circle projects to an ellipse. Trees are scenery, never obstacles.
const ASPECT := 0.72
const GROUND := Vector2(1.0, 1.0 / ASPECT)
const ORE_RANGE := 225.0
const ORE_BONUS := 55
const SUPPLY_VALUE := 100
const DEFAULT := preload("res://maps/twin-lakes.json")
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
static var _columns := 0
static var _shapes: Array[Vector4] = []
static var _buckets: Array = []


static func _static_init() -> void:
	# Fallback for headless simulations and pre-map cities. The app chooses its opening map.
	use_map(decode(DEFAULT.data))


static func _points(rows: Array) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for pair: Array in rows:
		points.append(Vector2(pair[0], pair[1]))
	points.make_read_only()
	return points


## Decode only the trusted bundled default or a validated map from the catalog.
## Sorted JSON keys and full numeric precision give the same map a stable identity
## across different folder names, whitespace and object property order.
static func decode(raw: Dictionary) -> Dictionary:
	var item := {
		"id": raw.id, "name": raw.name, "api": int(raw.api),
		"digest": JSON.stringify(raw, "", true, true).sha256_text(),
		"world": Vector2(raw.world[0], raw.world[1]),
		"tank_start": Vector2(raw.tank_start[0], raw.tank_start[1]),
	}
	for key in ["starts", "start", "fronts", "ore", "supplies", "camps"]:
		item[key] = _points(raw[key])
	for key in ["groves", "rocks"]:
		var groups: Array[Vector3] = []
		for row: Array in raw[key]:
			groups.append(Vector3(row[0], row[1], row[2]))
		groups.make_read_only()
		item[key] = groups
	var edges: Array[Vector4] = []
	for row: Array in raw.edges:
		edges.append(Vector4(row[0], row[1], row[2], row[3]))
	edges.make_read_only()
	item.edges = edges
	var lakes: Array[int] = []
	for index in raw.lakes:
		lakes.append(int(index))
	lakes.make_read_only()
	item.lakes = lakes
	var roads := []
	for path: Array in raw.roads:
		roads.append(_points(path))
	roads.make_read_only()
	item.roads = roads
	return item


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
	_prepare()
	revision += 1


static func obstacles(data: Dictionary) -> Array[Vector4]:
	var shapes: Array[Vector4] = data.edges.duplicate()
	for p: Vector3 in data.rocks:
		shapes.append(Vector4(p.x, p.y, p.z, p.z * ASPECT))
	for p: Vector2 in data.ore:
		shapes.append(Vector4(p.x, p.y, 62, 45))
	for p: Vector2 in data.camps:
		shapes.append(Vector4(p.x, p.y, 49, 35))
	return shapes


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


static func distance(a: Vector2, b: Vector2) -> float:
	return ((a - b) * GROUND).length()


static func intersects(pos: Vector2, radius: float, bounds: Vector2, shapes: Array) -> bool:
	if minf(pos.x, bounds.x - pos.x) < radius + 24.0 or minf(pos.y, bounds.y - pos.y) < radius * ASPECT + 24.0:
		return true
	for shape: Vector4 in shapes:
		var dx := (pos.x - shape.x) / (shape.z + radius)
		var dy := (pos.y - shape.y) / (shape.w + radius * ASPECT)
		if dx * dx + dy * dy < 1.0:
			return true
	return false


static func blocked(pos: Vector2, radius: float) -> bool:
	if not inside(pos) or pos.x == WORLD.x or pos.y == WORLD.y:
		return true
	var index := floori(pos.x / BUCKET) + _columns * floori(pos.y / BUCKET)
	return intersects(pos, radius, WORLD, _buckets[index] if radius <= PADDING else _shapes)


static func ore_bonus(pos: Vector2) -> int:
	for seam: Vector2 in ORE:
		if distance(pos, seam) <= ORE_RANGE:
			return ORE_BONUS
	return 0
