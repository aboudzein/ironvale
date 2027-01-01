extends RefCounted
## Where an aircraft is drawn. Everything that has to agree with the eye asks here:
## the aircraft itself, picking, marks, tracers and the camera that follows it.
##
##   const Aloft = preload("res://client/skirmish/sky.gd")     Sky belongs to the engine
##   Aloft.to_screen(camera, unit)    where to click for it, in screen pixels
##   Aloft.place(unit)                the same point on the field, in metres
##   Aloft.lift(unit)                 how high above the ground, in metres
##
## All three take any record. Whatever has no `height` stands on the ground, so there
## is no need to ask first. Between two ticks the field draws a unit a little behind
## its record. Whoever knows the drawn spot and height passes them along.
const Camera = preload("res://client/input/camera.gd")
## Metres above the ground at full height. Each kind has a level of its own, so a
## flight of all three doesn't melt into one. All are above every roof and mast.
const CRUISE := {"drone": 1.75, "gunship": 2.05, "jet": 2.45}
const USUAL := 2.05
## An Airfield's surface. Aircraft stand on it, and never on bare ground.
const DECK := 0.124
const DRAWN := Vector2.INF


static func flies(unit: Dictionary) -> bool:
	return unit.has("height")


## `height` runs evenly from 0 to 1 while it takes off. The climb starts and ends soft.
static func lift(unit: Dictionary, height := -1.0) -> float:
	if not unit.has("height"):
		return 0.0
	var up: float = unit.height if height < 0.0 else height
	return lerpf(DECK, CRUISE.get(unit.kind, USUAL), smoothstep(0.0, 1.0, up))


static func place(unit: Dictionary, spot := DRAWN, height := -1.0) -> Vector3:
	return Camera.ground(unit.pos if spot == DRAWN else spot, lift(unit, height))


static func to_screen(camera: Camera, unit: Dictionary, spot := DRAWN, height := -1.0) -> Vector2:
	return camera.to_screen(unit.pos if spot == DRAWN else spot, lift(unit, height))
