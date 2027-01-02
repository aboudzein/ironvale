extends RefCounted
## Signs that say what something hits: a tank, a plane and a ship, in the outlines that
## stand in front of the guns in the field. Each lies in the same place wherever it is
## shown, lit when it can be hit and dark when it can't. The groups of cards have signs
## of their own beside them.
##
## All of them share one texture, so that every sign of a page is one call.
const Emblem = preload("res://client/models/emblem.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
## Light paint for the ground, sky for the air and water for the sea. The shapes alone
## are enough to tell them apart.
const TINTS := {"tank": Color("ffe3a0"), "plane": Color("9fd4ff"), "ship": Color("7fe3cf"), "shield": Color("cdb8ff"), "train": Color("eceeea"), "support": Color("eceeea")}
## What can't be hit keeps its outline, a little lighter than what it lies on.
const DARK := Color("424e53")
const CELL := 128
## How many pixels of the texture one unit of an outline has.
const UNIT := 56.0
## A shield in two parts with a seam between them.
const SHIELD: Array[Array] = [
	[Vector2(-0.05, 0.98), Vector2(-0.05, -1.0), Vector2(-0.50, -0.66), Vector2(-0.80, -0.12), Vector2(-0.84, 0.70)],
	[Vector2(0.05, 0.98), Vector2(0.05, -1.0), Vector2(0.50, -0.66), Vector2(0.80, -0.12), Vector2(0.84, 0.70)],
]
## The chevrons of a rank.
const TRAIN: Array[Array] = [
	[Vector2(-0.86, 0.10), Vector2(0.0, 0.80), Vector2(0.0, 0.36), Vector2(-0.86, -0.34)],
	[Vector2(0.86, 0.10), Vector2(0.0, 0.80), Vector2(0.0, 0.36), Vector2(0.86, -0.34)],
	[Vector2(-0.86, -0.56), Vector2(0.0, 0.14), Vector2(0.0, -0.30), Vector2(-0.86, -1.0)],
	[Vector2(0.86, -0.56), Vector2(0.0, 0.14), Vector2(0.0, -0.30), Vector2(0.86, -1.0)],
]
static var _cut := {}


## One sign by name, cut out of the shared texture. It fills a place with `artwork`.
static func picture(name: String) -> Texture2D:
	if _cut.is_empty():
		_engrave()
	return _cut[name]


static func put(h, name: String, r: Rect2, tint: Color) -> void:
	h.artwork(picture(name), r, tint)


## What `kind` can hit, one place below the other or side by side, in `layers`. Nothing
## for whatever has no weapon. `faint` is for cards that can't be bought yet.
static func targets(h, layers, r: Rect2, kind: String, faint := false) -> void:
	var all := Rulebook.strikes(kind)
	if all.is_empty():
		return
	var upright := r.size.y > r.size.x
	var step := (r.size / all.size()) * (Vector2(0, 1) if upright else Vector2(1, 0))
	var cell := Vector2(r.size.x, step.y - 1) if upright else Vector2(step.x - 1, r.size.y)
	for i in all.size():
		var place := Rect2(r.position + step * i, cell)
		var name: String = all[i][0]
		var lit: bool = all[i][1]
		var tint: Color = TINTS[name] if lit else DARK
		if faint:
			tint = tint.darkened(0.22)
		layers.marks.append(func():
			h.draw_rect(place, Color(0.03, 0.045, 0.05, 0.82))
			if lit:
				h.draw_rect(place, Color(tint, 0.20))
				# A lit place has an edge as well, toward what it belongs to.
				h.draw_rect(Rect2(place.position, Vector2(1.5, place.size.y) if upright else Vector2(place.size.x, 1.5)), tint))
		layers.signs.append(func(): put(h, name, place.grow_individual(-2.5 if upright else -1.5, -1.5, -1.0 if upright else -1.5, -1.5), tint))


# --- The texture -----------------------------------------------------------------

static func _engrave() -> void:
	var shapes := {"tank": Emblem.TANK, "ship": Emblem.SHIP, "shield": SHIELD, "train": TRAIN}
	shapes.plane = []
	for piece in Emblem.JET:
		for side: float in [-1.0, 1.0]:
			shapes.plane.append(piece.map(func(p: Vector2) -> Vector2: return Vector2(p.x * side, p.y) * 1.18))
	# Waves that spread from a mast.
	shapes.support = [_arc(Vector2(-0.62, -0.62), 0.0, 0.26, TAU)]
	for ring in [[0.56, 0.82], [1.12, 1.38]]:
		shapes.support.append_array(_bow(Vector2(-0.62, -0.62), ring[0], ring[1]))
	var image := Image.create(CELL * shapes.size(), CELL, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, 0))
	var places := {}
	for name: String in shapes:
		var middle := Vector2((places.size() + 0.5) * CELL, CELL * 0.5)
		var bounds := Rect2(middle, Vector2.ZERO)
		for piece: Array in shapes[name]:
			var outline := PackedVector2Array(piece.map(func(p: Vector2) -> Vector2: return middle + Vector2(p.x, -p.y) * UNIT))
			_fill(image, outline)
			for p in outline:
				bounds = bounds.expand(p)
		places[name] = bounds.grow(2)
	image.generate_mipmaps()
	var sheet := ImageTexture.create_from_image(image)
	for name: String in places:
		var part := AtlasTexture.new()
		part.atlas = sheet
		part.region = places[name]
		_cut[name] = part


## A convex outline, row by row. That is quick enough to do in the frame that asks.
static func _fill(image: Image, outline: PackedVector2Array) -> void:
	var top := INF
	var bottom := -INF
	for p in outline:
		top = minf(top, p.y)
		bottom = maxf(bottom, p.y)
	for y in range(floori(top), ceili(bottom)):
		var left := INF
		var right := -INF
		for i in outline.size():
			var a := outline[i]
			var b := outline[(i + 1) % outline.size()]
			if (a.y > y + 0.5) != (b.y > y + 0.5):
				var x := lerpf(a.x, b.x, (y + 0.5 - a.y) / (b.y - a.y))
				left = minf(left, x)
				right = maxf(right, x)
		if right > left:
			image.fill_rect(Rect2i(roundi(left), y, roundi(right) - roundi(left), 1), Color.WHITE)


static func _arc(middle: Vector2, from: float, radius: float, turn: float) -> Array:
	return range(16).map(func(i): return middle + Vector2.from_angle(from + turn * i / 16.0) * radius)


static func _bow(middle: Vector2, near: float, far: float) -> Array:
	var list := []
	for i in 10:
		var a := Vector2.from_angle(PI * 0.5 * i / 10.0)
		var b := Vector2.from_angle(PI * 0.5 * (i + 1) / 10.0)
		list.append([middle + a * near, middle + a * far, middle + b * far, middle + b * near])
	return list
