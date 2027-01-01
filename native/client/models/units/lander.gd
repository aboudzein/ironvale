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
const TALL := 0.35
## Top speed in metres a second. At that speed it leans HEEL radians in a turn of TURN
## radians a second, outward or for a fast boat inward, and lifts its bow by LIFT.
const TOP := 1.3
const TURN := 1.0
const HEEL := 0.05
const LIFT := 0.02
## How far it rolls on the open sea.
const SWAY := 0.045
## The ramp turns about this place, in x and y, and this far to lie on the beach.
const HINGE := Vector2(0.404, 0.026)
const DROP := -1.66
## How its card turns it, and what it does there.
const CARD := 3.75
const SHOWN := {"open": 0.55, "carry": ["rifle", "tank", "tank", "rifle"]}
const POINTS := {
	"bow": [Vector3(0.40, 0, -0.18), Vector3(0.40, 0, 0.18)],
	"stern": [Vector3(-0.45, 0, 0)],
	"smoke": [Vector3(-0.36, 0.16, 0), Vector3(0.0, 0.06, 0.1)],
	"hold": [Vector3(0.220, 0.026, -0.080), Vector3(0.220, 0.026, 0.080), Vector3(-0.080, 0.026, -0.080), Vector3(-0.080, 0.026, 0.080)],
	"ramp": [Vector3(0.574, 0.012, 0)],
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
	const FLOOR := 0.024
	const WALL := 0.135
	const HALF := 0.205
	const STATIONS := [[0.410, 0.020, 0.170, 0.160, 0.014, 0.140], [0.330, 0.020, 0.200, 0.192, 0.050, 0.176], [-0.380, 0.020, 0.202, 0.196, 0.056, 0.180],
		[-0.450, 0.020, 0.186, 0.176, 0.030, 0.160]]


	func _whole() -> void:
		_form(STATIONS, coat, SOOT)
		_well()
		_ramp()
		_bridge()
		for i in Ships.PLACES:
			_guests(i)
		_from_afar(true)
		_slab([Vector2(0.41, 0.17), Vector2(0.33, 0.205), Vector2(-0.45, 0.205), Vector2(-0.45, -0.205), Vector2(0.33, -0.205), Vector2(0.41, -0.17)], 0.03, 0.06, shade)
		for s: float in [-1.0, 1.0]:
			_slab([Vector2(0.40, s * 0.165), Vector2(0.33, s * 0.205), Vector2(-0.45, s * 0.205), Vector2(-0.45, s * 0.160), Vector2(0.33, s * 0.160)] if s > 0.0 else [Vector2(0.40, -0.165), Vector2(0.33, -0.160), Vector2(-0.45, -0.160), Vector2(-0.45, -0.205), Vector2(0.33, -0.205)], 0.09, 0.10, accent)
		box(Vector3(-0.360, 0.150, 0.06), Vector3(0.14, 0.15, 0.24), coat)
		_from_afar(false)


	func _well() -> void:
		box(Vector3(-0.010, FLOOR - 0.004, 0), Vector3(0.800, 0.008, 0.320), shade)
		for i in 11:
			box(Vector3(0.350 - i * 0.055, FLOOR + 0.002, 0), Vector3(0.010, 0.004, 0.300), GUNMETAL)
		for s: float in [-1.0, 1.0]:
			# Thick double walls with a walkway on top, drawn in at the bow.
			_slab([Vector2(0.330, s * 0.160), Vector2(0.330, s * HALF), Vector2(-0.440, s * HALF), Vector2(-0.440, s * 0.160)], (WALL + 0.018) * 0.5, WALL - 0.018, accent)
			_slab([Vector2(0.405, s * 0.148), Vector2(0.405, s * 0.172), Vector2(0.328, s * HALF), Vector2(0.328, s * 0.160)], (WALL + 0.018) * 0.5, WALL - 0.018, accent)
			_slab([Vector2(0.330, s * 0.166), Vector2(0.330, s * (HALF - 0.006)), Vector2(-0.290, s * (HALF - 0.006)), Vector2(-0.290, s * 0.166)], WALL + 0.002, 0.006, pale)
			for i in 6:
				box(Vector3(0.270 - i * 0.125, 0.080, s * (HALF + 0.005)), Vector3(0.016, 0.090, 0.012), deep)
			# Old tyres against the quay.
			for x: float in [0.205, -0.045, -0.295]:
				var at := Vector3(x, 0.070, s * (HALF + 0.004))
				tube(at, at + Z * s * 0.018, 0.033, TYRE, 10)
				disc(at + Z * s * 0.017, Z * s, 0.016, VOID, 8)


	## It hangs upright in front of the hold and falls forward onto the beach. Yellow
	## and black bars on its inside say from afar that it is open.
	func _ramp() -> void:
		_fly(Air.HINGE, DROP, HINGE)
		box(Vector3(0.414, 0.108, 0), Vector3(0.016, 0.172, 0.300), coat)
		box(Vector3(0.4235, 0.108, 0), Vector3(0.005, 0.150, 0.270), accent)
		for i in 3:
			box(Vector3(0.427, 0.058 + i * 0.050, 0), Vector3(0.006, 0.010, 0.290), shade)
		for i in 6:
			box(Vector3(0.4045, 0.108, -0.125 + i * 0.050), Vector3(0.004, 0.164, 0.025), YELLOW if i % 2 == 0 else SOOT)
		_still()
		for s: float in [-1.0, 1.0]:
			tube(Vector3(0.404, 0.026, s * 0.152), Vector3(0.404, 0.026, s * 0.170), 0.012, GUNMETAL, 8)


	## A narrow bridge stands on one side of the stern, so nothing else has this outline.
	func _bridge() -> void:
		box(Vector3(-0.370, 0.085, 0), Vector3(0.130, 0.130, 0.330), coat, 0.006)
		box(Vector3(-0.370, 0.153, 0), Vector3(0.136, 0.008, 0.336), accent)
		_house(-0.430, -0.305, 0.156, 0.262, 0.062, coat, accent, 0.66, 0.078)
		for z: float in [-0.050, -0.105]:
			tube(Vector3(-0.400, 0.150, z), Vector3(-0.408, 0.248, z), 0.017, SOOT, 9)
			tube(Vector3(-0.4045, 0.205, z), Vector3(-0.406, 0.222, z), 0.0185, accent, 9)
		bar(Vector3(-0.385, 0.262, 0.078), Vector3(-0.392, 0.338, 0.078), 0.007, pale)
		_fly(Air.BLINK, 0.2)
		box(Vector3(-0.392, 0.342, 0.078), Vector3(0.012, 0.010, 0.012), lens(WHITE_LIGHT))
		_still()


	## Three soldiers or one small vehicle on each place.
	func _guests(place: int) -> void:
		var at: Vector3 = POINTS.hold[place]
		_fly(Air.CARGO, place * 4 + 1)
		for i in 3:
			var foot := at + Vector3([0.055, -0.005, -0.065][i], 0, [-0.025, 0.030, -0.020][i])
			box(foot + Y * 0.030, Vector3(0.026, 0.060, 0.036), shade)
			box(foot + Y * 0.078, Vector3(0.034, 0.044, 0.050), accent, 0.006)
			drum(foot + Y * 0.106, 0.020, 0.022, pale, 7, 0.012)
			bar(foot + Vector3(0.012, 0.060, 0.022), foot + Vector3(0.030, 0.112, 0.014), 0.006, SOOT)
		_fly(Air.CARGO, place * 4 + 2)
		for s: float in [-1.0, 1.0]:
			box(at + Vector3(0, 0.020, s * 0.052), Vector3(0.215, 0.040, 0.028), SOOT, 0.006)
		prism([Vector2(at.x - 0.100, 0.046), Vector2(at.x + 0.108, 0.046), Vector2(at.x + 0.080, 0.078), Vector2(at.x - 0.096, 0.078)], at.z - 0.058, at.z + 0.058, accent)
		drum(at + Vector3(-0.012, 0.064, 0), 0.040, 0.030, pale, 8, 0.032)
		tube(at + Vector3(0.018, 0.068, 0), at + Vector3(0.120, 0.072, 0), 0.0075, SOOT, 7)
		_still()
