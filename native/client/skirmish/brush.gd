extends RefCounted
## Draws like a CanvasItem, with the same calls, but in very few draw calls. A canvas
## starts a new one whenever it goes from a bar to a smooth line to a string and back,
## and for every smooth line. Here all shapes go into one array of triangles, in the
## order they were drawn. Text follows after them.
##
##   brush.draw_arc(...); brush.draw_rect(...); brush.draw_string(...)
##   brush.flush(canvas)                in _draw(), once everything is there
##
## A shape that comes after a text and covers part of it needs another layer, and the
## brush starts one by itself. `calls` is how many the last picture took.
##
## Smooth edges are made the way the engine makes them, measured on its own lines: a
## core that is narrower than the line, and a rim that fades out around it. An arc or a
## circle is worked out once and then only moved. figure() does that for a whole sign.
const FEATHER := 1.25
## Shapes and colours kept. A zoom makes new ones on every frame, so start afresh.
const KEPT := 800
const SEGMENTS := 64
const MITRE := 3.0


## Corners of quads, in three kinds: painted, painted on one side only, and painted in
## one corner only.
class Shape:
	var solid := PackedVector2Array()
	var rim := PackedVector2Array()
	var tip := PackedVector2Array()
	var points := PackedVector2Array()

	func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
		solid.append(a)
		solid.append(b)
		solid.append(c)
		solid.append(d)

	## From the painted edge a to b, out to the clear edge c to d.
	func edge(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
		rim.append(a)
		rim.append(b)
		rim.append(c)
		rim.append(d)

	func corner(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
		tip.append(a)
		tip.append(b)
		tip.append(c)
		tip.append(d)

	func close() -> Shape:
		points = solid + rim + tip
		return self

	func line(from: Vector2, to: Vector2, wide: float, smooth: bool) -> void:
		# A fleet can show thousands of dashes. A straight segment needs
		# no temporary polyline or joins, just the same strip and end caps.
		var along := (to - from).normalized()
		var half := core(wide) if smooth else wide * 0.5
		var side := along.orthogonal()
		var inner := side * half
		quad(from + inner, to + inner, to - inner, from - inner)
		if smooth:
			var soft := rim_of(wide)
			var outer := side * (half + soft)
			edge(from + inner, to + inner, to + outer, from + outer)
			edge(from - inner, to - inner, to - outer, from - outer)
			_end(from, -along, half, soft)
			_end(to, along, half, soft)

	## A line with any number of bends. One that ends where it began has no ends.
	func stroke(way: PackedVector2Array, wide: float, smooth: bool) -> void:
		var last := way.size() - 1
		if last < 1:
			return
		var half := core(wide) if smooth else wide * 0.5
		var soft := rim_of(wide)
		var loop := last > 1 and way[0].distance_to(way[last]) < 0.01
		var before := (way[last] - way[last - 1]).normalized() if loop else Vector2.ZERO
		var p := Vector2.ZERO
		var side := Vector2.ZERO
		for i in last + 1:
			var at := way[i]
			var ahead := before
			if i < last:
				ahead = (way[i + 1] - at).normalized()
			elif loop:
				ahead = (way[1] - way[0]).normalized()
			if i == 0 and not loop:
				before = ahead
			var out := ahead.orthogonal()
			if ahead != before:
				var middle := (before + ahead).normalized()
				if middle != Vector2.ZERO:
					out = middle.orthogonal()
					out *= minf(1.0 / maxf(out.dot(ahead.orthogonal()), 0.001), MITRE)
			if i > 0:
				quad(p + side * half, at + out * half, at - out * half, p - side * half)
				if smooth:
					edge(p + side * half, at + out * half, at + out * (half + soft), p + side * (half + soft))
					edge(p - side * half, at - out * half, at - out * (half + soft), p - side * (half + soft))
			p = at
			side = out
			before = ahead
		if smooth and not loop:
			_end(way[0], (way[0] - way[1]).normalized(), half, soft)
			_end(way[last], (way[last] - way[last - 1]).normalized(), half, soft)

	func _end(at: Vector2, away: Vector2, half: float, soft: float) -> void:
		var out := away.orthogonal()
		var far := at + away * soft
		var inner := out * half
		var outer := out * (half + soft)
		edge(at + inner, at - inner, far - inner, far + inner)
		corner(at - inner, at - outer, far - outer, far - inner)
		corner(at + inner, at + outer, far + outer, far + inner)

	func arc(radius: float, from: float, to: float, count: int, wide: float, smooth: bool) -> void:
		var way := PackedVector2Array()
		for i in count:
			way.append(Vector2.from_angle(lerpf(from, to, float(i) / (count - 1))) * radius)
		stroke(way, wide, smooth)

	static func rim_of(wide: float) -> float:
		return FEATHER * minf(wide * 0.5, 1.0)

	## From the middle of a smooth line to where it starts to fade.
	static func core(wide: float) -> float:
		return wide * 0.5 - lerpf(wide * 0.25, FEATHER * 0.25, clampf(wide / 2.5 - 1.0, 0.0, 1.0))

	func disc(radius: float, smooth: bool) -> void:
		var ring := PackedVector2Array()
		for i in SEGMENTS + 1:
			ring.append(Vector2.from_angle(TAU * i / SEGMENTS))
		var near := maxf(0.0, radius - FEATHER * 0.25) if smooth else radius
		for i in range(0, SEGMENTS, 2):
			quad(Vector2.ZERO, ring[i] * near, ring[i + 1] * near, ring[i + 2] * near)
		if smooth:
			var far := near + FEATHER
			for i in SEGMENTS:
				edge(ring[i] * near, ring[i + 1] * near, ring[i + 1] * far, ring[i] * far)


## One colour, as long as anyone needed it, for each kind of corner.
class Tint:
	var color: Color
	var solid := PackedColorArray()
	var rim := PackedColorArray()
	var tip := PackedColorArray()

	func _init(tint: Color) -> void:
		color = tint
		var clear := Color(tint, 0.0)
		solid = PackedColorArray([tint, tint, tint, tint])
		rim = PackedColorArray([tint, tint, clear, clear])
		tip = PackedColorArray([tint, clear, clear, clear])

	static func grown(row: PackedColorArray, size: int) -> PackedColorArray:
		while row.size() < size:
			row.append_array(row)
		return row


## Shapes on top of each other that always come together. Some have the colour asked
## for and others keep their own.
class Figure:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var reach := 0.0
	# The same figure in the colours it was last wanted in.
	var dyed := {}


const INK := Color(1, 0, 1, 1)

## Draw calls and layers of the last picture.
var calls := 0
var layers := 0
## Shapes worked out since the last picture, for tests.
var made := 0
var _points := PackedVector2Array()
var _colors := PackedColorArray()
# Text, as [place, font, size, outline, text, position, colour].
var _texts := []
var _glows := []
var _at := Transform2D.IDENTITY
var _moved := false
var _shapes := {}
var _figures := {}
var _tints := {}
var _canvas: CanvasItem
static var _corners := PackedInt32Array()
# The corners' order for a picture of as many quads as the last one.
var _order := PackedInt32Array()


## Name the canvas before the first call, for the layers that come out early.
func begin(canvas: CanvasItem) -> void:
	_canvas = canvas
	calls = 0
	layers = 0
	made = 0
	draw_set_transform_matrix(Transform2D.IDENTITY)


func draw_set_transform(at: Vector2, turn := 0.0, size := Vector2.ONE) -> void:
	_at = Transform2D(turn, size, 0.0, at)
	_moved = true


func draw_set_transform_matrix(at: Transform2D) -> void:
	_at = at
	_moved = at != Transform2D.IDENTITY


# Shapes -----------------------------------------------------------------------

func draw_rect(box: Rect2, tint: Color, filled := true, wide := -1.0, smooth := false) -> void:
	if not filled:
		var shape := Shape.new()
		shape.stroke(PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y), box.position]),
			maxf(wide, 1.0), smooth)
		_add(shape.close(), Vector2.ZERO, tint, box.grow(wide))
		return
	_make_room(box)
	var far := box.end
	var row := PackedVector2Array([box.position, Vector2(far.x, box.position.y), far, Vector2(box.position.x, far.y)])
	_points.append_array(_at * row if _moved else row)
	_colors.append_array(PackedColorArray([tint, tint, tint, tint]))


