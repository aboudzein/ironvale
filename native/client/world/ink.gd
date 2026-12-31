extends RefCounted
## Small world-space drawing primitives. Every transform is restored before returning.

static var _soft: GradientTexture2D


static func haze(c: CanvasItem, p: Vector2, size: Vector2, tint: Color) -> void:
	if _soft == null:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
		ramp.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0.71), Color(1,1,1,0.18), Color(1,1,1,0)])
		_soft = GradientTexture2D.new()
		_soft.gradient = ramp
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5,0.5)
		_soft.fill_to = Vector2(1.0,0.5)
		_soft.width = 128
		_soft.height = 128
	c.draw_texture_rect(_soft, Rect2(p - size, size * 2.0), false, tint)


static func lamp(c: CanvasItem, p: Vector2, r: float, color: Color) -> void:
	if r <= 0.1:
		return
	haze(c, p, Vector2(r, r), Color(color, color.a * 0.72))
	c.draw_circle(p, r * 0.22, color, true, -1, true)
	c.draw_circle(p, r * 0.10, Color(1, 1, 0.96, color.a), true, -1, true)


static func ellipse(c: CanvasItem, p: Vector2, radius: float, ratio: float, color: Color, line := -1.0) -> void:
	c.draw_set_transform(p, 0, Vector2(1, ratio))
	c.draw_circle(Vector2.ZERO, radius, color, line < 0.0, line, true)
	c.draw_set_transform_matrix(Transform2D.IDENTITY)


static func stamp(c: CanvasItem, texture: Texture2D, p: Vector2, w: float, tint := Color.WHITE, flip := false, angle := 0.0, anchor := 0.8) -> void:
	var h := w * texture.get_height() / texture.get_width()
	var center := p + Vector2(0, (0.5 - anchor) * h)
	c.draw_set_transform(center, -angle if flip else angle, Vector2(-1 if flip else 1, 1))
	c.draw_texture_rect(texture, Rect2(-w * 0.5, -h * 0.5, w, h), false, tint)
	c.draw_set_transform_matrix(Transform2D.IDENTITY)


static func shade(c: CanvasItem, texture: Texture2D, p: Vector2, w: float, flip := false, anchor := 0.8) -> void:
	var h := w * texture.get_height() / texture.get_width()
	# Skew the silhouette down-sun, placing its foot below the painted object.
	var shadow := Transform2D(Vector2(-1 if flip else 1, 0), Vector2(-0.62, -0.36), p)
	c.draw_set_transform_matrix(shadow)
	c.draw_texture_rect(texture, Rect2(-w * 0.5, -h * anchor, w, h), false, Color(0,0,0,0.38))
	c.draw_set_transform_matrix(Transform2D.IDENTITY)
	haze(c, p + Vector2(4, 1), Vector2(w * 0.62, w * 0.30), Color("151622d0"))


static func plume(c: CanvasItem, p: Vector2, t: float, height: float, steam := false) -> void:
	var color := Color("e2f9ff") if steam else Color("3f4148")
	for i in 9:
		var age := fposmod(t * 0.48 + i / 9.0, 1.0)
		var drift := Vector2(0.28 * age + sin(age * 7 + t) * 0.09, -age)
		var r := (0.07 + age * 0.16) * height
		haze(c, p + drift * height, Vector2(r, r * 1.38), Color(color, 0.24 * (1.0 - age)))


static func bolt(c: CanvasItem, a: Vector2, b: Vector2, t: float, color: Color) -> void:
	var n := clampi(roundi(a.distance_to(b) / 12.0), 4, 26)
	var normal := (b - a).normalized().orthogonal()
	var points := PackedVector2Array()
	for i in n + 1:
		var u := float(i) / n
		var offset := sin(i * 61.72 + floor(t * 33.0) * 1.85) * sin(u * PI) * minf(n * 0.84, 11.0)
		points.append(a.lerp(b, u) + normal * offset)
	c.draw_polyline(points, Color(color, color.a * 0.24), 12.0, true)
	c.draw_polyline(points, color, 4.0, true)
	c.draw_polyline(points, Color(0.95, 1, 1, color.a), 1.55, true)
