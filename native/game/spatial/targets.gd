extends RefCounted
## A short-lived view of one combat phase. Positions and column order stay
## fixed during the phase. HP is read live, including damage from earlier shots.
const Terrain = preload("res://game/terrain.gd")
const CELL := 320.0
const MIN_SIZE := 32

var _column: Array
var _buckets: Dictionary[Vector2i, Array] = {}


func _init(column: Array) -> void:
	_column = column


# Build on the first local query. Spent weapons and preparation cost no scan.
func _bounds(origin: Vector2, reach: float) -> Rect2i:
	# A whole-map query is cheaper as a linear scan. Pad the broad phase for
	# rounding at cell edges. Exact distances always decide the final result.
	var span := (2.0 * (reach + 1.0) / CELL) + 2.0
	if _column.size() < MIN_SIZE or span * span >= _column.size():
		return Rect2i()
	if _buckets.is_empty():
		for i in _column.size():
			var cell := Vector2i((_column[i].pos * Terrain.GROUND / CELL).floor())
			if not _buckets.has(cell):
				_buckets[cell] = []
			_buckets[cell].append(i)
	var center := origin * Terrain.GROUND
	var extent := Vector2.ONE * (reach + 1.0)
	var lo := Vector2i(((center - extent) / CELL).floor())
	var hi := Vector2i(((center + extent) / CELL).floor())
	return Rect2i(lo, hi - lo + Vector2i.ONE)


## The first live target in column order wins, regardless of cell iteration
## order. A chain shot can also require strictly more distance left to HQ.
func first(origin: Vector2, reach: float, after := -INF) -> Dictionary:
	var bounds := _bounds(origin, reach)
	if not bounds.has_area():
		for unit: Dictionary in _column:
			if unit.hp > 0 and (after == -INF or unit.distance > after) and Terrain.distance(origin, unit.pos) <= reach:
				return unit
		return {}
	var best := _column.size()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var group: Variant = _buckets.get(Vector2i(x, y))
			if group == null:
				continue
			for index: int in group:
				if index >= best:
					break
				var unit: Dictionary = _column[index]
				if unit.hp > 0 and (after == -INF or unit.distance > after) and Terrain.distance(origin, unit.pos) <= reach:
					best = index
					break
	return _column[best] if best < _column.size() else {}


## Broad phase for splash and ranked weapons. Keep the original traversal
## order for priority ties and spotting callbacks. Callers test the radius.
func candidates(origin: Vector2, reach: float) -> Array:
	var bounds := _bounds(origin, reach)
	if not bounds.has_area():
		return _column
	var indices := []
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var group: Variant = _buckets.get(Vector2i(x, y))
			if group == null:
				continue
			indices.append_array(group)
			if indices.size() * 2 >= _column.size():
				return _column
	indices.sort()
	var local := []
	for index: int in indices:
		local.append(_column[index])
	return local
