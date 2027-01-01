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
const RACK := Vector2(-0.072, 0.140)
const RAISED := 0.80
## Where on its length the racks turn.
const RACKS: Array[float] = [0.28, -0.32]
## How its card turns it, and what it does there.
const CARD := 3.75
const SHOWN := {"open": 0.8, "aim": 0.5}
const POINTS := {
	"gun": [Vector3(0.486, 0.1585, -0.043), Vector3(-0.114, 0.1585, 0.043), Vector3(0.486, 0.1585, 0.043), Vector3(-0.114, 0.1585, -0.043),
		Vector3(0.486, 0.1585, 0.0), Vector3(-0.114, 0.1585, 0.0)],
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
	const FLAT := 0.092
	const STATIONS := [[0.625, 0.128, 0.003, 0.001, 0.004, 0.001], [0.520, 0.116, 0.052, 0.022, 0.050, 0.006], [0.380, 0.104, 0.096, 0.062, 0.066, 0.022],
		[0.200, FLAT, 0.124, 0.100, 0.072, 0.050], [-0.360, FLAT, 0.130, 0.116, 0.070, 0.070], [-0.625, FLAT, 0.112, 0.100, 0.050, 0.060]]


	func _init(team := BLUE, style := "vale") -> void:
		super(team, style)
		coat = Color("4b4645") if union else Color("c2c9cc")
		deck = Color("6d6561") if union else Color("87949b")


	func _whole() -> void:
		_form(STATIONS, coat, deck, 0.34)
		_bow()
		_castle()
		_mast()
		_stern()
		for x in RACKS:
			_rack(x)
		_from_afar(true)
		_block(STATIONS, deck)
		box(Vector3(0.020, 0.170, 0), Vector3(0.260, 0.160, 0.180), coat)
		box(Vector3(0.020, 0.254, 0), Vector3(0.250, 0.010, 0.170), accent)
		box(Vector3(-0.030, 0.400, 0), Vector3(0.030, 0.280, 0.030), pale)
		for x in RACKS:
			_fly(Air.RACK, RAISED, Vector2(x, 0))
			box(Vector3(x, 0.140, 0), Vector3(0.190, 0.060, 0.140), pale)
			_still()
		_from_afar(false)


	func _bow() -> void:
		# A breakwater, anchors, and a number nobody can read but everybody sees.
		for s: float in [-1.0, 1.0]:
			bar(Vector3(0.450, 0.116, 0.0), Vector3(0.405, 0.112, s * 0.082), 0.008, pale, 0.022)
			box(Vector3(0.520, 0.082, s * 0.041), Vector3(0.022, 0.026, 0.010), SOOT, 0, Basis(Y, s * 0.35))
			bar(Vector3(0.615, 0.140, s * 0.006), Vector3(0.520, 0.136, s * 0.048), 0.004, pale)
			for i in 3:
				var x := 0.520 - i * 0.045
				bar(Vector3(x, 0.112, s * (0.048 + i * 0.014)), Vector3(x, 0.136, s * (0.048 + i * 0.014)), 0.004, pale)
			for i in 2:
				box(Vector3(0.330 + i * 0.030, 0.070, s * (0.094 - i * 0.008)), Vector3(0.016, 0.030, 0.006), pale, 0, Basis(Y, s * 0.17))
		drum(Vector3(0.485, 0.120, 0), 0.014, 0.016, SOOT, 8)


	## Two storeys with a bridge across the whole width, and a funnel behind it.
	func _castle() -> void:
		prism([Vector2(-0.215, FLAT - 0.004), Vector2(0.155, FLAT - 0.004), Vector2(0.125, 0.176), Vector2(-0.200, 0.176)], -0.098, 0.098, coat)
		box(Vector3(-0.040, 0.179, 0), Vector3(0.312, 0.008, 0.190), accent)
		_house(-0.005, 0.120, 0.180, 0.258, 0.088, coat, accent, 0.66)
		for s: float in [-1.0, 1.0]:
			for i in 5:
				box(Vector3(0.080 - i * 0.056, 0.146, s * 0.0985), Vector3(0.022, 0.016, 0.004), GLAZE)
			# A lifeboat under its davits on either side.
			_skin([Vector4(-0.060, 0.196, 0.003, 0.004), Vector4(-0.085, 0.196, 0.014, 0.012), Vector4(-0.135, 0.196, 0.014, 0.012), Vector4(-0.155, 0.196, 0.008, 0.009)], Color("e0702c"), pale, s * 0.080)
			box(Vector3(0.046, 0.272, s * 0.060), Vector3(0.020, 0.018, 0.020), shade, 0.004)
		# The funnel leans back and wears a band.
		prism([Vector2(-0.100, 0.180), Vector2(-0.180, 0.180), Vector2(-0.200, 0.290), Vector2(-0.135, 0.290)], -0.038, 0.038, coat)
		prism([Vector2(-0.1185, 0.232), Vector2(-0.1905, 0.232), Vector2(-0.1965, 0.264), Vector2(-0.1275, 0.264)], -0.040, 0.040, accent)
		box(Vector3(-0.168, 0.291, 0), Vector3(0.058, 0.006, 0.064), SOOT)


	func _mast() -> void:
		for s: float in [-1.0, 1.0]:
			bar(Vector3(-0.048, 0.182, s * 0.040), Vector3(-0.030, 0.440, 0), 0.010, pale, 0.014)
			bar(Vector3(-0.036, 0.350, s * 0.004), Vector3(-0.036, 0.362, s * 0.072), 0.005, pale)
			bar(Vector3(-0.036, 0.362, s * 0.070), Vector3(-0.036, 0.400, s * 0.070), 0.0035, SOOT)
		bar(Vector3(0.010, 0.262, 0), Vector3(-0.030, 0.440, 0), 0.010, pale, 0.014)
		drum(Vector3(-0.030, 0.440, 0), 0.018, 0.016, shade, 10)
		_fly(Air.RADAR, 1.5, Vector2(-0.030, 0))
		box(Vector3(-0.030, 0.474, 0), Vector3(0.014, 0.048, 0.170), accent, 0.004)
		box(Vector3(-0.022, 0.474, 0), Vector3(0.004, 0.036, 0.156), pale)
		_still()
		bar(Vector3(-0.034, 0.500, 0), Vector3(-0.040, 0.590, 0), 0.004, SOOT)
		_fly(Air.BLINK, 0.6)
		box(Vector3(-0.030, 0.444, 0.030), Vector3(0.010, 0.010, 0.010), lens(BEACON))
		_still()


	## A flat deck at the stern with the owner's stripes.
	func _stern() -> void:
		box(Vector3(-0.520, FLAT + 0.002, 0), Vector3(0.180, 0.005, 0.190), SOOT)
		for s: float in [-1.0, 1.0]:
			_slab([Vector2(-0.440, 0.0), Vector2(-0.500, s * 0.085), Vector2(-0.535, s * 0.085), Vector2(-0.475, 0.0)], FLAT + 0.006, 0.004, accent)
			_slab([Vector2(-0.500, 0.0), Vector2(-0.560, s * 0.085), Vector2(-0.595, s * 0.085), Vector2(-0.535, 0.0)], FLAT + 0.006, 0.004, pale)
			for i in 5:
				var x := -0.430 - i * 0.046
				bar(Vector3(x, FLAT, s * 0.114), Vector3(x, FLAT + 0.022, s * 0.114), 0.004, pale)
			bar(Vector3(-0.430, FLAT + 0.022, s * 0.116), Vector3(-0.614, FLAT + 0.022, s * 0.110), 0.004, pale)
		tube(Vector3(-0.622, FLAT, 0), Vector3(-0.650, FLAT + 0.090, 0), 0.0035, BARE, 5)


	## Six tubes on a turntable, in two layers. Their yellow noses look out in front.
	func _rack(x: float) -> void:
		drum(Vector3(x, FLAT + 0.006, 0), 0.084, 0.014, shade, 16)
		_fly(Air.GUN, 0.0, Vector2(x, 0))
		for s: float in [-1.0, 1.0]:
			prism([Vector2(x - 0.094, FLAT + 0.010), Vector2(x - 0.030, FLAT + 0.010), Vector2(x - 0.060, FLAT + 0.052), Vector2(x - 0.084, FLAT + 0.052)], s * 0.074 - 0.005, s * 0.074 + 0.005, accent)
		_fly(Air.RACK, RAISED, Vector2(x, 0))
		var middle := Vector3(x + 0.002, FLAT + 0.050, 0)
		for end: float in [-0.078, 0.000, 0.078]:
			box(middle + X * end, Vector3(0.016, 0.070, 0.138), accent if end == 0.0 else shade)
		for i in 6:
			var at := middle + Vector3(-0.100, 0.0165 if i < 3 else -0.0165, (i % 3 - 1) * 0.043)
			tube(at, at + X * 0.196, 0.0175, pale, 9)
			disc(at + X * 0.196, X, 0.0135, VOID, 9)
			tube(at + X * 0.184, at + X * 0.204, 0.0085, YELLOW, 7, 0.002)
		_still()
