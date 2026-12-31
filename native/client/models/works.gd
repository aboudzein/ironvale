extends "res://client/models/forge.gd"
## Vehicle Works. The assembly hall faces +Z behind a sinking blast door. Its roof
## telescopes over the rear bay while a job runs, exposing the line beneath.
## The workshop annex and foreman's office stand on the right.
##
## Moving pieces are modelled around their own pivots. assembly.gd owns their poses.

const Assembly = preload("res://client/models/assembly.gd")
const BAY := Assembly.BAY
const LINE := Vector3(BAY, 0, 0)
const CONCRETE := Color("85847b")
const SCREED := Color("9b9a90")
const JOINT := Color("4c4f4f")
const SAFETY := Color("d9a02c")
const GALVANIZED := Color("8a949b")
const LINING := Color("717d84")
const SOOT := Color("23282d")

## The livery color at full strength, reserved for identification panels.
var accent := BLUE


func _init(team := BLUE, level := 1) -> void:
	super(team, level)
	accent = team.lerp(Color("4d5a68"), 0.12)
	# Weathered military enamel, still recognisably the owner's color.
	paint = team.lerp(Color("596775"), 0.42)
	trim = paint.darkened(0.34)


## Moving pieces beyond Body, Shutter, Carrier and Hoist, in Arsenal's part format.
static func parts(team: Color, level: int) -> Array:
	var list := []
	for i in 3:
		_add(list, "Roof" + "ABC"[i], team, level, "_leaf", [i])
	if level == 1:
		_add(list, "Jib", team, level, "_jib", [], Assembly.JIB, Assembly.JIB_PARKED)
	_add(list, "Winch", team, level, "_winch", [], Assembly.idle_winch(level))
	_add(list, "Cable", team, level, "_cable", [], Assembly.idle_winch(level))
	_add(list, "Hook", team, level, "_hook", [], Assembly.idle_hook(level))
	# Everything below waits inside the closed hall.
	_add(list, "Lift", team, level, "_lift", [])
	_add(list, "Load", team, level, "_load", [], Vector3(BAY, 0.3, 0.1))
	_add(list, "Frame", team, level, "_frame", [], Vector3(BAY, 0.2, -0.16))
	_add(list, "Bogies", team, level, "_bogies", [], Vector3(BAY, 0.2, -0.16))
	for i in Assembly.arms(level):
		var root := Assembly.shoulder(i, level)
		_add(list, "Slide%d" % i, team, level, "_slide", [], root)
		_add(list, "Upper%d" % i, team, level, "_upper", [], root)
		_add(list, "Fore%d" % i, team, level, "_fore", [], root)
		_add(list, "Arc%d" % i, team, level, "_arc", [], Vector3(BAY, 0.4, 0), 0.0, true)
		_add(list, "Sparks%d" % i, team, level, "_sparks", [i], Vector3(BAY, 0.4, 0), 0.0, true)
	return list


static func _add(list: Array, label: String, team: Color, level: int, method: String,
		args: Array, at := Vector3.ZERO, turn := 0.0, glows := false) -> void:
	# get_script() is unavailable in a static function, so load the cached script.
	var piece = load("res://client/models/works.gd").new(team, level)
	piece.callv(method, args)
	var mesh: ArrayMesh = piece.finish()
	if glows:
		mesh.surface_set_material(0, Assembly.glow())
	list.append({"name": label, "mesh": mesh, "pos": at.rotated(Vector3.UP, Assembly.YAW),
		"yaw": Assembly.YAW + turn})


## Pose the whole works from one job. Progress is 0..1, time is in simulation seconds
## and kind is empty while idle. The product may be null.
static func assemble(model: Node3D, progress: float, kind: String, time: float, product: Node3D) -> void:
	Assembly.of(model).pose(progress, kind, time, product)


func factory() -> void:
	_slab()
	_floor()
	for side in [-1, 1]:
		_wall(side)
		_portal(side)
	_rear()
	_annex()
	_stacks()
	if rank == 1:
		_mast()
	else:
		_gantry()
	if rank == 3:
		_control_tower()


# Foundations and assembly floor

func _slab() -> void:
	box(Vector3(0, 0.025, 0), Vector3(1.68, 0.09, 1.50), DARK, 0.10)
	box(Vector3(0, 0.079, 0), Vector3(1.65, 0.082, 1.47), CONCRETE, 0.09)
	# Expansion joints, a trench drain and worn paint make the apron a real yard.
	for x in [-0.56, 0.262, 0.53]:
		box(Vector3(x, 0.1205, 0.63), Vector3(0.008, 0.004, 0.2), JOINT)
	box(Vector3(0.0, 0.1205, 0.655), Vector3(1.5, 0.004, 0.007), JOINT)
	grate(Vector3(0.6, 0.121, 0.565), 0.30, 0.055, 12)
	for s in [-1, 1]:
		for i in 5:
			box(LINE + Vector3(s * 0.40, 0.1215, 0.585 + i * 0.031), Vector3(0.075, 0.004, 0.013),
				SAFETY, 0, Basis(Y, s * 0.6))
		# Steel bollards guard the portal from outgoing tracks.
		var post := LINE + Vector3(s * 0.51, 0.172, 0.68)
		drum(post, 0.026, 0.11, SAFETY, 8)
		drum(post + Y * 0.012, 0.0275, 0.026, SOOT, 8)
		drum(post + Y * 0.058, 0.021, 0.012, GALVANIZED, 8)
	for i in 3:
		box(Vector3(0.47 + i * 0.12, 0.1215, 0.675), Vector3(0.008, 0.004, 0.09), WHITE.darkened(0.2))


