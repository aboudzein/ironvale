extends Control
## What one part of the console drew, kept as a picture. The graphics card paints
## the part into it when the part has been drawn again, and in every other frame
## it only has to show this one rectangle.
##
## The picture has the real pixels of the window, and lies on them exactly. The
## part keeps its place in the scene, so its text gets the same glyphs as on the
## screen. Only its canvas belongs to the picture.
static var _glass: CanvasItemMaterial
var sheet: Control
## The place on the hud that the part may draw on.
var area: Callable
## Whether the part often has nothing to show. Then the picture isn't either.
var sparse: bool
## How often the picture has been painted, for tests and the benchmark.
var made := 0
var _port: RID
var _canvas: RID
var _pixels := Rect2i()
var _scale := Vector2.ZERO


func _init(part: Control, place: Callable, now_and_then: bool) -> void:
	sheet = part
	area = place
	sparse = now_and_then
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Painting on nothing leaves colors that are already weighted by their alpha.
	if not _glass:
		_glass = CanvasItemMaterial.new()
		_glass.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = _glass
	_port = RenderingServer.viewport_create()
	_canvas = RenderingServer.canvas_create()
	RenderingServer.viewport_attach_canvas(_port, _canvas)
	RenderingServer.viewport_set_disable_3d(_port, true)
	RenderingServer.viewport_set_transparent_background(_port, true)
	RenderingServer.viewport_set_update_mode(_port, RenderingServer.VIEWPORT_UPDATE_DISABLED)
	RenderingServer.viewport_set_active(_port, true)


func _enter_tree() -> void:
	# Painted before the window that shows it, in the same frame.
	RenderingServer.viewport_set_parent_viewport(_port, get_viewport().get_viewport_rid())
	RenderingServer.canvas_item_set_parent(sheet.get_canvas_item(), _canvas)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		RenderingServer.free_rid(_port)
		RenderingServer.free_rid(_canvas)


## Paint it before this frame is shown. `scale` is how many pixels a unit has.
func make(scale: Vector2, window: Vector2) -> void:
	var place: Rect2 = area.call().intersection(Rect2(Vector2.ZERO, window))
	var from := Vector2i((place.position * scale).floor())
	var pixels := Rect2i(from, Vector2i((place.end * scale).ceil()) - from)
	if pixels != _pixels or scale != _scale:
		_pixels = pixels
		_scale = scale
		RenderingServer.viewport_set_size(_port, maxi(1, pixels.size.x), maxi(1, pixels.size.y))
		RenderingServer.viewport_set_canvas_transform(_port, _canvas, Transform2D(0, scale, 0, -Vector2(from)))
		queue_redraw()
	RenderingServer.viewport_set_update_mode(_port, RenderingServer.VIEWPORT_UPDATE_ONCE)
	made += 1


## A part without anything to say costs nothing at all.
func reveal(some: bool) -> void:
	if sparse:
		RenderingServer.canvas_item_set_visible(get_canvas_item(), some)


func _draw() -> void:
	RenderingServer.canvas_item_add_texture_rect(get_canvas_item(), Rect2(Vector2(_pixels.position) / _scale, Vector2(_pixels.size) / _scale), RenderingServer.viewport_get_texture(_port))
