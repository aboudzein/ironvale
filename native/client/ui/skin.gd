extends Control
## Drawing primitives for the command deck and native overlay panels.
const DISPLAY = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
const BRAND = preload("res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf")
const BODY = preload("res://assets/fonts/Barlow-SemiBold.ttf")
const WHITE := Color("eceeea")
const MUTED := Color("a9b0b0")
const GOLD := Color("efb84a")
const INK := Color("0d1113")
const CYAN := Color("86cbd8")
const GREEN := Color("93d49b")
const RED := Color("f58a6e")
const EDGE := Color("4b5458")
const PANEL := Color("1c2124f7")
const STEEL := Color("465054")
const STEEL_LOW := Color("2b3235")
const GRAIN := Vector2i(512, 256)
var pointer := Vector2(-1,-1)
var regions: Array = []
var _styles: Dictionary = {}
static var _grain: ImageTexture
static var _glow: GradientTexture2D

func hit(at: Vector2) -> String:
	for i in range(regions.size() - 1, -1, -1):
		if regions[i][0].has_point(at):
			return regions[i][1]
	return ""

func area(r: Rect2, key: String) -> void:
	regions.append([r, key])

func box(r: Rect2, color: Color, edge := Color.TRANSPARENT, radius := 5, shadow := 0) -> void:
	var key := Vector4i(color.to_rgba32(),edge.to_rgba32(),radius,shadow)
	if not _styles.has(key):
		var s := StyleBoxFlat.new()
		s.bg_color = color
		s.border_color = edge
		s.set_border_width_all(1 if edge.a > 0 else 0)
		s.set_corner_radius_all(radius)
		s.shadow_size = shadow
		s.shadow_color = Color(0,0,0,0.55)
		s.shadow_offset = Vector2(0, 3)
		_styles[key] = s
	draw_style_box(_styles[key],r)

func panel(r: Rect2) -> void:
	box(r.grow(3),Color("070909e6"),Color("000000"),7,10)
	box(r,PANEL,Color("626b6e"),5)
	brushed(r.grow(-2),0.5)
	draw_line(r.position + Vector2(6,1),r.position + Vector2(r.size.x-6,1),Color("aab2b355"),1)
	area(r,"block")


## Horizontal brushing, generated once. Stretching a few random columns gives
## long streaks, and matching the outer columns hides the seam when it tiles.
func brushed(r: Rect2, strength := 1.0) -> void:
	if not _grain:
		var rng := RandomNumberGenerator.new()
		rng.seed = 1207
		var image := Image.create(10, GRAIN.y, false, Image.FORMAT_LA8)
		for y in GRAIN.y:
			var row := rng.randf_range(-0.06, 0.06)
			for x in 10:
				var tone := row + rng.randf_range(-0.06, 0.06)
				image.set_pixel(x, y, Color(1,1,1,tone) if tone > 0 else Color(0,0,0,-tone * 1.6))
			image.set_pixel(9, y, image.get_pixel(0, y))
		image.resize(GRAIN.x, GRAIN.y, Image.INTERPOLATE_BILINEAR)
		_grain = ImageTexture.create_from_image(image)
	draw_texture_rect(_grain, r, true, Color(1,1,1,strength * 0.65))


## A raised steel plate, lit from above.
func plate(r: Rect2, top := STEEL, bottom := STEEL_LOW, rim := Color("0a0d0e"), radius := 3) -> void:
	box(r, bottom, rim, radius, 2)
	var face := r.grow(-1.5)
	gradient(face, top, bottom)
	brushed(face)
	draw_rect(Rect2(face.position, Vector2(face.size.x, 1)), Color(1,1,1,0.2))
	draw_rect(Rect2(face.position.x, face.end.y-1, face.size.x, 1), Color(0,0,0,0.35))


## A recessed instrument window. Its lower lip catches the light.
func well(r: Rect2, rim := Color("07090a")) -> void:
	draw_rect(Rect2(r.position.x+2, r.end.y, r.size.x-4, 1), Color(1,1,1,0.13))
	box(r, Color("12171a"), rim, 3)
	gradient(Rect2(r.position + Vector2(1,1), Vector2(r.size.x-2, 9)), Color(0,0,0,0.5), Color(0,0,0,0))


## Soft pool of light behind a building or vehicle portrait.
func glow(r: Rect2, color: Color) -> void:
	if not _glow:
		var ramp := Gradient.new()
		ramp.set_color(0, Color.WHITE)
		ramp.set_color(1, Color(1,1,1,0))
		_glow = GradientTexture2D.new()
		_glow.gradient = ramp
		_glow.width = 128
		_glow.height = 128
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5,0.5)
		_glow.fill_to = Vector2(1.0,0.5)
	draw_texture_rect(_glow, r, false, color)


func meter(r: Rect2, ratio: float, color: Color) -> void:
	draw_rect(r.grow(1), Color("050708"))
	draw_rect(r, Color("2b3336"))
	var fill := Rect2(r.position, Vector2(r.size.x * clampf(ratio,0,1), r.size.y))
	if fill.size.x > 0:
		draw_rect(fill, color)
		draw_rect(Rect2(fill.position, Vector2(fill.size.x, 1)), Color(1,1,1,0.35))

func line(a: Vector2, b: Vector2, color: Color, width := 1.0) -> void:
	draw_line(a,b,color,width,true)

func label(text: String, x: float, y: float, px := 20, color := WHITE, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, font: Font = DISPLAY) -> void:
	var baseline := y + (font.get_ascent(px) - font.get_descent(px)) * 0.5
	draw_string(font, Vector2(roundf(x),roundf(baseline)),text,align,w,px,color)

