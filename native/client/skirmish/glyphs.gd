extends RefCounted
## Small signs for orders and states, drawn from lines so they are sharp at any
## size. Shapes are described on a square from -1 to 1.
const DARK := Color("0e1820ee")


static func badge(c: CanvasItem, kind: String, at: Vector2, size: float, tint: Color) -> void:
	at = at.round()
	var r := size * 0.5
	c.draw_circle(at, r + 1.5, DARK, true, -1, true)
	c.draw_arc(at, r, 0, TAU, 32, tint, 1.6, true)
	stroke(c, kind, at, r * 0.60, tint)


static func stroke(c: CanvasItem, kind: String, at: Vector2, r: float, tint: Color) -> void:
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
		"enter":
			c.draw_polyline(_points(at, r, [[0.05, -0.9], [0.9, -0.9], [0.9, 0.9], [0.05, 0.9]]), tint, wide, true)
			c.draw_line(at + Vector2(-1.0, 0) * r, at + Vector2(0.30, 0) * r, tint, wide, true)
			c.draw_polyline(_points(at, r, [[-0.14, -0.46], [0.34, 0.0], [-0.14, 0.46]]), tint, wide, true)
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


static func _fill(c: CanvasItem, at: Vector2, r: float, tint: Color, shape: Array) -> void:
	c.draw_colored_polygon(_points(at, r, shape), tint)
