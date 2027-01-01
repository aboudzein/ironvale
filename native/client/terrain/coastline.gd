extends RefCounted
## The sea of a map as the land and the water need it: how far every corner of the
## relief grid lies from the shore, and whether that shore is sand or rock.
##
## Sand is where a Landing Craft can unload, and the rules decide that. A piece of coast
## is sand if a soldier fits behind it, and rock if something blocks the ground there.
## So whatever a map's author draws, the picture tells the truth about it.
##
##   reach    metres to the shore, more than 0 at sea, exact up to BAND
##   sand     0 rock to 1 sand, of the nearest shore
##   edge     the nearest point of the shore, for corners about a cell away from it
##   chart()  the same in large cells for open water, with how exposed it is
const Land = preload("res://game/terrain.gd")
## Nobody sees a hair's breadth further out than this, so the large cells will do.
const BAND := 3.0
## Grid corners to a side of a large cell.
const COARSE := 3
## The sea floor in metres. Water hides it, and level ground needs no triangles.
const FLOOR := -0.62
## A box this many metres around a place tells a harbour from the open sea.
const OPEN := 11.0

var reach := PackedFloat32Array()
var sand := PackedFloat32Array()
var edge := {}
## The shore as [from, to, sand at from, sand at to, out], in metres. `out` is a unit
## vector toward the sea.
var shore := []
var far := PackedFloat32Array()
var open := PackedFloat32Array()
var beach := PackedFloat32Array()
var size: Vector2i
var _stride: int
var _rows: int
var _cell: Vector2
var _offset: Vector2


func _init(stride: int, rows: int, cell: Vector2, offset: Vector2) -> void:
	_stride = stride
	_rows = rows
	_cell = cell
	_offset = offset
	reach.resize(stride * rows)
	reach.fill(-BAND)
	sand.resize(stride * rows)
	var rings := []
	for outline: Array in Land.current.sea:
		rings.append(_ring(outline))
	_flood(rings)
	_trace()
	for rock: Vector3 in Land.ROCKS:
		if Land.water(Vector2(rock.x, rock.y)):
			_reef(Vector2(rock.x, rock.y) * Land.GROUND / 100.0, rock.z * 0.0078)


## Whether a soldier can step ashore at a point of the coast. `out` points toward the sea.
static func landable(pos: Vector2, out: Vector2) -> bool:
	return Land.inside(pos) and not Land.blocked(pos - out * 62.0 / Land.GROUND, 40.0) and not Land.blocked(pos - out * 100.0 / Land.GROUND, 40.0)


# Water that runs off the map runs on to the horizon.
static func _ring(outline: Array) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for p: Vector2 in outline:
		var over := p - p.clamp(Vector2.ZERO, Land.WORLD)
		ring.append((p + over * 6.0) * Land.GROUND / 100.0)
	return ring


# Every row of the grid crosses the outlines an even number of times, and between an
# odd crossing and the next one lies water.
func _flood(rings: Array) -> void:
	var hits := []
	for y in _rows:
		hits.append(PackedFloat32Array())
	for ring: PackedVector2Array in rings:
		for i in ring.size():
			var a := ring[i - 1] / _cell + _offset
			var b := ring[i] / _cell + _offset
			if a.y > b.y:
				var swap := a
				a = b
				b = swap
			for y in range(maxi(ceili(a.y), 0), mini(ceili(b.y), _rows)):
				hits[y].append(a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y))
	for y in _rows:
		var row: PackedFloat32Array = hits[y]
		row.sort()
		for i in range(0, row.size() - 1, 2):
			for x in range(maxi(ceili(row[i]), 0), mini(ceili(row[i + 1]), _stride)):
				reach[x + y * _stride] = BAND


