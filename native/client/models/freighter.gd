extends RefCounted
## Freight truck. A cab and a long, low flatbed for two containers, in its owner's
## colours. The ore truck is short, tall and yellow, with a cutter at the nose.
## Local +X points forward.
##
##   var truck := Freighter.create(Forge.BLUE, "vale")
##   Freighter.load(truck, 1.0, "alloy")       both containers, and what they hold
##   Freighter.drive(truck, walked, speed, time)
##
## Every pose follows from the arguments alone, so a held clock holds the truck.

const Gear = preload("res://client/models/running_gear.gd")
const Rig = preload("res://client/models/rig.gd")
## For the shadow where it meets the ground, as details.gd takes it.
const CONTACT := 0.47
const CINDER := "cinder"

## Everything is one mesh. These are its parts in rig.gd's order, and the cargo
## among them shows or hides.
const PARTS := ["Body", "Gear", "Box0", "Box1", "Alloy", "Credits"]
const BARE := 3

static var _models := {}


## One MeshInstance3D, as portraits and wrecks expect.
static func create(team: Color, style := "vale") -> Node3D:
	var key := [team, style]
	if not _models.has(key):
		var pieces := []
		var joints := PackedVector3Array()
		for label: String in PARTS:
			var piece := Kit.new(team, style == CINDER)
			match label:
				"Body": piece._body()
				"Gear": piece._wheels()
				"Box0": piece._container(0)
				"Box1": piece._container(1)
				"Alloy": piece._ingots()
				"Credits": piece._coin()
			pieces.append(piece)
			joints.append(Vector3.ZERO)
		_models[key] = Rig.join(pieces, joints)
	var model := Node3D.new()
	model.name = "Freighter"
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _models[key]
	model.add_child(body)
	model.set_meta(&"shown", BARE)
	drive(model, 0.0, 0.0, 0.0)
	return model


## Show the cargo. Containers are on the bed or gone: one from the first bit of a
## load, both from more than half of it. `goods` is "alloy", "credits" or "".
static func load(model: Node3D, amount: float, goods := "alloy") -> void:
	var parts := BARE + (4 if amount > 0.001 else 0) + (8 if amount > 0.5 else 0)
	parts += 16 if goods == "alloy" else (32 if goods == "credits" else 0)
	if parts == model.get_meta(&"shown"):
		return
	model.set_meta(&"shown", parts)
	var body := model.get_node(^"Body") as GeometryInstance3D
	var ride: Vector4 = body.get_instance_shader_parameter(&"ride")
	ride.w = parts
	body.set_instance_shader_parameter(&"ride", ride)


## Whether a truck shows one of its parts.
static func shows(model: Node3D, part: String) -> bool:
	return int(model.get_meta(&"shown")) >> PARTS.find(part) & 1 == 1


## `walked` is the distance covered in metres. It turns the wheels and rocks the
## springs, less so under a load. The clock only keeps the engine shaking.
static func drive(model: Node3D, walked: float, speed: float, time: float) -> void:
	var shown: int = model.get_meta(&"shown")
	var laden := shown & 4 != 0
	var pace := clampf(absf(speed) / 1.6, 0.0, 1.0) * (0.55 if laden else 1.0)
	var body := model.get_node(^"Body") as GeometryInstance3D
	body.set_instance_shader_parameter(&"run", Vector4(walked, 0.0, 0.0, 0.0))
	body.set_instance_shader_parameter(&"ride", Vector4((sin(walked * 6.1) + 0.5 * sin(walked * 11.3)) * 0.008 * pace,
		(sin(walked * 4.7 + 0.6) + 0.5 * sin(walked * 9.1)) * 0.005 * pace,
		sin(walked * 8.3) * 0.0022 * pace + sin(time * 41.0) * 0.0006 * pace - (0.003 if laden else 0.0), shown))


# Modelling --------------------------------------------------------------------

