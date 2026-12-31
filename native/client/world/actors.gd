extends RefCounted

const Ink = preload("res://client/world/ink.gd")
const Sprites = preload("res://client/world/sprites.gd")
const VEHICLE_WIDTH := {"scout": 65.0, "tank": 81.0, "siege": 98.0}
const TANK_WIDTH := 102.0

static var _soil: Texture2D


static func _foundation() -> Texture2D:
	# A single deterministic gravel stamp keeps even newly built bases grounded.
	if _soil == null:
		var stamp := Image.create(320, 160, false, Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 1281
		for i in 1900:
			var a := rng.randf() * TAU
			var r := 58 + (rng.randf() + rng.randf()) * 41 + 6 * sin(a * 11)
			var p := Vector2i(160 + cos(a) * r, 80 + sin(a) * r * 0.5)
			var size := 1 + roundi(pow(rng.randf(), 5.0) * 4.6)
			stamp.fill_rect(Rect2i(p, Vector2i(size, maxi(1, size - 1))), Color("53351c69") if i % 3 else Color("eed4ad79"))
		stamp.generate_mipmaps()
		_soil = ImageTexture.create_from_image(stamp)
	return _soil


static func structure(c: CanvasItem, b: Dictionary, spec: Dictionary, t: float, flipped: bool, focused: bool) -> void:
	var p: Vector2 = b.pos
	var w: float = Sprites.WIDTH[spec.sprite]
	var frame := Sprites.building(spec.sprite)
	var tint := Color.from_string(spec.color, Color.WHITE)
	Ink.haze(c, p, Vector2(w * 0.77, w * 0.36), Color("835d34c2"))
	c.draw_texture_rect(_foundation(), Rect2(p - Vector2(w * 0.75, w * 0.34), Vector2(w * 1.5, w * 0.75)), false)
	if focused:
		_ring(c, p, w * 0.62, Color("ffe174"))
	Ink.shade(c, frame, p, w, flipped)
	Ink.stamp(c, frame, p, w, tint, flipped)
	_details(c, p, spec.sprite, t, tint, flipped)
	if b.level > 1:
		_rank(c, p + Vector2(0.3, 0.095) * w, b.level)


static func _details(c: CanvasItem, p: Vector2, kind: String, t: float, tint: Color, flip: bool) -> void:
	# Attachment points follow the source texture's pixels, including mirrored guns.
	var rect: Rect2 = Sprites.BUILDINGS[kind]
	var scale: float = Sprites.WIDTH[kind] / rect.size.x
	var size := Vector2(-scale if flip else scale, scale)
	var origin := p - (rect.position + rect.size * Vector2(0.5, 0.8)) * size
	var pulse := (1.0 + sin(t * 2.4)) * 0.5
	var blink := pow(pulse, 5.0)
	match kind:
		"hq":
			var pole := origin + Vector2(140, 51) * size
			_flag(c, pole, t)
			Ink.lamp(c, origin + Vector2(274, 16) * size, 4 + 12 * blink, Color("ff6c31"))
			Ink.lamp(c, origin + Vector2(136, 44) * size, 4 + 8 * blink, Color("ffa153"))
			for x in [132, 257]:
				Ink.lamp(c, origin + Vector2(x, 347) * size, 6 + 3 * pulse, Color("ff9218"))
			Ink.haze(c, origin + Vector2(256, 146) * size, Vector2(21, 8), Color(0.25,0.86,1,0.32 + pulse * 0.2))
		"power":
			for xy in [Vector2(153, 583), Vector2(357, 555)]:
				var stack: Vector2 = origin + xy * size
				Ink.plume(c, stack, t + xy.x, 112, true)
				Ink.haze(c, stack, Vector2(24, 15), Color(0.22,0.9,1,0.22 + pulse * 0.28))
				Ink.haze(c, stack, Vector2(12, 5), Color("e7ffff91"))
		"refinery":
			Ink.plume(c, origin + Vector2(862, 515) * size, t, 130)
			Ink.plume(c, origin + Vector2(930, 543) * size, t + 9, 104)
			var furnace := origin + Vector2(750, 868) * size
			Ink.haze(c, furnace, Vector2(38, 35), Color(1,0.48,0.09,0.22+0.3*pulse))
			Ink.lamp(c, furnace, 13 + pulse * 5, Color("ffb424"))
		"tesla":
			var glow := Color("44edff") if tint == Color.WHITE else tint
			var coil := origin + Vector2(1300, 647) * size
			Ink.haze(c, coil, Vector2(60, 65), Color(glow, 0.17 + pulse * 0.14))
			for y in [610, 655, 696]:
				var a: float = t * 3.2 + y * 0.1
				Ink.lamp(c, Vector2(p.x + 16 * cos(a), origin.y + y * scale - 3 * cos(a) ** 2), 7 + 4 * pulse, glow)
			if fposmod(t, 2.5) < 0.17:
				Ink.bolt(c, coil + Vector2(-12,-13), coil + Vector2(13,8), t, glow)
		"cannon":
			Ink.lamp(c, origin + Vector2(933, 50) * size, 3 + 7 * blink, Color("ff771a"))
		"missile":
			Ink.lamp(c, origin + Vector2(1159, 312) * size, 4 + 4 * pulse, Color("ff8e1d"))


static func _flag(c: CanvasItem, pole: Vector2, t: float) -> void:
	var last := pole
	for i in 12:
		var u := (i + 1.0) / 12.0
		var wave := sin(u * 6.0 - t * 3.6)
		var end := pole + Vector2(u * 32, u * (wave * 1.6 - 4.3))
		var down := Vector2(0, 15.4)
		var blue := Color.from_hsv(0.61, 0.90, 0.72 + 0.15 * cos(u * 6.0 - t * 3.6))
		c.draw_colored_polygon([last, end + Vector2.RIGHT, end + down + Vector2.RIGHT, last + down], blue)
		last = end
	var badge := pole + Vector2(14, 5.8 + 0.7 * sin(2.62 - t * 3.6))
	_star(c, badge, 4.0)


static func _star(c: CanvasItem, p: Vector2, radius: float) -> void:
	var points := PackedVector2Array()
	for i in 10:
		points.append(p + Vector2.UP.rotated(PI * i / 5) * radius * (0.43 if i % 2 else 1.0))
	c.draw_colored_polygon(points, Color.WHITE)


static func health(c: CanvasItem, p: Vector2, hp: int) -> void:
	p.y -= 188.0
	var bounds := Rect2(p - Vector2(58, 7), Vector2(117, 14))
	c.draw_rect(bounds, Color("09141ef2"))
	c.draw_rect(bounds, Color("aec3ca"), false, 1.25)
	var tint := Color("6bec8c") if hp > 10 else (Color("ffbc51") if hp > 5 else Color("ff6257"))
	c.draw_rect(Rect2(p + Vector2(-44, -3.5), Vector2(hp * 5, 7)), tint)
	for i in range(2, hp, 2):
		c.draw_rect(Rect2(p + Vector2(-44 + i * 5, -3.5), Vector2(1.25, 7)), Color("112c33"))
	c.draw_set_transform(p + Vector2(-57,0))
	var shield := PackedVector2Array([Vector2(-15,-12), Vector2(0,-17), Vector2(15,-12), Vector2(13,8), Vector2(0,18), Vector2(-13,8), Vector2(-15,-12)])
	c.draw_polyline(shield, Color("101821"), 5, true)
	c.draw_colored_polygon(shield.slice(0,6), Color("1657bd"))
	c.draw_colored_polygon([Vector2(-13,-11), Vector2(0,-15), Vector2(0,16), Vector2(-11,7)], Color("287dea"))
	c.draw_polyline(shield, Color("e5f6ff"), 1.8, true)
	_star(c, Vector2(0,-1), 10)
	c.draw_set_transform_matrix(Transform2D.IDENTITY)


static func _rank(c: CanvasItem, p: Vector2, level: int) -> void:
	var color := Color("aaecff") if level == 2 else Color("ffd75a")
	c.draw_rect(Rect2(p - Vector2(11,12), Vector2(22, 23)), Color("101e2dee"))
	c.draw_rect(Rect2(p - Vector2(11,12), Vector2(22, 23)), color, false, 1.5)
	for i in level:
		var q := p + Vector2(0, i * 6 - 7)
		c.draw_polyline([q + Vector2(-7,4), q, q + Vector2(7,4)], color, 3.0, true)


static func _ring(c: CanvasItem, p: Vector2, radius: float, color: Color) -> void:
	Ink.ellipse(c, p, radius, 0.54, Color(color, 0.14))
	Ink.ellipse(c, p, radius, 0.54, Color("13212cbd"), 6)
	Ink.ellipse(c, p, radius, 0.54, color, 3.2)


static func vehicle(c: CanvasItem, unit: Dictionary, t: float, angle: float, moving: bool, friendly: bool, selected: bool, kick: float) -> void:
	var p: Vector2 = unit.pos
	var forward := Vector2.from_angle(angle)
	var kind: String = "tank" if friendly else unit.kind
	var w: float = TANK_WIDTH if friendly else VEHICLE_WIDTH[kind]
	var tilt := asin(forward.y)
	var side := 1 if tilt > 0.34 else (2 if tilt < -0.34 else 0)
	var rotation: float = (tilt - [0.0, 0.64, -0.64][side]) * 0.59
	var tex := Sprites.vehicle(kind, side, friendly)
	if moving:
		for i in 5:
			var age := fposmod(t * 1.6 + i * 0.20, 1.0)
			var trail := p - forward * w * (0.28 + age * 0.72) + forward.orthogonal() * sin(i * 2.4) * 12
			Ink.haze(c, trail, Vector2(14, 10) * (1.0 + age), Color(0.91,0.79,0.60,0.44 * (1.0 - age)))
	if friendly:
		Ink.haze(c, p, Vector2(79, 41), Color(0.25,0.79,1,0.38 + 0.1 * sin(t * 3)))
		if selected:
			_ring(c, p, TANK_WIDTH * 0.64, Color("7ffaff"))
	elif unit.slow > 0:
		Ink.haze(c, p, Vector2(0.7,0.68) * w, Color("2edaffcc"))
	p -= forward * kick
	Ink.shade(c, tex, p, w, forward.x < 0)
	var bob := sin(t * 29 + unit.get("id", 0)) * 0.73 if moving else 0.0
	Ink.stamp(c, tex, p + Vector2(0, bob), w, Color.WHITE, forward.x < 0, rotation)
	if not friendly and unit.hp < unit.max_hp * 0.4:
		Ink.plume(c, p - forward * w * 0.17 - Vector2(0, w * 0.4), t + unit.id, 57)


static func enemy_health(c: CanvasItem, unit: Dictionary) -> void:
	var w: float = VEHICLE_WIDTH[unit.kind]
	var p: Vector2 = unit.pos - Vector2(w * 0.3, w * (0.58 + 0.16 * absf(sin(unit.angle))) + 9)
	var bar := Rect2(p, Vector2(w * 0.6, 4))
	c.draw_rect(bar.grow(1.7), Color("190e10ec"))
	bar.size.x *= clampf(float(unit.hp) / unit.max_hp, 0.0, 1.0)
	c.draw_rect(bar, Color("61ebff") if unit.slow > 0 else Color("ff5844"))