func _floor() -> void:
	box(LINE + Vector3(0, 0.122, -0.09), Vector3(0.94, 0.012, 1.16), SCREED)
	for s in [-1, 1]:
		# Recessed crane rails run from the first station to the end of the apron.
		box(LINE + Vector3(s * 0.25, 0.126, 0.052), Vector3(0.056, 0.009, 1.36), SOOT)
		box(LINE + Vector3(s * 0.25, 0.134, 0.052), Vector3(0.018, 0.018, 1.36), ALLOY)
		box(LINE + Vector3(s * 0.36, 0.129, -0.1), Vector3(0.014, 0.004, 1.08), SAFETY)
	# The elevator from the parts store opens between the rails.
	var pit := LINE + Z * Assembly.PIT
	box(pit + Y * 0.127, Vector3(0.45, 0.008, 0.45), SOOT)
	for s in [-1, 1]:
		for i in 7:
			var step := (i - 3) * 0.063
			box(pit + Vector3(step, 0.132, s * 0.215), Vector3(0.034, 0.005, 0.017), SAFETY, 0, Basis(Y, 0.4))
	for i in 4:
		box(LINE + Vector3(0, 0.129, -0.5 + i * 0.19), Vector3(0.36, 0.004, 0.009), JOINT)


# Hall shell

func _wall(s: int) -> void:
	var x := s * 0.53
	var at := LINE + X * x
	box(at + Vector3(0, 0.175, -0.10), Vector3(0.14, 0.115, 1.18), CONCRETE.darkened(0.08), 0.02)
	box(at + Vector3(0, 0.455, -0.10), Vector3(0.082, 0.47, 1.16), trim)
	box(at + Vector3(-s * 0.044, 0.44, -0.10), Vector3(0.012, 0.42, 1.12), LINING)
	box(at + Vector3(0, 0.713, -0.10), Vector3(0.13, 0.06, 1.20), paint, 0.014)
	# The telescoping roof runs on a bright rail inside the eaves gutter.
	box(at + Vector3(-s * 0.03, 0.75, -0.10), Vector3(0.022, 0.022, 1.18), ALLOY)
	box(at + Vector3(s * 0.075, 0.722, -0.10), Vector3(0.036, 0.034, 1.19), GALVANIZED)
	box(at + Vector3(s * 0.075, 0.7395, -0.10), Vector3(0.021, 0.004, 1.17), SOOT)
	for i in 10:
		box(at + Vector3(s * 0.05, 0.46, -0.61 + i * 0.112), Vector3(0.026, 0.44, 0.03), paint)
	for i in 3:
		var z := -0.51 + i * 0.37
		# Portal frames carry a triangulated knee brace on their inner face.
		var column := at + Vector3(-s * 0.062, 0, z)
		box(column + Y * 0.415, Vector3(0.036, 0.57, 0.046), GALVANIZED)
		box(column + Vector3(-s * 0.016, 0.415, 0), Vector3(0.009, 0.57, 0.062), STEEL)
		bar(column + Vector3(-s * 0.012, 0.56, 0), column + Vector3(-s * 0.012, 0.685, 0.115), 0.018, GALVANIZED)
		bar(column + Vector3(-s * 0.012, 0.56, 0), column + Vector3(-s * 0.012, 0.685, -0.115), 0.018, GALVANIZED)
	# Tool rail, cable tray and tubes of white task lighting.
	box(at + Vector3(-s * 0.082, 0.56, -0.08), Vector3(0.026, 0.034, 1.0), ALLOY)
	box(at + Vector3(-s * 0.06, 0.642, -0.08), Vector3(0.036, 0.013, 1.02), SOOT)
	for i in 3:
		box(at + Vector3(-s * 0.066, 0.628, -0.325 + i * 0.335), Vector3(0.022, 0.016, 0.2), lens(WHITE_LIGHT))
	for i in 2:
		tube(at + Vector3(-s * 0.058, 0.30 + i * 0.027, -0.62), at + Vector3(-s * 0.058, 0.30 + i * 0.027, 0.4),
			0.008, OCHRE.darkened(0.2) if i else GALVANIZED, 6)
	if s < 0:
		for z in [-0.42, 0.3]:
			tube(at + Vector3(-0.078, 0.12, z), at + Vector3(-0.078, 0.71, z), 0.013, GALVANIZED, 6)
		for i in 4:
			var glass := at + Vector3(-0.056, 0.57, -0.43 + i * 0.224)
			box(glass, Vector3(0.028, 0.092, 0.17), SOOT)
			box(glass - X * 0.014, Vector3(0.008, 0.068, 0.146), GLASS.lightened(0.12))
	# Cabinets and hose reels stay clear of the moving tool carriages.
	if s > 0:
		for i in 3:
			var locker := LINE + Vector3(0.425, 0.205, -0.52 + i * 0.13)
			box(locker, Vector3(0.07, 0.155, 0.115), STEEL if i != 1 else trim, 0.006)
			box(locker - X * 0.037 + Y * 0.045, Vector3(0.006, 0.02, 0.05), lens(CYAN) if i == 1 else SOOT)
	else:
		for i in 2:
			var bottle := LINE + Vector3(-0.425, 0.2, -0.54 + i * 0.07)
			drum(bottle, 0.026, 0.15, Color("6d3b2c") if i else GALVANIZED, 8)
			drum(bottle + Y * 0.085, 0.012, 0.024, BRASS.darkened(0.2), 6)