func _trace() -> void:
	for outline: Array in Land.current.sea:
		var count: int = outline.size()
		var points := []
		var outs := []
		var flat := PackedFloat32Array()
		for i in count:
			var a: Vector2 = outline[i] * Land.GROUND / 100.0
			var b: Vector2 = outline[(i + 1) % count] * Land.GROUND / 100.0
			var middle := (a + b) * 0.5
			var out := (b - a).orthogonal().normalized()
			if not Land.water((middle + out * 0.06) * 100.0 / Land.GROUND):
				out = -out
			points.append(a)
			outs.append(out)
			flat.append(1.0 if landable(middle * 100.0 / Land.GROUND, out) else 0.0)
		# One kind of shore turns into the other within a few steps.
		for turn in 2:
			var before := flat.duplicate()
			for i in count:
				flat[i] = (before[i - 1] + before[i] * 2.0 + before[(i + 1) % count]) * 0.25
		for i in count:
			var a: Vector2 = points[i]
			var b: Vector2 = points[(i + 1) % count]
			if not Land.inside(a * 100.0 / Land.GROUND) and not Land.inside(b * 100.0 / Land.GROUND):
				var over := Vector2.ONE * 3.0
				if Rect2(-over, Land.WORLD * Land.GROUND / 100.0 + over * 2.0).has_point(a) and Rect2(-over, Land.WORLD * Land.GROUND / 100.0 + over * 2.0).has_point(b):
					_bank(a, b, 0.0, 0.0)
				continue
			var from := (flat[i - 1] + flat[i]) * 0.5
			var to := (flat[i] + flat[(i + 1) % count]) * 0.5
			shore.append([a, b, from, to, outs[i]])
			_bank(a, b, from, to)


func _bank(a: Vector2, b: Vector2, from: float, to: float) -> void:
	var lo := ((a.min(b) - Vector2.ONE * BAND) / _cell + _offset).ceil().max(Vector2.ZERO)
	var hi := ((a.max(b) + Vector2.ONE * BAND) / _cell + _offset).floor().min(Vector2(_stride - 1, _rows - 1))
	var along := b - a
	var length := maxf(along.length_squared(), 0.000001)
	# The foot of a cliff takes in every corner that a face on the slant can reach.
	var close := _cell.x * 0.75
	var foot := _cell.x * 1.48
	for y in range(int(lo.y), int(hi.y) + 1):
		var py := (y - _offset.y) * _cell.y - a.y
		for x in range(int(lo.x), int(hi.x) + 1):
			var px := (x - _offset.x) * _cell.x - a.x
			var t := clampf((px * along.x + py * along.y) / length, 0.0, 1.0)
			var dx := px - along.x * t
			var dy := py - along.y * t
			var d := sqrt(dx * dx + dy * dy)
			var k := x + y * _stride
			if d < absf(reach[k]):
				reach[k] = d if reach[k] > 0.0 else -d
				sand[k] = from + (to - from) * t
				if d < (close if reach[k] < 0.0 else foot):
					edge[k] = a + along * t


func _reef(at: Vector2, radius: float) -> void:
	var room := Vector2.ONE * (radius + BAND)
	var lo := Vector2i(((at - room) / _cell + _offset).ceil()).max(Vector2i.ZERO)
	var hi := Vector2i(((at + room) / _cell + _offset).floor()).min(Vector2i(_stride - 1, _rows - 1))
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var k := x + y * _stride
			var d := ((Vector2(x, y) - _offset) * _cell).distance_to(at) - radius
			if reach[k] > d:
				# A reef barely breaks the surface, so the water goes on over it.
				reach[k] = maxf(d, 0.02)
				sand[k] = 0.0


