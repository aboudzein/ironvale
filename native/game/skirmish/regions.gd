extends RefCounted
## A diagonal is legal only when both cardinal neighbours are open. Grid
## reachability is therefore exactly the connectivity of overlapping open
## runs on successive rows. Rebuild only rows touched by a changed footprint.
var _runs := []
var _dirty := {}
var _roots := PackedInt32Array()
var _width := 0


func _init(grid: AStarGrid2D) -> void:
	_width = grid.region.size.x
	_runs.resize(grid.region.size.y)
	_roots.resize(_width * _runs.size())
	for y in _runs.size():
		_row(grid, y)
	_join()


func changed(y: int) -> void:
	_dirty[y] = true


func _row(grid: AStarGrid2D, y: int) -> void:
	var row := PackedInt32Array()
	var free := false
	for x in _width:
		if free == grid.is_point_solid(Vector2i(x, y)):
			row.append(y * _width + x)
			free = not free
	if free:
		row.append((y + 1) * _width)
	_runs[y] = row


func _root(i: int) -> int:
	while _roots[i] != i:
		_roots[i] = _roots[_roots[i]]
		i = _roots[i]
	return i


func _join() -> void:
	var previous := PackedInt32Array()
	for row: PackedInt32Array in _runs:
		var j := 0
		for i in range(0, row.size(), 2):
			var start := row[i]
			_roots[start] = start
			while j < previous.size() and previous[j + 1] + _width <= start:
				j += 2
			var k := j
			while k < previous.size() and previous[k] + _width < row[i + 1]:
				_roots[_root(start)] = _root(previous[k])
				k += 2
		previous = row


func _component(cell: Vector2i) -> int:
	var row: PackedInt32Array = _runs[cell.y]
	var edge := row.bsearch(cell.y * _width + cell.x, false)
	return _root(row[edge - 1]) if edge % 2 else -1


func connected(grid: AStarGrid2D, a: Vector2i, b: Vector2i) -> bool:
	if _dirty:
		for y in _dirty:
			_row(grid, y)
		_dirty.clear()
		_join()
	return _component(a) == _component(b)
