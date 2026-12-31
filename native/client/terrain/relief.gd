extends RefCounted
## The traversable valley is at sea level. Only the blocked perimeter rises
## into ridges or drops below the waterline, keeping the orders plane exact.
const Land = preload("res://game/terrain.gd")
# Preserve the native sampling pitch on small maps. Grow each cell with
# the selected map once the terrain reaches its vertex budget, leaving an
# offshore margin measured in metres rather than a fixed fraction of the map.
const PITCH := 38.4 / 324.0
const CELL_BUDGET := 186000.0
var region: Vector2
var inner: Vector2i
var pad: int
var _grid: Vector2i
var _stride: int
var _cell: Vector2
var _offset: Vector2
var _fine: float
var heights := PackedFloat32Array()
var _soil := PackedFloat32Array()
var _trail := PackedFloat32Array()
var _shore := PackedFloat32Array()
var _canopy := PackedFloat32Array()
var _noise := FastNoiseLite.new()
var _ridges := FastNoiseLite.new()


func _init() -> void:
	region = Land.WORLD * Land.GROUND / 100.0
	var pitch := maxf(PITCH, sqrt(region.x * region.y / CELL_BUDGET))
	inner = Vector2i((region / pitch).round())
	pad = ceili(3.55 / pitch)
	_grid = inner + Vector2i.ONE * (2 * pad)
	_stride = _grid.x + 1
	_cell = region / Vector2(inner)
	_offset = Vector2.ONE * pad
	_fine = 1.5 * PITCH / pitch
	var count := _stride * (_grid.y + 1)
	heights.resize(count)
	_soil.resize(count)
	_trail.resize(count)
	_shore.resize(count)
	_noise.seed = 2876
	_noise.frequency = 0.096
	_noise.fractal_octaves = 3
	_ridges.seed = 511
	_ridges.frequency = 0.062
	_ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridges.fractal_octaves = 4
	for lake in [false, true]:
		for i in Land.EDGES.size():
			if lake != (i in Land.LAKES):
				continue
			var e: Vector4 = Land.EDGES[i]
			var point := Vector2(e.x, e.y) * Land.GROUND / 100.0
			var radii := Vector2(e.z, e.w) * Land.GROUND / 100.0
			_crest(point, radii, lake)
	for y in _grid.y + 1:
		for x in _grid.x + 1:
			# Continue the ridges beyond the order bounds. Natural headlands
			# and offshore reefs remain visible in rotated strategic views.
			if mini(mini(x, _grid.x - x), mini(y, _grid.y - y)) >= pad:
				continue
			var k := x + y * _stride
			var offset := (Vector2(x,y) - Vector2(_grid) * 0.5).abs() - Vector2(inner) * 0.5
			offset /= _fine
			var rounded := offset + Vector2.ONE * 18.0
			var shore := rounded.max(Vector2.ZERO).length() - 18.0
			var rough := _noise.get_noise_2d(x * 0.42 / _fine, y * 0.42 / _fine)
			var d := shore - 9.5 - rough * 11.0
			var hill := smoothstep(0.0, 4.0, maxf(offset.x, offset.y)) * (0.36 + rough * 0.37)
			var h := maxf(heights[k], hill) if heights[k] > -0.02 else heights[k]
			if h > 0.0:
				h *= 0.62 + 0.72 * _crag(x, y)
			heights[k] = lerpf(h, -1.12, smoothstep(-2.5, 3.5, d))
			_shore[k] = maxf(_shore[k], smoothstep(-4.5, -0.5, d))
			_soil[k] = maxf(_soil[k], smoothstep(-3.4, 0.0, d))
	for p in Land.GROVES + Land.ROCKS:
		_disturb(Vector2(p.x, p.y) * Land.GROUND / 100, p.z / 100.0 + 0.25)
	for p in Land.CAMPS + Land.ORE:
		_disturb(p * Land.GROUND / 100, 0.82)
	for path: Array in Land.ROADS:
		_road(path)


func _bounds(at: Vector2, radius: Vector2) -> Rect2i:
	var lo := Vector2i(((at - radius) / _cell + _offset).floor()).max(Vector2i.ZERO)
	var hi := Vector2i(((at + radius) / _cell + _offset).ceil()).min(_grid)
	return Rect2i(lo, hi - lo + Vector2i.ONE)


func _crest(at: Vector2, radius: Vector2, lake: bool) -> void:
	var reach := radius + Vector2.ONE * 0.65 if lake else radius * 1.05
	var area := _bounds(at, reach)
	var amplitude := clampf(minf(radius.x, radius.y) * 0.68, 0.24, 2.7)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var k := x + y * _stride
			var d := (((Vector2(x, y) - _offset) * _cell - at) / radius).length()
			var rough := _noise.get_noise_2d(x / _fine, y / _fine)
			if not lake:
				# Erode the outline inward only. Blocked ground stays honest.
				d += maxf(0.0, _noise.get_noise_2d(x * 2.1 / _fine + 400, y * 2.1 / _fine) + 0.12) * 0.42 * smoothstep(0.35, 0.8, d)
			var interior := (1.0 - d) * (1.0 + rough * 0.29)
			var h := smoothstep(0.0, 0.42, interior)
			if lake:
				# Beaches keep a constant width around lakes of any size.
				_shore[k] = maxf(_shore[k], smoothstep(0.62, 0.02, (d - 1.0) * minf(radius.x, radius.y)))
			else:
				_soil[k] = maxf(_soil[k], smoothstep(-0.16, 0.1, interior))
			if lake and interior > 0.0:
				heights[k] = minf(heights[k], -1.45 * smoothstep(0.0, 0.54, interior + 0.046))
			elif not lake and h > 0.0:
				var ridge := (1.0 - 0.46 * d) * amplitude * (1.0 + rough * 0.5) * (0.52 + 0.82 * _crag(x, y))
				heights[k] = maxf(heights[k], _ledges(h * ridge, rough))


