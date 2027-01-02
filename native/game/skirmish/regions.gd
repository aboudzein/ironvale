extends RefCounted
## A diagonal is legal only when both cardinal neighbours are open. Grid
## reachability is therefore exactly the connectivity of overlapping open
## runs on successive rows. Rebuild only rows touched by a changed footprint.
const Terrain = preload("res://game/terrain.gd")
## Ground with fewer cells than this is a gap. The maps themselves close off 222 at most, and
## a base in the corner of a map left 488. The smallest land of a map has over 5,000.
const GAP := 1000
## How many cells a tight place may take.
const REACH := 4
var _runs := []
var _dirty := {}
var _split := false
var _roots := PackedInt32Array()
var _width := 0
var _largest := -1
var _sizes := {}
# Ground -> the tight places around it, as far as somebody has asked.
var _tight := {}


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


## Something moved on the exact ground. The grid may look the same even so.
func forget() -> void:
	_tight.clear()


## The tight places around a gap, each as a straight leg from one of its cells to a cell of
## other ground. The grid keeps five units more distance than a vehicle needs, so it can close
## a gap that one still fits out of. The search takes a while, so its answer stays until the
## ground changes.
func tight(grid: AStarGrid2D, land: int, visible: Callable) -> Array:
	if land == -1 or room(grid, land) >= GAP:
		return []
	if not _tight.has(land):
		var legs := []
		var rim := _rim(land)
		for cell: Vector2i in rim:
			var seen := {}
			rim[cell].sort()
			for near: Array in rim[cell]:
				var other := _component(near[1])
				if not seen.has(other) and visible.call(grid.get_point_position(cell), grid.get_point_position(near[1])):
					seen[other] = true
					legs.append([cell, near[1]])
		_tight[land] = legs
	return _tight[land]


# The runs of a ground, each as its first cell and the one after its last, from north to south.
func _spread(land: int) -> Array:
	var found := {}
	var queue := [land]
	while queue:
		var cell: int = queue.pop_back()
		var row: PackedInt32Array = _runs[cell / _width]
		var i := row.bsearch(cell, false) - 1
		if found.has(row[i]):
			continue
		found[row[i]] = row[i + 1]
		for offset: int in [-_width, _width]:
			if cell + offset < 0 or cell + offset >= _roots.size():
				continue
			var other: PackedInt32Array = _runs[(cell + offset) / _width]
			var k := other.bsearch(row[i] + offset, false)
			k -= k % 2
			while k < other.size() and other[k] < row[i + 1] + offset:
				queue.append(other[k])
				k += 2
	var starts := found.keys()
	starts.sort()
	return starts.map(func(start: int) -> Array: return [start, found[start]])


# The cells of a gap that have other ground in reach, each with those cells and how far they are.
func _rim(land: int) -> Dictionary:
	var rim := {}
	for run: Array in _spread(land):
		var y: int = run[0] / _width
		var from: int = run[0] - y * _width
		var to: int = run[1] - y * _width
		for v in range(maxi(0, y - REACH), mini(_runs.size(), y + REACH + 1)):
			var row: PackedInt32Array = _runs[v]
			var start := v * _width
			var k := row.bsearch(start + maxi(0, from - REACH), false)
			k -= k % 2
			while k < row.size() and row[k] - start < to + REACH:
				if _root(row[k]) != land:
					for x in range(maxi(row[k] - start, from - REACH), mini(row[k + 1] - start, to + REACH)):
						for here in range(maxi(from, x - REACH), mini(to, x + REACH + 1)):
							rim.get_or_add(Vector2i(here, y), []).append([maxi(absi(x - here), absi(v - y)), Vector2i(x, v)])
				k += 2
	return rim


## How much ground there is where one gets to from here, over tight places and `gates`, which
## are pairs of grounds. The answer may stop at GAP.
func far(grid: AStarGrid2D, from: int, visible: Callable, gates := []) -> int:
	var seen := {from: true}
	var queue := [from]
	var most := 0
	while queue and most < GAP:
		var land: int = queue.pop_front()
		most = maxi(most, room(grid, land))
		var next := tight(grid, land, visible).map(func(leg: Array) -> int: return _component(leg[1]))
		for pair: Array in gates:
			if land in pair:
				next.append_array(pair)
		for other: int in next:
			if not seen.has(other):
				seen[other] = true
				queue.append(other)
	return most


## The tight places on the way from a gap to ground that `wanted` accepts, each as two points.
## Up to the first one, and from each to the next, the grid has a road. Empty if they don't
## lead there. Where there are several side by side, `origin` and `goal` say which is nearest.
func passage(grid: AStarGrid2D, from: int, wanted: Callable, origin: Vector2, goal: Vector2, visible: Callable) -> Array:
	var before := {from: from}
	var queue := [from]
	while queue:
		var land: int = queue.pop_front()
		for leg: Array in tight(grid, land, visible):
			var next := _component(leg[1])
			if before.has(next):
				continue
			before[next] = land
			if not wanted.call(next):
				queue.append(next)
				continue
			var lands := [next]
			while lands[0] != from:
				lands.push_front(before[lands[0]])
			var legs := []
			for i in range(1, lands.size()):
				legs.append(_nearest(grid, lands[i - 1], lands[i], origin, goal))
				origin = legs[-1][1]
			return legs
	return []


func _nearest(grid: AStarGrid2D, from: int, to: int, origin: Vector2, goal: Vector2) -> Array:
	var best := INF
	var result := []
	for leg: Array in _tight[from]:
		if _component(leg[1]) != to:
			continue
		var a := grid.get_point_position(leg[0])
		var b := grid.get_point_position(leg[1])
		var length := Terrain.distance(origin, a) + Terrain.distance(a, b) + Terrain.distance(b, goal)
		if length < best:
			best = length
			result = [a, b]
	return result
