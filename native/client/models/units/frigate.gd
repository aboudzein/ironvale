extends RefCounted
## Missile Frigate: long and grey, with two racks of tubes that rise and a radar that turns.
## ships.gd sails it. These are its numbers and its shape.
const Ships = preload("res://client/models/ships.gd")
const Hull = preload("res://client/models/hull.gd")
## The water shades it. Nothing is drawn where it touches the ground.
const CONTACT := 0.0
const LENGTH := 1.25
const BEAM := 0.26
## Its highest point above the water.
const TALL := 0.60
## Top speed in metres a second. At that speed it leans HEEL radians in a turn of TURN
## radians a second, outward or for a fast boat inward, and lifts its bow by LIFT.
const TOP := 0.9
const TURN := 0.5
const HEEL := 0.07
const LIFT := 0.008
## How far it rolls on the open sea.
const SWAY := 0.022
## Hinge of a rack, from the axis it turns about: along x, and its height.
const RACK := Vector2(-0.07, 0.10)
const RAISED := 0.85
## Where on its length the racks turn.
const RACKS: Array[float] = [0.28, -0.32]
## How its card turns it, and what it does there.
const CARD := 3.75
const SHOWN := {"open": 0.8, "aim": 0.5}
const POINTS := {
	"gun": [Vector3(0.38, 0.13, -0.03), Vector3(0.38, 0.13, 0.03), Vector3(-0.22, 0.13, -0.03), Vector3(-0.22, 0.13, 0.03)],
	"bow": [Vector3(0.58, 0, -0.03), Vector3(0.58, 0, 0.03)],
	"stern": [Vector3(-0.625, 0, 0)],
	"smoke": [Vector3(-0.08, 0.22, 0), Vector3(0.26, 0.12, 0), Vector3(-0.45, 0.10, 0)],
}


static func create(team: Color, style := "vale") -> Node3D:
	return Ships.create("frigate", team, style)


static func animate(model: Node3D, state: Dictionary, time: float, _dt: float) -> void:
	Ships.pose(model, state, time)


static func portrait(model: Node3D) -> void:
	Ships.portrait(model)


static func mouth(place: Vector3, aim: float, tool: float) -> Vector3:
	var axis := RACKS[0] if place.x > 0.0 else RACKS[1]
	var pin := Vector3(axis + RACK.x, RACK.y, 0)
	var up := pin + Basis(Vector3.BACK, RAISED * tool) * (place - pin)
	return Vector3(axis, 0, 0) + Basis(Vector3.UP, aim) * (up - Vector3(axis, 0, 0))


static func build(team: Color, style: String) -> ArrayMesh:
	var kit := Kit.new(team, style)
	kit._whole()
	return kit.finish_afloat(load("res://client/models/units/frigate.gd"))


class Kit extends Hull:
	func _whole() -> void:
		tower([Vector2(0.60, 0.004), Vector2(0.25, 0.10), Vector2(-0.60, 0.09)], -0.06, [Vector2(0.625, 0.006), Vector2(0.25, 0.13), Vector2(-0.625, 0.12)], 0.08, coat)
		box(Vector3(0.0, 0.15, 0), Vector3(0.24, 0.14, 0.16), accent)
		for x in RACKS:
			_fly(Air.RACK, RAISED, Vector2(x, 0))
			box(Vector3(x + 0.0, 0.13, 0), Vector3(0.20, 0.06, 0.13), deep)
		_fly(Air.RADAR, 1.4, Vector2(0.02, 0))
		box(Vector3(0.02, 0.34, 0), Vector3(0.02, 0.05, 0.16), accent)
		_still()
