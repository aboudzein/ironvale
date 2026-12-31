extends RefCounted
## The traversable valley is at sea level. Only the blocked perimeter rises
## into ridges or drops below the waterline, keeping the orders plane exact.
const Land = preload("res://game/terrain.gd")
const REGION := Vector2(38.4, 25.6 / Land.ASPECT)
const INNER := Vector2i(324, 300)
const PAD := 30
const GRID := INNER + Vector2i.ONE * (PAD * 2)
const STRIDE := GRID.x + 1
const CELL := REGION / Vector2(INNER)
const OFFSET := Vector2.ONE * PAD
# Shape constants are tuned in units of the original survey grid.
const FINE := INNER.x / 216.0
const LAKES := [9, 10, 33, 34, 35, 36, 37]
var heights := PackedFloat32Array()
var _soil := PackedFloat32Array()
var _trail := PackedFloat32Array()
var _shore := PackedFloat32Array()
var _canopy := PackedFloat32Array()
var _noise := FastNoiseLite.new()
var _ridges := FastNoiseLite.new()


func _init() -> void:
	var count := STRIDE * (GRID.y + 1)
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
			if lake != (i in LAKES):
				continue
			var e: Vector4 = Land.EDGES[i]
			var point := Vector2(e.x, e.y) * Land.GROUND / 100.0
			var radii := Vector2(e.z, e.w) * Land.GROUND / 100.0
			_crest(point, radii, lake)
	for y in GRID.y + 1:
		for x in GRID.x + 1:
			# Continue the ridges beyond the order bounds. Natural headlands
			# and offshore reefs remain visible in rotated strategic views.
			if mini(mini(x, GRID.x - x), mini(y, GRID.y - y)) >= PAD:
				continue
			var k := x + y * STRIDE
			var offset := (Vector2(x,y) - Vector2(GRID) * 0.5).abs() - Vector2(INNER) * 0.5
			offset /= FINE
			var rounded := offset + Vector2.ONE * 18.0
			var shore := rounded.max(Vector2.ZERO).length() - 18.0
			var rough := _noise.get_noise_2d(x * 0.42 / FINE, y * 0.42 / FINE)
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
	_roads()


func _bounds(at: Vector2, radius: Vector2) -> Rect2i:
	var lo := Vector2i(((at - radius) / CELL + OFFSET).floor()).max(Vector2i.ZERO)
	var hi := Vector2i(((at + radius) / CELL + OFFSET).ceil()).min(GRID)
	return Rect2i(lo, hi - lo + Vector2i.ONE)


func _crest(at: Vector2, radius: Vector2, lake: bool) -> void:
	var reach := radius + Vector2.ONE * 0.65 if lake else radius * 1.05
	var area := _bounds(at, reach)
	var amplitude := clampf(minf(radius.x, radius.y) * 0.68, 0.24, 2.7)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var k := x + y * STRIDE
			var d := (((Vector2(x, y) - OFFSET) * CELL - at) / radius).length()
			var rough := _noise.get_noise_2d(x / FINE, y / FINE)
			if not lake:
				# Erode the outline inward only. Blocked ground stays honest.
				d += maxf(0.0, _noise.get_noise_2d(x * 2.1 / FINE + 400, y * 2.1 / FINE) + 0.12) * 0.42 * smoothstep(0.35, 0.8, d)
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
	return clampf(_ridges.get_noise_2d(x / FINE, y / FINE) * 0.5 + 0.5, 0.0, 1.0)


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
			var k := x + y * STRIDE
			var r := (at - (Vector2(x, y) - OFFSET) * CELL).length() / radius
			_soil[k] = maxf(_soil[k], 1.0 - smoothstep(0.45, 1.0, r))


