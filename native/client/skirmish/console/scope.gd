extends RefCounted
## The radar of a Skirmish. It shares its plate and footprint with the wave
## modes, but both sides come from the same lists here, and a Union building
## stays where it was last seen.
const Terrain = preload("res://game/terrain.gd")
const Radar = preload("res://client/ui/radar.gd")
const Sidebar = preload("res://client/ui/sidebar.gd")
const PULSE := 1.4
static var _dot: ImageTexture


## The map keeps its proportions inside the bay.
static func _map(bay: Rect2) -> Rect2:
	var fit := bay.size / Terrain.WORLD
	var extent: Vector2 = Terrain.WORLD * minf(fit.x, fit.y)
	return Rect2(bay.get_center() - extent * 0.5, extent)


## The ground never moves, and the field writes the fog into the same texture.
static func land(c, bay: Rect2) -> void:
	var h = c.h
	var rect := _map(bay)
	h.map_rect = rect
	h.plate(bay.grow(5), Color("5a6468"), Color("262c2f"), Color("07090a"), 4)
	h.draw_rect(bay.grow(2), Color("05090b"))
	h.draw_texture_rect(Radar._terrain(), rect, false)
	h.draw_rect(rect, Color("0d36404a"))
	if h.fog_texture:
		h.draw_texture_rect(h.fog_texture, rect, false, Color("061822"))
	for i in range(1, 12):
		h.draw_rect(Rect2(rect.position.x + rect.size.x * i / 12.0, rect.position.y, 1, rect.size.y), Color("72ceb61c"))
	for i in range(1, 8):
		h.draw_rect(Rect2(rect.position.x, rect.position.y + rect.size.y * i / 8.0, rect.size.x, 1), Color("72ceb61c"))


static func sight(c, bay: Rect2) -> void:
	var rect := _map(bay)
	Radar._footprint(c.h, rect, rect.size / Terrain.WORLD)


static func bases(c, bay: Rect2) -> void:
	var rect := _map(bay)
	_ground(c, rect, rect.size / Terrain.WORLD)
	_bases(c, rect, rect.size / Terrain.WORLD)


static func forces(c, bay: Rect2) -> void:
	var rect := _map(bay)
	_forces(c, rect, rect.size / Terrain.WORLD)


## Fresh alarms and the rim they run under. Nothing moves here in peace.
static func rings(c, bay: Rect2) -> void:
	var h = c.h
	var rect := _map(bay)
	_alarms(c, rect, rect.size / Terrain.WORLD)
	h.draw_rect(rect, Radar.FRAME, false, 1.0)
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			var p := rect.get_center() + Vector2(sx, sy) * (rect.size * 0.5 - Vector2(3, 3))
			h.draw_polyline([p - Vector2(9*sx, 0), p, p - Vector2(0, 9*sy)], Color("b6cdd6"), 2)
	h.area(rect, "minimap")


static func pulse(c) -> float:
	return c.alerts.clock() if not c.alerts.fresh().is_empty() else -1.0


static func _ground(c, rect: Rect2, scale: Vector2) -> void:
	var h = c.h
	var game = c.game
	for pos: Vector2 in Terrain.ORE:
		if game.intel.known(pos):
			var p := rect.position + pos * scale
			h.poly([p - Vector2(0,4), p + Vector2(4,0), p + Vector2(0,4), p - Vector2(4,0)], h.GOLD)
	for i in Terrain.SUPPLIES.size():
		if not game.claimed.has(i) and game.intel.visible(Terrain.SUPPLIES[i]):
			var p: Vector2 = rect.position + Terrain.SUPPLIES[i] * scale
			h.draw_rect(Rect2(p - Vector2(1,3.5), Vector2(2,7)), h.GREEN)
			h.draw_rect(Rect2(p - Vector2(3.5,1), Vector2(7,2)), h.GREEN)
	for i in Terrain.CAMPS.size():
		if game.intel.known(Terrain.CAMPS[i]):
			Radar._flag(h, rect.position + Terrain.CAMPS[i] * scale, Radar.UNIT if game.outposts.has(i) else h.GOLD)


static func _bases(c, rect: Rect2, scale: Vector2) -> void:
	var h = c.h
	var game = c.game
	for b: Dictionary in c.mine:
		var p: Vector2 = rect.position + b.pos * scale
		var half := clampf(b.radius * scale.x * 0.95, 0.9, 4.5)
		var tint: Color = h.RED if b.get("breaches", []) else (Radar.UNIT if b.working else Color("4d6f8d"))
		if b.id in h.view.sites:
			tint = h.GOLD
		var block := Rect2(p - Vector2.ONE * half, Vector2.ONE * half * 2)
		h.draw_rect(block.grow(0.5), Color("0a1a26"))
		h.draw_rect(block, tint, b.ready, -1.0 if b.ready else 1.0)
	# The enemy HQ is a known objective. Everything else has to be scouted.
	for id in game.scouted:
		var b: Dictionary = game.scouted[id]
		if id != game.rival.hq:
			Radar.rival(h, rect.position + b.pos * scale, 2.6)
	var keep: Dictionary = game.find(game.rival.hq)
	if not keep.is_empty():
		Radar.rival(h, rect.position + keep.pos * scale, 6.5)


