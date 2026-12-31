extends RefCounted
## Match-local effects consume commands after simulation, never hold units alive.

const Ink = preload("res://client/world/ink.gd")
const Combat = preload("res://game/combat.gd")
const FONT = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
const LIFE := {
	"shot": 0.22, "destroy": 1.1, "breach": 1.1, "pickup": 1.25,
	"build": 0.6, "sell": 0.5, "upgrade": 1.25, "strike": 1.18, "trained": 1.3, "income": 1.6,
}

var camera
var _active: Array[Dictionary] = []
var _scars: Array[Dictionary] = []
var _tracks: Array[Dictionary] = []


func advance(events: Array, game, t: float) -> void:
	for i in range(_active.size() - 1, -1, -1):
		if t - _active[i].start >= _active[i].life:
			_active.remove_at(i)
	while not _scars.is_empty() and t - _scars.front().start > 12:
		_scars.pop_front()
	while not _tracks.is_empty() and t - _tracks.front().start > 5:
		_tracks.pop_front()
	if game.tank.moving and (_tracks.is_empty() or game.tank.pos.distance_squared_to(_tracks.back().pos) > 56):
		_tracks.append({"pos": game.tank.pos, "angle": game.tank.angle, "start": t})
	for event: Dictionary in events:
		if not LIFE.has(event.type) or (event.type == "destroy" and not game.intel.visible(event.pos)):
			continue
		var fx := event.duplicate()
		fx.start = t
		fx.life = LIFE[event.type]
		match event.type:
			"income":
				fx.pos = game.buildings[0].pos
			"upgrade":
				fx.tier = game.buildings[event.site].level if event.site < game.buildings.size() else 0
			"destroy", "breach", "strike":
				_scars.append({"pos": event.pos, "start": t, "size": 138 if event.type == "strike" else 51})
			"shot":
				if event.kind == "missile":
					fx.life = Combat.MISSILE_FLIGHT + 0.54
				elif event.kind == "tesla":
					var site: int = event.site
					fx.chain = site >= 0 and site < game.buildings.size() and event.from != game.buildings[site].pos
					var tint := Color.from_string(game.catalog[event.structure_kind].color, Color.WHITE)
					fx.color = Color("4bdfff") if tint == Color.WHITE else tint
		_active.append(fx)


func ground(c: CanvasItem, t: float) -> void:
	for mark in _scars:
		var at: Vector2 = camera.to_screen(mark.pos)
		var size: Vector2 = Vector2(1, 0.66) * float(mark.size) * camera.zoom
		var fade: float = minf(1.0, (mark.start + 12 - t) * 0.25)
		Ink.haze(c, at, size, Color(0.13, 0.075, 0.047, fade * 0.80))
		for i in 8:
			var offset := Vector2.from_angle(i * 2.4) * size * (0.37 + sin(i * 12.1) * 0.29)
			Ink.haze(c, at + offset, size * 0.36, Color(0.09, 0.09, 0.075, fade * 0.34))
	for track in _tracks:
		if t - track.start < 0.16:
			continue
		var side := (Vector2.from_angle(track.angle) / Vector2(1,0.72)).normalized().orthogonal() * Vector2(1,0.72)
		var tint := Color(0.16, 0.10, 0.05, 0.43 * (1.0 - (t - track.start) / 5))
		for sign_ in [-1, 1]:
			c.draw_line(camera.to_screen(track.pos + side * 15 * sign_), camera.to_screen(track.pos + side * 25 * sign_), tint, 4.3 * camera.zoom, true)


func draw(c: CanvasItem, t: float) -> void:
	for fx in _active:
		var age: float = t - fx.start
		var u: float = age / fx.life
		var pos: Vector2 = camera.to_screen(fx.pos) if fx.has("pos") else Vector2.ZERO
		match fx.type:
			"shot":
				_shot(c, fx, age, u, t)
			"destroy", "breach":
				_blast(c, pos, u, 55)
				var hit: bool = fx.type == "breach"
				_label(c, pos, u, ("−" if hit else "+") + str(fx.amount), Color("ff897a") if hit else Color("ffe998"))
			"strike":
				_blast(c, pos, u, 128)
				for i in 6:
					var offset := Vector2.from_angle(i * 2.4) * Vector2(111, 73)
					var delay := i * 0.052
					if u > delay:
						_blast(c, pos + offset, (u - delay) / (1.0 - delay), 74)
			"pickup":
				_ring(c, pos, u, 65, Color("83ffae"))
				_label(c, pos, u, "+" + str(fx.amount), Color("90ffa4"))
			"income":
				_label(c, pos - Vector2(0,75 * camera.zoom), u, "+%d   •   +%d alloy" % [fx.amount, fx.alloy], Color("ffdf79"))
			"trained":
				_ring(c, pos, u, 74, Color("67f9fa"))
				_label(c, pos, u, fx.kind.capitalize() + " ready", Color("98eeff"))
			"build", "upgrade", "sell":
				if fx.type == "upgrade" and fx.tier > 0:
					_label(c, pos - Vector2(0, 50 * camera.zoom), u, "Level %d" % fx.tier, Color("ffdf79"))
				var tint := Color("ffd56b") if fx.type == "upgrade" else Color("98eeff")
				_ring(c, pos, u, 121, tint)


