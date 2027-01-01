extends RefCounted
## Gunship: two big rotors that lean forward, a gun under the nose and two racks.
## aircraft.gd flies it. These are its numbers and its shape.
const Aircraft = preload("res://client/models/aircraft.gd")
const Airframe = preload("res://client/models/airframe.gd")
## The field draws a soft shadow below it, and nothing where it touches the ground.
const CONTACT := 0.0
## Top speed in metres a second, and turns a second of what spins or flickers.
const TOP := 3.2
const SPIN := 8.0
## Radians it leans into a turn of TURN radians a second, dips its nose at top speed,
## and lifts it while it climbs.
const BANK := 0.34
const TURN := 3.0
const DIP := 0.1
const CLIMB := 0.0
## How large it is at full height, compared with its pad.
const GROWN := 1.75
## How its card turns it.
const CARD := 3.75
const HUBS: Array[Vector3] = [Vector3(0.0, 0.176, -0.132), Vector3(0.0, 0.176, 0.132)]
const AXLE := Vector2(0.0, 0.11)
const LEANING := 0.55
const POINTS := {
	"gun": [Vector3(0.250, 0.036, -0.008), Vector3(0.250, 0.036, 0.008)],
	"arms": [Vector3(0.082, 0.061, -0.089), Vector3(0.082, 0.061, 0.067), Vector3(0.082, 0.061, -0.067), Vector3(0.082, 0.061, 0.089),
		Vector3(0.082, 0.076, -0.089), Vector3(0.082, 0.076, 0.067), Vector3(0.082, 0.076, -0.067), Vector3(0.082, 0.076, 0.089)],
	"jets": [Vector3(0.0, 0.070, -0.132), Vector3(0.0, 0.070, 0.132)],
	"smoke": [Vector3(-0.030, 0.150, 0)],
}


static func create(team: Color, style := "vale") -> Node3D:
	return Aircraft.create("gunship", team, style)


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
	var piece := Kit.new(team, style)
	piece._torn_off()
	return [{"mesh": hull.finish(), "at": Transform3D(Basis(Vector3.BACK, 0.06) * Basis(Vector3.RIGHT, -0.22), Vector3(0, -0.010, 0))}, {"mesh": piece.finish(), "at": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.13, 0.13))}]


