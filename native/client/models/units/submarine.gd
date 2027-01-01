extends RefCounted
## Submarine: a dark back with a tower. Under water only its owner sees it, as a shape.
## ships.gd sails it. These are its numbers and its shape.
const Ships = preload("res://client/models/ships.gd")
const Hull = preload("res://client/models/hull.gd")
## The water shades it. Nothing is drawn where it touches the ground.
const CONTACT := 0.0
const LENGTH := 0.85
const BEAM := 0.15
## Its highest point above the water.
const TALL := 0.30
## Top speed in metres a second. At that speed it leans HEEL radians in a turn of TURN
## radians a second, outward or for a fast boat inward, and lifts its bow by LIFT.
const TOP := 1.1
const TURN := 0.8
const HEEL := 0.04
const LIFT := 0.0
## How far it rolls on the open sea.
const SWAY := 0.030
## How far it goes down, which takes the top of its masts under water.
const DRAUGHT := 0.30
## How its card turns it, and what it does there.
const CARD := 3.75
const SHOWN := {}
const POINTS := {
	"gun": [Vector3(0.43, -0.02, -0.03), Vector3(0.43, -0.02, 0.03)],
	"bow": [Vector3(0.38, 0, -0.03), Vector3(0.38, 0, 0.03)],
	"stern": [Vector3(-0.40, 0, 0)],
	"smoke": [Vector3(0.04, 0.16, 0), Vector3(-0.20, 0.05, 0)],
}


static func create(team: Color, style := "vale") -> Node3D:
	return Ships.create("submarine", team, style)


static func animate(model: Node3D, state: Dictionary, time: float, _dt: float) -> void:
	Ships.pose(model, state, time)


static func portrait(model: Node3D) -> void:
	Ships.portrait(model)


static func mouth(place: Vector3, _aim: float, _tool: float) -> Vector3:
	return place


static func build(team: Color, style: String) -> ArrayMesh:
	var kit := Kit.new(team, style)
	kit._whole()
	return kit.finish_afloat(load("res://client/models/units/submarine.gd"))


class Kit extends Hull:
	func _whole() -> void:
		_skin([Vector4(0.425, -0.02, 0.01, 0.01), Vector4(0.33, -0.02, 0.06, 0.06), Vector4(-0.10, -0.02, 0.075, 0.075), Vector4(-0.425, -0.02, 0.012, 0.012)], coat, shade)
		box(Vector3(0.06, 0.10, 0), Vector3(0.16, 0.13, 0.05), accent, 0.01)