func _portal(s: int) -> void:
	var at := LINE + Vector3(s * 0.52, 0, 0.525)
	box(at + Y * 0.165, Vector3(0.20, 0.10, 0.2), CONCRETE.darkened(0.1), 0.026)
	box(at + Y * 0.475, Vector3(0.155, 0.56, 0.155), paint, 0.024)
	box(at + Y * 0.768, Vector3(0.18, 0.045, 0.18), trim, 0.022)
	# Recessed web with bolted flanges, like a rolled steel column.
	box(at + Vector3(0, 0.50, 0.079), Vector3(0.082, 0.36, 0.008), trim)
	for i in 5:
		for j in [-1, 1]:
			box(at + Vector3(j * 0.057, 0.34 + i * 0.075, 0.08), Vector3(0.012, 0.012, 0.012), GALVANIZED)
	for i in 5:
		box(at + Vector3(0, 0.232 + i * 0.03, 0.0805), Vector3(0.135, 0.015, 0.009),
			SAFETY if i % 2 == 0 else SOOT, 0, Basis(Z, -s * 0.16))
	box(at + Vector3(-s * 0.082, 0.42, 0.0), Vector3(0.012, 0.56, 0.055), SOOT)
	# Shielded floodlight and a rotating exit beacon.
	bar(at + Vector3(0, 0.665, 0.07), at + Vector3(0, 0.69, 0.13), 0.018, SOOT)
	box(at + Vector3(0, 0.672, 0.128), Vector3(0.095, 0.022, 0.05), GALVANIZED, 0.008)
	box(at + Vector3(0, 0.66, 0.132), Vector3(0.074, 0.011, 0.036), lens(WHITE_LIGHT))
	drum(at + Y * 0.798, 0.03, 0.022, SOOT, 8)
	drum(at + Y * 0.82, 0.02, 0.03, lens(BEACON), 8, 0.014)


func _rear() -> void:
	var at := LINE + Vector3(0, 0, -0.665)
	box(at + Y * 0.44, Vector3(1.08, 0.56, 0.075), trim)
	box(at + Vector3(0, 0.44, 0.042), Vector3(0.98, 0.52, 0.012), LINING)
	box(at + Vector3(0, 0.175, 0), Vector3(1.12, 0.115, 0.13), CONCRETE.darkened(0.08), 0.02)
	for i in 9:
		box(at + Vector3((i - 4) * 0.121, 0.46, -0.044), Vector3(0.03, 0.46, 0.02), paint)
	for i in 5:
		box(at + Vector3(0, 0.40 + i * 0.042, 0.053), Vector3(0.36, 0.02, 0.014), SOOT, 0, Basis(X, 0.45))
	# This fixed bay is the garage for the three moving leaves.
	_deck(Vector3(BAY, 0.785, -0.56), 0.30, false)
	_truss(Vector3(BAY, 0.70, -0.425), 0.96, 0.095)


func _truss(at: Vector3, span: float, rise: float) -> void:
	for end in [0.0, rise]:
		box(at + Y * end, Vector3(span, 0.018, 0.022), GALVANIZED)
	for i in 8:
		var a := (i / 8.0 - 0.5) * span
		var b := ((i + 1) / 8.0 - 0.5) * span
		var low := i % 2 == 0
		bar(at + Vector3(a, 0.0 if low else rise, 0), at + Vector3(b, rise if low else 0.0, 0), 0.011, STEEL)


## Standing-seam roofing with cross bearers. The leading leaf carries the head beam.
func _deck(at: Vector3, depth: float, bright: bool) -> void:
	box(at, Vector3(1.03, 0.026, depth), paint, 0.006)
	for i in 11:
		box(at + Vector3((i - 5) * 0.096, 0.017, 0), Vector3(0.016, 0.014, depth * 0.985),
			paint.lightened(0.13) if i % 2 else trim)
	for s in [-1, 1]:
		box(at + Vector3(s * 0.505, 0.002, 0), Vector3(0.03, 0.036, depth), GALVANIZED if bright else trim)
	box(at + Vector3(0, 0.004, depth * 0.5 - 0.008), Vector3(1.03, 0.034, 0.018), GALVANIZED)


