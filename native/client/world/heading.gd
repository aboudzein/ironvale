extends RefCounted
## An arrow that lies on the ground in front of a building, for everything that is drawn
## flat over the field. Ground units come out where it points.
const Terrain = preload("res://game/terrain.gd")
## Where it begins and ends beyond the footprint, and half as wide as it is, in map units.
const NEAR := 12.0
const FAR := 104.0
const SHAFT := 13.0
const HEAD := 36.0
const TIP := 46.0


## Its outline on the screen. `bearing` is an angle on the ground, and `scale` makes it
## larger on a map that is seen from far away.
static func arrow(camera, pos: Vector2, radius: float, bearing: float, scale := 1.0) -> PackedVector2Array:
	var ahead := Vector2.from_angle(bearing)
	var side := ahead.orthogonal()
	var start := radius + NEAR * scale
	var neck := radius + (FAR - TIP) * scale
	var outline := PackedVector2Array()
	for corner: Vector2 in [Vector2(start, SHAFT), Vector2(neck, SHAFT), Vector2(neck, HEAD), Vector2(radius + FAR * scale, 0),
			Vector2(neck, -HEAD), Vector2(neck, -SHAFT), Vector2(start, -SHAFT)]:
		outline.append(camera.to_screen(pos + (ahead * corner.x + side * corner.y * scale) / Terrain.GROUND))
	return outline