func draw_line(from: Vector2, to: Vector2, tint: Color, wide := 1.0, smooth := false) -> void:
	var shape := Shape.new()
	shape.line(from, to, wide, smooth)
	_add(shape.close(), Vector2.ZERO, tint, Rect2(from, Vector2.ZERO).expand(to).grow(wide))


func draw_polyline(way: PackedVector2Array, tint: Color, wide := 1.0, smooth := false) -> void:
	var shape := Shape.new()
	shape.stroke(way, wide, smooth)
	_add(shape.close(), Vector2.ZERO, tint, _bounds(way).grow(wide))


func draw_dashed_line(from: Vector2, to: Vector2, tint: Color, wide := 1.0, dash := 2.0, aligned := true, smooth := false) -> void:
	var long := from.distance_to(to)
	var shape := Shape.new()
	if long < dash or dash <= 0.0:
		shape.line(from, to, wide, smooth)
	else:
		var way := (to - from) / long
		var steps := ceili(long / dash) if aligned else floori(long / dash)
		if steps % 2 == 0:
			steps -= 1
		var start := from + way * ((long - steps * dash) * 0.5 if aligned else 0.0)
		for i in range(0, steps, 2):
			# The first and the last dash reach to the very ends.
			shape.line(from if aligned and i == 0 else start + way * dash * i,
				to if aligned and i == steps - 1 else start + way * dash * (i + 1), wide, smooth)
	_add(shape.close(), Vector2.ZERO, tint, Rect2(from, Vector2.ZERO).expand(to).grow(wide))