func _leaf(index: int) -> void:
	var at := Vector3(BAY, 0.785, Assembly.LEAVES[index])
	_deck(at, 0.32, true)
	match index:
		0:
			# Ridge vent, or a pair of extraction fans on the later works.
			if rank == 1:
				for s in [-1, 1]:
					grate(at + Vector3(s * 0.23, 0.027, 0), 0.3, 0.16, 8)
			else:
				for s in [-1, 1]:
					drum(at + Vector3(s * 0.24, 0.022, 0), 0.105, 0.022, GALVANIZED, 14)
					drum(at + Vector3(s * 0.24, 0.031, 0), 0.087, 0.01, SOOT, 14)
					for j in 3:
						box(at + Vector3(s * 0.24, 0.037, 0), Vector3(0.166, 0.006, 0.024), STEEL, 0, Basis(Y, j * PI / 3))
		1:
			for s in [-1, 0, 1]:
				box(at + Vector3(s * 0.29, 0.022, 0), Vector3(0.235, 0.022, 0.2), GALVANIZED, 0.006)
				box(at + Vector3(s * 0.29, 0.033, 0), Vector3(0.205, 0.006, 0.17), GLASS.lightened(0.08))
				for j in 2:
					box(at + Vector3(s * 0.29 + (j - 0.5) * 0.07, 0.036, 0), Vector3(0.007, 0.006, 0.17), GALVANIZED)
		2:
			box(at + Y * 0.024, Vector3(0.42, 0.012, 0.25), accent, 0.012)
			livery(at + Vector3(0, 0.034, 0.02), 1.08)
			# The head beam closes the portal above the blast door.
			var beam := at + Vector3(0, -0.045, 0.158)
			box(beam, Vector3(0.88, 0.115, 0.05), paint, 0.008)
			box(beam + Vector3(0, -0.047, 0.027), Vector3(0.86, 0.018, 0.008), SOOT)
			for i in 11:
				box(beam + Vector3((i - 5) * 0.077, -0.047, 0.031), Vector3(0.032, 0.017, 0.006), SAFETY, 0, Basis(Z, -0.5))
			box(beam + Vector3(0, 0.013, 0.027), Vector3(0.30, 0.056, 0.01), trim)
			for i in 3:
				box(beam + Vector3((i - 1) * 0.06, 0.013, 0.033), Vector3(0.034, 0.036, 0.006),
					WHITE if i < rank else SOOT)
			for s in [-1, 1]:
				box(beam + Vector3(s * 0.29, 0.014, 0.03), Vector3(0.10, 0.026, 0.014), lens(WHITE_LIGHT))


# Workshop annex