func _roads() -> void:
	# Wheel ruts link the survey stations to the center. Nothing here
	# influences route planning, placement, or where enemies will march.
	_road([Vector2(520, 1360), Vector2(851, 1254), Vector2(1150, 1286),
		Vector2(1420, 1365), Vector2(1675, 1412), Vector2(1920, 1336),
		Vector2(2150, 1268), Vector2(2410, 1277), Vector2(2650, 1340),
		Vector2(2980, 1354), Vector2(3230, 1275)])
	_road([Vector2(655, 822), Vector2(850, 980), Vector2(1088, 1140),
		Vector2(1150, 1286), Vector2(1320, 1516), Vector2(1360, 1690),
		Vector2(1410, 1836), Vector2(1630, 1910), Vector2(1880, 1960)])
	_road([Vector2(1640, 580), Vector2(1820, 659), Vector2(1930, 810),
		Vector2(1950, 995), Vector2(1850, 1150), Vector2(1690, 1412)])
	_road([Vector2(1930, 810), Vector2(2193, 755), Vector2(2420, 806),
		Vector2(2640, 839), Vector2(2860, 810), Vector2(3060, 650)])
	_road([Vector2(2190, 1250), Vector2(2320, 1070), Vector2(2500, 881),
		Vector2(2640, 839)])
	_road([Vector2(1920, 1336), Vector2(2165, 1440), Vector2(2450, 1548),
		Vector2(2610, 1720), Vector2(2750, 1886), Vector2(3080, 2030)])


func _road(path: Array) -> void:
	const REACH := 0.73
	var start: Vector2 = path[0] * Land.GROUND / 100.0
	# Round the wheel paths at junctions so tire marks follow a turn.
	var smooth := PackedVector2Array()
	for i in range(1, path.size() - 1):
		smooth.append(path[i].lerp(path[i - 1], 0.23))
		smooth.append(path[i].lerp(path[i + 1], 0.23))
	smooth.append(path.back())
	for point_on_road in smooth:
		var end: Vector2 = point_on_road * Land.GROUND / 100.0
		var area := _bounds((start + end) * 0.5, (start - end).abs() * 0.5 + Vector2.ONE * REACH)
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var point := (Vector2(x, y) - OFFSET) * CELL
				var d := point.distance_to(Geometry2D.get_closest_point_to_segment(point, start, end))
				var k := x + y * STRIDE
				_trail[k] = maxf(_trail[k], 1.0 - d / REACH)
		start = end


func elevation(at: Vector2) -> float:
	var p := (at / CELL + OFFSET).clamp(Vector2.ZERO, Vector2(GRID) - Vector2.ONE * 0.001)
	var k := int(p.x) + int(p.y) * STRIDE
	var u := p.x - floorf(p.x)
	return lerpf(lerpf(heights[k], heights[k + 1], u),
		lerpf(heights[k + STRIDE], heights[k + STRIDE + 1], u), p.y - floorf(p.y))


## How much traffic or shingle keeps plants from growing here.
func worn(at: Vector2) -> float:
	var p := Vector2i((at / CELL + OFFSET).round()).clamp(Vector2i.ZERO, GRID)
	var k := p.x + p.y * STRIDE
	return maxf(_trail[k], _shore[k])


func mesh() -> ArrayMesh:
	var indices := PackedInt32Array()
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	indices.resize(GRID.x * GRID.y * 6)
	vertices.resize(heights.size())
	colors.resize(heights.size())
	normals.resize(heights.size())
	for y in GRID.y + 1:
		for x in GRID.x + 1:
			var k := x + y * STRIDE
			var p := (Vector2(x, y) - OFFSET) * CELL
			var dx := heights[k - mini(x, 1)] - heights[k + mini(GRID.x - x, 1)]
			var dz := heights[k - mini(y, 1) * STRIDE] - heights[k + mini(GRID.y - y, 1) * STRIDE]
			vertices[k] = Vector3(p.x, heights[k], p.y)
			normals[k] = Vector3(dx, CELL.x * 2.0, dz).normalized()
			colors[k] = Color(_trail[k], _soil[k], _shore[k], 1)
			if x == GRID.x or y == GRID.y:
				continue
			var i := (y * GRID.x + x) * 6
			indices[i] = k
			indices[i + 1] = k + 1
			indices[i + 2] = k + STRIDE
			indices[i + 3] = k + 1
			indices[i + 4] = k + STRIDE + 1
			indices[i + 5] = k + STRIDE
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
	var p := Vector2i((at / CELL + OFFSET).round())
	for y in range(maxi(p.y - 1, 0), mini(p.y + 2, GRID.y + 1)):
		for x in range(maxi(p.x - 1, 0), mini(p.x + 2, GRID.x + 1)):
			var k := x + y * STRIDE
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
	return ImageTexture.create_from_image(Image.create_from_data(STRIDE, GRID.y + 1, false, Image.FORMAT_RG8, bytes))
