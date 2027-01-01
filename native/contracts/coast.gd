extends RefCounted
## Coast queries use ground distances, even for oblique shores. The decoded
## outlines stay in map coordinates for drawing. No active map is required.
const CELL := 256
const PAD := 128.0
const MIXED := 2
var _ground: Vector2
var _size: Vector2i
var _rings: Array[PackedVector2Array] = []
var _edges := []
var _near := []
var _rows := []
var _nearest := {}
var _kind := PackedByteArray()
var _sweep := 0


class Edge:
	var a: Vector2
	var b: Vector2
	var normal: Vector2
	var basin: int
	var sweep := 0


func _init(map: Dictionary, ground: Vector2) -> void:
	_ground = ground
	_size = Vector2i((map.world / CELL).ceil())
	_kind.resize(_size.x * _size.y)
	for i in _kind.size():
		_near.append([])
	for y in _size.y:
		_rows.append([])
	for outline in map.sea:
		_rings.append(PackedVector2Array(outline))
		for i in outline.size():
			var a: Vector2 = outline[i - 1]
			var b: Vector2 = outline[i]
			if a.y > b.y:
				a = outline[i]
				b = outline[i - 1]
			if a.y == b.y:
				continue
			var edge := Vector4(a.x, a.y, (b.x - a.x) / (b.y - a.y), b.y)
			for y in range(maxi(0, floori(a.y / CELL)), mini(_size.y, floori(b.y / CELL) + 1)):
				_rows[y].append(edge)
	var bounds: Vector2 = map.world * ground
	for ring in _rings:
		var depth := 0
		var basin := _rings.find(ring)
		var smallest := INF
		for other in _rings:
			if other != ring and Geometry2D.is_point_in_polygon(ring[0], other):
				depth += 1
				var area := absf(_area(other))
				if area < smallest:
					smallest = area
					basin = _rings.find(other)
		var signum := 1 if _area(ring) > 0 else -1
		if depth % 2:
			signum = -signum
		else:
			basin = _rings.find(ring)
		for i in ring.size():
			_add(ring[i - 1] * ground, ring[i] * ground, bounds, signum, basin)
	for y in _size.y:
		for x in _size.x:
			var index := y * _size.x + x
			if _kind[index] != MIXED:
				_kind[index] = int(_contains(Vector2(x, y) * CELL))


static func _area(ring: PackedVector2Array) -> float:
	var area := 0.0
	for i in ring.size():
		area += ring[i - 1].cross(ring[i])
	return area


# Clip off-map segments before finding the nearest coast. The world frame
# itself never becomes a beach where an outline runs out to sea.
func _add(a: Vector2, b: Vector2, bounds: Vector2, signum: int, basin: int) -> void:
	var v := b - a
	var lo := 0.0
	var hi := 1.0
	for axis in 2:
		if v[axis] == 0:
			if a[axis] < 0 or a[axis] > bounds[axis]:
				return
		else:
			var left: float = -a[axis] / v[axis]
			var right: float = (bounds[axis] - a[axis]) / v[axis]
			lo = maxf(lo, minf(left, right))
			hi = minf(hi, maxf(left, right))
	if lo >= hi:
		return
	var edge := Edge.new()
	edge.a = a + lo * v
	edge.b = a + hi * v
	edge.normal = Vector2(-v.y, v.x).normalized() * signum
	edge.basin = basin
	_edges.append(edge)
	var pad := Vector2.ONE * PAD
	var first := Vector2i(((edge.a.min(edge.b) - pad) / _ground / CELL).floor()).max(Vector2i.ZERO)
	var last := Vector2i(((edge.a.max(edge.b) + pad) / _ground / CELL).floor()).min(_size - Vector2i.ONE)
	var half := Vector2.ONE * CELL * 0.5 * _ground
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var center := Vector2(x, y) * CELL * _ground + half
			var d := center.distance_to(Geometry2D.get_closest_point_to_segment(center, edge.a, edge.b))
			var index := y * _size.x + x
			if d <= half.length() + PAD:
				_near[index].append(edge)
			if d <= half.length():
				_kind[index] = MIXED