func _annex() -> void:
	var top := 0.53 if rank == 1 else 0.62
	var middle := Vector3(0.622, 0, -0.03)
	box(middle + Y * 0.165, Vector3(0.345, 0.10, 1.04), CONCRETE.darkened(0.08), 0.02)
	box(middle + Y * ((top + 0.2) * 0.5), Vector3(0.315, top - 0.2, 1.0), paint, 0.014)
	box(middle + Y * (top + 0.008), Vector3(0.345, 0.034, 1.035), GALVANIZED, 0.012)
	box(middle + Y * (top + 0.024), Vector3(0.30, 0.012, 0.98), trim, 0.01)
	var face := middle.x + 0.158
	for i in 12:
		box(Vector3(face, (top + 0.2) * 0.5, -0.50 + i * 0.0855), Vector3(0.014, top - 0.23, 0.019), trim)
	# Louvred plant doors and glazing on the outside wall.
	for i in 2:
		var door := Vector3(face + 0.008, 0.315, -0.36 + i * 0.27)
		box(door, Vector3(0.016, 0.21, 0.175), STEEL, 0.004)
		for j in 6:
			box(door + Vector3(0.011, -0.075 + j * 0.029, 0), Vector3(0.012, 0.011, 0.142), SOOT, 0, Basis(Z, -0.4))
	var window := Vector3(face + 0.008, top - 0.17, 0.235)
	box(window, Vector3(0.018, 0.12, 0.31), SOOT)
	for i in 3:
		box(window + Vector3(0.008, 0, (i - 1) * 0.098), Vector3(0.008, 0.092, 0.084), lens(TEAL.darkened(0.25)))
	# A personnel door faces the apron beneath a caged lamp.
	var front := middle.z + 0.50
	box(Vector3(0.68, 0.30, front + 0.005), Vector3(0.115, 0.2, 0.018), SOOT)
	box(Vector3(0.68, 0.296, front + 0.014), Vector3(0.092, 0.182, 0.01), STEEL)
	box(Vector3(0.68, 0.35, front + 0.021), Vector3(0.052, 0.04, 0.006), GLASS.lightened(0.2))
	box(Vector3(0.68, 0.425, front + 0.026), Vector3(0.14, 0.014, 0.055), GALVANIZED)
	box(Vector3(0.68, 0.414, front + 0.03), Vector3(0.05, 0.012, 0.024), lens(WHITE_LIGHT))
	# Compressed air and coolant rise out of the ground into the hall.
	for i in 3:
		var foot := Vector3(0.492 + i * 0.04, 0.12, front + 0.034)
		var color: Color = [GALVANIZED, OCHRE.darkened(0.15), STEEL][i]
		tube(foot, foot + Y * (top - 0.18 - i * 0.03), 0.013, color, 6)
		tube(foot + Y * (top - 0.18 - i * 0.03), foot + Vector3(0, top - 0.18 - i * 0.03, -0.05), 0.013, color, 6)
		box(foot + Y * 0.14, Vector3(0.034, 0.012, 0.034), SOOT)
	# Rooftop plant.
	var unit := Vector3(0.625, top + 0.065, 0.02)
	box(unit, Vector3(0.21, 0.078, 0.2), GALVANIZED, 0.012)
	drum(unit + Y * 0.044, 0.078, 0.014, SOOT, 14)
	for j in 3:
		box(unit + Y * 0.053, Vector3(0.146, 0.006, 0.018), ALLOY, 0, Basis(Y, j * PI / 3 + 0.3))
	for j in 4:
		box(unit + Vector3(0.107, -0.024 + j * 0.016, 0), Vector3(0.007, 0.007, 0.16), SOOT)
	tube(unit + Vector3(-0.06, -0.01, -0.1), unit + Vector3(-0.06, -0.01, -0.33), 0.022, GALVANIZED, 8)
	if rank == 1:
		box(Vector3(0.625, top + 0.05, 0.32), Vector3(0.18, 0.045, 0.2), trim, 0.012)
		grate(Vector3(0.625, top + 0.077, 0.32), 0.14, 0.15, 5)
	elif rank == 2:
		# Two cartridge filters clean the welding bay.
		for i in 2:
			var filter := Vector3(0.625, top + 0.075, 0.25 + i * 0.15)
			tube(filter - X * 0.12, filter + X * 0.12, 0.058, GALVANIZED, 12)
			for s in [-1, 1]:
				tube(filter + X * (s * 0.085), filter + X * (s * 0.1), 0.062, STEEL, 12)
			box(filter - Y * 0.045, Vector3(0.18, 0.035, 0.05), SOOT)


func _stacks() -> void:
	# Exhaust emitters use these positions. Keep both stacks aligned with details.gd.
	for i in (2 if rank > 1 else 1):
		var stack := Vector3(0.593, 0.467, -0.464 + 0.241 * i)
		var height := 0.435 + (rank - 1) * 0.211 - i * 0.084
		drum(stack + Y * height * 0.5, 0.084, height, GALVANIZED, 14, 0.07)
		drum(stack + Y * 0.10, 0.099, 0.05, trim, 14)
		for j in 3:
			drum(stack + Y * (height - 0.05 - 0.115 * j), 0.0795, 0.014, STEEL, 14)
		drum(stack + Y * (height - 0.012), 0.079, 0.036, SOOT, 14)
		drum(stack + Y * (height + 0.012), 0.062, 0.018, BLACK, 14)
		for j in 7:
			var y := 0.13 + j * 0.043
			if y < height - 0.05:
				box(stack + Vector3(0.082, y, 0), Vector3(0.024, 0.008, 0.05), SAFETY)


# Lifting equipment

func _mast() -> void:
	var at := Assembly.JIB
	box(Vector3(at.x, 0.17, at.z), Vector3(0.15, 0.11, 0.17), CONCRETE.darkened(0.1), 0.02)
	drum(Vector3(at.x, 0.55, at.z), 0.036, 0.76, SAFETY.darkened(0.12), 10)
	for y in [0.27, 0.71]:
		drum(Vector3(at.x, y, at.z), 0.045, 0.03, SOOT, 10)
	bar(Vector3(at.x, 0.69, at.z), Vector3(at.x + 0.09, 0.69, at.z), 0.03, STEEL)


func _jib() -> void:
	# Boom extends along local +X from the slewing ring at its origin.
	var color := SAFETY.darkened(0.08)
	drum(Vector3.ZERO, 0.052, 0.045, SOOT, 12)
	box(Vector3(0.36, 0.0, 0), Vector3(0.76, 0.026, 0.046), color)
	box(Vector3(0.36, -0.018, 0), Vector3(0.76, 0.01, 0.062), STEEL)
	drum(Vector3(0, 0.055, 0), 0.026, 0.1, color, 8)
	bar(Vector3(0, 0.09, 0), Vector3(0.5, 0.012, 0), 0.013, GALVANIZED)
	box(Vector3(-0.06, 0.0, 0), Vector3(0.075, 0.06, 0.08), SOOT, 0.01)
	box(Vector3(0.735, 0.005, 0), Vector3(0.016, 0.05, 0.07), SOOT)