## Distance, exposure and kind of shore in large cells, out to where nobody can tell.
## `heights` adds the lakes and the ocean around the map.
func survey(heights: PackedFloat32Array) -> void:
	size = Vector2i((_stride - 1) / COARSE + 1, (_rows - 1) / COARSE + 1)
	var count := size.x * size.y
	far.resize(count)
	open.resize(count)
	beach.resize(count)
	var wide := size.x + 1
	var sums := PackedInt32Array()
	sums.resize(wide * (size.y + 1))
	for y in size.y:
		var line := 0
		for x in size.x:
			var k := x * COARSE + y * COARSE * _stride
			var wet := heights[k] < -0.085
			far[x + y * size.x] = (absf(reach[k]) if absf(reach[k]) < BAND else 1000.0) if wet else 0.0
			beach[x + y * size.x] = sand[k]
			line += 1 if wet else 0
			sums[x + 1 + (y + 1) * wide] = sums[x + 1 + y * wide] + line
	var step := _cell.x * COARSE
	# Hand the distance on from cell to cell, once toward each corner of the map.
	var slant := step * 1.414
	for turn in [1, -1]:
		var back: int = -turn
		var across: int = -turn * size.x
		for v in range(1, size.y):
			var y: int = v if turn > 0 else size.y - 1 - v
			for u in range(1, size.x - 1):
				var k: int = (u if turn > 0 else size.x - 1 - u) + y * size.x
				var best := far[k]
				if best <= step:
					continue
				var from := k
				if far[k + back] + step < best:
					best = far[k + back] + step
					from = k + back
				if far[k + across] + step < best:
					best = far[k + across] + step
					from = k + across
				if far[k + across - 1] + slant < best:
					best = far[k + across - 1] + slant
					from = k + across - 1
				if far[k + across + 1] + slant < best:
					best = far[k + across + 1] + slant
					from = k + across + 1
				if from != k:
					far[k] = best
					beach[k] = beach[from]
	# The sweeps leave out the rim. It carries on what lies next to it.
	for x in size.x:
		for pair: Array in [[0, 1], [size.y - 1, size.y - 2]]:
			far[x + pair[0] * size.x] = far[clampi(x, 1, size.x - 2) + pair[1] * size.x]
	for y in size.y:
		far[y * size.x] = far[1 + y * size.x]
		far[size.x - 1 + y * size.x] = far[size.x - 2 + y * size.x]
	var box := maxi(1, roundi(OPEN / step))
	for y in size.y:
		for x in size.x:
			var x0 := maxi(x - box, 0)
			var x1 := mini(x + box + 1, size.x)
			var y0 := maxi(y - box, 0)
			var y1 := mini(y + box + 1, size.y)
			var wet := sums[x1 + y1 * wide] - sums[x0 + y1 * wide] - sums[x1 + y0 * wide] + sums[x0 + y0 * wide]
			open[x + y * size.x] = float(wet) / ((x1 - x0) * (y1 - y0))


	# Far from both, the water can't tell which of two shores is the nearer one.
	var blur := Image.create_from_data(size.x, size.y, false, Image.FORMAT_RF, beach.to_byte_array())
	blur.resize(maxi(size.x / 9, 2), maxi(size.y / 9, 2), Image.INTERPOLATE_TRILINEAR)
	blur.resize(size.x, size.y, Image.INTERPOLATE_CUBIC)
	beach = blur.get_data().to_float32_array()


## How open the water is at a place in metres, from 0 in a pond to 1 at sea.
func exposure(at: Vector2) -> float:
	var p := Vector2i(((at / _cell + _offset) / COARSE).round()).clamp(Vector2i.ZERO, size - Vector2i.ONE)
	return open[p.x + p.y * size.x]


## Distance in metres in red, exposure in green, sand in blue, and in alpha how close an
## offshore deposit is, from 1 above it to 0 at two metres.
func chart() -> Texture2D:
	var values := PackedFloat32Array()
	values.resize(far.size() * 4)
	for i in far.size():
		values[i * 4] = minf(far[i], 40.0)
		values[i * 4 + 1] = open[i]
		values[i * 4 + 2] = beach[i]
	for point in Land.DEPOSITS:
		var at := (point * Land.GROUND / 100.0 / _cell + _offset) / COARSE
		for y in range(maxi(int(at.y) - 3, 0), mini(int(at.y) + 5, size.y)):
			for x in range(maxi(int(at.x) - 3, 0), mini(int(at.x) + 5, size.x)):
				var d := at.distance_to(Vector2(x, y)) * COARSE * _cell.x
				var k := (x + y * size.x) * 4 + 3
				values[k] = maxf(values[k], 1.0 - d * 0.5)
	var image := Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBAF, values.to_byte_array())
	image.convert(Image.FORMAT_RGBAH)
	return ImageTexture.create_from_image(image)
