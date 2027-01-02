extends RefCounted
## The radar of a Skirmish. It shares its plate and footprint with the wave
## modes, but both sides come from the same lists here, and a Union building
## stays where it was last seen.
const Terrain = preload("res://game/terrain.gd")
const Radar = preload("res://client/ui/radar.gd")
const Sidebar = preload("res://client/ui/sidebar.gd")
const Arsenal = preload("res://client/skirmish/console/arsenal.gd")
const PULSE := 1.4
## An enemy building, red around a dark middle, and the ring of a radar echo. Both
## fade out over the last unit or so, as smooth lines do.
const SITE := [[0.0, Color("0d1113")], [0.4, Color("0d1113")], [1.4, Radar.HOSTILE], [3.4, Radar.HOSTILE], [5.4, Color(Radar.HOSTILE, 0.0)]]
const ECHO := [[2.0, Color("efb84a00")], [3.0, Color("efb84a")], [3.6, Color("efb84a")], [4.8, Color("efb84a00")]]
## Outlines that point where somebody moves: an aircraft, and a ship.
const DART := [Vector2(1, 0), Vector2(-0.75, 0.85), Vector2(-0.35, 0), Vector2(-0.75, -0.85)]
const HULL := [Vector2(1.1, 0), Vector2(0.3, 0.5), Vector2(-0.95, 0.42), Vector2(-0.95, -0.42), Vector2(0.3, -0.5)]
static var _dot: ImageTexture
static var _shapes := {}


## The map keeps its proportions inside the bay.
static func _map(bay: Rect2) -> Rect2:
	var fit := bay.size / Terrain.WORLD
	var extent: Vector2 = Terrain.WORLD * minf(fit.x, fit.y)
	return Rect2(bay.get_center() - extent * 0.5, extent)


## What never changes belongs to the frame.
static func ground(c, bay: Rect2) -> void:
	var h = c.h
	var rect := _map(bay)
	h.plate(bay.grow(5), Color("5a6468"), Color("262c2f"), Color("07090a"), 4)
	h.draw_rect(bay.grow(2), Color("05090b"))
	h.draw_texture_rect(Radar._terrain(), rect, false)
	h.draw_rect(rect, Color("0d36404a"))


## The field writes the fog into the same texture, so it can't be kept.
static func land(c, bay: Rect2) -> void:
	var h = c.h
	var rect := _map(bay)
	h.map_rect = rect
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
	_heavens(c, rect, rect.size / Terrain.WORLD)
	_alarms(c, rect, rect.size / Terrain.WORLD)
	h.draw_rect(rect, Radar.FRAME, false, 1.0)
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			var p := rect.get_center() + Vector2(sx, sy) * (rect.size * 0.5 - Vector2(3, 3))
			# Two bars that meet at the corner, each two units wide.
			h.draw_rect(Rect2(p.x - 1 - (9 if sx > 0 else 0), p.y - 1, 11, 2), Color("b6cdd6"))
			h.draw_rect(Rect2(p.x - 1, p.y + (1 if sy < 0 else -10), 2, 9), Color("b6cdd6"))
	h.area(rect, "minimap")


static func pulse(c) -> Array:
	var flying: Array = c.side.missiles()
	var list := [c.alerts.clock() if flying or not c.alerts.fresh().is_empty() else -1.0]
	for each: Dictionary in flying + c.side.scans() + c.side.domes():
		list.append([each.id, (each.get("pos", Vector2.ZERO) / 60.0).round()])
	return list


static func _ground(c, rect: Rect2, scale: Vector2) -> void:
	var h = c.h
	var game = c.game
	for pos: Vector2 in Terrain.ORE:
		if game.intel.known(pos):
			var p := rect.position + pos * scale
			h.poly([p - Vector2(0,4), p + Vector2(4,0), p + Vector2(0,4), p - Vector2(4,0)], h.GOLD)
	for pos: Vector2 in Terrain.DEPOSITS:
		if game.intel.known(pos):
			Radar.deposit(h, rect.position + pos * scale, 3.6)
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
	var found := PackedVector2Array()
	for id in game.scouted:
		if id != game.rival.hq:
			found.append(rect.position + game.scouted[id].pos * scale)
	_scatter(h, found, 4, SITE)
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
	var wings := {}
	var echoes := PackedVector2Array()
	for u: Dictionary in game.units:
		if u.inside or u.owner != game.player.id and not c.sighted.has(u.id):
			continue
		var p: Vector2 = rect.position + u.pos * scale
		var spot := Vector3i(roundi(p.x * 0.7), roundi(p.y * 0.7), int(u.owner == game.player.id) + int(c.chosen.has(u.id)))
		if taken.has(spot):
			continue
		taken[spot] = true
		if u.armor in ["air", "ship"] and (u.owner == game.player.id or c.sighted[u.id]):
			var tint: Color = Radar.HOSTILE if u.owner != game.player.id else (h.GREEN if c.chosen.has(u.id) else h.CYAN)
			# Only its owner sees a hidden submarine, and sees that it is one.
			var key := [tint.darkened(0.45) if u.get("hidden", false) else tint, u.armor]
			if not wings.has(key):
				wings[key] = []
			wings[key].append(Transform2D(u.angle, p))
		elif u.owner == game.player.id:
			_mark(h, p, 3.0, h.GREEN if c.chosen.has(u.id) else h.CYAN)
		elif c.sighted[u.id]:
			_mark(h, p, 3.0, Radar.HOSTILE)
		else:
			# A sensor return does not identify the unit or reveal terrain.
			echoes.append(p)
	_scatter(h, echoes, 14, ECHO)
	for key: Array in wings:
		_flight(h, wings[key], key[0], DART if key[1] == "air" else HULL)