func _gantry() -> void:
	var tall := rank == 3
	for s in [-1, 1]:
		var at: Vector3 = LINE + X * (s * 0.575)
		for z in [-0.60, -0.12, 0.36]:
			box(at + Vector3(0, 0.88, z), Vector3(0.05, 0.32, 0.055), GALVANIZED)
			box(at + Vector3(0, 0.748, z), Vector3(0.085, 0.022, 0.1), STEEL)
			for i in [-1, 1]:
				bar(at + Vector3(0, 0.90, z), at + Vector3(0, 1.015, z + i * 0.11), 0.018, STEEL)
		box(at + Vector3(0, 1.032, -0.10), Vector3(0.058, 0.04, 1.14), SAFETY.darkened(0.1), 0.006)
		box(at + Vector3(0, 1.057, -0.10), Vector3(0.022, 0.016, 1.13), ALLOY)
		for z in [-0.665, 0.465]:
			box(at + Vector3(0, 1.07, z), Vector3(0.06, 0.055, 0.022), SOOT)
		if tall:
			# Heavy works have armored knees and a walkway along the crane rail.
			box(at + Vector3(s * 0.035, 0.955, -0.10), Vector3(0.05, 0.012, 1.1), GALVANIZED)
			for i in 6:
				bar(at + Vector3(s * 0.058, 0.96, -0.62 + i * 0.21), at + Vector3(s * 0.058, 1.03, -0.62 + i * 0.21), 0.008, SAFETY)
			box(at + Vector3(s * 0.058, 1.03, -0.095), Vector3(0.009, 0.009, 1.06), SAFETY)


func _control_tower() -> void:
	var at := Vector3(0.622, 0, 0.29)
	box(at + Y * 0.80, Vector3(0.265, 0.36, 0.34), paint, 0.018)
	for i in 4:
		box(at + Vector3(0.136, 0.79, (i - 1.5) * 0.075), Vector3(0.012, 0.28, 0.018), trim)
	box(at + Y * 0.985, Vector3(0.35, 0.025, 0.43), GALVANIZED, 0.012)
	box(at + Y * 1.08, Vector3(0.292, 0.165, 0.37), GLASS, 0.02)
	for s in [-1, 1]:
		for i in 3:
			box(at + Vector3(s * 0.148, 1.085, (i - 1) * 0.112), Vector3(0.008, 0.105, 0.094), lens(TEAL.darkened(0.2)))
		for i in 2:
			box(at + Vector3((i - 0.5) * 0.125, 1.085, s * 0.187), Vector3(0.108, 0.105, 0.008), lens(TEAL.darkened(0.2)))
		for z in [-1, 1]:
			box(at + Vector3(s * 0.142, 1.08, z * 0.18), Vector3(0.022, 0.17, 0.022), trim)
			bar(at + Vector3(s * 0.168, 1.0, z * 0.205), at + Vector3(s * 0.168, 1.05, z * 0.205), 0.008, SAFETY)
		box(at + Vector3(s * 0.168, 1.052, 0), Vector3(0.008, 0.008, 0.41), SAFETY)
		box(at + Vector3(0, 1.052, s * 0.205), Vector3(0.336, 0.008, 0.008), SAFETY)
	box(at + Y * 1.18, Vector3(0.345, 0.04, 0.425), paint, 0.022)
	box(at + Y * 1.203, Vector3(0.24, 0.01, 0.30), accent, 0.014)
	livery(at + Vector3(0, 1.213, 0.02), 0.8)
	aerial(at + Vector3(0.12, 1.2, -0.16), 0.27)
	aerial(at + Vector3(-0.12, 1.2, -0.16), 0.16)


func hoist() -> void:
	# A travelling lattice bridge. Twin girders mark the heavy crane on tier three.
	var rows := [-0.06, 0.06] if rank == 3 else [0.0]
	var color := SAFETY.darkened(0.1)
	for z in rows:
		var beam := LINE + Vector3(0, 1.105, z)
		box(beam, Vector3(1.12, 0.026, 0.036), color)
		box(beam + Y * 0.082, Vector3(1.12, 0.018, 0.03), color)
		for i in 10:
			var a := (i / 10.0 - 0.5) * 1.1
			var b := ((i + 1) / 10.0 - 0.5) * 1.1
			var up := i % 2 == 0
			bar(beam + Vector3(a, 0.012 if up else 0.075, 0), beam + Vector3(b, 0.075 if up else 0.012, 0), 0.011, color)
	for s in [-1, 1]:
		var truck := LINE + Vector3(s * 0.575, 1.09, 0)
		box(truck, Vector3(0.07, 0.05, 0.25), SOOT, 0.01)
		for z in [-0.085, 0.085]:
			tube(truck + Vector3(-0.04, -0.018, z), truck + Vector3(0.04, -0.018, z), 0.02, GALVANIZED, 10)
		box(truck + Vector3(0, 0.055, 0), Vector3(0.075, 0.06, 0.12), color, 0.01)
		box(truck + Vector3(0, 0.092, 0.03), Vector3(0.032, 0.016, 0.032), lens(BEACON))
	if rank == 3:
		# Operator's cab slung beneath the outboard end.
		box(LINE + Vector3(-0.46, 1.055, 0), Vector3(0.10, 0.085, 0.12), paint, 0.012)
		box(LINE + Vector3(-0.46, 1.055, 0.062), Vector3(0.08, 0.05, 0.008), lens(TEAL))


