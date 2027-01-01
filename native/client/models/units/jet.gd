extends RefCounted
## Strike Jet: a sharp wing that folds on the pad, two engines and two racks of bombs.
## aircraft.gd flies it. These are its numbers and its shape.
const Aircraft = preload("res://client/models/aircraft.gd")
const Airframe = preload("res://client/models/airframe.gd")
## The field draws a soft shadow below it, and nothing where it touches the ground.
const CONTACT := 0.0
## Top speed in metres a second, and turns a second of what spins or flickers.
const TOP := 6.2
const SPIN := 7.0
## Radians it leans into a turn of TURN radians a second, dips its nose at top speed,
## and lifts it while it climbs.
const BANK := 1.05
const TURN := 2.4
const DIP := 0.0
const CLIMB := 0.3
## How large it is at full height, compared with its pad.
const GROWN := 1.45
## How its card turns it.
const CARD := 0.6
const HUBS: Array[Vector3] = []
const AXLE := Vector2.ZERO
const LEANING := 0.0
const POINTS := {"jets": [Vector3(-0.21, 0.07, -0.03), Vector3(-0.21, 0.07, 0.03)], "tips": [Vector3(-0.15, 0.07, -0.30), Vector3(-0.15, 0.07, 0.30)], "arms": [Vector3(0, 0.05, -0.1), Vector3(0, 0.05, 0.1), Vector3(0, 0.05, -0.1), Vector3(0, 0.05, 0.1), Vector3(0, 0.05, -0.1), Vector3(0, 0.05, 0.1)], "smoke": [Vector3(-0.1, 0.09, 0)]}


static func create(team: Color, style := "vale") -> Node3D:
	return Aircraft.create("jet", team, style)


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
		tower([Vector2(0.23, 0.005), Vector2(-0.02, 0.05), Vector2(-0.21, 0.05)], 0.05, [Vector2(0.2, 0.004), Vector2(-0.02, 0.03), Vector2(-0.21, 0.04)], 0.09, coat)
		for s: float in [-1.0, 1.0]:
			box(Vector3(-0.08, 0.07, s * 0.1), Vector3(0.16, 0.01, 0.12), accent)
			_fly(Air.WING, 1.9, Vector2(0.07, s * 0.16))
			box(Vector3(-0.12, 0.07, s * 0.23), Vector3(0.10, 0.01, 0.14), accent)
			for i in 3:
				_fly(Air.STORE, (i * 2 + (0.5 if s < 0.0 else 1.5)) / 6.0)
				box(Vector3(-0.05, 0.05, s * (0.07 + i * 0.03)), Vector3(0.07, 0.018, 0.018), SOOT)
		_still()
