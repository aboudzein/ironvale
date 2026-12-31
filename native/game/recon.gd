extends RefCounted
## Visibility belongs to the mission. Cells never return to uncharted after discovery.
const Terrain = preload("res://game/terrain.gd")
const CELL := 20
const UNKNOWN := 244
const MEMORY := 105
const SCOUT_RADIUS := 710.0
const POST_RADIUS := 760.0

var width := ceili(Terrain.WORLD.x / CELL)
var height := ceili(Terrain.WORLD.y / CELL)
var revision := 0
var coverage := PackedByteArray()
var _remembered := PackedByteArray()
var _stations := PackedByteArray()
var _last_cell := Vector2i(-1, -1)
var _army_cells: Array[Vector2i] = []


func _init() -> void:
	_remembered.resize(width * height)
	_remembered.fill(UNKNOWN)
	coverage = _remembered
	_stations = _remembered


func _index(pos: Vector2) -> int:
	return mini(floori(pos.y / CELL), height - 1) * width + mini(floori(pos.x / CELL), width - 1)


func known(pos: Vector2) -> bool:
	return Terrain.inside(pos) and coverage[_index(pos)] < UNKNOWN


func visible(pos: Vector2) -> bool:
	return Terrain.inside(pos) and coverage[_index(pos)] == 0


# Permanent sources change only when the base changes or a lookout is captured.
func rebuild(buildings: Array, outposts: Array, tank: Vector2, units: Array = []) -> void:
	_stations = _remembered.duplicate()
	for b: Dictionary in buildings:
		var reach := 450.0 if b.sprite in ["radar", "mortar", "shield"] else maxf(450, b.stats.range + 110)
		if b.kind == "hq":
			reach = 685 + b.level * 35 + 295.0 * (Terrain.regional_scale() - 1.0)
		_reveal(_stations, b.pos, reach)
	for i in outposts:
		_reveal(_stations, Terrain.CAMPS[i], POST_RADIUS)
	_last_cell = Vector2i(-1, -1)
	scout(tank, units)


func scout(pos: Vector2, units: Array = []) -> void:
	var cell := Vector2i(pos / CELL)
	var changed := cell != _last_cell or units.size() != _army_cells.size()
	if units.size() != _army_cells.size():
		_army_cells.resize(units.size())
	for i in units.size():
		var next := Vector2i(units[i].pos / CELL)
		if next != _army_cells[i]:
			_army_cells[i] = next
			changed = true
	if not changed:
		return
	_last_cell = cell
	coverage = _stations.duplicate()
	_reveal(coverage, pos, SCOUT_RADIUS, true)
	for unit: Dictionary in units:
		_reveal(coverage, unit.pos, unit.sight, true)
	revision += 1


func explored() -> PackedByteArray:
	return _remembered.duplicate()


func restore(data: PackedByteArray) -> bool:
	if data.size() != width * height:
		return false
	for value in data:
		if value != UNKNOWN and value != MEMORY:
			return false
	_remembered = data.duplicate()
	return true


func _reveal(layer: PackedByteArray, pos: Vector2, radius: float, mobile := false) -> void:
	# Scan contiguous spans of a ground circle in projected map coordinates.
	var mid := pos / CELL - Vector2(0.5, 0.5)
	var r := radius / CELL
	var y0 := maxi(0, ceili(mid.y - r * Terrain.ASPECT))
	var y1 := mini(height - 1, floori(mid.y + r * Terrain.ASPECT))
	for y in range(y0, y1 + 1):
		var dy := (y - mid.y) / Terrain.ASPECT
		var half := sqrt(maxf(0, r * r - dy * dy))
		var left := maxi(0, ceili(mid.x - half))
		var right := mini(width - 1, floori(mid.x + half))
		for i in range(y * width + left, y * width + right + 1):
			layer[i] = 0
			if _remembered[i] == UNKNOWN:
				_remembered[i] = MEMORY
				if mobile and _stations[i] == UNKNOWN:
					_stations[i] = MEMORY