func _winch() -> void:
	var y := 0.0 if rank == 1 else 0.038
	box(Vector3(0, y, 0), Vector3(0.105, 0.032, 0.115), SOOT, 0.008)
	if rank > 1:
		tube(Vector3(-0.045, y + 0.035, 0), Vector3(0.045, y + 0.035, 0), 0.03, GALVANIZED, 12)
		box(Vector3(0.062, y + 0.035, 0), Vector3(0.03, 0.055, 0.06), paint, 0.006)
	drum(Vector3(0, y - 0.022, 0), 0.026, 0.02, STEEL, 10)


func _cable() -> void:
	# One unit long; the winch pays it out by scaling Y.
	for s in [-1, 1]:
		tube(Vector3(s * 0.011, -1, 0), Vector3(s * 0.011, 0, 0), 0.0045, SOOT, 5)


func _hook() -> void:
	box(Vector3(0, 0.044, 0), Vector3(0.05, 0.05, 0.036), SAFETY, 0.008)
	tube(Vector3(0, 0.044, -0.022), Vector3(0, 0.044, 0.022), 0.017, SOOT, 10)
	bar(Vector3(0, 0.02, 0), Vector3(0.0, 0.002, 0), 0.012, STEEL)
	bar(Vector3(0.0, 0.002, 0), Vector3(0.018, -0.009, 0), 0.011, STEEL)
	bar(Vector3(0.018, -0.009, 0), Vector3(0.025, 0.007, 0), 0.01, STEEL)


# Doors and the assembly line

func shutter() -> void:
	var at := LINE + Z * 0.525
	box(at + Y * 0.40, Vector3(0.87, 0.55, 0.03), trim)
	for i in 8:
		var slat := at + Vector3(0, 0.165 + i * 0.062, 0.018)
		box(slat, Vector3(0.86, 0.05, 0.022), STEEL.darkened(0.08) if i % 2 else STEEL, 0.004)
	for s in [-1, 0, 1]:
		box(at + Vector3(s * 0.29, 0.40, 0.031), Vector3(0.024, 0.52, 0.014), trim)
	for s in [-1, 1]:
		var port := at + Vector3(s * 0.145, 0.512, 0.034)
		box(port, Vector3(0.17, 0.05, 0.012), SOOT)
		box(port + Z * 0.007, Vector3(0.142, 0.028, 0.006), lens(TEAL.darkened(0.25)))
	for i in 11:
		box(at + Vector3((i - 5) * 0.077, 0.152, 0.036), Vector3(0.036, 0.034, 0.008),
			SAFETY if i % 2 else SOOT, 0, Basis(Z, -0.35))


func carrier() -> void:
	# Low rail bogie with adjustable clamps. Vehicles rest at Assembly.DECK.
	var y := Assembly.DECK
	for s in [-1, 1]:
		box(LINE + Vector3(s * 0.25, y - 0.034, 0), Vector3(0.05, 0.046, 0.46), SAFETY.darkened(0.12), 0.01)
		for z in [-0.17, 0.17]:
			tube(LINE + Vector3(s * 0.25 - 0.031, y - 0.047, z), LINE + Vector3(s * 0.25 + 0.031, y - 0.047, z), 0.019, ALLOY, 10)
			box(LINE + Vector3(s * 0.25, y - 0.006, z), Vector3(0.062, 0.012, 0.07), RUBBER)
			box(LINE + Vector3(s * 0.302, y - 0.004, z), Vector3(0.03, 0.05, 0.046), STEEL, 0.006)
		box(LINE + Vector3(s * 0.25, y - 0.032, 0.234), Vector3(0.042, 0.022, 0.008), lens(BEACON))
	for z in [-0.18, 0.0, 0.18]:
		box(LINE + Vector3(0, y - 0.03, z), Vector3(0.5, 0.026, 0.045), STEEL)
	box(LINE + Y * (y - 0.03), Vector3(0.055, 0.028, 0.4), SOOT)


func _lift() -> void:
	# The elevator deck lies flush with the hall floor at its origin.
	var at := LINE + Vector3(0, 0.129, Assembly.PIT)
	box(at, Vector3(0.40, 0.014, 0.38), STEEL)
	for i in 6:
		box(at + Vector3(0, 0.009, (i - 2.5) * 0.057), Vector3(0.36, 0.005, 0.014), GALVANIZED)
	box(at - Y * 0.07, Vector3(0.11, 0.13, 0.11), SOOT)


