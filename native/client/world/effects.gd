extends RefCounted
## Match-local effects consume commands after simulation, never hold units alive.

const Ink = preload("res://client/world/ink.gd")
const Combat = preload("res://game/combat.gd")
const Terrain = preload("res://game/terrain.gd")
const FONT = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
const LIFE := {
	"shot": 0.22, "destroy": 1.1, "breach": 1.1, "pickup": 1.25,
	"incoming": 0.28, "shield": 0.65, "jammed": 0.52,
	"build": 0.6, "sell": 0.5, "upgrade": 1.25, "strike": 1.18, "trained": 1.3, "refitted": 1.3, "income": 1.6, "delivery": 1.8,
}

var camera
var _active: Array[Dictionary] = []
var _scars: Array[Dictionary] = []


func advance(events: Array, game, t: float) -> void:
	for i in range(_active.size() - 1, -1, -1):
		if t - _active[i].start >= _active[i].life:
			_active.remove_at(i)
	while not _scars.is_empty() and t - _scars.front().start > 12:
		_scars.pop_front()
	for index in events.size():
		var event: Dictionary = events[index]
		if not LIFE.has(event.type) or (event.type == "destroy" and not game.intel.visible(event.pos)):
			continue
		var fx := event.duplicate()
		fx.start = t
		fx.life = LIFE[event.type]
		match event.type:
			"income":
				fx.pos = game.buildings[0].pos
			"incoming":
				fx.seen = game.intel.visible(event.from)
				# The next event resolves this round. Several hits in the same
				# frame can strike the same tower and exhaust its last charge.
				var next: Dictionary = events[index + 1] if index + 1 < events.size() else {}
				fx.blocked = next.get("type") == "shield" and next.pos == event.pos
				if fx.blocked:
					fx.radius = _shield_radius(event.pos, game)
			"shield":
				fx.radius = _shield_radius(event.pos, game)
			"upgrade":
				fx.tier = game.buildings[event.site].level if event.site < game.buildings.size() else 0
			"destroy", "breach", "strike":
				_scars.append({"pos": event.pos, "start": t, "size": 138 if event.type == "strike" else 51})
			"shot":
				if event.kind in ["missile", "barrage", "mortar"]:
					fx.flight = event.get("flight", Combat.MISSILE_FLIGHT)
					fx.life = fx.flight + 0.54
				elif event.kind == "gatling":
					fx.life = 0.12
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


func draw(c: CanvasItem, t: float) -> void:
	for fx in _active:
		var age: float = t - fx.start
		var u: float = age / fx.life
		var pos: Vector2 = camera.to_screen(fx.pos) if fx.has("pos") else Vector2.ZERO
		match fx.type:
			"shot":
				_shot(c, fx, age, u, t)
			"incoming":
				_incoming(c, fx, u)
			"shield":
				_shield(c, fx, pos, u)
			"jammed":
				var at: Vector2 = camera.to_screen(fx.pos, 0.56)
				for i in 4:
					var offset := Vector2.from_angle(TAU * i / 4.0 + 0.58) * (12 + 29 * u)
					Ink.bolt(c, at, at + offset, t, Color(1, 0.42, 0.1, 1.0 - u))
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
			"delivery":
				_label(c, pos - Vector2(0, 49 * camera.zoom), u, "+%d   •   +%d alloy" % [fx.amount, fx.alloy], Color("ffdb68"))
			"refitted":
				_label(c, pos, u, "Mk %d fitted" % fx.level, Color("ffdf79"))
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
		"missile", "barrage", "mortar":
			_projectile(c, fx, age, q)
		"gatling":
			p = _muzzle(fx, 48, 0.40)
			var dir := p.direction_to(q)
			Ink.lamp(c, p, 24 * fade, Color("ffba4d"))
			for i in 2:
				var offset := dir.orthogonal() * (i * 2 - 1) * 1.7
				var end := minf(1.0, 1.6 * u + i * 0.38)
				c.draw_line(p.lerp(q, maxf(0, end - 0.26)) + offset, p.lerp(q, end) + offset, Color(1, 0.93, 0.52, fade), 1.8, true)
			Ink.lamp(c, q, 15 * fade, Color("ffc458"))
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


func _muzzle(fx: Dictionary, reach: float, height: float, side := 0.0) -> Vector2:
	# Rotate on the ground before projection, keeping flashes attached to the
	# raised barrel even when the camera is looking down the bore.
	var forward: Vector2 = ((fx.to - fx.from) * Terrain.GROUND).normalized()
	var offset := forward * reach + forward.orthogonal() * side
	return camera.to_screen(fx.from + offset / Terrain.GROUND, height)


