extends RefCounted
## The radar is always north-up. The footprint follows all four corners of the
## playable area, including when the commander turns the camera.
const Terrain = preload("res://game/terrain.gd")
const Coastline = preload("res://client/terrain/coastline.gd")
static var _plate: ImageTexture
static var _revision := -1
const RESOLUTION := Vector2i(560, 372)
const FRAME := Color("739095")
const UNIT := Color("2b9dff")
const HOSTILE := Color("ff6548")
const SIGHT := Color("d8ffff")


# Rasterize the actual map once, clipping coastal ellipses at the radar bezel.
static func _patch(image: Image, shape: Vector4, color: Color) -> void:
	var scale := Vector2(RESOLUTION) / Terrain.WORLD
	var center := Vector2(shape.x, shape.y) * scale
	var radii := Vector2(shape.z, shape.w) * scale
	for y in range(maxi(0, ceili(center.y-radii.y)), mini(RESOLUTION.y, ceili(center.y+radii.y))):
		var dy := (y - center.y) / radii.y
		var span := radii.x * sqrt(maxf(0, 1.0 - dy*dy))
		var x := maxi(0, floori(center.x - span))
		var end := mini(RESOLUTION.x, ceili(center.x + span))
		if end > x:
			image.fill_rect(Rect2i(x, y, end-x, 1), color)


# Water between every pair of crossings of a row, then the shore in the two colours that
# tell where a Landing Craft can unload.
static func _sea(image: Image) -> void:
	var scale := Vector2(RESOLUTION) / Terrain.WORLD
	for y in RESOLUTION.y:
		var row := (y + 0.5) / scale.y
		var hits := []
		for outline: Array in Terrain.current.sea:
			for i in outline.size():
				var a: Vector2 = outline[i - 1]
				var b: Vector2 = outline[i]
				if (a.y > row) != (b.y > row):
					hits.append((a.x + (b.x - a.x) * (row - a.y) / (b.y - a.y)) * scale.x)
		hits.sort()
		for i in range(0, hits.size() - 1, 2):
			var from := clampi(roundi(hits[i]), 0, RESOLUTION.x)
			var to := clampi(roundi(hits[i + 1]), 0, RESOLUTION.x)
			if to > from:
				image.fill_rect(Rect2i(from, y, to - from, 1), Color("1f5a74"))
	for outline: Array in Terrain.current.sea:
		for i in outline.size():
			var a: Vector2 = outline[i - 1]
			var b: Vector2 = outline[i]
			var out := ((b - a) * Terrain.GROUND).orthogonal().normalized()
			var middle := (a + b) * 0.5
			if not Terrain.inside(middle):
				continue
			if not Terrain.water(middle + out * 6.0 / Terrain.GROUND):
				out = -out
			var sand := Coastline.landable(middle, out)
			var steps := maxi(1, ceili((b - a).length() * scale.x))
			for k in steps:
				var at := Vector2i(a.lerp(b, float(k) / steps) * scale - out * (1.0 if sand else 0.4))
				image.fill_rect(Rect2i(at - Vector2i.ONE, Vector2i(3, 3) if sand else Vector2i(2, 2)).intersection(Rect2i(Vector2i.ZERO, RESOLUTION)), Color("dcc794") if sand else Color("35322b"))
	for rock: Vector3 in Terrain.ROCKS:
		if Terrain.water(Vector2(rock.x, rock.y)):
			_patch(image, Vector4(rock.x, rock.y, maxf(rock.z, 34.0), maxf(rock.z, 34.0) * Terrain.ASPECT), Color("756d56"))


