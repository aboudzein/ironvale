extends RefCounted
## The traversable valley is at sea level. Only the blocked perimeter rises
## into ridges or drops below the waterline, keeping the orders plane exact.
const Land = preload("res://game/terrain.gd")
const Coastline = preload("res://client/terrain/coastline.gd")
# Preserve the native sampling pitch on small maps. Grow each cell with
# the selected map once the terrain reaches its vertex budget, leaving an
# offshore margin measured in metres rather than a fixed fraction of the map.
const PITCH := 38.4 / 324.0
const CELL_BUDGET := 186000.0
## The side of a tile in metres, more or less. The largest and the smallest block of
## level ground in cells.
const TILE := 14.0
const LEAF := 32
const FINEST := 4
## No bank is deep enough for its lip to shade anything further back than this.
const SHADE := 1.6
## Metres of sand between the sea and the meadow.
const BEACH := 2.0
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
## Only on a map with a sea.
var coast: Coastline
# How deep each corner lies inside blocked ground, for the cliffs.
var _bulk := PackedFloat32Array()
# Rock the sea reaches, 1 at the edge to 0 a metre inland.
var _crags := PackedFloat32Array()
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
	if Land.coastal:
		_bulk.resize(count)
	for lake in [false, true]:
		for i in Land.EDGES.size():
			if lake != (i in Land.LAKES):
				continue
			var e: Vector4 = Land.EDGES[i]
			var point := Vector2(e.x, e.y) * Land.GROUND / 100.0
			var radii := Vector2(e.z, e.w) * Land.GROUND / 100.0
			_crest(point, radii, lake)
	for y in _grid.y + 1:
		# Continue the ridges beyond the order bounds. Natural headlands
		# and offshore reefs remain visible in rotated strategic views.
		var rim: Array = range(_grid.x + 1)
		if mini(y, _grid.y - y) >= pad:
			rim = range(pad) + range(_grid.x - pad + 1, _grid.x + 1)
		for x: int in rim:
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
	if Land.coastal:
		coast = Coastline.new(_stride, _grid.y + 1, _cell, _offset)
		_shape_coast()
		coast.survey(heights)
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
	var coast_bulk := not _bulk.is_empty()
	var amplitude := clampf(minf(radius.x, radius.y) * 0.68, 0.24, 2.7)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var k := x + y * _stride
			var d := (((Vector2(x, y) - _offset) * _cell - at) / radius).length()
			var rough := _noise.get_noise_2d(x / _fine, y / _fine)
			if coast_bulk and not lake:
				_bulk[k] = maxf(_bulk[k], 1.0 - d)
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


# Sand runs out level and dips under the water. Rock stands up at its very edge, with
# deep water at the foot, and only where the map blocks the ground.
func _shape_coast() -> void:
	_crags.resize(heights.size())
	# The sound opens into the ocean around the map, without a line between them.
	for y in _grid.y + 1:
		for x in _stride:
			var k := x + y * _stride
			var over := ((Vector2(x, y) - Vector2(_grid) * 0.5).abs() - Vector2(inner) * 0.5) * _cell
			var out := maxf(over.x, over.y)
			if out > 0.0 and (coast.reach[k] > 0.0 or heights[k] < -0.3):
				coast.reach[k] = lerpf(maxf(coast.reach[k], 0.02), Coastline.BAND, smoothstep(0.0, 1.2, out)) if coast.reach[k] > 0.0 else Coastline.BAND
				coast.sand[k] = 0.0
				coast.edge.erase(k)
	for k in heights.size():
		var d := coast.reach[k]
		if d <= -Coastline.BAND:
			continue
		# Half sand is no kind of shore, so one turns into the other within a step or two.
		var soft := smoothstep(0.30, 0.55, coast.sand[k])
		if d > 0.0:
			var shelf := maxf(-0.30 * d, Coastline.FLOOR)
			var drop := maxf(-0.20 - 1.9 * d, Coastline.FLOOR)
			heights[k] = lerpf(drop, shelf, soft) if d < Coastline.BAND else Coastline.FLOOR
			_soil[k] = 0.0
			_shore[k] = 0.0
			_crags[k] = 1.0 - soft
			continue
		var inland := -d
		var hard := (1.0 - soft) * smoothstep(0.02, 0.34, _bulk[k])
		if hard > 0.0 and inland < 1.7:
			var x := k % _stride
			var y := k / _stride
			var crest := (0.66 + 0.95 * _crag(x, y)) * smoothstep(1.7, 0.45, inland) * hard
			heights[k] = maxf(heights[k], _ledges(crest, _noise.get_noise_2d(x / _fine, y / _fine)))
		_crags[k] = (1.0 - soft) * smoothstep(1.1, 0.0, inland)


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
	var worn_here := maxf(_trail[k], _shore[k])
	return maxf(worn_here, maxf(_strand(k), _crags[k])) if coast else worn_here


