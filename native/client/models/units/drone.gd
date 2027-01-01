extends RefCounted
## Recon Drone: four rotors around a round hull, and one big eye underneath.
## aircraft.gd flies it. These are its numbers and its shape.
const Aircraft = preload("res://client/models/aircraft.gd")
const Airframe = preload("res://client/models/airframe.gd")
## The field draws a soft shadow below it, and nothing where it touches the ground.
const CONTACT := 0.0
## Top speed in metres a second, and turns a second of what spins or flickers.
const TOP := 2.6
const SPIN := 9.0
## Radians it leans into a turn of TURN radians a second, dips its nose at top speed,
## and lifts it while it climbs.
const BANK := 0.3
const TURN := 4.0
const DIP := 0.2
const CLIMB := 0.0
## How large it is at full height, compared with its pad.
const GROWN := 1.3
## How its card turns it.
const CARD := 0.6
const HUBS: Array[Vector3] = [Vector3(0.095, 0.085, -0.095), Vector3(0.095, 0.085, 0.095), Vector3(-0.095, 0.085, 0.095), Vector3(-0.095, 0.085, -0.095)]
const AXLE := Vector2.ZERO
const LEANING := 0.0
const POINTS := {"smoke": [Vector3(0, 0.08, 0)]}


static func create(team: Color, style := "vale") -> Node3D:
	return Aircraft.create("drone", team, style)


static func animate(model: Node3D, state: Dictionary, time: float, _dt: float) -> void:
	Aircraft.animate(model, state, time)


static func portrait(model: Node3D) -> void:
	Aircraft.portrait(model)


static func build(team: Color, style: String) -> ArrayMesh:
	var kit := Kit.new(team, style)
	kit._whole()
	return kit.finish_aloft(PackedVector3Array(HUBS), AXLE, LEANING)


static func ruin(team: Color, style: String) -> Array:
	var kit := Kit.new(team, style)
	kit.box(Vector3(0, 0.05, 0), Vector3(0.3, 0.05, 0.1), kit.coat)
	var piece := Kit.new(team, style)
	piece.box(Vector3.ZERO, Vector3(0.1, 0.01, 0.16), piece.accent)
	return [{"mesh": kit.finish(), "at": Transform3D.IDENTITY}, {"mesh": piece.finish(), "at": Transform3D(Basis.IDENTITY, Vector3(0, 0.08, 0.1))}]


class Kit extends Airframe:
	func _whole() -> void:
		lathe(Vector3(0, 0.05, 0), [Vector2(0.03, -0.01), Vector2(0.06, 0.01), Vector2(0.03, 0.04)], [coat], 10)
		for i in 4:
			_rotor(i, 0.055)


	func _rotor(hub: int, r: float) -> void:
		var at := HUBS[hub]
		_fly(Air.ROTOR, hub)
		for i in 3:
			box(at + Basis(Y, i * TAU / 3) * Vector3(r * 0.5, 0, 0), Vector3(r, 0.004, r * 0.16), SOOT, 0, Basis(Y, i * TAU / 3))
		_still()