static func _terrain() -> ImageTexture:
	if _revision == Terrain.revision:
		return _plate
	var image := Image.create(RESOLUTION.x, RESOLUTION.y, false, Image.FORMAT_RGB8)
	image.fill(Color("596541"))
	for group in [Terrain.GROVES, Terrain.ROCKS]:
		for s: Vector3 in group:
			_patch(image, Vector4(s.x,s.y,s.z,s.z*Terrain.ASPECT), Color("314f32") if is_same(group, Terrain.GROVES) else Color("756d56"))
	for i in Terrain.EDGES.size():
		var e := Terrain.EDGES[i]
		var water := i in Terrain.LAKES
		_patch(image, e, Color("748973") if water else Color("7b7557"))
		_patch(image, Vector4(e.x,e.y,e.z*0.94,e.w*0.94), Color("245870") if water else Color("524f43"))
	if Terrain.coastal:
		_sea(image)
	_plate = ImageTexture.create_from_image(image)
	_revision = Terrain.revision
	return _plate


## The bay keeps its size for every map, so nothing below it ever shifts.
static func draw(h, bay: Rect2, rect: Rect2) -> void:
	var game = h.game
	var scale := rect.size / Terrain.WORLD
	h.plate(bay.grow(5), Color("5a6468"), Color("262c2f"), Color("07090a"), 4)
	h.draw_rect(bay.grow(2), Color("05090b"))
	h.draw_texture_rect(_terrain(), rect, false)
	h.draw_rect(rect, Color("0d36404a"))
	if h.fog_texture:
		h.draw_texture_rect(h.fog_texture, rect, false, Color("061822"))
	for i in range(1, 12):
		var a := rect.position + Vector2(rect.size.x * i / 12.0, 0)
		h.line(a, a + Vector2(0, rect.size.y), Color("72ceb625"))
	for i in range(1, 8):
		var a := rect.position + Vector2(0, rect.size.y * i / 8.0)
		h.line(a, a + Vector2(rect.size.x, 0), Color("72ceb625"))
	_footprint(h, rect, scale)
	for pos: Vector2 in Terrain.ORE:
		if game.intel.known(pos):
			var p := rect.position + pos * scale
			h.poly([p - Vector2(0,5), p + Vector2(5,0), p + Vector2(0,5), p - Vector2(5,0)], h.GOLD)
	for pos: Vector2 in Terrain.DEPOSITS:
		if game.intel.known(pos):
			deposit(h, rect.position + pos * scale, 4.5)
	for i in Terrain.SUPPLIES.size():
		if i not in game.claimed and game.intel.visible(Terrain.SUPPLIES[i]):
			var p: Vector2 = rect.position + Terrain.SUPPLIES[i] * scale
			h.draw_rect(Rect2(p - Vector2(1.2,4), Vector2(2.4,8)), h.GREEN)
			h.draw_rect(Rect2(p - Vector2(4,1.2), Vector2(8,2.4)), h.GREEN)
	for i in Terrain.CAMPS.size():
		if game.intel.known(Terrain.CAMPS[i]):
			var p: Vector2 = rect.position + Terrain.CAMPS[i] * scale
			_flag(h, p, UNIT if game.outposts.has(i) else h.GOLD)
	if game.no_rush:
		for truck: Dictionary in game.hauling.trucks.values():
			if Terrain.inside(truck.pos):
				var p: Vector2 = rect.position + truck.pos * scale
				h.draw_circle(p, 3.7, h.INK, true, -1, true)
				h.draw_circle(p, 2.7, h.GOLD if truck.cargo > 0 else h.WHITE, true, -1, true)
		var dispatch = game.directives.dispatch
		for site in dispatch.plans:
			var p: Vector2 = rect.position + site.pos * scale
			h.draw_rect(Rect2(p - Vector2(3,3), Vector2(6,6)), h.CYAN, false, 1.3)
		if dispatch.rally != dispatch.IDLE:
			var p: Vector2 = rect.position + dispatch.rally * scale
			h.draw_arc(p, 6, 0, TAU, 16, h.GOLD, 1.5, true)
			h.draw_circle(p, 1.8, h.GOLD)
	for index in game.buildings.size():
		var building: Dictionary = game.buildings[index]
		var p: Vector2 = rect.position + building.pos * scale
		var half := 4.5 if building.kind == "hq" else 3.0
		var block := Rect2(p - Vector2.ONE * half, Vector2.ONE * half * 2)
		h.draw_rect(block, UNIT if index not in h.view.sites else h.GOLD)
		h.draw_rect(block, h.WHITE, false, 1.0)
	for ally in game.army.units:
		var p: Vector2 = rect.position + ally.pos * scale
		h.draw_circle(p, 3.8, h.INK, true, -1, true)
		h.draw_circle(p, 3.0, h.GREEN if ally.id in h.view.army else h.CYAN, true, -1, true)
	for enemy in game.enemies:
		if game.intel.visible(enemy.pos):
			h.draw_circle(rect.position + enemy.pos * scale, 3.1, HOSTILE, true, -1, true)
		elif game.detected(enemy.pos):
			# A sensor return does not identify the vehicle or reveal terrain.
			h.draw_arc(rect.position + enemy.pos * scale, 4, 0, TAU, 16, h.GOLD, 1.7, true)
	var tank: Vector2 = rect.position + game.tank.pos * scale
	h.draw_circle(tank, 4.3, h.INK, true, -1, true)
	h.draw_circle(tank, 3.4, h.GREEN if h.view.tank_selected else h.CYAN, true, -1, true)
	if game.tank.moving:
		var end: Vector2 = rect.position + game.destination * scale
		h.draw_dashed_line(tank, end, h.CYAN, 1.5, 3.5, true, true)
		h.draw_arc(end, 3.5, 0, TAU, 12, h.CYAN, 1.3, true)
	h.draw_rect(rect, FRAME, false, 1.0)
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			var p := rect.get_center() + Vector2(sx,sy) * (rect.size * 0.5 - Vector2(3,3))
			h.draw_polyline([p - Vector2(9*sx,0), p, p - Vector2(0,9*sy)], Color("b6cdd6"), 2)
	h.area(rect, "minimap")