func _load() -> void:
	# A formed armor panel in four-leg slings. The origin is the hook eye.
	var plate := Vector3(0, -0.155, 0)
	box(plate, Vector3(0.30, 0.022, 0.30), ALLOY, 0.05)
	box(plate + Y * 0.013, Vector3(0.21, 0.008, 0.20), GALVANIZED, 0.03)
	for s in [-1, 1]:
		box(plate + Vector3(s * 0.14, -0.018, 0), Vector3(0.018, 0.034, 0.22), STEEL)
		for z in [-1, 1]:
			bar(plate + Vector3(s * 0.105, 0.01, z * 0.10), Vector3(0, -0.004, 0), 0.006, SOOT)


func _frame() -> void:
	# Bare ladder chassis at the size of Assembly.JIG. The rig stretches it to the class.
	var jig := Assembly.JIG
	for s in [-1, 1]:
		box(jig * Vector3(s * 0.27, 0.42, 0), jig * Vector3(0.09, 0.22, 0.94), GALVANIZED)
	for i in 5:
		box(jig * Vector3(0, 0.44, (i - 2) * 0.19 + 0.09), jig * Vector3(0.52, 0.12, 0.035), STEEL)
	for z in [-0.32, 0.32]:
		tube(jig * Vector3(-0.42, 0.27, z), jig * Vector3(0.42, 0.27, z), 0.014, ALLOY, 8)
	# Power pack and transmission travel with the ladder.
	box(jig * Vector3(0, 0.66, -0.29), jig * Vector3(0.36, 0.42, 0.24), Color("5e6a5c"), 0.02)
	for i in 3:
		box(jig * Vector3(0, 0.89, -0.37 + i * 0.08), jig * Vector3(0.28, 0.06, 0.035), SOOT)
	box(jig * Vector3(0, 0.5, -0.1), jig * Vector3(0.18, 0.2, 0.15), GALVANIZED, 0.012)


func _bogies() -> void:
	# Torsion bars and road wheel hubs are fitted to the ladder of tracked classes.
	var jig := Assembly.JIG
	for i in 5:
		var z := (i - 2) * 0.19
		tube(jig * Vector3(-0.36, 0.27, z), jig * Vector3(0.36, 0.27, z), 0.012, ALLOY, 6)
		for s in [-1, 1]:
			var hub := jig * Vector3(s * 0.36, 0.27, z)
			tube(hub, hub + X * (s * jig.x * 0.12), 0.05, STEEL, 10)
			tube(hub + X * (s * jig.x * 0.12), hub + X * (s * jig.x * 0.135), 0.022, SOOT, 8)


# Tooling and light effects

func _slide() -> void:
	box(Vector3.ZERO, Vector3(0.05, 0.066, 0.09), SOOT, 0.01)
	tube(Vector3(0, 0, -0.052), Vector3(0, 0, 0.052), 0.03, SAFETY.darkened(0.05), 10)


func _upper() -> void:
	var reach := Assembly.UPPER
	box(Vector3(reach * 0.5, 0, 0), Vector3(reach, 0.042, 0.034), SAFETY.darkened(0.04), 0.008)
	box(Vector3(reach * 0.45, 0.028, 0), Vector3(reach * 0.6, 0.012, 0.012), SOOT)
	tube(Vector3(reach, 0, -0.03), Vector3(reach, 0, 0.03), 0.028, SOOT, 10)


func _fore() -> void:
	# The torch tip lies exactly at Assembly.FORE along +X.
	var reach := Assembly.FORE
	box(Vector3(reach * 0.36, 0, 0), Vector3(reach * 0.72, 0.032, 0.026), PALE.darkened(0.08), 0.006)
	tube(Vector3(reach * 0.68, 0, 0), Vector3(reach * 0.8, 0, 0), 0.02, SOOT, 8)
	tube(Vector3(reach * 0.8, 0, 0), Vector3(reach, 0, 0), 0.0095, OCHRE, 6, 0.005)
	tube(Vector3(0.02, 0.026, 0), Vector3(reach * 0.7, 0.026, 0), 0.006, RUBBER, 5)


func _arc() -> void:
	# The glow shader fades this sphere toward its rim.
	var ring := []
	for i in 9:
		var angle := lerpf(-1.45, 1.45, i / 8.0)
		ring.append(Vector2(cos(angle), sin(angle)) * 0.085)
	lathe(Vector3.ZERO, ring, [Color(0.55, 0.78, 1.0, 1.0)], 18)


func _sparks(seed_: int) -> void:
	for i in 13:
		var turn := i * 2.399 + seed_ * 0.7
		var rise := 0.15 + fposmod(i * 0.37 + seed_ * 0.21, 0.95)
		var way := Vector3(cos(turn), rise, sin(turn)).normalized()
		var near := 0.035 + fposmod(i * 0.031, 0.05)
		# Zero alpha tells the glow shader to keep these solid.
		tube(way * near, way * (near + 0.034), 0.0036, Color(1.0, 0.68, 0.26, 0.0), 4, 0.0012)
