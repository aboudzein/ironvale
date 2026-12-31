extends RefCounted
## Visibility belongs to the mission. Cells never return to uncharted after discovery.
const Terrain = preload("res://game/terrain.gd")
const CELL := 20
const WIDTH := 192
const HEIGHT := 128
const UNKNOWN := 244
const MEMORY := 105
const SCOUT_RADIUS := 710.0
const POST_RADIUS := 760.0

var revision := 0
var coverage := PackedByteArray()
var _remembered := PackedByteArray()
var _stations := PackedByteArray()
var _last_cell := Vector2i(-1, -1)


func _init() -> void:
	_remembered.resize(WIDTH * HEIGHT)
	_remembered.fill(UNKNOWN)
	coverage = _remembered
	_stations = _remembered


func _index(pos: Vector2) -> int:
	return mini(floori(pos.y / CELL), HEIGHT - 1) * WIDTH + mini(floori(pos.x / CELL), WIDTH - 1)


func known(pos: Vector2) -> bool:
	return Terrain.inside(pos) and coverage[_index(pos)] < UNKNOWN


func visible(pos: Vector2) -> bool:
	return Terrain.inside(pos) and coverage[_index(pos)] == 0


# Permanent sources change only when the base changes or a lookout is captured.
func rebuild(buildings: Array, outposts: Array, tank: Vector2) -> void:
	_stations = _remembered.duplicate()
	for b: Dictionary in buildings:
		var reach := maxf(450, b.stats.range + 110)
		if b.kind == "hq":
			reach = 685 + b.level * 35
		_reveal(_stations, b.pos, reach)
	for i in outposts:
		_reveal(_stations, Terrain.CAMPS[i], POST_RADIUS)
	_last_cell = Vector2i(-1, -1)
	scout(tank)


func scout(pos: Vector2) -> void:
	var cell := Vector2i(pos / CELL)
	if cell == _last_cell:
		return
	_last_cell = cell
	coverage = _stations.duplicate()
	_reveal(coverage, pos, SCOUT_RADIUS, true)
	revision += 1


func _reveal(layer: PackedByteArray, pos: Vector2, radius: float, mobile := false) -> void:
	# Scan contiguous spans of a ground circle in projected map coordinates.
	var mid := pos / CELL - Vector2(0.5, 0.5)
	var r := radius / CELL
	var y0 := maxi(0, ceili(mid.y - r * Terrain.ASPECT))
	var y1 := mini(HEIGHT - 1, floori(mid.y + r * Terrain.ASPECT))
	for y in range(y0, y1 + 1):
		var dy := (y - mid.y) / Terrain.ASPECT
		var half := sqrt(maxf(0, r * r - dy * dy))
		var left := maxi(0, ceili(mid.x - half))
		var right := mini(WIDTH - 1, floori(mid.x + half))
		for i in range(y * WIDTH + left, y * WIDTH + right + 1):
			layer[i] = 0
			if _remembered[i] == UNKNOWN:
				_remembered[i] = MEMORY
				if mobile and _stations[i] == UNKNOWN:
					_stations[i] = MEMORY