static func _footprint(h, rect: Rect2, scale: Vector2) -> void:
	var field: Rect2 = h.camera.field_rect()
	var footprint := PackedVector2Array()
	for corner in [field.position, Vector2(field.end.x, field.position.y), field.end, Vector2(field.position.x, field.end.y)]:
		footprint.append(rect.position + h.camera.to_world(corner) * scale)
	var bounds := PackedVector2Array([rect.position, Vector2(rect.end.x,rect.position.y), rect.end, Vector2(rect.position.x,rect.end.y)])
	for visible_area in Geometry2D.intersect_polygons(footprint, bounds):
		if visible_area.size() >= 3:
			h.draw_colored_polygon(visible_area, Color("b2ffff19"))
			visible_area.append(visible_area[0])
			h.draw_polyline(visible_area, SIGHT, 1.5, true)
	# The pointed edge distinguishes opposite headings after an orbit.
	var front := (footprint[0] + footprint[1]) * 0.5
	if rect.grow(-7).has_point(front):
		var across := footprint[0].direction_to(footprint[1])
		h.poly([front - across*4, front + across.orthogonal()*6, front + across*4], SIGHT)


## An enemy site. Only a headquarters is large enough to carry the white dot.
static func rival(h, p: Vector2, radius: float) -> void:
	var diamond := PackedVector2Array([p+Vector2.UP*radius, p+Vector2.RIGHT*radius,
		p+Vector2.DOWN*radius, p+Vector2.LEFT*radius, p+Vector2.UP*radius])
	h.draw_colored_polygon(diamond.slice(0, 4), h.INK)
	h.draw_polyline(diamond, HOSTILE, 2.4, true)
	if radius > 5:
		h.draw_circle(p, 2, h.WHITE, true, -1, true)