class Kit extends Gear:
	const AXLES: Array[float] = [-0.475, -0.335, -0.195, 0.420]
	const RADIUS := 0.066
	const WIDTH := 0.066
	const TRACK := 0.142
	## Top of the bed, and where the two containers stand on it.
	const BED := 0.176
	const SEATS: Array[float] = [0.045, -0.385]
	## A container: length, height, width.
	const BOX := Vector3(0.410, 0.172, 0.200)
	const TAIL := -0.620
	const NOSE := 0.560
	const COIN := Color("f0a326")
	const INGOT := Color("9ccbe6")

	var _union := false


	func _init(team := BLUE, union := false) -> void:
		super(team, 1)
		_union = union
		accent = Color.from_hsv(team.h, 0.68, 0.62)
		deep = accent.darkened(0.35)
		coat = Color("3d3a3a") if union else Color("c9c7bc")
		shade = Color("2e2b2b") if union else Color("50585d")


	func _wheels() -> void:
		for x in AXLES:
			for s: float in [-1.0, 1.0]:
				_tyre(Vector3(x, RADIUS, s * TRACK), RADIUS, WIDTH, s)


	## A plain road tyre: a rounded tread, a dished rim and five dark hand holes that
	## show it turning.
	func _tyre(at: Vector3, r: float, width: float, s: float) -> void:
		_move(Motion.WHEEL, r, Vector2(at.x, at.y))
		var out := Basis(X, Z * s, X.cross(Z * s))
		var w := width * 0.5
		lathe(at, [Vector2(r * 0.70, -w), Vector2(r * 0.97, -w * 0.72), Vector2(r, w * 0.55), Vector2(r * 0.90, w), Vector2(r * 0.62, w), Vector2(r * 0.52, w * 0.52), Vector2(r * 0.20, w * 0.70)],
			[TYRE, TYRE, TYRE, TYRE, GUNMETAL, shade], 14, out)
		for i in 5:
			_spot(at + Vector3.RIGHT.rotated(Z, i * TAU / 5) * r * 0.40 + Z * s * (w * 0.60 + 0.001), Z * s, r * 0.085, VOID, 5)
		_still()


	func _body() -> void:
		_chassis()
		_cab()


	func _chassis() -> void:
		var middle := (TAIL + 0.27) * 0.5
		var long := 0.27 - TAIL
		for s: float in [-1.0, 1.0]:
			box(Vector3(-0.03, 0.128, s * 0.062), Vector3(1.10, 0.040, 0.026), SOOT)
			# A thin edge in the owner's colour runs the whole length of the bed.
			box(Vector3(middle, BED - 0.016, s * 0.106), Vector3(long, 0.026, 0.014), accent)
			for i in 7:
				box(Vector3(TAIL + 0.06 + i * 0.128, BED - 0.016, s * 0.1145), Vector3(0.016, 0.010, 0.003), lens(Color("ffa51f") if i < 6 else WHITE_LIGHT))
			for x in AXLES:
				tube(Vector3(x, RADIUS, 0), Vector3(x, RADIUS, s * 0.118), 0.013, GUNMETAL, 8)
			# Tank and locker between the axles, mudguards over the bogies.
			tube(Vector3(0.06, 0.098, s * 0.112), Vector3(0.24, 0.098, s * 0.112), 0.034, BARE if s > 0.0 else shade, 12)
			box(Vector3(-0.055, 0.098, s * 0.112), Vector3(0.12, 0.060, 0.050), shade, 0.005)
			box(Vector3(-0.335, 0.141, s * TRACK), Vector3(0.42, 0.007, 0.076), SOOT)
			box(Vector3(-0.552, 0.118, s * TRACK), Vector3(0.007, 0.052, 0.074), TYRE)
		# Plank deck with cross members that show while it is empty.
		box(Vector3(middle, BED - 0.010, 0), Vector3(long, 0.016, 0.200), shade)
		for i in 11:
			box(Vector3(TAIL + 0.045 + i * 0.080, BED - 0.001, 0), Vector3(0.052, 0.004, 0.186), CANVAS.darkened(0.12) if not _union else shade.lightened(0.10))
		# Twist locks wait at the corners of both places.
		for seat in SEATS:
			for dx: float in [-1.0, 1.0]:
				for s: float in [-1.0, 1.0]:
					box(Vector3(seat + dx * (BOX.x * 0.5 - 0.012), BED + 0.004, s * 0.088), Vector3(0.018, 0.010, 0.018), BARE)
		# Headboard, and a bar of lamps at the tail.
		box(Vector3(0.276, BED + 0.050, 0), Vector3(0.012, 0.115, 0.200), shade)
		for i in 5:
			box(Vector3(0.269, BED + 0.050, (i - 2) * 0.040), Vector3(0.006, 0.100, 0.010), GUNMETAL)
		box(Vector3(TAIL - 0.006, 0.136, 0), Vector3(0.014, 0.036, 0.230), SOOT)
		for s: float in [-1.0, 1.0]:
			box(Vector3(TAIL - 0.014, 0.138, s * 0.088), Vector3(0.004, 0.018, 0.040), lens(BEACON))


	func _cab() -> void:
		var half := 0.108
		# A flat-nosed cab: painted shell, one wide pane and a raised roof fairing.
		prism([Vector2(0.300, 0.100), Vector2(NOSE - 0.008, 0.100), Vector2(NOSE, 0.118), Vector2(NOSE - 0.004, 0.220), Vector2(0.300, 0.220)], -half, half, accent)
		prism([Vector2(0.306, 0.218), Vector2(NOSE - 0.005, 0.218), Vector2(NOSE - 0.040, 0.318), Vector2(0.306, 0.318)], -half + 0.006, half - 0.006, GLAZE)
		prism([Vector2(0.296, 0.316), Vector2(NOSE - 0.030, 0.316), Vector2(NOSE - 0.050, 0.338), Vector2(0.360, 0.366), Vector2(0.296, 0.366)], -half, half, coat)
		for s: float in [-1.0, 1.0]:
			var skin := s * (half - 0.003)
			bar(Vector3(NOSE - 0.005, 0.220, skin), Vector3(NOSE - 0.040, 0.318, skin), 0.013, accent)
			box(Vector3(0.318, 0.268, skin), Vector3(0.036, 0.104, 0.010), accent)
			bar(Vector3(0.430, 0.220, skin), Vector3(0.430, 0.318, skin), 0.008, SOOT)
			box(Vector3(0.425, 0.160, s * (half + 0.001)), Vector3(0.190, 0.026, 0.004), coat)
			# Arch over the front wheel, a step, and a mirror on its arm.
			var last := Vector3.ZERO
			for i in 6:
				var angle := lerpf(0.10, PI - 0.10, i / 5.0)
				var p := Vector3(0.420 + cos(angle) * 0.082, RADIUS + sin(angle) * 0.082, s * 0.140)
				if i > 0:
					bar(last, p, 0.008, shade, 0.072)
				last = p
			bar(Vector3(NOSE - 0.02, 0.300, skin), Vector3(NOSE + 0.012, 0.290, s * 0.138), 0.005, SOOT)
			box(Vector3(NOSE + 0.010, 0.262, s * 0.140), Vector3(0.010, 0.056, 0.020), SOOT, 0.003)
			lamp(Vector3(NOSE + 0.006, 0.134, s * 0.080), 0.014)
			# Two upright stacks behind the cab.
			tube(Vector3(0.290, 0.150, s * 0.092), Vector3(0.290, 0.392, s * 0.092), 0.011, BARE, 8)
			tube(Vector3(0.290, 0.385, s * 0.092), Vector3(0.276, 0.408, s * 0.092), 0.010, SOOT, 8)
		box(Vector3(NOSE + 0.002, 0.108, 0), Vector3(0.016, 0.030, 0.226), SOOT, 0.004)
		for i in 4:
			box(Vector3(NOSE + 0.001, 0.148 + i * 0.016, 0), Vector3(0.006, 0.007, 0.120), SOOT)
		box(Vector3(NOSE - 0.030, 0.328, 0), Vector3(0.018, 0.010, 0.190), SOOT)
		for i in 4:
			box(Vector3(NOSE - 0.022, 0.332, (i - 1.5) * 0.048), Vector3(0.010, 0.010, 0.022), lens(WHITE_LIGHT))
		# A dark plate on the roof carries the mark.
		box(Vector3(0.392, 0.369, 0), Vector3(0.170, 0.008, 0.172), SOOT, 0.006)


	# Cargo --------------------------------------------------------------------------

	func _container(index: int) -> void:
		var middle := Vector3(SEATS[index], BED + 0.006 + BOX.y * 0.5, 0)
		var colour := accent if index == 0 else (Color("8f4a2c") if _union else Color("d2cbb8"))
		var band := coat if index == 0 else accent
		var dark := colour.darkened(0.32)
		box(middle, BOX - Vector3(0.014, 0.008, 0.012), colour)
		for s: float in [-1.0, 1.0]:
			# Pressed ribs along the sides and a frame around every edge.
			for i in 13:
				box(middle + Vector3((i - 6) * 0.029, 0, s * (BOX.z * 0.5 - 0.005)), Vector3(0.013, BOX.y - 0.030, 0.007), colour.darkened(0.10))
			for y: float in [-1.0, 1.0]:
				box(middle + Vector3(0, y * (BOX.y * 0.5 - 0.008), s * (BOX.z * 0.5 - 0.006)), Vector3(BOX.x - 0.006, 0.014, 0.013), dark)
			for x: float in [-1.0, 1.0]:
				box(middle + Vector3(x * (BOX.x * 0.5 - 0.008), 0, s * (BOX.z * 0.5 - 0.006)), Vector3(0.016, BOX.y, 0.014), dark)
			box(middle + Vector3(0, 0.014, s * (BOX.z * 0.5)), Vector3(0.130, 0.060, 0.005), band)
			# Doors with their locking bars close the rear.
			box(middle + Vector3(-BOX.x * 0.5 + 0.005, 0, s * 0.045), Vector3(0.008, BOX.y - 0.034, 0.078), colour.darkened(0.14))
			for dz: float in [0.030, 0.060]:
				tube(middle + Vector3(-BOX.x * 0.5 - 0.001, -0.066, s * dz), middle + Vector3(-BOX.x * 0.5 - 0.001, 0.066, s * dz), 0.0035, BARE, 5)
		for i in 9:
			box(middle + Vector3((i - 4) * 0.042, BOX.y * 0.5 - 0.003, 0), Vector3(0.018, 0.006, BOX.z - 0.036), colour.darkened(0.08))
		# A broad band across the roof, seen from the tactical camera.
		box(middle + Vector3(0.0, BOX.y * 0.5 + 0.001, 0), Vector3(0.090, 0.005, BOX.z - 0.028), band)


	## Three bars in a heap.
	func _ingots() -> void:
		for i in 3:
			var at := Vector3(0.392, 0.384 + (0.026 if i == 2 else 0.0), 0.0 if i == 2 else (i * 2.0 - 1.0) * 0.044)
			box(at - Y * 0.010, Vector3(0.136, 0.010, 0.060), SOOT)
			box(at, Vector3(0.120, 0.024, 0.044), INGOT, 0.0, Basis.IDENTITY, 0.007)


	## One big coin: a raised rim around a dark field with a smaller disc on it.
	func _coin() -> void:
		var at := Vector3(0.392, 0.376, 0)
		tube(at, at + Y * 0.014, 0.072, lens(COIN), 18)
		tube(at + Y * 0.0135, at + Y * 0.016, 0.054, Color("4a3210"), 18)
		tube(at + Y * 0.0155, at + Y * 0.022, 0.032, lens(COIN), 14)
