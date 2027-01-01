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
const TALL := 0.40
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
	"gun": [Vector3(0.37, 0.116, 0)],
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
	const STATIONS := [[0.375, 0.094, 0.002, 0.001, 0.004, 0.001], [0.300, 0.088, 0.052, 0.018, 0.030, 0.006], [0.190, 0.080, 0.096, 0.056, 0.048, 0.020],
		[0.040, 0.070, 0.118, 0.092, 0.052, 0.050], [-0.160, 0.062, 0.120, 0.104, 0.048, 0.076], [-0.375, 0.058, 0.110, 0.100, 0.040, 0.080]]


	func _whole() -> void:
		_form(STATIONS, coat, deck)
		_foredeck()
		_cabin()
		_stern()
		_gun()
		_from_afar(true)
		_block(STATIONS, coat)
		_slab([Vector2(0.06, 0.07), Vector2(-0.16, 0.07), Vector2(-0.16, -0.07), Vector2(0.06, -0.07)], 0.125, 0.11, accent)
		box(Vector3(0.27, 0.118, 0), Vector3(0.20, 0.016, 0.016), SOOT)
		_from_afar(false)


	## An arrow in the owner's colour points where it is going.
	func _foredeck() -> void:
		for s: float in [-1.0, 1.0]:
			_slab([Vector2(0.345, 0.0), Vector2(0.250, s * 0.056), Vector2(0.215, s * 0.056), Vector2(0.300, 0.0)], 0.0935, 0.004, accent)
			bar(Vector3(0.300, 0.094, s * 0.046), Vector3(0.300, 0.118, s * 0.046), 0.004, pale)
			bar(Vector3(0.190, 0.084, s * 0.090), Vector3(0.190, 0.110, s * 0.090), 0.004, pale)
			bar(Vector3(0.355, 0.120, s * 0.006), Vector3(0.300, 0.118, s * 0.046), 0.004, pale)
			bar(Vector3(0.300, 0.118, s * 0.046), Vector3(0.190, 0.110, s * 0.090), 0.004, pale)


	func _cabin() -> void:
		_house(-0.150, 0.085, 0.064, 0.150, 0.072, coat, accent, 0.62)
		# A second, lower step ahead of the wheelhouse.
		prism([Vector2(0.060, 0.068), Vector2(0.128, 0.074), Vector2(0.110, 0.098), Vector2(0.060, 0.104)], -0.056, 0.056, accent)
		# An arch over the roof carries the antennas, far taller than the boat.
		for s: float in [-1.0, 1.0]:
			bar(Vector3(-0.150, 0.066, s * 0.088), Vector3(-0.118, 0.196, s * 0.060), 0.011, pale)
			bar(Vector3(-0.118, 0.194, s * 0.052), Vector3(-0.165, 0.400, s * 0.078), 0.0048, SOOT)
			box(Vector3(-0.040, 0.161, s * 0.048), Vector3(0.022, 0.014, 0.014), lens(BEACON if s < 0.0 else Color("4fd07a")))
		bar(Vector3(-0.118, 0.198, -0.062), Vector3(-0.118, 0.198, 0.062), 0.013, pale)
		bar(Vector3(-0.118, 0.198, 0.0), Vector3(-0.150, 0.330, 0.0), 0.0048, SOOT)
		drum(Vector3(-0.060, 0.164, 0), 0.014, 0.020, SOOT, 8)
		_fly(Air.RADAR, 2.6, Vector2(-0.060, 0))
		box(Vector3(-0.060, 0.184, 0), Vector3(0.014, 0.014, 0.096), pale, 0.003)
		_still()
		tube(Vector3(0.006, 0.158, 0.030), Vector3(0.020, 0.170, 0.030), 0.012, GUNMETAL, 8)
		disc(Vector3(0.020, 0.170, 0.030), Vector3(0.76, 0.65, 0), 0.010, lens(WHITE_LIGHT), 8)


	## Charges for submarines in two racks, which is what it is for.
	func _stern() -> void:
		box(Vector3(-0.235, 0.074, 0), Vector3(0.090, 0.024, 0.090), shade, 0.005)
		for i in 3:
			box(Vector3(-0.210 - i * 0.024, 0.088, 0), Vector3(0.009, 0.005, 0.074), SOOT)
		for s: float in [-1.0, 1.0]:
			box(Vector3(-0.300, 0.066, s * 0.070), Vector3(0.130, 0.008, 0.040), SOOT)
			for i in 3:
				tube(Vector3(-0.255 - i * 0.042, 0.084, s * 0.070 - 0.019), Vector3(-0.255 - i * 0.042, 0.084, s * 0.070 + 0.019), 0.0165, YELLOW if i == 1 else shade, 9)
			tube(Vector3(-0.360, 0.022, s * 0.045), Vector3(-0.390, 0.022, s * 0.045), 0.016, SOOT, 8)


	func _gun() -> void:
		var at := Vector3(GUN.x, 0.0, GUN.y)
		drum(at + Y * 0.088, 0.046, 0.016, shade, 12)
		_fly(Air.GUN, 0.0, GUN)
		prism([Vector2(at.x - 0.044, 0.094), Vector2(at.x + 0.036, 0.094), Vector2(at.x + 0.018, 0.136), Vector2(at.x - 0.030, 0.136)], -0.034, 0.034, accent)
		box(at + Vector3(-0.008, 0.139, 0), Vector3(0.036, 0.006, 0.040), pale)
		_fly(Air.BARREL, 0.026, GUN)
		tube(at + Vector3(0.020, 0.116, 0), at + Vector3(0.100, 0.116, 0), 0.0130, GUNMETAL, 9)
		tube(at + Vector3(0.100, 0.116, 0), at + Vector3(0.186, 0.116, 0), 0.0085, SOOT, 8)
		tube(at + Vector3(0.166, 0.116, 0), at + Vector3(0.190, 0.116, 0), 0.0125, SOOT, 8)
		_still()