func draw_arc(center: Vector2, radius: float, from: float, to: float, count: int, tint: Color, wide := 1.0, smooth := false) -> void:
	var key := [radius, from, to, count, wide, smooth]
	var shape: Shape = _shapes.get(key)
	if shape == null:
		shape = Shape.new()
		shape.arc(radius, from, to, count, wide, smooth)
		_keep(key, shape)
	_add(shape, center, tint, Rect2(center, Vector2.ZERO).grow(radius + wide))


func draw_circle(center: Vector2, radius: float, tint: Color, filled := true, wide := -1.0, smooth := false) -> void:
	if not filled:
		draw_arc(center, radius, 0.0, TAU, SEGMENTS + 1, tint, wide, smooth)
		return
	var key := [radius, smooth]
	var shape: Shape = _shapes.get(key)
	if shape == null:
		shape = Shape.new()
		shape.disc(radius, smooth)
		_keep(key, shape)
	_add(shape, center, tint, Rect2(center, Vector2.ZERO).grow(radius))


func draw_colored_polygon(way: PackedVector2Array, tint: Color) -> void:
	var shape := Shape.new()
	var corners := Geometry2D.triangulate_polygon(way)
	for i in range(0, corners.size(), 3):
		shape.quad(way[corners[i]], way[corners[i + 1]], way[corners[i + 2]], way[corners[i + 2]])
	_add(shape.close(), Vector2.ZERO, tint, _bounds(way))


## A sign that looks the same wherever it stands. The first time this key is asked for,
## `draw` draws it on the brush around (0, 0), with INK for whatever gets the colour.
## After that it is only moved and dyed. No text in there.
func figure(key: Variant, center: Vector2, tint: Color, draw: Callable) -> void:
	var sign: Figure = _figures.get(key)
	if sign == null:
		if _figures.size() >= KEPT:
			_figures.clear()
		sign = _record(draw)
		_figures[key] = sign
		made += 1
	var colors: Variant = sign.dyed.get(tint)
	if colors == null:
		if sign.dyed.size() >= 16:
			sign.dyed.clear()
		colors = sign.colors.duplicate()
		for i in colors.size():
			var ink: Color = colors[i]
			if ink.r == 1.0 and ink.g == 0.0 and ink.b == 1.0:
				colors[i] = Color(tint, tint.a * ink.a)
		sign.dyed[tint] = colors
	if not _texts.is_empty():
		_make_room(Rect2(center, Vector2.ZERO).grow(sign.reach))
	_points.append_array((_at.translated_local(center) if _moved else Transform2D(0.0, center)) * sign.points)
	_colors.append_array(colors)


func _record(draw: Callable) -> Figure:
	var held := [_points, _colors, _texts, _at, _moved]
	_points = PackedVector2Array()
	_colors = PackedColorArray()
	_texts = []
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw.call()
	var sign := Figure.new()
	sign.points = _points
	sign.colors = _colors
	for point in _points:
		sign.reach = maxf(sign.reach, maxf(absf(point.x), absf(point.y)))
	_points = held[0]
	_colors = held[1]
	_texts = held[2]
	_at = held[3]
	_moved = held[4]
	return sign


## Soft light under everything else of its layer.
func draw_texture_rect(texture: Texture2D, box: Rect2, _tile: bool, tint := Color.WHITE) -> void:
	_glows.append([texture, box, tint])


func _keep(key: Array, shape: Shape) -> void:
	if _shapes.size() >= KEPT:
		_shapes.clear()
	made += 1
	_shapes[key] = shape.close()


static func _bounds(way: PackedVector2Array) -> Rect2:
	var box := Rect2(way[0], Vector2.ZERO)
	for point in way:
		box = box.expand(point)
	return box


