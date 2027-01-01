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
const GROWN := 1.75
## How its card turns it.
const CARD := 3.75
const HUBS: Array[Vector3] = [Vector3(0.082, 0.102, -0.082), Vector3(0.082, 0.102, 0.082), Vector3(-0.082, 0.102, 0.082), Vector3(-0.082, 0.102, -0.082)]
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
	var hull := Kit.new(team, style)
	hull._burnt_hull()
	var piece := Kit.new(team, style)
	piece._torn_off()
	return [{"mesh": hull.finish(), "at": Transform3D(Basis(Vector3.BACK, -0.24) * Basis(Vector3.RIGHT, 0.20), Vector3(0, -0.005, 0))}, {"mesh": piece.finish(), "at": Transform3D(Basis.IDENTITY, Vector3(0.05, 0.08, 0.06))}]


class Kit extends Airframe:
	const ROTOR := 0.052


	func _whole() -> void:
		_hull()
		for i in 4:
			_arm(i)
			_leg(Vector3(HUBS[i].x * 0.52, 0, HUBS[i].z * 0.52), 0.060, 0.006)
		_eye()
		_afar()
		# What it sees, as light. It shows from every side that this one watches.
		_beam(Vector3(0.060, 0.030, 0), Vector3(0.34, -0.94, 0).normalized(), 0.016, 0.070, 0.18, accent.lightened(0.25))
		for i in 4:
			_blades(i, HUBS[i], ROTOR * 0.94, 2, 0.011, SOOT, _mark(i))
		for i in 4:
			_disc(i, HUBS[i] + Y * 0.003, ROTOR * 0.94, Color("b9c4c9"), _mark(i).lightened(0.25))


	## The front pair of rotors is in the owner's colour and the rear pair is not, which
	## is how one sees where a thing with four equal corners is going.
	func _mark(hub: int) -> Color:
		return accent.lightened(0.0 if union else 0.16) if hub < 2 else (Color("d9c9a8") if union else Color("f4f2ea"))


	func _hull() -> void:
		_skin([Vector4(0.098, 0.074, 0.007, 0.006), Vector4(0.070, 0.078, 0.028, 0.017), Vector4(0.020, 0.080, 0.036, 0.022), Vector4(-0.040, 0.080, 0.030, 0.020),
			Vector4(-0.088, 0.082, 0.012, 0.010)], coat, shade)
		# A dark visor in front, an arrow on the back, and a tail with a lamp.
		_slab([Vector2(0.091, 0.0), Vector2(0.066, 0.021), Vector2(0.052, 0.019), Vector2(0.060, 0.0), Vector2(0.052, -0.019), Vector2(0.066, -0.021)], 0.0975, 0.004, GLAZE)
		for s: float in [-1.0, 1.0]:
			_slab([Vector2(0.046, 0.0), Vector2(-0.016, s * 0.024), Vector2(-0.040, s * 0.020), Vector2(0.012, 0.0)], 0.1025, 0.003, accent)
			box(Vector3(-0.010, 0.080, s * 0.035), Vector3(0.060, 0.006, 0.004), lens(accent.lightened(0.15)))
		_plate([Vector3(-0.050, 0.098, 0.002), Vector3(-0.086, 0.136, 0.002), Vector3(-0.104, 0.136, 0.002), Vector3(-0.092, 0.088, 0.002)], Z, accent)
		_plate([Vector3(-0.050, 0.098, -0.002), Vector3(-0.086, 0.136, -0.002), Vector3(-0.104, 0.136, -0.002), Vector3(-0.092, 0.088, -0.002)], -Z, accent)
		_fly(Air.BLINK, 0.3)
		box(Vector3(-0.096, 0.139, 0), Vector3(0.014, 0.006, 0.006), lens(WHITE_LIGHT))
		_still()


	func _arm(i: int) -> void:
		var at := HUBS[i]
		bar(Vector3(at.x * 0.20, 0.080, at.z * 0.25), at - Y * 0.012, 0.012, shade, 0.015)
		drum(at - Y * 0.022, 0.011, 0.022, shade, 8)
		# A guard around each rotor. Four rings are the whole outline from above.
		_ring(at - Y * 0.007, ROTOR, 0.009, 0.012, _mark(i))


	## The eye hangs low in front on its own neck and looks where it flies.
	func _eye() -> void:
		var at := Vector3(0.056, 0.042, 0)
		tube(at + Y * 0.016, at + Y * 0.030, 0.012, SOOT, 10)
		var look := Basis(Z, -0.55)
		lathe(at - look.x * 0.027, [Vector2(0.010, 0.0), Vector2(0.026, 0.008), Vector2(0.033, 0.027), Vector2(0.030, 0.044), Vector2(0.024, 0.050)], [SOOT, shade, shade, SOOT], 14, Basis(look.y, look.x, look.y.cross(look.x)))
		disc(at + look.x * 0.0225, look.x, 0.0225, lens(accent.lightened(0.15)), 14)
		disc(at + look.x * 0.0235, look.x, 0.008, lens(Color("fff8ea")), 10)


	func _afar() -> void:
		_from_afar(true)
		_slab([Vector2(0.098, 0), Vector2(0.020, 0.040), Vector2(-0.090, 0.012), Vector2(-0.090, -0.012), Vector2(0.020, -0.040)], 0.085, 0.030, coat)
		for i in 4:
			_slab([Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)].map(func(p: Vector2) -> Vector2: return Vector2(HUBS[i].x, HUBS[i].z) + p * 0.060), HUBS[i].y, 0.006, _mark(i))
		_from_afar(false)


	func _burnt_hull() -> void:
		_hull()
		for i in [0, 2, 3]:
			_arm(i)
		_eye()
		_settle()


	func _torn_off() -> void:
		_arm(1)
		for i in _points.size():
			_points[i] -= HUBS[1] + Y * LAND
		_settle()