## 1 at the water's edge to 0 where the meadow begins, along sand only.
func _strand(k: int) -> float:
	return clampf(1.0 + minf(coast.reach[k], 0.0) / BEACH, 0.0, 1.0) * smoothstep(0.25, 0.50, coast.sand[k])


## The land as square tiles, which the engine skips outside the view. Each is a pair
## of meshes: what is seen, and the part of it that can throw a shadow. The second may
## be the same one again, or null.
##
## Level ground needs no fine mesh, because its soil and wheel tracks come from
## cover(). Blocks of it become a fan around their middle. A fan takes in every
## corner that its neighbours use along their common edge, in this tile or the next
## one, so there is never a seam for the sky to shine through.
func tiles() -> Array:
	var restless := _restlessness()
	var wide := _stride + 1
	var span := LEAF * maxi(1, roundi(TILE / (LEAF * _cell.x)))
	var margin := ceili(SHADE / _cell.x)
	var used := PackedByteArray()
	used.resize(heights.size())
	# Fine and level blocks of every tile, as x, y, width and depth.
	var plans := []
	for ty in range(0, _grid.y, span):
		for tx in range(0, _grid.x, span):
			var fine := PackedInt32Array()
			var level := PackedInt32Array()
			for y in range(ty, mini(ty + span, _grid.y), LEAF):
				for x in range(tx, mini(tx + span, _grid.x), LEAF):
					_split(x, y, LEAF, restless, fine, level)
			for i in range(0, fine.size(), 4):
				for y in range(fine[i + 1], fine[i + 1] + fine[i + 3] + 1):
					var k := fine[i] + y * _stride
					for n in range(k, k + fine[i + 2] + 1):
						used[n] = 1
			for i in range(0, level.size(), 4):
				var k := level[i] + level[i + 1] * _stride
				var down := level[i + 3] * _stride
				used[k] = 1
				used[k + level[i + 2]] = 1
				used[k + down] = 1
				used[k + down + level[i + 2]] = 1
			plans.append([fine, level])
	var columns := PackedFloat32Array()
	for x in _stride:
		columns.append(((Vector2(x, 0) - _offset) * _cell).x)
	var rows := PackedFloat32Array()
	for y in _grid.y + 1:
		rows.append(((Vector2(0, y) - _offset) * _cell).y)
	# Where each corner stands in the tile at hand. Numbers of earlier tiles are
	# smaller than `first`, so the list never has to be cleared.
	var slots := PackedInt32Array()
	slots.resize(heights.size())
	slots.fill(-1)
	var first := 0
	var tall := heights
	var rise := _cell.x * 2.0
	var edge := _grid.x
	var list := []
	for plan: Array in plans:
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var indices := PackedInt32Array()
		var fine: PackedInt32Array = plan[0]
		var size := 0
		for i in range(0, fine.size(), 4):
			size += fine[i + 2] * fine[i + 3] * 6
		indices.resize(size)
		var at := 0
		for i in range(0, fine.size(), 4):
			var x0 := fine[i]
			var x1 := x0 + fine[i + 2]
			var y0 := fine[i + 1]
			for y in range(y0, y0 + fine[i + 3] + 1):
				var row := y * _stride
				var up := row - mini(y, 1) * _stride
				var down := row + mini(_grid.y - y, 1) * _stride
				var z := rows[y]
				for x in range(x0, x1 + 1):
					var k := row + x
					if slots[k] >= first:
						continue
					slots[k] = first + vertices.size()
					vertices.append(Vector3(columns[x], tall[k], z) if not coast or not coast.edge.has(k) else _brink(k))
					normals.append(Vector3(tall[k - 1 if x else k] - tall[k + 1 if x < edge else k], rise, tall[up + x] - tall[down + x]).normalized())
				if y == y0:
					continue
				# The row of cells above this one.
				var near := slots[row - _stride + x0] - first
				var far := slots[row + x0] - first
				for k in range(row + x0 + 1, row + x1 + 1):
					var right := slots[k - _stride] - first
					var corner := slots[k] - first
					indices[at] = near
					indices[at + 1] = right
					indices[at + 2] = far
					indices[at + 3] = right
					indices[at + 4] = corner
					indices[at + 5] = far
					at += 6
					near = right
					far = corner
		# Everything uneven can throw a shadow. Level ground only matters beside it,
		# as the lip of a bank.
		var casting := indices.duplicate()
		var level: PackedInt32Array = plan[1]
		for i in range(0, level.size(), 4):
			var x0 := level[i]
			var y0 := level[i + 1]
			var x1 := x0 + level[i + 2]
			var y1 := y0 + level[i + 3]
			var ring := PackedInt32Array()
			for k in range(x0 + y0 * _stride, x1 + y0 * _stride):
				if used[k]:
					ring.append(k)
			for k in range(x1 + y0 * _stride, x1 + y1 * _stride, _stride):
				if used[k]:
					ring.append(k)
			for k in range(x1 + y1 * _stride, x0 + y1 * _stride, -1):
				if used[k]:
					ring.append(k)
			for k in range(x0 + y1 * _stride, x0 + y0 * _stride, -_stride):
				if used[k]:
					ring.append(k)
			var height := heights[ring[0]]
			for k in ring:
				if slots[k] < first:
					slots[k] = first + vertices.size()
					vertices.append(Vector3(columns[k % _stride], height, rows[k / _stride]))
					normals.append(Vector3.UP)
			var hub := vertices.size()
			vertices.append(Vector3(columns[(x0 + x1) / 2], height, rows[(y0 + y1) / 2]))
			normals.append(Vector3.UP)
			var fan := PackedInt32Array()
			var last := slots[ring[-1]] - first
			for k in ring:
				var next := slots[k] - first
				fan.append_array([hub, last, next])
				last = next
			indices.append_array(fan)
			var low := Vector2i(maxi(x0 - margin, 0), maxi(y0 - margin, 0))
			var high := Vector2i(mini(x1 + margin, _grid.x) + 1, mini(y1 + margin, _grid.y) + 1)
			if restless[high.x + high.y * wide] - restless[low.x + high.y * wide] - restless[high.x + low.y * wide] + restless[low.x + low.y * wide]:
				casting.append_array(fan)
		first += vertices.size()
		var seen := _mesh(vertices, normals, indices)
		# A tile that is uneven nearly everywhere throws its shadow as it is.
		var caster: ArrayMesh = null
		if casting.size() > indices.size() * 0.9:
			caster = seen
		elif not casting.is_empty():
			caster = _mesh(vertices, normals, casting)
		list.append([seen, caster])
	return list


