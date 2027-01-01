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
## How far it goes down, which takes the tops of its masts under water.
const DRAUGHT := 0.30
## How its card turns it, and what it does there.
const CARD := 3.75
const SHOWN := {}
const POINTS := {
	"gun": [Vector3(0.430, -0.024, -0.022), Vector3(0.430, -0.024, 0.022)],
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
	const KEEL := -0.022


	func _init(team := BLUE, style := "vale") -> void:
		super(team, style)
		coat = Color("3a3130") if union else Color("35424b")
		shade = Color("211c1c") if union else Color("1e272d")


	func _whole() -> void:
		_skin([Vector4(0.425, KEEL, 0.014, 0.014), Vector4(0.400, KEEL, 0.042, 0.042), Vector4(0.330, KEEL, 0.066, 0.064), Vector4(0.200, KEEL, 0.076, 0.074),
			Vector4(-0.120, KEEL, 0.076, 0.074), Vector4(-0.270, KEEL, 0.054, 0.056), Vector4(-0.380, KEEL + 0.004, 0.022, 0.024), Vector4(-0.420, KEEL + 0.004, 0.008, 0.008)], coat, shade)
		# A pale walkway along its back. Dark water would swallow the hull without it.
		_slab([Vector2(0.330, 0.010), Vector2(0.300, 0.021), Vector2(-0.200, 0.021), Vector2(-0.250, 0.010), Vector2(-0.250, -0.010), Vector2(-0.200, -0.021), Vector2(0.300, -0.021), Vector2(0.330, -0.010)], 0.053, 0.008, deck)
		for x: float in [0.265, -0.120, -0.185]:
			drum(Vector3(x, 0.060, 0), 0.015, 0.006, SOOT, 10)
		_tower()
		_tail()
		# Bands in the owner's colour around bow and stern.
		_skin([Vector4(0.352, KEEL, 0.0602, 0.0588), Vector4(0.318, KEEL, 0.0686, 0.0666)], accent, accent)
		_skin([Vector4(-0.212, KEEL, 0.0642, 0.0646), Vector4(-0.246, KEEL, 0.0592, 0.0606)], accent, accent)
		for s: float in [-1.0, 1.0]:
			# Mouths of the torpedo tubes.
			for y: float in [-0.012, -0.036]:
				disc(Vector3(0.409, y, s * 0.022), Vector3(0.75, 0, s * 0.66), 0.010, VOID, 8)
		_from_afar(true)
		_slab([Vector2(0.425, 0), Vector2(0.330, 0.070), Vector2(-0.120, 0.076), Vector2(-0.420, 0.008), Vector2(-0.420, -0.008), Vector2(-0.120, -0.076), Vector2(0.330, -0.070)], 0.010, 0.060, coat)
		box(Vector3(0.060, 0.110, 0), Vector3(0.170, 0.140, 0.050), accent)
		box(Vector3(0.080, 0.110, 0), Vector3(0.050, 0.010, 0.180), pale)
		_from_afar(false)


	func _tower() -> void:
		# Slim as a fin, rounded in front, with two small wings.
		var outline := [Vector2(0.150, 0.008), Vector2(0.128, 0.025), Vector2(0.040, 0.031), Vector2(-0.040, 0.016), Vector2(-0.052, 0.004)]
		tower(outline, 0.045, outline.map(func(p: Vector2) -> Vector2: return Vector2(0.046 + (p.x - 0.046) * 0.90, p.y * 0.92)), 0.168, accent)
		var band := outline.map(func(p: Vector2) -> Vector2: return Vector2(0.046 + (p.x - 0.046) * 0.93, p.y * 1.02))
		tower(band, 0.140, band, 0.152, pale)
		var top := outline.map(func(p: Vector2) -> Vector2: return Vector2(0.046 + (p.x - 0.046) * 0.80, p.y * 0.70))
		tower(top, 0.1685, top, 0.1710, SOOT)
		_slab([Vector2(0.112, 0.100), Vector2(0.078, 0.100), Vector2(0.066, 0.0), Vector2(0.078, -0.100), Vector2(0.112, -0.100), Vector2(0.122, 0.0)], 0.112, 0.009, pale)
		# Two periscopes and a snorkel.
		tube(Vector3(0.066, 0.165, 0), Vector3(0.066, 0.262, 0), 0.0060, BARE, 7)
		box(Vector3(0.070, 0.262, 0), Vector3(0.020, 0.014, 0.012), SOOT)
		disc(Vector3(0.0805, 0.262, 0), X, 0.005, lens(accent.lightened(0.3)), 6)
		tube(Vector3(0.040, 0.165, 0.004), Vector3(0.040, 0.228, 0.004), 0.0048, GUNMETAL, 6)
		tube(Vector3(0.006, 0.165, 0), Vector3(0.006, 0.212, 0), 0.0100, SOOT, 8)


	func _tail() -> void:
		_slab([Vector2(-0.330, 0.0), Vector2(-0.358, 0.100), Vector2(-0.400, 0.100), Vector2(-0.398, 0.0), Vector2(-0.400, -0.100), Vector2(-0.358, -0.100)], KEEL + 0.004, 0.008, shade)
		for s: float in [-1.0, 1.0]:
			box(Vector3(-0.380, KEEL + 0.004, s * 0.100), Vector3(0.048, 0.012, 0.010), accent)
		prism([Vector2(-0.322, 0.010), Vector2(-0.352, 0.088), Vector2(-0.398, 0.088), Vector2(-0.394, 0.000)], -0.005, 0.005, accent)
		prism([Vector2(-0.330, -0.050), Vector2(-0.356, -0.112), Vector2(-0.398, -0.112), Vector2(-0.394, -0.040)], -0.005, 0.005, shade)
		tube(Vector3(-0.416, KEEL + 0.004, 0), Vector3(-0.434, KEEL + 0.004, 0), 0.007, GUNMETAL, 7)
		for i in 5:
			var way := Basis(X, i * TAU / 5)
			box(Vector3(-0.428, KEEL + 0.004, 0) + way * Vector3(0, 0.009, 0), Vector3(0.005, 0.012, 0.011), BRASS, 0, way * Basis(Y, 0.5))
