extends RefCounted
## Patrol Boat: small and sharp, with a gun on the bow and a whip of antennas.
## ships.gd sails it. These are its numbers and its shape.
const Ships = preload("res://client/models/ships.gd")
const Hull = preload("res://client/models/hull.gd")
## The water shades it. Nothing is drawn where it touches the ground.
const CONTACT := 0.0
const LENGTH := 0.75
const BEAM := 0.24
## Its highest point above the water.
const TALL := 0.30
## Top speed in metres a second. At that speed it leans HEEL radians in a turn of TURN
## radians a second, outward or for a fast boat inward, and lifts its bow by LIFT.
const TOP := 2.0
const TURN := 1.6
const HEEL := -0.16
const LIFT := 0.085
## How far it rolls on the open sea.
const SWAY := 0.040
## The axis its gun turns about, in x and z.
const GUN := Vector2(0.18, 0.0)
## How its card turns it, and what it does there.
const CARD := 3.75
const SHOWN := {"aim": 0.3}
const POINTS := {
	"gun": [Vector3(0.36, 0.105, 0)],
	"bow": [Vector3(0.34, 0, -0.04), Vector3(0.34, 0, 0.04)],
	"stern": [Vector3(-0.375, 0, 0)],
	"smoke": [Vector3(-0.20, 0.09, 0), Vector3(0.02, 0.17, 0)],
}


static func create(team: Color, style := "vale") -> Node3D:
	return Ships.create("boat", team, style)


static func animate(model: Node3D, state: Dictionary, time: float, _dt: float) -> void:
	Ships.pose(model, state, time)


static func portrait(model: Node3D) -> void:
	Ships.portrait(model)


static func mouth(place: Vector3, aim: float, _tool: float) -> Vector3:
	return Vector3(GUN.x, 0, GUN.y) + Basis(Vector3.UP, aim) * (place - Vector3(GUN.x, 0, GUN.y))


static func build(team: Color, style: String) -> ArrayMesh:
	var kit := Kit.new(team, style)
	kit._whole()
	return kit.finish_afloat(load("res://client/models/units/boat.gd"))


class Kit extends Hull:
	func _whole() -> void:
		tower([Vector2(0.375, 0.004), Vector2(0.10, 0.11), Vector2(-0.375, 0.10)], -0.05, [Vector2(0.375, 0.006), Vector2(0.10, 0.12), Vector2(-0.375, 0.11)], 0.06, coat)
		box(Vector3(-0.06, 0.11, 0), Vector3(0.18, 0.10, 0.14), accent)
		_fly(Air.BARREL, 0.02, GUN)
		tube(Vector3(0.18, 0.105, 0), Vector3(0.36, 0.105, 0), 0.010, SOOT, 8)
		_still()
