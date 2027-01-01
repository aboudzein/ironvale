extends "res://client/ui/skin.gd"
## One part of the console on a canvas of its own. The engine keeps what it drew,
## so a part costs nothing until stack.gd asks for it again. The modules draw on
## it with the same calls they would use on the hud, and read the hud through it.
const WIDTH := preload("res://client/input/camera.gd").SIDEBAR
const NOWHERE := Vector2(-1, -1)
var hud
var console
var paint: Callable
## Frames between two looks at this part, and how far it is from the others.
var every := 1
var turn := 0
## What this part answers to at once instead of at its next turn. See stack.gd.
var heeds := 0
## True while it waits for a frame with room after something happened to the base.
var owed := false
## What the part shows, where that is cheaper to say than to draw. While the
## answer stays the same there is nothing to draw. Rounding here would leave a
## bar a pixel short.
var face: Callable
var shown: Variant
## Places that explain themselves, as the console registers them.
var hints := []
## The button the pointer was on when this was last drawn.
var over := Rect2()
## The button that is being held down.
var held := Rect2()
## How often it has been drawn, for tests and the benchmark.
var drawn := 0
## What keeps running on this part while the rest stays as it is, below its picture
## and above it. Each one paints itself from the numbers of the moment.
var below := []
var above := []
## The picture that keeps it, or null for a part that goes straight to the screen.
var picture
var _blank := true

var game:
	get: return hud.game
var view: Dictionary:
	get: return hud.view
var camera:
	get: return hud.camera
var menu: String:
	get: return hud.menu
var fog_texture: Texture2D:
	get: return hud.fog_texture
var map_rect: Rect2:
	get: return hud.map_rect
	set(r): hud.map_rect = r
var marker_positions: Dictionary:
	get: return hud.marker_positions
var sound_available: bool:
	get: return hud.sound_available
var muted: bool:
	get: return hud.muted
var speed: int:
	get: return hud.speed
var _portraits:
	get: return hud._portraits


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	regions.clear()
	hints.clear()
	below.clear()
	above.clear()
	_blank = true
	# Controls behind an open menu stay dark under the pointer.
	pointer = hud.pointer if hud.menu == "" else NOWHERE
	console.h = self
	paint.call()
	if held.has_area():
		_press()
	console.h = hud
	over = under(pointer)
	drawn += 1
	if picture:
		picture.reveal(not _blank)


## A held button sinks in: darker, with the shadow of the plate around it. The map
## is a place to point at and not a button.
func _press() -> void:
	if regions.any(func(region): return region[0] == held and region[1] == "minimap"):
		return
	draw_rect(held, Color(0, 0, 0, 0.3))
	gradient(Rect2(held.position, Vector2(held.size.x, minf(9, held.size.y * 0.5))), Color(0, 0, 0, 0.6), Color(0, 0, 0, 0))
	draw_rect(Rect2(held.position, Vector2(2, held.size.y)), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(held.position.x, held.end.y - 1, held.size.x, 1), Color(1, 1, 1, 0.22))


## Every part with something to show writes a word, and an empty one doesn't.
func label(text: String, x: float, y: float, px := 20, color := WHITE, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, font: Font = DISPLAY) -> void:
	_blank = false
	super(text, x, y, px, color, w, align, font)


## The button at a point, or nothing.
func under(at: Vector2) -> Rect2:
	for i in range(regions.size() - 1, -1, -1):
		if regions[i][0].has_point(at):
			return regions[i][0] if regions[i][1] != "block" else Rect2()
	return Rect2()


func hit(at: Vector2) -> String:
	return hud.hit(at)


func map_title(width: int, px: int) -> String:
	return hud.map_title(width, px)
