extends RefCounted
## Tactical annotations reflect the simulation's range and terrain projection.

const Ground = preload("res://game/terrain.gd")
const Combat = preload("res://game/combat.gd")
const Ink = preload("res://client/world/ink.gd")
const Sprites = preload("res://client/world/sprites.gd")

const FRIEND := Color("6becff")
const CLEAR := Color("8df9a3")
const BLOCKED := Color("ff6c59")
const GOLD := Color("ffd666")


static func _zone(c: CanvasItem, p: Vector2, radius: float, tint: Color) -> void:
	if radius <= 0:
		return
	Ink.ellipse(c, p, radius, Ground.ASPECT, Color(tint, 0.115))
	Ink.ellipse(c, p, radius, Ground.ASPECT, Color("121f2987"), 5)
	Ink.ellipse(c, p, radius, Ground.ASPECT, Color(tint, 0.94), 2.4)
	for i in 32:
		var d := Vector2.from_angle(i * TAU / 32) * Vector2(1, Ground.ASPECT)
		var length := 13 if i % 4 == 0 else 6
		c.draw_line(p + d * (radius - length), p + d * radius, tint, 2, true)


static func _ores(c: CanvasItem, target: Vector2) -> void:
	for p in Ground.ORE:
		var linked := Ground.distance(p, target) <= Ground.ORE_RANGE
		_zone(c, p, Ground.ORE_RANGE, GOLD if linked else Color("efbf65"))
		if linked:
			c.draw_dashed_line(p, target, GOLD, 4, 11, true, true)


static func _commands(c: CanvasItem, game, t: float) -> void:
	if game.destination.x < 0:
		return
	var p: Vector2 = game.destination
	var start: Vector2 = game.tank.pos
	var v := start.direction_to(p)
	for waypoint: Vector2 in game.tank_route():
		v = start.direction_to(waypoint)
		c.draw_dashed_line(start, waypoint, Color("123751ac"), 5, 11, true, true)
		c.draw_dashed_line(start, waypoint, FRIEND, 2, 11, true, true)
		start = waypoint
	for i in 3:
		var a := p - v * (10 * i + 9 * fposmod(-t * 1.4, 1.0))
		var wing := v.orthogonal() * 11
		c.draw_polyline([a - v * 8 - wing, a, a - v * 8 + wing], FRIEND, 3.0, true)


static func markers(c: CanvasItem, game, t: float, bounds: Rect2) -> void:
	for i in Ground.SUPPLIES.size():
		var p: Vector2 = Ground.SUPPLIES[i]
		if not bounds.has_point(p) or i in game.claimed:
			continue
		var tex := Sprites.prop("crate")
		Ink.shade(c, tex, p, 62)
		Ink.haze(c, p, Vector2(65,42), Color(0.33,1,0.46,0.35 + sin(t * 4) * 0.1))
		Ink.stamp(c, tex, p, 62)
		var badge := p + Vector2(0,-62 + 3 * sin(t * 2.6 + i))
		c.draw_circle(badge, 11, Color("132d21f8"), true, -1, true)
		c.draw_circle(badge, 11, CLEAR, false, 1.6, true)
		for d in [Vector2.DOWN, Vector2.RIGHT]:
			c.draw_line(badge - 6 * d, badge + 6 * d, CLEAR, 3.1, true)
	for p in Ground.ORE:
		if not bounds.has_point(p):
			continue
		for i in 4:
			var shine := pow(maxf(0, sin(t * 2.5 + i * 1.5 + p.x)), 15.0)
			var q: Vector2 = p + Vector2(34 * sin(i * 2), 17 * cos(i * 7.8) - 24)
			Ink.lamp(c, q, 22 * shine, Color("fff089"))
	for p in game.fronts():
		if not bounds.has_point(p):
			continue
		var wave := fposmod(t * 0.7, 1.0)
		Ink.ellipse(c, p, 34 + 38 * wave, Ground.ASPECT, Color(BLOCKED, 1.0 - wave), 3.0)
		for i in [-1, 1]:
			var flare: Vector2 = p + Vector2(0, i * 42)
			Ink.plume(c, flare, t + i, 74)
			Ink.lamp(c, flare, 30 + 6 * sin(t * 17 + i), Color("ff461d"))


static func ranges(c: CanvasItem, game, view: Dictionary, t: float) -> void:
	_commands(c, game, t)
	var p: Vector2 = view.pointer
	if view.targeting:
		if p.x >= 0:
			_zone(c, p, Combat.STRIKE_RADIUS, BLOCKED)
	elif view.placing != "":
		var spec: Dictionary = game.catalog[view.placing]
		if spec.sprite == "refinery":
			_ores(c, p)
		if p.x >= 0:
			var color := CLEAR if view.valid else BLOCKED
			_zone(c, p, spec.range, color)
			Ink.ellipse(c, p, spec.radius, Ground.ASPECT, Color(color, 0.32))
			Ink.ellipse(c, p, spec.radius, Ground.ASPECT, color, 3.5)
	elif view.tank_selected:
		_zone(c, game.tank.pos, Combat.TANK_RANGE, FRIEND)
	elif view.selected >= 0 and view.selected < game.buildings.size():
		var b: Dictionary = game.buildings[view.selected]
		_zone(c, b.pos, b.stats.range, FRIEND)
		if b.sprite == "refinery":
			_ores(c, b.pos)


static func preview(c: CanvasItem, game, view: Dictionary) -> void:
	var p: Vector2 = view.pointer
	if p.x < 0:
		return
	if view.targeting:
		c.draw_circle(p, 25, BLOCKED, false, 2.7, true)
		for i in 4:
			var d := Vector2.RIGHT.rotated(PI * i / 2)
			c.draw_line(p + d * 12, p + d * 44, BLOCKED, 2.8, true)
	elif view.placing != "":
		var spec: Dictionary = game.catalog[view.placing]
		var tint := Color.from_string(spec.color, Color.WHITE) * Color("aeffe2dd") if view.valid else Color("ff8b83aa")
		Ink.stamp(c, Sprites.building(spec.sprite), p, Sprites.WIDTH[spec.sprite], tint)
		if not view.valid:
			for d in [Vector2(11,11), Vector2(-11,11)]:
				c.draw_line(p - d, p + d, Color("521315"), 7.0, true)
				c.draw_line(p - d, p + d, BLOCKED, 3.5, true)