func _index(p: Vector2) -> int:
	return mini(floori(p.x / CELL), _size.x - 1) + _size.x * mini(floori(p.y / CELL), _size.y - 1)


func _contains(p: Vector2) -> bool:
	var wet := false
	# A horizontal ray with half-open edges counts a shared vertex once.
	# The generic polygon test can count both sides of a distant vertex.
	for edge: Vector4 in _rows[mini(floori(p.y / CELL), _size.y - 1)]:
		if edge.y <= p.y and p.y < edge.w and p.x < edge.x + (p.y - edge.y) * edge.z:
			wet = not wet
	return wet


func water(p: Vector2) -> bool:
	var kind := _kind[_index(p)]
	return _contains(p) if kind == MIXED else kind == 1


func fits(p: Vector2, radius: float, sea: bool) -> bool:
	var index := _index(p)
	if (_contains(p) if _kind[index] == MIXED else _kind[index] == 1) != sea:
		return false
	var at := p * _ground
	for edge: Edge in (_near[index] if radius <= PAD else _edges):
		var closest := Geometry2D.get_closest_point_to_segment(at, edge.a, edge.b)
		if closest == at or at.distance_squared_to(closest) < radius * radius:
			return false
	return true


# A point in the bucket can change the difference between two distances
# by at most one bucket diagonal. Cache just the edges that can win.
func _candidates(index: int) -> Array:
	if not _nearest.has(index):
		var center := (Vector2(index % _size.x, floori(float(index) / _size.x)) + Vector2.ONE * 0.5) * CELL * _ground
		var best := INF
		var distances := PackedFloat32Array()
		for edge: Edge in _edges:
			var d := center.distance_to(Geometry2D.get_closest_point_to_segment(center, edge.a, edge.b))
			distances.append(d)
			best = minf(best, d)
		var local := []
		for i in _edges.size():
			if distances[i] <= best + CELL * _ground.length() + 0.1:
				local.append(_edges[i])
		_nearest[index] = local
	return _nearest[index]


func shore(pos: Vector2) -> Dictionary:
	var at := pos * _ground
	var best := INF
	var point := Vector2.ZERO
	var normal := Vector2.ZERO
	for edge: Edge in _candidates(_index(pos)):
		var p := Geometry2D.get_closest_point_to_segment(at, edge.a, edge.b)
		var d := p.distance_squared_to(at)
		if d < best:
			best = d
			point = p
			normal = edge.normal
		elif d == best and point == p:
			normal = (normal + edge.normal).normalized()
	return {"pos": point / _ground, "distance": sqrt(best), "normal": normal}


func shared(starts: Array) -> bool:
	var reached := {}
	for p: Vector2 in starts:
		var at := p * _ground
		for edge: Edge in _edges:
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, edge.a, edge.b)) <= 900:
				if reached.has(edge.basin) and reached[edge.basin] != p:
					return true
				reached[edge.basin] = p
	return false


# Sweep left to right. Adjacent segments may share just their common end.
static func simple(outlines: Array) -> bool:
	var lines := []
	for ring in outlines:
		if not _area(PackedVector2Array(ring)):
			return false
		for i in ring.size():
			var a: Vector2 = ring[i - 1]
			var b: Vector2 = ring[i]
			var c: Vector2 = ring[(i + 1) % ring.size()]
			if a == b or ((a - b).cross(c - b) == 0 and (a - b).dot(c - b) > 0):
				return false
			lines.append([a, b, minf(a.x, b.x), maxf(a.x, b.x), ring, i])
	lines.sort_custom(func(a, b): return a[2] < b[2])
	for i in lines.size():
		var line: Array = lines[i]
		var a: Vector2 = line[0]
		var b: Vector2 = line[1]
		for j in range(i + 1, lines.size()):
			var other: Array = lines[j]
			if other[2] > line[3]:
				break
			var c: Vector2 = other[0]
			var d: Vector2 = other[1]
			if maxf(a.y, b.y) < minf(c.y, d.y) or maxf(c.y, d.y) < minf(a.y, b.y):
				continue
			if is_same(line[4], other[4]) and absi(line[5] - other[5]) in [1, line[4].size() - 1]:
				continue
			if (b - a).cross(c - a) * (b - a).cross(d - a) <= 0 and (d - c).cross(a - c) * (d - c).cross(b - c) <= 0:
				return false
	return true