static func _forces(c, rect: Rect2, scale: Vector2) -> void:
	var h = c.h
	var game = c.game
	for truck: Dictionary in game.trucks:
		if truck.owner == game.player.id or game.sees(truck.pos):
			_mark(h, rect.position + truck.pos * scale, 2.6, h.GOLD if truck.owner == game.player.id else Radar.HOSTILE)
	# A packed army would paint the same few pixels hundreds of times.
	var taken := {}
	for u: Dictionary in game.units:
		if u.inside or u.owner != game.player.id and not c.sighted.has(u.id):
			continue
		var p: Vector2 = rect.position + u.pos * scale
		var spot := Vector3i(roundi(p.x * 0.7), roundi(p.y * 0.7), int(u.owner == game.player.id) + int(c.chosen.has(u.id)))
		if taken.has(spot):
			continue
		taken[spot] = true
		if u.owner == game.player.id:
			_mark(h, p, 3.0, h.GREEN if c.chosen.has(u.id) else h.CYAN)
		elif c.sighted[u.id]:
			_mark(h, p, 3.0, Radar.HOSTILE)
		else:
			# A sensor return does not identify the unit or reveal terrain.
			h.draw_arc(p, 3.4, 0, TAU, 14, h.GOLD, 1.4, true)


## A dot with a dark rim. One small texture costs far less than two smooth
## circles for each of several hundred units.
static func _mark(h, p: Vector2, radius: float, tint: Color) -> void:
	if not _dot:
		var image := Image.create(32, 32, true, Image.FORMAT_RGBA8)
		for y in 32:
			for x in 32:
				var d := Vector2(x - 15.5, y - 15.5).length()
				var light := 1.0 - smoothstep(10.5, 12.0, d)
				image.set_pixel(x, y, Color(light, light, light, 1.0 - smoothstep(14.5, 15.5, d)))
		image.generate_mipmaps()
		_dot = ImageTexture.create_from_image(image)
	h.draw_texture_rect(_dot, Rect2(p - Vector2(radius, radius), Vector2(radius, radius) * 2), false, tint)


## Fresh alerts ring on the map, so a glance tells where to look.
static func _alarms(c, rect: Rect2, scale: Vector2) -> void:
	for note: Dictionary in c.alerts.fresh():
		var age: float = fmod(c.alerts.age(note), PULSE) / PULSE
		var p: Vector2 = rect.position + note.pos * scale
		if rect.has_point(p):
			c.h.draw_arc(p, 3 + age * 11, 0, TAU, 24, Color(note.tint, 1.0 - age), 1.8, true)


static func controls(c, r: Rect2) -> void:
	var h = c.h
	var step := (r.size.y - 44) / 3.0
	var keys := ["in", "out", "home"]
	for i in 3:
		var cell := Rect2(r.position.x, r.position.y + i * (step + 3), r.size.x, step)
		h.button(keys[i], cell, ["+", "−", "HQ"][i], false, 15 if i == 2 else 22)
	var posts := Rect2(r.position.x, r.end.y - 35, r.size.x, 35)
	h.well(posts)
	var flag := Vector2(posts.get_center().x - 3, posts.position.y + 13)
	h.line(flag + Vector2(0,4), flag - Vector2(0,7), h.WHITE, 1.5)
	h.poly([flag - Vector2(0,7), flag + Vector2(8,-4), flag - Vector2(0,1)], h.GOLD)
	var held := "%d/%d" % [c.game.outposts.size(), Terrain.CAMPS.size()]
	h.label(held, posts.position.x, posts.end.y - 9, h.fitted(held, posts.size.x-3, 13, 9), h.MUTED, posts.size.x, Sidebar.CENTER, Sidebar.figures())
	c.zone(posts, "lookouts")


## The fog hides the rival HQ, so its place is marked on the ground as well.
static func objective(c) -> void:
	if c.h.menu == "" and hidden(c):
		_objective(c.h, c.game.find(c.game.rival.hq).pos)


static func hidden(c) -> bool:
	var keep: Dictionary = c.game.find(c.game.rival.hq)
	return not keep.is_empty() and not c.game.sees(keep.pos)


static func _objective(h, pos: Vector2) -> void:
	var center: Vector2 = h.camera.to_screen(pos)
	if not h.camera.field_rect().grow(-30).has_point(center):
		return
	var r := 17.0
	var points := PackedVector2Array([center+Vector2.UP*r, center+Vector2.RIGHT*r,
		center+Vector2.DOWN*r, center+Vector2.LEFT*r, center+Vector2.UP*r])
	h.draw_colored_polygon(points.slice(0, 4), Color("10171be6"))
	h.draw_polyline(points, h.RED, 2.5, true)
	h.draw_circle(center, 3.0, h.WHITE, true, -1, true)
	var text := "CINDER UNION HQ"
	var left := clampf(center.x - 76, 4, h.camera.field_rect().end.x - 156)
	var top := center.y + 26 if center.y < 65 else center.y - 54
	h.box(Rect2(left, top, 152, 26), Color("10171bf5"), h.RED, 3)
	h.label(text, left, top+13, 16, h.WHITE, 152, HORIZONTAL_ALIGNMENT_CENTER)