func _projectile(c: CanvasItem, fx: Dictionary, age: float, q: Vector2) -> void:
	# Stagger the launches in a salvo to match the three simulation impacts.
	var mortar: bool = fx.kind == "mortar"
	var salvo: bool = fx.kind == "barrage"
	var delay := maxf(0, fx.flight - Combat.MISSILE_FLIGHT) if salvo else 0.0
	if age < delay:
		return
	var p: Vector2 = camera.to_screen(fx.from, 0.78)
	if salvo:
		p = _muzzle(fx, 16, 0.74, (delay / Combat.SALVO_DELAY - 1.0) * 15)
	elif mortar:
		p = _muzzle(fx, 24, 0.88)
	var flight: float = (age - delay) / (fx.flight - delay)
	var lift := clampf((205.0 if mortar else 95.0) * camera.zoom, 35.0, 320.0)
	var flare := 1.0 - smoothstep(0.0, 0.11, age - delay)
	if flare > 0:
		Ink.lamp(c, p, 34 * flare, Color("ffac40"))
	var last := p
	for i in range(11, -1, -1):
		var f := flight - i * (0.013 if mortar else 0.049)
		if f < 0 or f > 1:
			continue
		var a := p.lerp(q,f) - Vector2(0, lift * 4.0 * f * (1.0 - f))
		if mortar:
			if i < 11:
				c.draw_line(last, a, Color(1, 0.73, 0.46, (11 - i) * 0.067), 2.7, true)
			if i == 0:
				Ink.lamp(c, a, 19, Color("ff9743"))
				c.draw_circle(a, 3.8, Color("403834"), true, -1, true)
			last = a
			continue
		var radius := 6.0 + i * 0.92
		if i < 11:
			c.draw_line(last, a, Color(0.95, 0.93, 0.90, (11 - i) * 0.043), 2.1 + i * 0.45, true)
		Ink.haze(c, a, Vector2.ONE * radius, Color(0.98, 0.95, 0.9, (12 - i) * 0.04))
		if i == 0:
			Ink.lamp(c, a, 27, Color("ff8e23"))
			c.draw_line(a, a + last.direction_to(a) * 14, Color("ffeebc"), 4, true)
		last = a
	if flight >= 1:
		_blast(c, q, (age - fx.flight) / 0.54, 92 if mortar else (45 if salvo else 67))


func _incoming(c: CanvasItem, fx: Dictionary, u: float) -> void:
	var target: Vector2 = camera.to_screen(fx.pos, 0.65)
	var fade := 1.0 - u
	# A hit may be visible while the firing vehicle is outside sight.
	if fx.seen:
		var start: Vector2 = camera.to_screen(fx.from, 0.43)
		start += start.direction_to(target) * 43.0 * camera.zoom
		if fx.blocked:
			var pulse := _pulse(fx.radius, u * fx.life / LIFE.shield)
			target = _contact(camera.to_screen(fx.pos), start, pulse)
			Ink.lamp(c, target, 39 * fade, Color("b6faff"))
		Ink.lamp(c, start, 36 * fade, Color("ff7745"))
		c.draw_line(start, target, Color(0.94, 0.25, 0.12, fade * 0.37), 5.2, true)
		c.draw_line(start.lerp(target, u), target, Color(1, 0.85, 0.64, fade), 2, true)
	if not fx.blocked:
		Ink.lamp(c, target, 48 * fade, Color("ff754d"))


static func _shield_radius(target: Vector2, game) -> float:
	return 146.0 if target == game.buildings[0].pos else 90.0


func _pulse(radius: float, u: float) -> float:
	return clampf(radius * camera.zoom, 23.0, 460.0) * (0.86 + 0.14 * smoothstep(0, 0.27, u))


static func _contact(at: Vector2, source: Vector2, pulse: float) -> Vector2:
	var scale := Terrain.GROUND if source.y > at.y else Vector2.ONE
	return at + ((source - at) * scale).limit_length(pulse) / scale


func _shield(c: CanvasItem, fx: Dictionary, at: Vector2, u: float) -> void:
	var fade := (1.0 - u) * (1.0 - u)
	var pulse := _pulse(fx.radius, u)
	var cyan := Color(0.27, 0.90, 1.0, fade)
	if fx.from != fx.pos:
		var source: Vector2 = camera.to_screen(fx.from, 0.91)
		var hit := _contact(at, source, pulse)
		c.draw_line(source, hit, Color(cyan, fade * 0.17), 10.0, true)
		c.draw_line(source, hit, cyan, 1.8, true)
		Ink.lamp(c, source, 43 * fade, cyan)
	# A translucent cap and a travelling latitude show the impact
	# independently of which way the player has turned the camera.
	var shell := PackedVector2Array()
	for i in 49:
		var angle := TAU * i / 48
		shell.append(at + Vector2(cos(angle), sin(angle) * (Terrain.ASPECT if i < 24 else 1.0)) * pulse)
	c.draw_colored_polygon(shell.slice(0, 48), Color(0.08, 0.65, 1.0, 0.21 * fade))
	c.draw_polyline(shell, Color(cyan, 0.23 * fade), 10, true)
	c.draw_polyline(shell, cyan, 2.6, true)
	var tilt := u * PI * 0.48
	Ink.ellipse(c, at - Vector2(0, sin(tilt) * pulse * 0.69), cos(tilt) * pulse, Terrain.ASPECT, Color(cyan, fade * 0.8), 1.8)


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