## Aircraft are arrowheads and ships are hulls. Both point where they go, and all of
## one kind and color are one call.
static func _flight(h, at: Array, tint: Color, shape: Array) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for size in [7.0, 5.2]:
		for place: Transform2D in at:
			var first := points.size()
			for corner: Vector2 in shape:
				points.append(place * (corner * size))
				colors.append(Color("06131c") if size > 6 else tint)
			for i in range(1, shape.size() - 1):
				indices.append_array([first, first + i, first + i + 1])
	RenderingServer.canvas_item_add_triangle_array(h.get_canvas_item(), indices, points, colors)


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


## The same small shape many times, in one call and as sharp as if each were drawn
## alone. A shape is rings around its middle: how far out, and in which color.
static func _scatter(h, at: PackedVector2Array, corners: int, rings: Array) -> void:
	if at.is_empty():
		return
	if not _shapes.has(rings):
		_shapes[rings] = _shape(corners, rings)
	var shape: Array = _shapes[rings]
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices: PackedInt32Array = shape[3]
	for i in at.size():
		points.append_array(Transform2D(0, at[i]) * shape[0])
		colors.append_array(shape[1])
		if indices.size() <= i * shape[2].size():
			for index: int in shape[2]:
				indices.append(index + i * shape[0].size())
	shape[3] = indices
	RenderingServer.canvas_item_add_triangle_array(h.get_canvas_item(), indices.slice(0, at.size() * shape[2].size()), points, colors)


static func _shape(corners: int, rings: Array) -> Array:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for ring: Array in rings:
		for i in corners:
			points.append(Vector2.UP.rotated(TAU * i / corners) * ring[0])
			colors.append(ring[1])
	for k in rings.size() - 1:
		for i in corners:
			var next := (i + 1) % corners
			var from := k * corners
			indices.append_array([from + i, from + next, from + corners + next, from + i, from + corners + next, from + corners + i])
	return [points, colors, indices, PackedInt32Array()]


## What comes from above: the circle a station looks into, shields, and where a
## missile will land. Everybody may see that one, so its cross is never in the fog.
static func _heavens(c, rect: Rect2, scale: Vector2) -> void:
	var h = c.h
	for each: Dictionary in c.side.scans():
		if each.radius <= 0:
			h.draw_rect(rect.grow(-1.5), Color(h.CYAN, 0.8), false, 1.5)
			continue
		_circle(h, rect, rect.position + each.pos * scale, each.radius * scale.x, h.CYAN, 0.16)
	for each: Dictionary in c.side.domes():
		_circle(h, rect, rect.position + each.pos * scale, each.radius * scale.x, Arsenal.VIOLET if each.side == c.side.id else Radar.HOSTILE, 0.25)
	for each: Dictionary in c.side.missiles():
		var p: Vector2 = rect.position + each.to * scale
		var tint: Color = h.GOLD if each.side == c.side.id else h.RED
		var beat := 0.5 + 0.5 * cos(each.left / 30.0 * TAU)
		_circle(h, rect, p, each.reach * scale.x, tint, 0.3 + 0.3 * beat)
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			h.line(p + d * 5, p + d * 13, tint, 2.0)


static func _circle(h, rect: Rect2, p: Vector2, radius: float, tint: Color, fill: float) -> void:
	if not rect.grow(radius).has_point(p):
		return
	h.draw_circle(p, radius, Color(tint, fill), true, -1, true)
	h.draw_arc(p, radius, 0, TAU, 32, tint, 1.5, true)


## Fresh alerts ring on the map, so a glance tells where to look.
static func _alarms(c, rect: Rect2, scale: Vector2) -> void:
	for note: Dictionary in c.alerts.fresh():
		var age: float = fmod(c.alerts.age(note), PULSE) / PULSE
		var p: Vector2 = rect.position + note.pos * scale
		if note.pos != c.NOWHERE and rect.has_point(p):
			c.h.draw_arc(p, 3 + age * 11, 0, TAU, 24, Color(note.tint, 1.0 - age), 1.8, true)


## Zoom, the way home and the lookouts: in one column beside a large radar, and two
## by two beside a small one.
static func controls(c, r: Rect2) -> void:
	var h = c.h
	var pairs := r.size.x > 40
	var wide := (r.size.x - 3) * 0.5 if pairs else r.size.x
	var step := (r.size.y - 3) * 0.5 if pairs else (r.size.y - 44) / 3.0
	var keys := ["in", "out", "home"]
	for i in 3:
		var at := Vector2(i % 2, i / 2) if pairs else Vector2(0, i)
		h.button(keys[i], Rect2(r.position + at * Vector2(wide + 3, step + 3), Vector2(wide, step)), ["+", "−", "HQ"][i], false, 15 if i == 2 else 22)
	var tall := step if pairs else 35.0
	var posts := Rect2(r.end - Vector2(wide, tall), Vector2(wide, tall))
	h.well(posts)
	var flag := Vector2(posts.get_center().x - 3, posts.position.y + (11 if pairs else 13))
	h.line(flag + Vector2(0,4), flag - Vector2(0,7), h.WHITE, 1.5)
	h.poly([flag - Vector2(0,7), flag + Vector2(8,-4), flag - Vector2(0,1)], h.GOLD)
	var held := "%d/%d" % [c.game.outposts.size(), Terrain.CAMPS.size()]
	h.label(held, posts.position.x, posts.end.y - (8 if pairs else 9), h.fitted(held, posts.size.x-3, 13, 9), h.MUTED, posts.size.x, Sidebar.CENTER, Sidebar.figures())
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
