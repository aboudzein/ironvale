extends RefCounted
## A diagonal is legal only when both cardinal neighbours are open. Grid
## reachability is therefore exactly the connectivity of overlapping open
## runs on successive rows. Rebuild only rows touched by a changed footprint.
var _runs := []
var _dirty := {}
var _split := false
var _roots := PackedInt32Array()
var _width := 0
var _largest := -1
var _sizes := {}


func _init(grid: AStarGrid2D) -> void:
	_width = grid.region.size.x
	_runs.resize(grid.region.size.y)
	_roots.resize(_width * _runs.size())
	for y in _runs.size():
		_row(grid, y)
	_join()


func changed(y: int, opening := false) -> void:
	_dirty[y] = true
	if not opening:
		_split = true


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
		_link(row, previous, _width, true)
		previous = row


# Compare runs in the same coordinates by shifting the other row.
# Opening cells only merges components. When replacing a row with a
# wider one, keep every old root and attach all swallowed runs to it.
func _link(row: PackedInt32Array, other: PackedInt32Array, offset: int, reset := false) -> void:
	var j := 0
	for i in range(0, row.size(), 2):
		var start := row[i]
		while j < other.size() and other[j + 1] + offset <= start:
			j += 2
		if reset or (offset == 0 and (j == other.size() or other[j] != start)):
			_roots[start] = start
		var k := j
		while k < other.size() and other[k] + offset < row[i + 1]:
			_roots[_root(start)] = _root(other[k])
			k += 2


func _component(cell: Vector2i) -> int:
	var row: PackedInt32Array = _runs[cell.y]
	var edge := row.bsearch(cell.y * _width + cell.x, false)
	return _root(row[edge - 1]) if edge % 2 else -1


func _refresh(grid: AStarGrid2D) -> void:
	if not _dirty:
		return
	_largest = -1
	for y: int in _dirty:
		var old: PackedInt32Array = _runs[y]
		_row(grid, y)
		if not _split:
			_link(_runs[y], old, 0)
			if y > 0:
				_link(_runs[y], _runs[y - 1], _width)
			if y + 1 < _runs.size():
				_link(_runs[y], _runs[y + 1], -_width)
	_dirty.clear()
	if _split:
		_join()
		_split = false


func component(grid: AStarGrid2D, cell: Vector2i) -> int:
	_refresh(grid)
	return _component(cell)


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
	return widest(grid) == _component(cell)


## The component with the most cells, and how many cells any of them has.
func widest(grid: AStarGrid2D) -> int:
	_refresh(grid)
	if _largest == -1:
		_sizes.clear()
		for row: PackedInt32Array in _runs:
			for i in range(0, row.size(), 2):
				var root := _root(row[i])
				_sizes[root] = _sizes.get(root, 0) + row[i + 1] - row[i]
		for root in _sizes:
			if _largest == -1 or _sizes[root] > _sizes[_largest]:
				_largest = root
	return _largest


func room(grid: AStarGrid2D, which: int) -> int:
	widest(grid)
	return _sizes.get(which, 0)


## Short straight legs that lead out of a gap, from `origin` beside its cell `first` to ground
## with `enough` cells. The grid keeps five units more distance than a vehicle needs, so it
## can close a gap that one still fits through. Empty if nobody fits through either.
func way_out(grid: AStarGrid2D, origin: Vector2, first: Vector2i, enough: int, visible: Callable) -> Array[Vector2]:
	var queue := [first]
	var previous := {first: first}
	var cursor := 0
	while cursor < queue.size() and cursor < 48:
		var cell: Vector2i = queue[cursor]
		var start := origin if cursor == 0 else grid.get_point_position(cell)
		var land := component(grid, cell)
		cursor += 1
		for reach in [1, 2, 3, 4]:
			for y in range(cell.y - reach, cell.y + reach + 1):
				for x in range(cell.x - reach, cell.x + reach + 1):
					var next := Vector2i(x, y)
					if maxi(absi(x - cell.x), absi(y - cell.y)) != reach or previous.has(next) or not grid.is_in_boundsv(next) or grid.is_point_solid(next):
						continue
					var other := component(grid, next)
					if other == land and reach > 1 or not visible.call(start, grid.get_point_position(next)):
						continue
					previous[next] = cell
					if room(grid, other) >= enough:
						var legs: Array[Vector2] = []
						while next != first:
							legs.push_front(grid.get_point_position(next))
							next = previous[next]
						return legs
					queue.append(next)
	return []