class Kit extends Airframe:
	const ROTOR := 0.118
	const ROCKETS := 4

	var _pale: Color


	func _init(team := BLUE, style := "vale") -> void:
		super(team, style)
		_pale = Color("d9c9a8") if union else Color("f4f2ea")


	func _whole() -> void:
		_hull()
		_gun()
		for s: float in [-1.0, 1.0]:
			_wing(s)
			_nacelle(s)
			_rack(s)
			_leg(Vector3(-0.030, 0, s * 0.055), 0.060, 0.013)
		_leg(Vector3(0.130, 0, 0), 0.055, 0.011)
		_afar()
		for i in 2:
			_blades(i, HUBS[i], ROTOR, 3, 0.019, SOOT, _pale)
		for i in 2:
			_disc(i, HUBS[i] + Y * 0.004, ROTOR, Color("c6cdd0"), accent.lightened(0.25))


	## A deep chest with a cabin of glass, and a thin tail. Nothing like the needle of
	## the jet, even when its rotors can't be made out.
	func _hull() -> void:
		_skin([Vector4(0.214, 0.066, 0.014, 0.014), Vector4(0.180, 0.074, 0.032, 0.028), Vector4(0.100, 0.086, 0.040, 0.040), Vector4(0.010, 0.094, 0.042, 0.044),
			Vector4(-0.060, 0.098, 0.034, 0.036), Vector4(-0.110, 0.104, 0.016, 0.018), Vector4(-0.215, 0.114, 0.010, 0.010)], coat, shade)
		# Two panes in steps, one behind the other.
		_skin([Vector4(0.196, 0.084, 0.012, 0.008), Vector4(0.168, 0.096, 0.024, 0.016), Vector4(0.130, 0.106, 0.026, 0.018), Vector4(0.122, 0.106, 0.024, 0.016)], GLAZE, GLAZE)
		_skin([Vector4(0.118, 0.116, 0.024, 0.014), Vector4(0.092, 0.126, 0.026, 0.017), Vector4(0.064, 0.128, 0.022, 0.014)], GLAZE, GLAZE)
		box(Vector3(0.121, 0.116, 0), Vector3(0.008, 0.030, 0.052), coat)
		# A broad back in the owner's colour, with its engines' grilles.
		_skin([Vector4(0.058, 0.132, 0.024, 0.014), Vector4(0.030, 0.138, 0.030, 0.014), Vector4(-0.050, 0.134, 0.026, 0.012), Vector4(-0.112, 0.120, 0.010, 0.007)], accent, accent)
		for s: float in [-1.0, 1.0]:
			box(Vector3(-0.010, 0.1485, s * 0.014), Vector3(0.046, 0.004, 0.015), VOID)
			for i in 4:
				box(Vector3(0.006 - i * 0.011, 0.151, s * 0.014), Vector3(0.005, 0.003, 0.015), GUNMETAL)
			box(Vector3(0.060, 0.088, s * 0.0415), Vector3(0.110, 0.024, 0.004), accent)
		# A pale stripe down the spine and the tail. Rotors and roofs may hide the rest.
		box(Vector3(0.000, 0.1525, 0), Vector3(0.090, 0.003, 0.009), _pale)
		box(Vector3(-0.092, 0.1275, 0), Vector3(0.070, 0.003, 0.010), _pale, 0, Basis(Z, 0.16))
		box(Vector3(-0.165, 0.1245, 0), Vector3(0.018, 0.005, 0.026), accent)
		# The tail: a level plane with a fin at either end.
		_slab([Vector2(-0.172, 0.075), Vector2(-0.214, 0.080), Vector2(-0.214, -0.080), Vector2(-0.172, -0.075)], 0.118, 0.006, accent)
		for s: float in [-1.0, 1.0]:
			_plate([Vector3(-0.168, 0.100, s * 0.080), Vector3(-0.196, 0.166, s * 0.084), Vector3(-0.228, 0.166, s * 0.084), Vector3(-0.222, 0.100, s * 0.080)], Z * s, accent)
			_plate([Vector3(-0.168, 0.100, s * 0.077), Vector3(-0.196, 0.166, s * 0.081), Vector3(-0.228, 0.166, s * 0.081), Vector3(-0.222, 0.100, s * 0.077)], Z * -s, accent)
			box(Vector3(-0.212, 0.166, s * 0.0825), Vector3(0.034, 0.008, 0.006), _pale)
		_fly(Air.BLINK, 0.55)
		box(Vector3(-0.060, 0.150, 0), Vector3(0.010, 0.008, 0.010), lens(BEACON))
		_still()


	## Two barrels on a ball under the nose.
	func _gun() -> void:
		lathe(Vector3(0.150, 0.026, 0), [Vector2(0.012, 0.0), Vector2(0.020, 0.008), Vector2(0.018, 0.022)], [SOOT, GUNMETAL], 10)
		box(Vector3(0.168, 0.036, 0), Vector3(0.040, 0.020, 0.030), GUNMETAL, 0.004)
		for s: float in [-1.0, 1.0]:
			tube(Vector3(0.180, 0.036, s * 0.008), Vector3(0.246, 0.036, s * 0.008), 0.0048, SOOT, 7)
			tube(Vector3(0.234, 0.036, s * 0.008), Vector3(0.250, 0.036, s * 0.008), 0.0070, GUNMETAL, 7)


	func _wing(s: float) -> void:
		_slab([Vector2(0.040, s * 0.030), Vector2(0.026, s * 0.128), Vector2(-0.034, s * 0.128), Vector2(-0.044, s * 0.030)], 0.112, 0.012, accent)
		bar(Vector3(0.040, 0.114, s * 0.040), Vector3(0.027, 0.114, s * 0.120), 0.013, _pale)


	## Engine pod at the end of a wing. It leans with its rotor.
	func _nacelle(s: float) -> void:
		_fly(Air.NACELLE)
		var at := HUBS[0 if s < 0.0 else 1]
		lathe(Vector3(at.x, 0.070, at.z), [Vector2(0.012, 0.0), Vector2(0.021, 0.014), Vector2(0.024, 0.050), Vector2(0.018, 0.082), Vector2(0.009, 0.100)], [SOOT, coat, accent, shade], 12)
		drum(Vector3(at.x, 0.078, at.z), 0.0235, 0.008, _pale, 12)
		disc(Vector3(at.x, 0.0715, at.z), -Y, 0.010, lens(Color("ff9a3c")), 8)
		_still()


	## Four rockets to a side, in an open frame so that one can count them. The lower
	## ones go first.
	func _rack(s: float) -> void:
		var middle := Vector3(0.016, 0.082, s * 0.078)
		box(middle + Y * 0.016, Vector3(0.060, 0.010, 0.040), SOOT)
		for x: float in [-0.024, 0.024]:
			box(middle + X * x, Vector3(0.007, 0.028, 0.046), shade)
		for i in ROCKETS:
			_fly(Air.STORE, ((3 - (i + 2) % ROCKETS) * 2 + (1 if s < 0.0 else 0) + 0.5) / (ROCKETS * 2.0))
			var at := middle + Vector3(-0.040, -0.006 - 0.015 * (i / 2), (i % 2 - 0.5) * 0.022)
			tube(at, at + X * 0.082, 0.0068, Color("cfcabb"), 7)
			lathe(at + X * 0.082, [Vector2(0.0076, 0.0), Vector2(0.0060, 0.012), Vector2(0.001, 0.024)], [Color("e8b428")], 7, Basis(Y, X, -Z))
			_still()


	func _afar() -> void:
		_from_afar(true)
		_slab([Vector2(0.214, 0.014), Vector2(0.100, 0.042), Vector2(-0.060, 0.034), Vector2(-0.215, 0.010), Vector2(-0.215, -0.010), Vector2(-0.060, -0.034), Vector2(0.100, -0.042), Vector2(0.214, -0.014)], 0.100, 0.060, coat)
		_slab([Vector2(0.060, 0.030), Vector2(-0.110, 0.012), Vector2(-0.110, -0.012), Vector2(0.060, -0.030)], 0.136, 0.014, accent)
		_slab([Vector2(0.030, 0.150), Vector2(-0.034, 0.150), Vector2(-0.034, -0.150), Vector2(0.030, -0.150)], 0.112, 0.014, accent)
		_slab([Vector2(-0.172, 0.082), Vector2(-0.220, 0.082), Vector2(-0.220, -0.082), Vector2(-0.172, -0.082)], 0.125, 0.014, accent)
		for hub in 2:
			_fly(Air.ROTOR, hub)
			for i in 3:
				var turn := Basis(Y, i * TAU / 3)
				_plate([Vector3(0, 0, -0.010), Vector3(ROTOR, 0, -0.010), Vector3(ROTOR, 0, 0.010), Vector3(0, 0, 0.010)].map(func(p: Vector3) -> Vector3: return HUBS[hub] + turn * p), Y, SOOT)
			_fly(Air.DISC, hub, Vector2(0.45, 0))
			_plate(range(8).map(func(i: int) -> Vector3: return HUBS[hub] + Basis(Y, i * TAU / 8).x * ROTOR + Y * 0.004), Y, Color("c6cdd0"))
			_still()
		_from_afar(false)


	func _burnt_hull() -> void:
		_hull()
		_gun()
		_wing(-1.0)
		_wing(1.0)
		_nacelle(-1.0)
		_rack(-1.0)
		_blades(0, HUBS[0], ROTOR, 3, 0.019, SOOT, _pale)
		_settle()


	func _torn_off() -> void:
		_nacelle(1.0)
		_blades(1, HUBS[1], ROTOR, 3, 0.019, SOOT, _pale)
		for i in _points.size():
			_points[i] -= Vector3(HUBS[1].x, 0.11 + LAND * 0.5, HUBS[1].z)
		_settle()
