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
## and lifts it while it climbs. The camera looks down at half a right angle. A jet that
## leaned as far as a real one would be a mere line in every other turn.
const BANK := 0.55
const TURN := 2.4
const DIP := 0.0
const CLIMB := 0.3
## How large it is at full height, compared with its pad.
const GROWN := 1.45
## How its card turns it.
const CARD := 3.85
const HUBS: Array[Vector3] = []
const AXLE := Vector2.ZERO
const LEANING := 0.0
const POINTS := {
	"jets": [Vector3(-0.214, 0.066, -0.036), Vector3(-0.214, 0.066, 0.036)],
	"tips": [Vector3(-0.204, 0.070, -0.300), Vector3(-0.204, 0.070, 0.300)],
	"arms": [Vector3(-0.054, 0.052, -0.130), Vector3(-0.054, 0.052, 0.130), Vector3(-0.025, 0.052, -0.100), Vector3(-0.025, 0.052, 0.100),
		Vector3(0.004, 0.052, -0.070), Vector3(0.004, 0.052, 0.070)],
	"smoke": [Vector3(-0.120, 0.090, 0.036)],
}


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
	var hull := Kit.new(team, style)
	hull._burnt_hull()
	var wing := Kit.new(team, style)
	wing._torn_wing()
	return [{"mesh": hull.finish(), "at": Transform3D(Basis(Vector3.BACK, -0.10) * Basis(Vector3.RIGHT, 0.16), Vector3(0, -0.012, 0))},
		{"mesh": wing.finish(), "at": Transform3D(Basis.IDENTITY, Vector3(-0.05, 0.07, 0.10))}]


