extends RefCounted
## The radar is always north-up. The footprint follows all four corners of the
## playable area, including when the commander turns the camera.
const Terrain = preload("res://game/terrain.gd")
const PLATE = preload("res://assets/frontier.webp")
const FRAME := Color("739095")
const UNIT := Color("2b9dff")
const HOSTILE := Color("ff6548")
const SIGHT := Color("d8ffff")


static func draw(h, rect: Rect2) -> void:
	var game = h.game
	var scale := rect.size / Terrain.WORLD
	h.box(rect.grow(4), h.INK, Color("425864"), 3)
	h.draw_texture_rect(PLATE, rect, false, Color("9cb9bd"))
	h.draw_rect(rect, Color("0d36404a"))
	for grove: Vector3 in Terrain.GROVES:
		var p := rect.position + Vector2(grove.x, grove.y) * scale
		if rect.grow(-grove.z * scale.x).has_point(p):
			h.draw_circle(p, grove.z * scale.x, Color("15331e91"), true, -1, true)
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
	for i in Terrain.SUPPLIES.size():
		if i not in game.claimed and game.intel.visible(Terrain.SUPPLIES[i]):
			var p: Vector2 = rect.position + Terrain.SUPPLIES[i] * scale
			h.draw_rect(Rect2(p - Vector2(1.2,4), Vector2(2.4,8)), h.GREEN)
			h.draw_rect(Rect2(p - Vector2(4,1.2), Vector2(8,2.4)), h.GREEN)
	for i in Terrain.CAMPS.size():
		if game.intel.known(Terrain.CAMPS[i]):
			var p: Vector2 = rect.position + Terrain.CAMPS[i] * scale
			_flag(h, p, UNIT if game.outposts.has(i) else h.GOLD)
	for building in game.buildings:
		var p: Vector2 = rect.position + building.pos * scale
		var half := 4.5 if building.kind == "hq" else 3.0
		var block := Rect2(p - Vector2.ONE * half, Vector2.ONE * half * 2)
		h.draw_rect(block, UNIT)
		h.draw_rect(block, h.WHITE, false, 1.0)
	for ally in game.army.units:
		var p: Vector2 = rect.position + ally.pos * scale
		h.draw_circle(p, 3.8, h.INK, true, -1, true)
		h.draw_circle(p, 3.0, h.GREEN if ally.id in h.view.army else h.CYAN, true, -1, true)
	for enemy in game.enemies:
		if game.intel.visible(enemy.pos):
			h.draw_circle(rect.position + enemy.pos * scale, 3.1, HOSTILE, true, -1, true)
	var tank: Vector2 = rect.position + game.tank.pos * scale
	h.draw_circle(tank, 4.3, h.INK, true, -1, true)
	h.draw_circle(tank, 3.4, h.CYAN, true, -1, true)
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


static func _flag(h, p: Vector2, tint: Color) -> void:
	h.line(p + Vector2(0,3), p - Vector2(0,7), h.WHITE, 1.4)
	h.poly([p - Vector2(0,7), p + Vector2(8,-4.5), p - Vector2(0,2)], tint)


static func markers(h) -> void:
	h.marker_positions.clear()
	if h.menu != "":
		return
	var providers: Array = h.get_tree().get_nodes_in_group("ironvale_markers")
	if providers.is_empty():
		return
	var field: Rect2 = h.camera.field_rect()
	var bounds := field.grow(-43)
	var mid := bounds.get_center()
	var hostiles := PackedVector2Array()
	for enemy in h.game.enemies:
		if h.game.intel.visible(enemy.pos):
			hostiles.append(enemy.pos)
	var targets := []
	for provider in providers:
		var state := {"hq": h.game.buildings[0].pos, "tank": h.game.tank.pos, "hostiles": hostiles.duplicate()}
		targets.append_array(provider.map_markers(state))
	var occupied := PackedVector2Array()
	for i in targets.size():
		var marker: Dictionary = targets[i]
		var p: Vector2 = h.camera.to_screen(marker.pos)
		if field.has_point(p):
			continue
		var d := p - mid
		var at := mid + d * minf(bounds.size.x / maxf(2 * absf(d.x), 0.01), bounds.size.y / maxf(2 * absf(d.y), 0.01))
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