# The grid is too coarse for a cliff. Its corners move to the shore itself, the upper
# ones to the brink and the lower ones right below, so the rock follows the outline.
func _brink(k: int) -> Vector3:
	var at: Vector2 = coast.edge[k]
	var here := (Vector2(k % _stride, k / _stride) - _offset) * _cell
	var off := here - at
	var soft := coast.sand[k]
	if off.length() > 0.001:
		at += off.normalized() * (0.06 if coast.reach[k] > 0.0 else 0.015)
	at = at.lerp(here, smoothstep(0.55, 0.85, soft))
	return Vector3(at.x, heights[k], at.y)


static func _mesh(vertices: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


## Running totals of the corners whose ground is not level on all sides, so that any
## block can be asked how many it holds.
func _restlessness() -> PackedInt32Array:
	var sums := PackedInt32Array()
	sums.resize((_stride + 1) * (_grid.y + 2))
	var tall := heights
	var wide := _stride + 1
	var edge := _grid.x
	for y in _grid.y + 1:
		var start := y * _stride
		var up := mini(y, 1) * _stride
		var down := mini(_grid.y - y, 1) * _stride
		var count := 0
		var before := tall[start]
		var h := before
		for k in range(start, start + edge + 1):
			var next := tall[k + 1] if k < start + edge else h
			if h != before or h != next or h != tall[k - up] or h != tall[k + down]:
				count += 1
			# One line down and one column in, because the first of each stay empty.
			var slot := k + y + wide + 1
			sums[slot] = sums[slot - wide] + count
			before = h
			h = next
	return sums


func _split(x: int, y: int, size: int, restless: PackedInt32Array, fine: PackedInt32Array, level: PackedInt32Array) -> void:
	var across := mini(size, _grid.x - x)
	var deep := mini(size, _grid.y - y)
	if across <= 0 or deep <= 0:
		return
	var wide := _stride + 1
	var top := x + y * wide
	var base := top + (deep + 1) * wide
	var count := restless[base + across + 1] - restless[base] - restless[top + across + 1] + restless[top]
	if count == 0 and across > 1 and deep > 1:
		# The sea floor is level too, and nobody ever sees it.
		if coast and heights[x + y * _stride] == Coastline.FLOOR:
			return
		level.append_array([x, y, across, deep])
	elif size <= FINEST or count > (across + 1) * (deep + 1) * 0.9:
		fine.append_array([x, y, across, deep])
	else:
		var half := size >> 1
		_split(x, y, half, restless, fine, level)
		_split(x + half, y, half, restless, fine, level)
		_split(x, y + half, half, restless, fine, level)
		_split(x + half, y + half, half, restless, fine, level)


## Wheel tracks in red, trodden soil in green and shingle in blue, one texel for each
## corner of the grid. The shader blends them over the same triangles a full mesh had.
## On a map with a sea, alpha is 0.5, more toward sand and less toward cliffs.
func cover() -> Texture2D:
	if coast:
		return _coastal_cover()
	var bytes := PackedByteArray()
	bytes.resize(heights.size() * 3)
	var slot := 0
	for amount in _trail:
		if amount > 0.0:
			bytes[slot] = int(amount * 255.0)
		slot += 3
	slot = 1
	for amount in _soil:
		if amount > 0.0:
			bytes[slot] = int(amount * 255.0)
		slot += 3
	slot = 2
	for amount in _shore:
		if amount > 0.0:
			bytes[slot] = int(amount * 255.0)
		slot += 3
	return ImageTexture.create_from_image(Image.create_from_data(_stride, _grid.y + 1, false, Image.FORMAT_RGB8, bytes))


func _coastal_cover() -> Texture2D:
	var bytes := PackedByteArray()
	bytes.resize(heights.size() * 4)
	var slot := 0
	for k in heights.size():
		bytes[slot] = int(_trail[k] * 255.0)
		bytes[slot + 1] = int(_soil[k] * 255.0)
		bytes[slot + 2] = int(_shore[k] * 255.0)
		bytes[slot + 3] = int((0.5 + 0.5 * _strand(k) - 0.5 * _crags[k]) * 255.0)
		slot += 4
	return ImageTexture.create_from_image(Image.create_from_data(_stride, _grid.y + 1, false, Image.FORMAT_RGBA8, bytes))


## Metres from the sea's shore in red, reflected skyline in green and the depth of lakes
## and of the ocean around the map in blue, and how sandy the shore is in alpha. Half floats keep the breakers smooth.
func soundings() -> Texture2D:
	var skyline := heights if _canopy.is_empty() else _canopy
	var values := PackedFloat32Array()
	values.resize(heights.size() * 4)
	var slot := 0
	for k in heights.size():
		var d := coast.reach[k]
		values[slot] = maxf(d, 0.0)
		values[slot + 1] = maxf(skyline[k], 0.0)
		values[slot + 2] = maxf(-heights[k], 0.0) if d <= 0.0 else 0.0
		values[slot + 3] = coast.sand[k]
		slot += 4
	var image := Image.create_from_data(_stride, _grid.y + 1, false, Image.FORMAT_RGBAF, values.to_byte_array())
	image.convert(Image.FORMAT_RGBAH)
	return ImageTexture.create_from_image(image)


## What the shader needs to find a place in cover().
func dress(material: ShaderMaterial) -> void:
	material.set_shader_parameter("cover", cover())
	material.set_shader_parameter("cell", _cell)
	material.set_shader_parameter("margin", _offset)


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
	# Most of a map is level ground, and zero already.
	var slot := 0
	for height in heights:
		if height < 0.0:
			bytes[slot] = mini(roundi(-height * 255.0), 255)
		slot += 2
	slot = 1
	for height in skyline:
		if height > 0.0:
			bytes[slot] = mini(roundi(height / 3.4 * 255.0), 255)
		slot += 2
	return ImageTexture.create_from_image(Image.create_from_data(_stride, _grid.y + 1, false, Image.FORMAT_RG8, bytes))