class Kit extends Airframe:
	## Height of the wing, and where its outer half is hinged.
	const LINE := 0.070
	const HINGE := 0.150
	const FOLD := 1.95
	const FLARE := 0.066
	const INNER: Array[Vector2] = [Vector2(0.060, 0.028), Vector2(-0.058, 0.150), Vector2(-0.142, 0.150), Vector2(-0.158, 0.028)]
	const OUTER: Array[Vector2] = [Vector2(-0.058, 0.150), Vector2(-0.178, 0.300), Vector2(-0.204, 0.300), Vector2(-0.142, 0.150)]
	const FIN: Array[Vector2] = [Vector2(-0.100, 0.0), Vector2(-0.172, 0.088), Vector2(-0.214, 0.088), Vector2(-0.208, 0.0)]

	var _pale: Color
	var _heat: Color


	func _init(team := BLUE, style := "vale") -> void:
		super(team, style)
		_pale = Color("d9c9a8") if union else Color("f4f2ea")
		_heat = Color("ff7a1f") if union else Color("3f9dff")


	func _whole() -> void:
		_body()
		for s: float in [-1.0, 1.0]:
			_inner_wing(s)
			_fly(Air.WING, FOLD, Vector2(LINE, s * HINGE))
			_outer_wing(s)
			_still()
			_fin(s)
			_bombs(s)
			_leg(Vector3(-0.065, 0, s * 0.048), 0.050)
		_leg(Vector3(0.118, 0, 0), 0.060, 0.010)
		_afar()
		# What light shines through comes last, over all that is solid.
		for s: float in [-1.0, 1.0]:
			_plume(Vector3(-0.212, FLARE, s * 0.036), 0.200, 0.019, _heat)
			_plume(Vector3(-0.212, FLARE, s * 0.036), 0.110, 0.012, Color("ffe9a8") if union else Color("dff4ff"))


	func _body() -> void:
		# A long needle of a nose, a flat back and a belly between two engines.
		_skin([Vector4(0.235, 0.066, 0.002, 0.002), Vector4(0.190, 0.068, 0.010, 0.009), Vector4(0.125, 0.072, 0.019, 0.017),
			Vector4(0.050, 0.075, 0.024, 0.021), Vector4(-0.090, 0.076, 0.022, 0.020), Vector4(-0.200, 0.074, 0.012, 0.012)], coat, shade)
		_skin([Vector4(0.2352, 0.066, 0.0025, 0.0025), Vector4(0.192, 0.068, 0.0104, 0.0094)], accent, accent)
		# Canopy, its frame and a ridge behind it down to the tail.
		_skin([Vector4(0.142, 0.086, 0.004, 0.003), Vector4(0.112, 0.091, 0.011, 0.012), Vector4(0.072, 0.095, 0.011, 0.011), Vector4(0.040, 0.095, 0.006, 0.006)], GLAZE, GLAZE)
		box(Vector3(0.090, 0.1035, 0), Vector3(0.004, 0.003, 0.016), coat)
		_skin([Vector4(0.046, 0.094, 0.007, 0.009), Vector4(-0.060, 0.096, 0.007, 0.007), Vector4(-0.185, 0.086, 0.004, 0.003)], accent, accent)
		for s: float in [-1.0, 1.0]:
			# Sharp shoulders run from the cockpit into the wing.
			_slab([Vector2(0.168, s * 0.010), Vector2(0.050, s * 0.056), Vector2(-0.020, s * 0.056), Vector2(0.050, s * 0.010)], LINE, 0.006, coat)
			_slab([Vector2(0.118, s * 0.016), Vector2(0.066, s * 0.072), Vector2(0.050, s * 0.072), Vector2(0.076, s * 0.016)], 0.080, 0.005, accent)
			# The engines: a dark mouth, a pale back and a ring that glows inside.
			_skin([Vector4(0.046, 0.064, 0.015, 0.014), Vector4(0.010, 0.066, 0.018, 0.018), Vector4(-0.130, 0.068, 0.019, 0.019), Vector4(-0.190, FLARE, 0.016, 0.016)], coat, shade, s * 0.036)
			box(Vector3(0.047, 0.064, s * 0.036), Vector3(0.002, 0.020, 0.022), VOID)
			lathe(Vector3(-0.184, FLARE, s * 0.036), [Vector2(0.021, 0.0), Vector2(0.021, 0.014), Vector2(0.017, 0.030)], [GUNMETAL, SOOT], 10, Basis(Y, -X, Z))
			disc(Vector3(-0.2145, FLARE, s * 0.036), -X, 0.014, lens(_heat), 10)
			for i in 4:
				box(Vector3(-0.040 - i * 0.022, 0.0875, s * 0.036), Vector3(0.006, 0.003, 0.020), shade)


	func _inner_wing(s: float) -> void:
		_slab(INNER.map(func(p: Vector2) -> Vector2: return Vector2(p.x, p.y * s)), LINE, 0.009, accent)
		# Flaps, a pale leading edge and a seam where it folds.
		_slab([Vector2(-0.122, s * 0.062), Vector2(-0.112, s * 0.144), Vector2(-0.138, s * 0.144), Vector2(-0.152, s * 0.062)], LINE + 0.0045, 0.003, deep)
		bar(Vector3(0.050, LINE + 0.002, s * 0.040), Vector3(-0.058, LINE + 0.002, s * 0.150), 0.007, _pale)
		box(Vector3(-0.100, LINE + 0.004, s * HINGE), Vector3(0.082, 0.006, 0.005), SOOT)


	func _outer_wing(s: float) -> void:
		_slab(OUTER.map(func(p: Vector2) -> Vector2: return Vector2(p.x, p.y * s)), LINE, 0.007, accent)
		bar(Vector3(-0.060, LINE + 0.002, s * 0.152), Vector3(-0.178, LINE + 0.002, s * 0.299), 0.006, _pale)
		# A pale band and a dark tip, which a turn shows from far away.
		_slab([Vector2(-0.131, s * 0.236), Vector2(-0.147, s * 0.256), Vector2(-0.184, s * 0.256), Vector2(-0.176, s * 0.236)], LINE + 0.0035, 0.003, _pale)
		_slab([Vector2(-0.160, s * 0.280), Vector2(-0.180, s * 0.3015), Vector2(-0.208, s * 0.3015), Vector2(-0.197, s * 0.280)], LINE, 0.009, SOOT)


	func _fin(s: float) -> void:
		var foot := Vector3(0, LINE + 0.012, s * 0.058)
		var lean := Vector3(0, cos(0.42), s * sin(0.42))
		for piece: Array in [[0.0, 0.70, accent], [0.70, 1.0, _pale]]:
			var low: float = piece[0]
			var high: float = piece[1]
			var corners := []
			for p: Vector2 in [FIN[0].lerp(FIN[1], low), FIN[0].lerp(FIN[1], high), FIN[3].lerp(FIN[2], high), FIN[3].lerp(FIN[2], low)]:
				corners.append(Vector3(p.x, 0, 0) + foot + lean * p.y)
			var thick := Vector3(0, -sin(0.42) * s, cos(0.42)) * 0.0035
			loft(PackedVector3Array(corners.map(func(c: Vector3) -> Vector3: return c - thick)), PackedVector3Array(corners.map(func(c: Vector3) -> Vector3: return c + thick)), piece[2])
		_fly(Air.BLINK, 0.0)
		box(foot + lean * 0.090 + X * -0.193, Vector3(0.010, 0.005, 0.005), lens(WHITE_LIGHT))
		_still()


	## Three to a wing, and the outer ones go first. Their noses stick out in front of it, where the camera sees them.
	func _bombs(s: float) -> void:
		for i in 3:
			_fly(Air.STORE, (i * 2 + (1 if s < 0.0 else 0) + 0.5) / 6.0)
			var z := s * (0.070 + i * 0.030)
			var front := 0.060 - (absf(z) - 0.028) * 0.967 + 0.034
			lathe(Vector3(front - 0.100, 0.052, z), [Vector2(0.004, 0.0), Vector2(0.0095, 0.022), Vector2(0.0105, 0.070), Vector2(0.008, 0.086), Vector2(0.002, 0.100)],
				[SOOT, GUNMETAL, Color("e8b428"), Color("e8b428")], 7, Basis(Y, X, Z * -1.0))
			box(Vector3(front - 0.094, 0.052, z), Vector3(0.014, 0.022, 0.003), SOOT)
			box(Vector3(front - 0.094, 0.052, z), Vector3(0.014, 0.003, 0.022), SOOT)
		_still()


	## A few triangles with the same outline.
	func _afar() -> void:
		_from_afar(true)
		_slab([Vector2(0.235, 0), Vector2(0.040, 0.052), Vector2(-0.212, 0.052), Vector2(-0.212, -0.052), Vector2(0.040, -0.052)], 0.080, 0.020, coat)
		for s: float in [-1.0, 1.0]:
			_plate([Vector3(0.060, LINE, s * 0.028), Vector3(-0.058, LINE, s * 0.150), Vector3(-0.142, LINE, s * 0.150), Vector3(-0.158, LINE, s * 0.028)], Y, accent)
			_fly(Air.WING, FOLD, Vector2(LINE, s * HINGE))
			for side: float in [-1.0, 1.0]:
				_plate([Vector3(-0.058, LINE, s * 0.150), Vector3(-0.178, LINE, s * 0.300), Vector3(-0.204, LINE, s * 0.300), Vector3(-0.142, LINE, s * 0.150)], Y * side, accent)
			_still()
			for side: float in [-1.0, 1.0]:
				_plate([Vector3(-0.100, 0.082, s * 0.058), Vector3(-0.172, 0.162, s * 0.094), Vector3(-0.214, 0.162, s * 0.094), Vector3(-0.208, 0.082, s * 0.058)], Z * side, accent)
		_from_afar(false)


	# On the ground -----------------------------------------------------------------

	func _burnt_hull() -> void:
		_body()
		_inner_wing(-1.0)
		_outer_wing(-1.0)
		_fin(-1.0)
		_inner_wing(1.0)
		for bit: Vector3 in [Vector3(0.16, 0.02, 0.10), Vector3(-0.18, 0.02, 0.19), Vector3(0.05, 0.02, -0.17)]:
			box(bit, Vector3(0.05, 0.008, 0.03), shade, 0, Basis(Y, bit.x * 20.0) * Basis(X, 0.5))
		_settle()


	func _torn_wing() -> void:
		_outer_wing(1.0)
		for i in _points.size():
			_points[i] -= Vector3(-0.12, LINE + LAND, 0.21)
		_settle()
