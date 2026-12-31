extends RefCounted
## A column is rebuilt each tick in right-of-way order. Each follower sees
## the final position of every earlier vehicle, including stationary shooters.
const Terrain = preload("res://game/terrain.gd")
# Below this point a direct scan is cheaper than building and probing cells.
const MIN_SIZE := 28
const NEIGHBORS := [
	Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN,
	Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1),
]
var _cells: Dictionary[Vector2i, Array] = {}
var _width: float


func _init(units: Array, dt: float) -> void:
	# A leader can only shorten a step inside (mean spacing + stride).
	# Bound both terms independently so custom vehicles also fit a 3×3 query.
	var spacing := 0.0
	var step := 0.0
	for unit: Dictionary in units:
		spacing = maxf(spacing, unit.spacing)
		step = maxf(step, unit.speed * dt)
	_width = spacing + step + 1.0  # Pad ground-coordinate rounding at cell edges.


func _cell(pos: Vector2) -> Vector2i:
	return Vector2i((pos * Terrain.GROUND / _width).floor())


func insert(unit: Dictionary) -> void:
	var cell := _cell(unit.pos)
	if not _cells.has(cell):
		_cells[cell] = []
	_cells[cell].append(unit)


func limit(unit: Dictionary, stride: float) -> float:
	var cell := _cell(unit.pos)
	for offset: Vector2i in NEIGHBORS:
		var group: Variant = _cells.get(cell + offset)
		if group == null:
			continue
		stride = limit_group(unit, stride, group, group.size())
		if stride == 0.0:
			break
	return stride


## Clamp against a cell or directly against the preceding units in a small wave.
static func limit_group(unit: Dictionary, stride: float, group: Array, count: int) -> float:
	var pos: Vector2 = unit.pos
	var spacing: float = unit.spacing
	for i in count:
		var front: Dictionary = group[i]
		var gap: float = (front.spacing + spacing) * 0.5
		stride = clampf(Terrain.distance(pos, front.pos) - gap, 0.0, stride)
		if stride == 0.0:
			break
	return stride