static func _label(c: CanvasItem, p: Vector2, u: float, text: String, color: Color) -> void:
	var baseline := p - Vector2(103, 42 + 65 * sqrt(u))
	var alpha := minf(1, 3.0 * (1.0 - u))
	c.draw_string_outline(FONT, baseline, text, HORIZONTAL_ALIGNMENT_CENTER, 206, 24, 5, Color(0.07, 0.1, 0.13, alpha))
	c.draw_string(FONT, baseline, text, HORIZONTAL_ALIGNMENT_CENTER, 206, 24, Color(color, alpha))


static func _ring(c: CanvasItem, p: Vector2, u: float, size: float, color: Color) -> void:
	Ink.ellipse(c, p, size * (0.5 + u), 0.56, Color(color, 1.0 - u), 3.5)
	for i in 14:
		var d := Vector2.from_angle(i * TAU / 14.0) * Vector2(1,0.56)
		var q := p + d * size * 0.64 - Vector2(0,u * (45 + 31 * cos(i * 2.4)))
		Ink.lamp(c, q, 14 * (1.0 - u), color)


func _shot(c: CanvasItem, fx: Dictionary, age: float, u: float, t: float) -> void:
	var p: Vector2 = camera.to_screen(fx.from)
	var q: Vector2 = camera.to_screen(fx.to, 0.22)
	var fade := 1.0 - u
	match fx.kind:
		"tesla":
			p = camera.to_screen(fx.from, 0.22 if fx.chain else 1.13)
			Ink.bolt(c, p, q, t, Color(fx.color, fade))
			Ink.lamp(c, p, fade * 52, fx.color)
			Ink.lamp(c, q, fade * 53, Color("eaffff"))
		"missile":
			p = camera.to_screen(fx.from, 0.78)
			_rocket(c, p, q, age)
		_:
			if fx.kind == "tank":
				p = camera.to_screen(fx.from, 0.38)
				p += p.direction_to(q) * 48 * camera.zoom
			else:
				p = camera.to_screen(fx.from, 0.56)
				p += p.direction_to(q) * 55 * camera.zoom
			Ink.lamp(c, p, 49 * fade, Color("ffb540"))
			c.draw_line(p, q, Color(1, 0.43, 0.04, fade * 0.56), 4.2, true)
			c.draw_line(p.lerp(q, u), q, Color(1, 0.98, 0.63, fade), 1.7, true)
			Ink.lamp(c, q, 46 * fade, Color("ffd160"))


static func _rocket(c: CanvasItem, p: Vector2, q: Vector2, age: float) -> void:
	var flight := age / Combat.MISSILE_FLIGHT
	var last := p
	for i in range(11, -1, -1):
		var f := flight - i * 0.049
		if f < 0 or f > 1:
			continue
		var a := p.lerp(q,f) - Vector2(0, 400 * f * (1.0 - f))
		var radius := 6.0 + i * 0.92
		Ink.haze(c, a, Vector2.ONE * radius, Color(0.98, 0.95, 0.9, (12 - i) * 0.04))
		if i == 0:
			Ink.lamp(c, a, 27, Color("ff8e23"))
			c.draw_line(a, a + last.direction_to(a) * 14, Color("ffeebc"), 4, true)
		last = a
	if flight >= 1:
		_blast(c, q, (age - Combat.MISSILE_FLIGHT) / 0.54, 67)


static func _blast(c: CanvasItem, p: Vector2, u: float, size: float) -> void:
	var fade := 1.0 - u
	var flash := maxf(0, 1.0 - u * 2.7)
	if flash > 0:
		Ink.ellipse(c, p, size * (1.4 - flash), 0.65, Color(1, 0.84, 0.47, flash * 0.8), 3.5)
	for i in 9:
		var axis := Vector2.from_angle(i * 2.4 + p.x)
		var smoke := p + (axis * (0.15 + u * 0.48) + Vector2(0.28, -0.96) * u) * size
		Ink.haze(c, smoke, Vector2.ONE * size * (0.33 + u * 0.45), Color(0.12, 0.115, 0.10, fade * 0.6))
		if u < 0.62:
			var spark := p + (axis * sqrt(u) * (2.3 + 0.7 * sin(i * 0.8)) + Vector2(0, u * u)) * size
			c.draw_line(spark, spark - axis * 11, Color(1, 0.75, 0.2, 1 - u / 0.62), 2.6, true)
	if flash > 0:
		Ink.haze(c, p, Vector2.ONE * size * 1.31, Color(1, 0.33, 0.05, flash))
		Ink.lamp(c, p - Vector2(0, u * size), size * flash, Color("ffd25c"))
