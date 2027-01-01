extends "res://client/skirmish/brush.gd"
## Writes down what marks.gd draws and draws nothing, so a test can ask whether a mark
## is there, where, and in which colour.
##
##   field.marks._brush = ledger
##   ledger.rows        [{"what", "at", "box", "tint", "text", "key"}, ...] on the screen
var rows: Array[Dictionary] = []
var _base := Transform2D.IDENTITY
var _ink := Color.WHITE
var _key: Variant = null


func clear() -> void:
	rows.clear()
	draw_set_transform_matrix(Transform2D.IDENTITY)


func begin(_target: CanvasItem) -> void:
	clear()


func flush(_target: CanvasItem) -> void:
	pass


func _row(what: String, box: Rect2, tint: Color, text := "") -> void:
	var placed := _base * (_at * box.abs())
	rows.append({"what": what, "at": placed.get_center(), "box": placed, "tint": _ink if tint.is_equal_approx(INK) else tint, "text": text, "key": _key})


static func _round(way: PackedVector2Array) -> Rect2:
	var box := Rect2(way[0], Vector2.ZERO)
	for point in way:
		box = box.expand(point)
	return box


func draw_rect(box: Rect2, tint: Color, _filled := true, _wide := -1.0, _smooth := false) -> void:
	_row("rect", box, tint)


func draw_line(from: Vector2, to: Vector2, tint: Color, _wide := 1.0, _smooth := false) -> void:
	_row("line", Rect2(from, to - from), tint)


func draw_polyline(way: PackedVector2Array, tint: Color, _wide := 1.0, _smooth := false) -> void:
	_row("line", _round(way), tint)


func draw_dashed_line(from: Vector2, to: Vector2, tint: Color, _wide := 1.0, _dash := 2.0, _aligned := true, _smooth := false) -> void:
	_row("path", Rect2(from, to - from), tint)


func draw_arc(center: Vector2, radius: float, _from: float, _to: float, _count: int, tint: Color, _wide := 1.0, _smooth := false) -> void:
	_row("arc", Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), tint)


func draw_circle(center: Vector2, radius: float, tint: Color, _filled := true, _wide := -1.0, _smooth := false) -> void:
	_row("circle", Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), tint)


func draw_colored_polygon(way: PackedVector2Array, tint: Color) -> void:
	_row("fill", _round(way), tint)


func draw_texture_rect(_texture: Texture2D, box: Rect2, _tile: bool, tint := Color.WHITE) -> void:
	_row("glow", box, tint)


func draw_string(_font: Font, at: Vector2, text: String, _align := HORIZONTAL_ALIGNMENT_LEFT, _width := -1.0, size := 16, tint := Color.WHITE) -> void:
	_row("text", Rect2(at - Vector2(0, size), Vector2(text.length() * size * 0.5, size)), tint, text)


func draw_string_outline(_font: Font, _place: Vector2, _text: String, _align := HORIZONTAL_ALIGNMENT_LEFT, _width := -1.0, _size := 16, _outline := 1, _tint := Color.WHITE) -> void:
	pass


## A sign that is kept as a whole: its strokes, each with the sign's key.
func figure(key: Variant, center: Vector2, tint: Color, draw: Callable) -> void:
	var was := [_base, _at, _ink, _key]
	_base = _base * _at * Transform2D(0.0, center)
	_ink = tint
	_key = key
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw.call()
	_base = was[0]
	_ink = was[2]
	_key = was[3]
	draw_set_transform_matrix(was[1])


# Questions --------------------------------------------------------------------

## Is there something of this colour whose middle is this close to a point?
func has(at: Vector2, near: float, tint: Color, what := "") -> bool:
	return rows.any(func(row: Dictionary) -> bool:
		return (what == "" or row.what == what) and row.at.distance_to(at) <= near and Color(row.tint, 1.0).is_equal_approx(Color(tint, 1.0)))


## Is there a round sign of this kind this close to a point?
func badge(at: Vector2, near: float, kind: String) -> bool:
	return rows.any(func(row: Dictionary) -> bool:
		return row.key is Array and row.key.size() == 2 and row.key[0] is String and row.key[0] == kind and row.at.distance_to(at) <= near)


func says(text: String) -> bool:
	return rows.any(func(row: Dictionary) -> bool: return row.text == text)