func _add(shape: Shape, center: Vector2, tint: Color, box: Rect2) -> void:
	_make_room(box)
	if _moved:
		_points.append_array(_at.translated_local(center) * shape.points)
	elif center != Vector2.ZERO:
		_points.append_array(Transform2D(0.0, center) * shape.points)
	else:
		_points.append_array(shape.points)
	var paint: Tint = _tints.get(tint)
	if paint == null:
		if _tints.size() >= KEPT:
			_tints.clear()
		paint = Tint.new(tint)
		_tints[tint] = paint
	var size := shape.solid.size()
	if size:
		paint.solid = Tint.grown(paint.solid, size)
		_colors.append_array(paint.solid if paint.solid.size() == size else paint.solid.slice(0, size))
	size = shape.rim.size()
	if size:
		paint.rim = Tint.grown(paint.rim, size)
		_colors.append_array(paint.rim if paint.rim.size() == size else paint.rim.slice(0, size))
	size = shape.tip.size()
	if size:
		paint.tip = Tint.grown(paint.tip, size)
		_colors.append_array(paint.tip if paint.tip.size() == size else paint.tip.slice(0, size))


# Text -------------------------------------------------------------------------

func draw_string(font: Font, at: Vector2, text: String, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, size := 16, tint := Color.WHITE) -> void:
	_write(font, at, text, align, width, size, 0, tint)


func draw_string_outline(font: Font, at: Vector2, text: String, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, size := 16, outline := 1, tint := Color.WHITE) -> void:
	_write(font, at, text, align, width, size, outline, tint)


func _write(font: Font, at: Vector2, text: String, align: int, width: float, size: int, outline: int, tint: Color) -> void:
	var long := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if width >= 0.0:
		long = minf(long, width)
	var left := at.x + ((width - long) * 0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else 0.0)
	var box := Rect2(left, at.y - size, long, size * 1.3)
	# The letters lie on their own outline, and on nobody else's.
	for other: Array in _texts:
		if other[4] != text and other[0].intersects(box):
			flush(_canvas)
			break
	_texts.append([box, font, size, outline, text, at, tint, align, width])


## A shape over a text that is already there needs a layer above it.
func _make_room(box: Rect2) -> void:
	if _texts.is_empty():
		return
	if _moved:
		box = _at * box
	for text: Array in _texts:
		if text[0].intersects(box):
			flush(_canvas)
			return


# The picture ------------------------------------------------------------------

## Draw what has come together: lights, shapes, then text by size, outlines first.
func flush(canvas: CanvasItem) -> void:
	if _points.is_empty() and _texts.is_empty() and _glows.is_empty():
		return
	layers += 1
	for glow: Array in _glows:
		canvas.draw_texture_rect(glow[0], glow[1], false, glow[2])
	calls += mini(1, _glows.size())
	_glows.clear()
	if not _points.is_empty():
		var quads := _points.size() / 4
		if _order.size() != quads * 6:
			_order = _indices(quads)
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _order, _points, _colors)
		calls += 1
		_points.clear()
		_colors.clear()
	if _texts.is_empty():
		return
	var groups := {}
	for outlined: bool in [true, false]:
		for text: Array in _texts:
			if (text[3] > 0) == outlined:
				var key := [text[1], text[2], text[3]]
				if not groups.has(key):
					groups[key] = []
				groups[key].append(text)
	for key: Array in groups:
		for text: Array in groups[key]:
			if key[2] > 0:
				canvas.draw_string_outline(key[0], text[5], text[4], text[7], text[8], key[1], key[2], text[6])
			else:
				canvas.draw_string(key[0], text[5], text[4], text[7], text[8], key[1], text[6])
	calls += groups.size()
	_texts.clear()


static func _indices(quads: int) -> PackedInt32Array:
	if _corners.size() < quads * 6:
		var first := _corners.size() / 6
		# Double small buffers. Above that, crossing a power of two by
		# one mark should cost at most another block of 4096 quads.
		var size := maxi(1024, nearest_po2(quads)) if quads <= 4096 else ceili(quads / 4096.0) * 4096
		var corners := _corners
		corners.resize(size * 6)
		# The first order to a fleet adds thousands of quads in one
		# frame. Write both triangles without allocating a list per index.
		for i in range(first, size):
			var at := i * 6
			var v := i * 4
			corners[at] = v
			corners[at + 1] = v + 1
			corners[at + 2] = v + 2
			corners[at + 3] = v
			corners[at + 4] = v + 2
			corners[at + 5] = v + 3
		_corners = corners
	return _corners.slice(0, quads * 6)