# Use the same 32-unit lattice and clearance as the Vanguard. Rasterize
# ellipses only over their bounds so validation never scans a map's entire
# list of rocks for every cell.
func connected(world: Vector2, shapes: Array, a: Vector2, b: Vector2) -> bool:
	var cell := Vector2.ONE * 32 / _ground
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO, Vector2i((world / cell).ceil()))
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var margin := Vector2.ONE * 45 / _ground + Vector2.ONE * 24
	for y in grid.region.size.y:
		for x in grid.region.size.x:
			var p := (Vector2(x, y) + Vector2.ONE * 0.5) * cell
			var edge := p.min(world - p)
			if edge.x < margin.x or edge.y < margin.y or not fits(p, 45, false):
				grid.set_point_solid(Vector2i(x, y))
	for shape: Vector4 in shapes:
		var center := Vector2(shape.x, shape.y)
		var radius := Vector2(shape.z, shape.w) + Vector2.ONE * 45 / _ground
		var lo := Vector2i((center - radius) / cell).max(Vector2i.ZERO)
		var hi := Vector2i((center + radius) / cell).min(grid.region.size - Vector2i.ONE)
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var p := (Vector2(x, y) + Vector2.ONE * 0.5) * cell
				if ((p - center) / radius).length_squared() < 1:
					grid.set_point_solid(Vector2i(x, y))
	return not grid.get_id_path(Vector2i(a / cell), Vector2i(b / cell)).is_empty()


# Thin spits and islands must stop a smoothed path even if both endpoints
# are open. The inputs and the edges here are already in ground coordinates.
func clear(a: Vector2, b: Vector2, radius: float) -> bool:
	var lo := a.min(b) - Vector2.ONE * radius
	var hi := a.max(b) + Vector2.ONE * radius
	_sweep += 1
	if radius > PAD / 2 or _edges.size() < 40:
		return _clear_edges(_edges, a, b, radius, lo, hi)
	# Every point on the leg is within PAD/2 of a sample. Thus every
	# edge within hull radius is in a sampled bucket's PAD margin.
	var count := maxi(1, ceili(a.distance_to(b) / PAD))
	var last := -1
	for i in count + 1:
		var index := _index(a.lerp(b, float(i) / count) / _ground)
		if index != last and not _clear_edges(_near[index], a, b, radius, lo, hi):
			return false
		last = index
	return true


func _clear_edges(edges: Array, a: Vector2, b: Vector2, radius: float, lo: Vector2, hi: Vector2) -> bool:
	for edge: Edge in edges:
		if edge.sweep == _sweep:
			continue
		edge.sweep = _sweep
		if maxf(edge.a.x, edge.b.x) < lo.x or minf(edge.a.x, edge.b.x) > hi.x \
				or maxf(edge.a.y, edge.b.y) < lo.y or minf(edge.a.y, edge.b.y) > hi.y:
			continue
		var points := Geometry2D.get_closest_points_between_segments(a, b, edge.a, edge.b)
		if points[0].distance_squared_to(points[1]) < radius * radius:
			return false
	return true


# Project onto each section first. Long straight shores also need
# alternatives when a building blocks the closest point.
func beaches(pos: Vector2) -> Array:
	var at := pos * _ground
	var options := []
	for edge: Edge in _edges:
		var nearest := Geometry2D.get_closest_point_to_segment(at, edge.a, edge.b)
		var count := ceili(edge.a.distance_to(edge.b) / 100)
		for i in count:
			var p := nearest if not i else edge.a.lerp(edge.b, float(i) / count)
			options.append({"pos": p / _ground, "normal": edge.normal, "distance": p.distance_squared_to(at)})
	options.sort_custom(func(a, b): return a.distance < b.distance)
	return options