func _crag(x: int, y: int) -> float:
	return clampf(_ridges.get_noise_2d(x / _fine, y / _fine) * 0.5 + 0.5, 0.0, 1.0)


func _ledges(height: float, shift: float) -> float:
	# Glacial benches: sheer risers between narrow, grassy treads.
	const RISE := 0.46
	var level := height / RISE + shift * 0.8
	var tread := floorf(level) + smoothstep(0.42, 0.92, level - floorf(level))
	var fade := smoothstep(0.12, 0.5, height)
	return maxf(lerpf(height, (tread - shift * 0.8) * RISE, 0.72 * fade), 0.0)


func _disturb(at: Vector2, radius: float) -> void:
	var area := _bounds(at, Vector2.ONE * radius)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var k := x + y * _stride
			var r := (at - (Vector2(x, y) - _offset) * _cell).length() / radius
			_soil[k] = maxf(_soil[k], 1.0 - smoothstep(0.45, 1.0, r))


func _road(path: Array) -> void:
	var start: Vector2 = path[0] * Land.GROUND / 100.0
	# Round the wheel paths at junctions so tire marks follow a turn.
	var smooth := PackedVector2Array()
	for i in range(1, path.size() - 1):
		smooth.append(path[i].lerp(path[i - 1], 0.23))
		smooth.append(path[i].lerp(path[i + 1], 0.23))
	smooth.append(path.back())
	for point_on_road in smooth:
		var end: Vector2 = point_on_road * Land.GROUND / 100.0
		# Bound the rasterized area even for a single cross-map diagonal.
		var steps := maxi(1, ceili(start.distance_to(end) / 3.0))
		var previous := start
		for j in range(1, steps + 1):
			var point := start.lerp(end, float(j) / steps)
			_stroke(previous, point)
			previous = point
		start = end


func _stroke(start: Vector2, end: Vector2) -> void:
	const REACH := 0.73
	var area := _bounds((start + end) * 0.5, (start - end).abs() * 0.5 + Vector2.ONE * REACH)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var point := (Vector2(x, y) - _offset) * _cell
			var d := point.distance_to(Geometry2D.get_closest_point_to_segment(point, start, end))
			var k := x + y * _stride
			_trail[k] = maxf(_trail[k], 1.0 - d / REACH)


func elevation(at: Vector2) -> float:
	var p := (at / _cell + _offset).clamp(Vector2.ZERO, Vector2(_grid) - Vector2.ONE * 0.001)
	var k := int(p.x) + int(p.y) * _stride
	var u := p.x - floorf(p.x)
	return lerpf(lerpf(heights[k], heights[k + 1], u),
		lerpf(heights[k + _stride], heights[k + _stride + 1], u), p.y - floorf(p.y))


## How much traffic or shingle keeps plants from growing here.
func worn(at: Vector2) -> float:
	var p := Vector2i((at / _cell + _offset).round()).clamp(Vector2i.ZERO, _grid)
	var k := p.x + p.y * _stride
	return maxf(_trail[k], _shore[k])


func mesh() -> ArrayMesh:
	var indices := PackedInt32Array()
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	indices.resize(_grid.x * _grid.y * 6)
	vertices.resize(heights.size())
	colors.resize(heights.size())
	normals.resize(heights.size())
	for y in _grid.y + 1:
		for x in _grid.x + 1:
			var k := x + y * _stride
			var p := (Vector2(x, y) - _offset) * _cell
			var dx := heights[k - mini(x, 1)] - heights[k + mini(_grid.x - x, 1)]
			var dz := heights[k - mini(y, 1) * _stride] - heights[k + mini(_grid.y - y, 1) * _stride]
			vertices[k] = Vector3(p.x, heights[k], p.y)
			normals[k] = Vector3(dx, _cell.x * 2.0, dz).normalized()
			colors[k] = Color(_trail[k], _soil[k], _shore[k], 1)
			if x == _grid.x or y == _grid.y:
				continue
			var i := (y * _grid.x + x) * 6
			indices[i] = k
			indices[i + 1] = k + 1
			indices[i + 2] = k + _stride
			indices[i + 3] = k + 1
			indices[i + 4] = k + _stride + 1
			indices[i + 5] = k + _stride
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_NORMAL] = normals
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


func shade(at: Vector2, height: float) -> void:
	# Record a tree top so the lakes can mirror the tree line.
	if _canopy.is_empty():
		_canopy = heights.duplicate()
	var p := Vector2i((at / _cell + _offset).round())
	for y in range(maxi(p.y - 1, 0), mini(p.y + 2, _grid.y + 1)):
		for x in range(maxi(p.x - 1, 0), mini(p.x + 2, _grid.x + 1)):
			var k := x + y * _stride
			var top := height if x == p.x and y == p.y else height * 0.55
			_canopy[k] = maxf(_canopy[k], top)


## Depth below datum in red, reflected skyline height in green.
func bathymetry() -> Texture2D:
	var skyline := heights if _canopy.is_empty() else _canopy
	var bytes := PackedByteArray()
	bytes.resize(heights.size() * 2)
	for i in heights.size():
		bytes[i * 2] = clampi(roundi(-heights[i] * 255.0), 0, 255)
		bytes[i * 2 + 1] = clampi(roundi(skyline[i] / 3.4 * 255.0), 0, 255)
	return ImageTexture.create_from_image(Image.create_from_data(_stride, _grid.y + 1, false, Image.FORMAT_RG8, bytes))
