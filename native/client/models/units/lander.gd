extends RefCounted
## Landing Craft: a steel box with a ramp at the bow and room for four units.
## ships.gd sails it. These are its numbers and its shape.
const Ships = preload("res://client/models/ships.gd")
const Hull = preload("res://client/models/hull.gd")
## The water shades it. Nothing is drawn where it touches the ground.
const CONTACT := 0.0
const LENGTH := 0.90
const BEAM := 0.42
## Its highest point above the water.
const TALL := 0.34
## Top speed in metres a second. At that speed it leans HEEL radians in a turn of TURN
## radians a second, outward or for a fast boat inward, and lifts its bow by LIFT.
const TOP := 1.3
const TURN := 1.0
const HEEL := 0.05
const LIFT := 0.02
## How far it rolls on the open sea.
const SWAY := 0.045
## How its card turns it, and what it does there.
const CARD := 3.75
const SHOWN := {"open": 0.55, "carry": ["rifle", "tank", "tank", "rifle"]}
const POINTS := {
	"bow": [Vector3(0.40, 0, -0.18), Vector3(0.40, 0, 0.18)],
	"stern": [Vector3(-0.45, 0, 0)],
	"smoke": [Vector3(-0.36, 0.16, 0), Vector3(0.0, 0.06, 0.1)],
	"hold": [Vector3(0.22, 0.03, -0.09), Vector3(0.22, 0.03, 0.09), Vector3(-0.06, 0.03, -0.09), Vector3(-0.06, 0.03, 0.09)],
	"ramp": [Vector3(0.66, 0.0, 0)],
}


static func create(team: Color, style := "vale") -> Node3D:
	return Ships.create("lander", team, style)


static func animate(model: Node3D, state: Dictionary, time: float, _dt: float) -> void:
	Ships.pose(model, state, time)


static func portrait(model: Node3D) -> void:
	Ships.portrait(model)


static func mouth(place: Vector3, _aim: float, _tool: float) -> Vector3:
	return place


static func build(team: Color, style: String) -> ArrayMesh:
	var kit := Kit.new(team, style)
	kit._whole()
	return kit.finish_afloat(load("res://client/models/units/lander.gd"))


class Kit extends Hull:
	func _whole() -> void:
		box(Vector3(-0.03, -0.01, 0), Vector3(0.84, 0.06, 0.40), shade)
		for s: float in [-1.0, 1.0]:
			box(Vector3(-0.03, 0.08, s * 0.195), Vector3(0.84, 0.13, 0.03), accent)
		box(Vector3(-0.37, 0.14, 0), Vector3(0.14, 0.18, 0.36), coat)
		_fly(Air.HINGE, -1.75, Vector2(0.40, 0.02))
		box(Vector3(0.40, 0.10, 0), Vector3(0.02, 0.18, 0.36), coat)
		for i in 4:
			var at: Vector3 = POINTS.hold[i]
			_fly(Air.CARGO, i * 4 + 1)
			box(at + Y * 0.05, Vector3(0.10, 0.10, 0.08), CANVAS)
			_fly(Air.CARGO, i * 4 + 2)
			box(at + Y * 0.04, Vector3(0.22, 0.08, 0.13), deep)
		_still()
