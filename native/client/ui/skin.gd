extends Control
## Drawing primitives for the command deck and native overlay panels.
const DISPLAY = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
const BRAND = preload("res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf")
const BODY = preload("res://assets/fonts/Barlow-SemiBold.ttf")
const WHITE := Color("edf3f5")
const MUTED := Color("acbec8")
const GOLD := Color("ffc447")
const INK := Color("0c171f")
const CYAN := Color("63dcf2")
const GREEN := Color("7af2aa")
const RED := Color("ff9075")
const EDGE := Color("445864")
const PANEL := Color("15222bf7")
var pointer := Vector2(-1,-1)
var regions: Array = []
var _styles: Dictionary = {}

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
		s.shadow_color = Color(0,0.025,0.04,0.64)
		s.shadow_offset = Vector2(0, 3)
		_styles[key] = s
	draw_style_box(_styles[key],r)

func panel(r: Rect2) -> void:
	box(r.grow(2),Color("061016de"),Color("09131b"),8,8)
	box(r,PANEL,Color("52636c"),6)
	draw_line(r.position + Vector2(6,1),r.position + Vector2(r.size.x-6,1),Color("70818b77"),1)
	area(r,"block")

func line(a: Vector2, b: Vector2, color: Color, width := 1.0) -> void:
	draw_line(a,b,color,width,true)

func label(text: String, x: float, y: float, px := 20, color := WHITE, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, font: Font = DISPLAY) -> void:
	var baseline := y + (font.get_ascent(px) - font.get_descent(px)) * 0.5
	draw_string(font, Vector2(roundf(x),roundf(baseline)),text,align,w,px,color)

func paragraph(text: String, x: float, y: float, w: float, lines := 2, col := MUTED, px := 18) -> void:
	draw_multiline_string(BODY,Vector2(x,y+BODY.get_ascent(px)),text,HORIZONTAL_ALIGNMENT_LEFT,w,px,lines,col)

func button(key: String, r: Rect2, text: String, accent := false, px := 20, disabled := false) -> void:
	var hover := r.has_point(pointer) and not disabled
	var face := Color("334855") if hover else Color("22333e")
	var rim := Color("84979c") if hover else EDGE
	if accent:
		face = Color("ffdc70") if hover else GOLD
		rim = Color("ffe18a")
	if disabled:
		face = Color("1a2932")
		rim = Color("35434a")
	box(r,face,rim,4,2)
	if accent and not disabled:
		draw_rect(Rect2(r.position + Vector2(2,r.size.y-4),Vector2(r.size.x-4,3)),Color("df8f1b"))
	label(text, r.position.x, r.get_center().y-1, px, MUTED if disabled else (INK if accent else WHITE), r.size.x,HORIZONTAL_ALIGNMENT_CENTER)
	area(r,"block" if disabled else key)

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
		line(p+Vector2(-5,-3),p+Vector2(5,-3),Color("fff1af"),2)
		line(p+Vector2(3,-1),p+Vector2(4,4),Color("af6518"),2)
	draw_set_transform(Vector2.ZERO)

func artwork(texture: Texture2D, r: Rect2, tint := Color.WHITE) -> void:
	var s := texture.get_size()
	var scaled := s * minf(r.size.x/s.x,r.size.y/s.y)
	draw_texture_rect(texture,Rect2(r.get_center()-scaled/2.0,scaled),false,tint)

func rule(x: float, y: float, width: float) -> void:
	line(Vector2(x,y),Vector2(x+width,y),Color("354650"))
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


func bolt(p: Vector2, r: float) -> void:
	var shape := PackedVector2Array([
		Vector2(-0.1,-1), Vector2(0.8,-1), Vector2(0.12,-0.2), Vector2(0.7,-0.2),
		Vector2(-0.65,1), Vector2(-0.23,0.13), Vector2(-0.8,0.13)
	])
	for i in shape.size():
		shape[i] = p + shape[i] * r
	draw_colored_polygon(shape, CYAN)


func shield(p: Vector2, r: float, color: Color) -> void:
	draw_polyline([
		p + Vector2(0,-r), p + Vector2(0.85,-0.6) * r, p + Vector2(0.7,0.36) * r,
		p + Vector2(0,r), p + Vector2(-0.7,0.36) * r, p + Vector2(-0.85,-0.6) * r,
		p + Vector2(0,-r)
	], color, 2, true)
	line(p - Vector2(0,3.7), p + Vector2(0,2.4), color, 1.6)
	line(p - Vector2(3.1,0.6), p + Vector2(3.1,-0.6), color, 1.6)
