extends RefCounted
## Small signs for orders and states, drawn from lines so they are sharp at any
## size. Shapes are described on a square from -1 to 1.
const DARK := Color("0e1820ee")


static func badge(c, kind: String, at: Vector2, size: float, tint: Color) -> void:
	at = at.round()
	var r := size * 0.5
	c.draw_circle(at, r + 1.5, DARK, true, -1, true)
	c.draw_arc(at, r, 0, TAU, 32, tint, 1.6, true)
	stroke(c, kind, at, r * 0.60, tint)


static func stroke(c, kind: String, at: Vector2, r: float, tint: Color) -> void:
	var wide := maxf(1.6, r * 0.26)
	match kind:
		"power":
			_fill(c, at, r, tint, [[0.25, -1.05], [-0.62, 0.16], [-0.06, 0.16], [-0.26, 1.05], [0.64, -0.24], [0.06, -0.24]])
		"off":
			c.draw_arc(at, r * 0.78, -PI * 0.5 + 0.62, PI * 1.5 - 0.62, 20, tint, wide, true)
			c.draw_line(at - Vector2(0, r), at - Vector2(0, r * 0.1), tint, wide, true)
		"blocked":
			c.draw_line(at - Vector2(0, r * 0.95), at + Vector2(0, r * 0.22), tint, wide * 1.35, true)
			c.draw_circle(at + Vector2(0, r * 0.78), wide * 0.78, tint, true, -1, true)
		"crew":
			# An hourglass. The work waits for people.
			_fill(c, at, r, tint, [[-0.66, -0.92], [0.66, -0.92], [0.10, 0.0], [0.66, 0.92], [-0.66, 0.92], [-0.10, 0.0]])
		"mend", "repair":
			# An open spanner.
			c.draw_line(at + Vector2(-0.72, 0.72) * r, at + Vector2(0.24, -0.24) * r, tint, wide * 1.5, true)
			c.draw_arc(at + Vector2(0.48, -0.48) * r, r * 0.42, -PI * 0.25 + 0.75, PI * 1.75 - 0.75, 14, tint, wide * 1.25, true)
		"attack":
			c.draw_arc(at, r * 0.62, 0, TAU, 20, tint, wide * 0.9, true)
			for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				c.draw_line(at + way * r * 0.32, at + way * r * 1.08, tint, wide * 0.9, true)
		"guard":
			_fill(c, at, r, tint, [[0.0, -1.0], [0.82, -0.62], [0.74, 0.22], [0.0, 1.0], [-0.74, 0.22], [-0.82, -0.62]])
		"capture", "rally":
			c.draw_line(at + Vector2(-0.52, -0.95) * r, at + Vector2(-0.52, 1.0) * r, tint, wide, true)
			_fill(c, at, r, tint, [[-0.52, -0.95], [0.86, -0.48], [-0.52, 0.08]])
		"breach":
			# Somebody types, and nobody knows what yet.
			c.draw_polyline(_points(at, r, [[-0.85, -0.62], [-0.18, 0.0], [-0.85, 0.62]]), tint, wide * 1.2, true)
			c.draw_line(at + Vector2(0.10, 0.66) * r, at + Vector2(0.92, 0.66) * r, tint, wide * 1.2, true)
		"investigate":
			# An eye.
			c.draw_arc(at + Vector2(0, 0.62) * r, r * 1.16, -PI * 0.5 - 0.98, -PI * 0.5 + 0.98, 14, tint, wide * 0.95, true)
			c.draw_arc(at - Vector2(0, 0.62) * r, r * 1.16, PI * 0.5 - 0.98, PI * 0.5 + 0.98, 14, tint, wide * 0.95, true)
			c.draw_circle(at, r * 0.30, tint, true, -1, true)
		"siphon":
			# A coin on its way out.
			c.draw_circle(at - Vector2(0.42, 0) * r, r * 0.58, tint, true, -1, true)
			c.draw_line(at + Vector2(-0.42, -0.26) * r, at + Vector2(-0.42, 0.26) * r, DARK, wide, true)
			c.draw_line(at + Vector2(0.30, 0) * r, at + Vector2(0.96, 0) * r, tint, wide * 1.1, true)
			c.draw_polyline(_points(at, r, [[0.56, -0.44], [1.02, 0.0], [0.56, 0.44]]), tint, wide * 1.1, true)
		"blackout":
			# A bulb without light.
			c.draw_arc(at - Vector2(0, 0.26) * r, r * 0.62, PI * 0.80, PI * 2.20, 20, tint, wide, true)
			c.draw_polyline(_points(at, r, [[-0.50, 0.10], [-0.26, 0.46], [0.26, 0.46], [0.50, 0.10]]), tint, wide, true)
			c.draw_line(at + Vector2(-0.24, 0.84) * r, at + Vector2(0.24, 0.84) * r, tint, wide * 1.1, true)
			c.draw_line(at + Vector2(-0.24, -0.50) * r, at + Vector2(0.24, -0.02) * r, tint, wide * 0.8, true)
			c.draw_line(at + Vector2(0.24, -0.50) * r, at + Vector2(-0.24, -0.02) * r, tint, wide * 0.8, true)
		"lock":
			c.draw_arc(at - Vector2(0, 0.18) * r, r * 0.46, PI, TAU, 14, tint, wide, true)
			_fill(c, at, r, tint, [[-0.74, -0.14], [0.74, -0.14], [0.74, 0.88], [-0.74, 0.88]])
			c.draw_line(at + Vector2(0, 0.20) * r, at + Vector2(0, 0.56) * r, DARK, wide, true)
		"takeover":
			# A gun that looks back at its owner.
			_fill(c, at, r, tint, [[-0.10, -0.06], [0.84, -0.06], [0.84, 0.72], [-0.10, 0.72]])
			c.draw_line(at + Vector2(0.1, 0.30) * r, at + Vector2(-0.98, 0.30) * r, tint, wide * 1.3, true)
			c.draw_arc(at + Vector2(0.12, -0.20) * r, r * 0.66, PI * 1.06, PI * 1.85, 14, tint, wide * 0.9, true)
			_fill(c, at, r, tint, [[-0.86, -0.56], [-0.22, -0.56], [-0.56, 0.02]])
		"open":
			for side: int in [-1, 1]:
				c.draw_line(at + Vector2(side * 0.24, -0.86) * r, at + Vector2(side * 0.24, 0.86) * r, tint, wide, true)
				c.draw_polyline(_points(at, r, [[side * 0.58, -0.40], [side * 0.98, 0.0], [side * 0.58, 0.40]]), tint, wide, true)
		"enter":
			c.draw_polyline(_points(at, r, [[0.05, -0.9], [0.9, -0.9], [0.9, 0.9], [0.05, 0.9]]), tint, wide, true)
			c.draw_line(at + Vector2(-1.0, 0) * r, at + Vector2(0.30, 0) * r, tint, wide, true)
			c.draw_polyline(_points(at, r, [[-0.14, -0.46], [0.34, 0.0], [-0.14, 0.46]]), tint, wide, true)
		"board", "unload":
			# A hull, and an arrow into it or out of it.
			c.draw_polyline(_points(at, r, [[-0.98, 0.24], [-0.62, 0.90], [0.62, 0.90], [0.98, 0.24]]), tint, wide, true)
			var tip := 0.46 if kind == "board" else -1.0
			c.draw_line(at + Vector2(0, -0.96) * r, at + Vector2(0, 0.42) * r, tint, wide, true)
			c.draw_polyline(_points(at, r, [[-0.44, lerpf(tip, -0.27, 0.64)], [0.0, tip], [0.44, lerpf(tip, -0.27, 0.64)]]), tint, wide, true)
		"patrol":
			# There and back again.
			for side: int in [-1, 1]:
				var y := side * 0.40
				c.draw_line(at + Vector2(-0.86, y) * r, at + Vector2(0.86, y) * r, tint, wide, true)
				c.draw_polyline(_points(at, r, [[side * 0.42, y - 0.40], [side * 0.90, y], [side * 0.42, y + 0.40]]), tint, wide, true)
		"home":
			# Down onto a pad.
			c.draw_line(at - Vector2(0, 1.0) * r, at + Vector2(0, 0.30) * r, tint, wide, true)
			c.draw_polyline(_points(at, r, [[-0.50, -0.14], [0.0, 0.38], [0.50, -0.14]]), tint, wide, true)
			c.draw_line(at + Vector2(-0.86, 0.86) * r, at + Vector2(0.86, 0.86) * r, tint, wide * 1.1, true)
		"strike", "mark":
			# A bomb, nose down.
			_fill(c, at, r, tint, [[0.0, 1.05], [-0.42, 0.52], [-0.42, -0.14], [0.42, -0.14], [0.42, 0.52]])
			c.draw_polyline(_points(at, r, [[-0.52, -0.92], [0.0, -0.42], [0.52, -0.92]]), tint, wide, true)
			c.draw_line(at - Vector2(0, 0.95) * r, at - Vector2(0, 0.1) * r, tint, wide, true)
		"retreat":
			c.draw_polyline(_points(at, r, [[0.1, -0.8], [-0.7, 0.0], [0.1, 0.8]]), tint, wide, true)
			c.draw_line(at + Vector2(-0.7, 0) * r, at + Vector2(0.95, 0) * r, tint, wide, true)
		_:
			for i in 2:
				var x := i * 0.62 - 0.55
				c.draw_polyline(_points(at, r, [[x, -0.66], [x + 0.56, 0.0], [x, 0.66]]), tint, wide, true)


static func _points(at: Vector2, r: float, shape: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point: Array in shape:
		points.append(at + Vector2(point[0], point[1]) * r)
	return points


static func _fill(c, at: Vector2, r: float, tint: Color, shape: Array) -> void:
	c.draw_colored_polygon(_points(at, r, shape), tint)
