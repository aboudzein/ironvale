extends RefCounted
## A diagonal is legal only when both cardinal neighbours are open. Grid
## reachability is therefore exactly the connectivity of overlapping open
## runs on successive rows. Rebuild only rows touched by a changed footprint.
var _runs := []
var _dirty := {}
var _roots := PackedInt32Array()
var _width := 0
var _largest := -1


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
	_largest = -1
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


func _refresh(grid: AStarGrid2D) -> void:
	if _dirty:
		for y in _dirty:
			_row(grid, y)
		_dirty.clear()
		_join()


func connected(grid: AStarGrid2D, a: Vector2i, b: Vector2i) -> bool:
	_refresh(grid)
	return _component(a) == _component(b)


# Bound a whole set of destinations at once. A sealed pocket can be
# rejected without looking for an anchor at every cell along the coast.
func extent(grid: AStarGrid2D, cells: Array) -> Rect2i:
	_refresh(grid)
	var roots := {}
	for cell in cells:
		roots[_component(cell)] = true
	var area := Rect2i()
	for y in _runs.size():
		var row: PackedInt32Array = _runs[y]
		for i in range(0, row.size(), 2):
			if roots.has(_root(row[i])):
				var span := Rect2i(row[i] - y * _width, y, row[i + 1] - row[i], 1)
				area = area.merge(span) if area.has_area() else span
	return area


func largest(grid: AStarGrid2D, cell: Vector2i) -> bool:
	_refresh(grid)
	if _largest == -1:
		var sizes := {}
		for row: PackedInt32Array in _runs:
			for i in range(0, row.size(), 2):
				var root := _root(row[i])
				sizes[root] = sizes.get(root, 0) + row[i + 1] - row[i]
		for root in sizes:
			if _largest == -1 or sizes[root] > sizes[_largest]:
				_largest = root
	return _component(cell) == _largest