## Oil under the sea, as a drop with a golden rim.
static func deposit(h, p: Vector2, radius: float) -> void:
	var drop := PackedVector2Array([p + Vector2(0, -1.5) * radius])
	for i in 9:
		drop.append(p + Vector2.from_angle(-0.5 + i * (PI + 1.0) / 8.0) * radius)
	h.draw_colored_polygon(drop, Color("0d1214"))
	drop.append(drop[0])
	h.draw_polyline(drop, h.GOLD, maxf(1.3, radius * 0.24), true)


static func _flag(h, p: Vector2, tint: Color) -> void:
	h.line(p + Vector2(0,3), p - Vector2(0,7), h.WHITE, 1.4)
	h.poly([p - Vector2(0,7), p + Vector2(8,-4.5), p - Vector2(0,2)], tint)


## Arrows at the edge of the field. A Skirmish names the enemy units worth one,
## and learns which of them got it. An arrow steps aside for what is `taken`.
static func markers(h, units := [], taken := []) -> Array:
	if not h.console:
		h.marker_positions.clear()
	if h.menu != "":
		return []
	var providers: Array = h.get_tree().get_nodes_in_group("ironvale_markers")
	if providers.is_empty():
		return []
	var field: Rect2 = h.camera.field_rect()
	var bounds := field.grow(-43)
	var mid := bounds.get_center()
	var hostiles := PackedVector2Array()
	var hq: Vector2
	var tank: Vector2
	if h.console:
		var side = h.game.player
		hq = h.game.find(side.hq).get("pos", h.camera.headquarters)
		tank = h.game.find(side.vanguard).get("pos", hq)
		for enemy in units:
			if enemy.hp > 0 and not enemy.inside and side.sees(enemy.pos):
				hostiles.append(enemy.pos)
	else:
		hq = h.game.buildings[0].pos
		tank = h.game.tank.pos
		for enemy in h.game.enemies:
			if h.game.intel.visible(enemy.pos):
				hostiles.append(enemy.pos)
	var targets := []
	for provider in providers:
		var state := {"hq": hq, "tank": tank, "hostiles": hostiles.duplicate()}
		targets.append_array(provider.map_markers(state))
	var occupied := PackedVector2Array()
	for i in targets.size():
		var marker: Dictionary = targets[i]
		var p: Vector2 = h.camera.to_screen(marker.pos)
		if field.has_point(p):
			continue
		var d := p - mid
		var at := mid + d * minf(bounds.size.x / maxf(2 * absf(d.x), 0.01), bounds.size.y / maxf(2 * absf(d.y), 0.01))
		for place: Rect2 in taken:
			if place.intersects(Rect2(at, Vector2.ZERO).grow(36)):
				at.x = place.end.x + 42
		var near := false
		for prev in occupied:
			if at.distance_to(prev) < 78:
				near = true
				break
		if near:
			continue
		occupied.append(at)
		var key := "jump/%d" % i
		var r := Rect2(at - Vector2(22,20), Vector2(44,40))
		if h.console and h.hit(at) != "":
			continue
		var col: Color = marker.get("color", h.CYAN)
		h.box(r, h.INK.lerp(col, 0.27), col, 4, 4)
		h.draw_set_transform(at, d.angle())
		h.poly([Vector2(25,-7), Vector2(35,0), Vector2(25,7)], col)
		h.draw_set_transform(Vector2.ZERO)
		if marker.get("icon") != "armor":
			h.label(marker.get("label","?"), at.x - 22, at.y, 18, h.WHITE, 44, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			h.draw_rect(Rect2(at + Vector2(-12,0), Vector2(24,6)), Color("ffd2b7"))
			h.draw_rect(Rect2(at + Vector2(-7,-7), Vector2(12,5)), Color("ffd2b7"))
			h.line(at + Vector2(4,-4), at + Vector2(12,-4), Color("ffd2b7"), 2)
		h.marker_positions[key] = marker.pos
		h.area(r, key)
		if occupied.size() >= 5:
			break
	return h.marker_positions.values() if h.console else []