func paragraph(text: String, x: float, y: float, w: float, lines := 2, col := MUTED, px := 18, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_multiline_string(BODY,Vector2(x,y+BODY.get_ascent(px)),text,align,w,px,lines,col)

func button(key: String, r: Rect2, text: String, accent := false, px := 20, disabled := false) -> void:
	var hover := r.has_point(pointer) and not disabled
	if disabled:
		box(r,Color("1b2022"),Color("343b3e"),3)
	elif accent:
		plate(r, Color("ffd879") if hover else Color("f6c65e"), Color("dc9f35") if hover else Color("c98a25"))
	else:
		plate(r, Color("566064") if hover else STEEL, Color("363e41") if hover else STEEL_LOW)
	var tint := Color("7c8485") if disabled else (INK if accent else WHITE)
	label(text, r.position.x, r.get_center().y-1, px, tint, r.size.x,HORIZONTAL_ALIGNMENT_CENTER)
	area(r,"block" if disabled else key)


## Tabs use an amber edge so the solid amber face stays unique to key actions.
func tab(key: String, r: Rect2, text: String, active: bool, px := 17) -> void:
	if active:
		plate(r, Color("5c6569"), Color("3b4447"))
		draw_rect(Rect2(r.position.x+2, r.end.y-4, r.size.x-4, 3), GOLD)
		label(text, r.position.x, r.get_center().y-2, px, WHITE, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		area(r, key)
	else:
		button(key, r, text, false, px)


func keycap(r: Rect2, text: String, active := false) -> void:
	box(r, GOLD if active else Color("0b0e10d8"), Color("00000000") if active else Color("5b6568"), 2)
	label(text, r.position.x, r.get_center().y-0.5, 14, INK if active else WHITE, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)

func poly(points: Array, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points),col)

func emblem(at: Vector2, k: float) -> void:
	draw_set_transform(at,0,Vector2.ONE*k)
	poly([Vector2(-17,-15),Vector2(0,-20),Vector2(17,-15),Vector2(17,3),Vector2(0,24),Vector2(-17,3)],GOLD)
	poly([Vector2(-12,-11),Vector2(0,-15),Vector2(12,-11),Vector2(12,1),Vector2(0,16),Vector2(-12,1)],INK)
	poly([Vector2(-8,-8),Vector2(-3,-8),Vector2(-3,-2),Vector2(3,-2),Vector2(3,-8),Vector2(8,-8),Vector2(8,0),Vector2(0,10),Vector2(-8,0)],GOLD)
	for side in [-1,1]:
		for j in 2:
			var y := -12 + j*8
			var w := 32-j*5
			poly([Vector2(side*20,y),Vector2(side*w,y),Vector2(side*(w-4),y+5),Vector2(side*20,y+5)],GOLD)
	draw_set_transform(Vector2.ZERO)

func bullion(at: Vector2, s := 1.0) -> void:
	draw_set_transform(at,0,Vector2.ONE*s)
	for p in [Vector2(-8,4),Vector2(8,4),Vector2(0,-7)]:
		poly([p+Vector2(-8,6),p+Vector2(-5,-4),p+Vector2(5,-4),p+Vector2(8,6)],GOLD)
		line(p+Vector2(-5,-3),p+Vector2(5,-3),Color("fbe3a4"),2)
		line(p+Vector2(3,-1),p+Vector2(4,4),Color("8f5b1c"),2)
	draw_set_transform(Vector2.ZERO)

func artwork(texture: Texture2D, r: Rect2, tint := Color.WHITE) -> void:
	var s := texture.get_size()
	var scaled := s * minf(r.size.x/s.x,r.size.y/s.y)
	draw_texture_rect(texture,Rect2(r.get_center()-scaled/2.0,scaled),false,tint)

func rule(x: float, y: float, width: float) -> void:
	line(Vector2(x,y),Vector2(x+width,y),Color("4b5458"))
	for i in 5:
		var at := Vector2(x+width-8-i*10,y)
		line(at+Vector2(-2,5),at+Vector2(3,-5),EDGE,5)


func gradient(r: Rect2, top: Color, bottom: Color) -> void:
	draw_polygon(
		[r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)],
		[top, top, bottom, bottom]
	)


func fitted(text: String, w: float, max_px: int, min_px := 13) -> int:
	var px := max_px
	while px > min_px and DISPLAY.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w:
		px -= 1
	return px


func bolt(p: Vector2, r: float, color := CYAN) -> void:
	var shape := PackedVector2Array([
		Vector2(-0.1,-1), Vector2(0.8,-1), Vector2(0.12,-0.2), Vector2(0.7,-0.2),
		Vector2(-0.65,1), Vector2(-0.23,0.13), Vector2(-0.8,0.13)
	])
	for i in shape.size():
		shape[i] = p + shape[i] * r
	draw_colored_polygon(shape, color)


func shield(p: Vector2, r: float, color: Color) -> void:
	draw_polyline([
		p + Vector2(0,-r), p + Vector2(0.85,-0.6) * r, p + Vector2(0.7,0.36) * r,
		p + Vector2(0,r), p + Vector2(-0.7,0.36) * r, p + Vector2(-0.85,-0.6) * r,
		p + Vector2(0,-r)
	], color, 2, true)
	line(p - Vector2(0,3.7), p + Vector2(0,2.4), color, 1.6)
	line(p - Vector2(3.1,0.6), p + Vector2(3.1,-0.6), color, 1.6)
