extends "res://client/models/forge.gd"
## Long-range radar post and shield generator. Positive Z faces the service side.
## Moving assemblies are posed from the clock alone, so a paused game holds still.

const YAW := -0.47
const FOUNDATION := Color("65635e", 0.96)
const CAST := Color("89867d", 0.96)
const SHEET := Color("7d8486", 0.92)
const COPPER := Color("8a5136", 0.99)
const PORCELAIN := Color("7a4a38")
const PLASMA := Color("4fd3ea")
const PLASMA_DEEP := Color("2596b8")

const MAST := Vector3(0, 0.13, -0.1)
const REFLECTOR := Vector3(0, 0.31, -0.08)
const REFLECTOR_TILT := -0.17
const CURVE := 0.82
const FINDER := Vector3(0.24, 0.452, 0.315)

const DECK_TOP := 0.215
const FIN_RADIUS := 0.435
const FIN_LEAN := 0.2
const FIN_REST := 0.085


static func parts(kind: String, level: int, team: Color) -> Array:
	var list := []
	if kind == "radar":
		_add(list, "Body", level, team, "radar_post")
		_add(list, "Antenna", level, team, "antenna", MAST + Y * _mast_height(level))
		if level >= 3:
			_add(list, "Finder", level, team, "finder", FINDER)
	elif kind == "shield":
		_add(list, "Body", level, team, "shield_plant")
		_add(list, "Core", level, team, "core", Y * 0.86)
		_add(list, "Rotor", level, team, "rotor", Y * 0.565)
		if level >= 2:
			_add(list, "Counter", level, team, "counter", Y * 0.695)
		# One fin mesh serves every sleeve around the ring.
		_add(list, "Fin0", level, team, "fin")
		var mesh: Mesh = list.pop_back().mesh
		for i in _fins(level):
			var yaw := YAW + _fin_angle(i, level)
			list.append({"name": "Fin%d" % i, "mesh": mesh, "pos": _fin_position(yaw, FIN_REST), "yaw": yaw})
	return list


static func antenna_yaw(clock: float) -> float:
	return YAW + fmod(clock * 0.85, TAU)


static func animate(model: Node3D, clock: float) -> void:
	var antenna := model.get_node_or_null("Antenna") as Node3D
	if antenna:
		antenna.rotation.y = antenna_yaw(clock)
		var sector := model.get_node_or_null("Finder") as Node3D
		if sector:
			sector.rotation.y = YAW + sin(clock * 0.7) * 0.95
		return
	var emitter := model.get_node_or_null("Core") as Node3D
	if not emitter:
		return
	var breath := 1.0 + sin(clock * 2.1) * 0.035
	emitter.rotation.y = YAW - fmod(clock * 0.35, TAU)
	emitter.scale = Vector3(breath, 1.0, breath)
	model.get_node("Rotor").rotation.y = YAW + fmod(clock * 1.15, TAU)
	var counter_ring := model.get_node_or_null("Counter") as Node3D
	if counter_ring:
		counter_ring.rotation.y = YAW - fmod(clock * 1.7, TAU)
	for i in 8:
		var blade := model.get_node_or_null("Fin%d" % i) as Node3D
		if not blade:
			break
		# Opposite fins travel together, which keeps the crown balanced.
		var travel := FIN_REST + sin(clock * 0.8 + (i % 2) * PI) * 0.05
		blade.position = _fin_position(blade.rotation.y, travel)


static func _add(list: Array, label: String, level: int, team: Color, method: String, at := Vector3.ZERO) -> void:
	# A static function cannot name its own script, so load the cached one.
	var assembly = load("res://client/models/support_stations.gd").new(team, level)
	assembly.call(method)
	list.append({"name": label, "mesh": assembly.finish(), "pos": at.rotated(Y, YAW), "yaw": YAW})


static func _mast_height(level: int) -> float:
	return 0.66 + level * 0.035


static func _fins(level: int) -> int:
	return 2 + clampi(level, 1, 3) * 2


## Fins straddle the service side, so the front bay always stays open.
static func _fin_angle(index: int, level: int) -> float:
	return -PI * 0.5 + (index + 0.5) * TAU / _fins(level)


static func _fin_position(yaw: float, travel: float) -> Vector3:
	var out := Basis(Y, yaw).x
	return out * (FIN_RADIUS - sin(FIN_LEAN) * travel) + Y * (DECK_TOP + cos(FIN_LEAN) * travel)


func _run(points: Array, radius: float, color: Color) -> void:
	# Jacketed cable or pipe with a collar covering each bend.
	for i in points.size() - 1:
		tube(points[i], points[i + 1], radius, color, 7)
		if i > 0:
			box(points[i], Vector3.ONE * radius * 2.1, color, radius * 0.6)


func _hoop(at: Vector3, radius: float, width: float, height: float, color: Color, steps := 24) -> void:
	# An open ring: the assembly inside stays visible through its middle.
	var chord := 2.0 * (radius + width * 0.5) * tan(PI / steps)
	for i in steps:
		var spin := Basis(Y, i * TAU / steps)
		box(at + spin.x * radius, Vector3(width, height, chord), color, 0, spin)


# Radar -----------------------------------------------------------------------

func radar_post() -> void:
	drum(Y * 0.025, 0.65, 0.09, FOUNDATION, 12, 0.64)
	lathe(Vector3.ZERO, [Vector2(0.63, 0.06), Vector2(0.615, 0.115), Vector2(0.59, 0.13)], [CAST], 12)
	for i in 12:
		var spin := Basis(Y, (i + 0.5) * TAU / 12)
		if i % 3 == 0:
			box(spin.x * 0.605 + Y * 0.125, Vector3(0.03, 0.022, 0.2), BRASS, 0.004, spin)
		else:
			drum(spin.x * 0.6 + Y * 0.135, 0.01, 0.02, STEEL, 6)
	_lattice_mast()
	_equipment_room()
	_control_housings()
	if rank >= 2:
		_generator_set()
	if rank >= 3:
		_relay_dome()


func _lattice_mast() -> void:
	var height := _mast_height(rank) - 0.035
	var wide := 0.175
	var narrow := 0.095
	var bays := 4
	box(MAST + Y * 0.012, Vector3(0.46, 0.05, 0.46), CAST, 0.02)
	for side in 4:
		var axis := Basis(Y, side * PI * 0.5)
		var foot := MAST + axis * Vector3(wide, 0.03, wide)
		var head := MAST + axis * Vector3(narrow, height, narrow)
		bar(foot, head, 0.028, STEEL)
		box(foot + Y * 0.015, Vector3(0.075, 0.022, 0.075), DECK, 0.008)
		for dx in [-0.026, 0.026]:
			drum(foot + axis * Vector3(dx, 0.032, 0.026), 0.007, 0.016, ALLOY, 6)
		for bay in bays:
			var low := float(bay) / bays
			var high := float(bay + 1) / bays
			var a := lerpf(wide, narrow, low)
			var b := lerpf(wide, narrow, high)
			var y0 := lerpf(0.03, height, low)
			var y1 := lerpf(0.03, height, high)
			bar(MAST + axis * Vector3(-a, y0, a), MAST + axis * Vector3(b, y1, b), 0.012, ALLOY)
			bar(MAST + axis * Vector3(a, y0, a), MAST + axis * Vector3(-b, y1, b), 0.012, ALLOY)
			bar(MAST + axis * Vector3(-b, y1, b), MAST + axis * Vector3(b, y1, b), 0.015, STEEL)
			# Gusset plate at every node, painted at the owner's band.
			box(MAST + axis * Vector3(b, y1, b), Vector3(0.042, 0.042, 0.042), paint if bay == 1 else STEEL, 0.006)
	# Waveguide and power risers climb inside the frame.
	for x in [-0.03, 0.0, 0.03]:
		tube(MAST + Vector3(x, 0.03, 0.02), MAST + Vector3(x, height, 0.02), 0.011, RUBBER if x else COPPER, 6)
	kit_ladder(MAST + Vector3(0, 0.04, -0.15), height - 0.06, -Z)
	# Bearing gallery with a guard rail below the sweep of the reflector.
	var top := MAST + Y * height
	box(top - Y * 0.012, Vector3(0.36, 0.022, 0.36), DECK, 0.03)
	box(top - Y * 0.03, Vector3(0.375, 0.022, 0.375), paint, 0.03)
	for side in 4:
		var axis := Basis(Y, side * PI * 0.5)
		kit_rail(top + axis * Vector3(-0.165, 0, 0.17), top + axis * Vector3(0.165, 0, 0.17), BRASS, 0.075)
	drum(top + Y * 0.012, 0.1, 0.03, STEEL, 18)
	for i in 12:
		drum(top + Basis(Y, i * TAU / 12).x * 0.088 + Y * 0.03, 0.006, 0.01, ALLOY, 6)
	if rank >= 2:
		# A braced mid gallery stiffens the taller mast.
		var mid := MAST + Y * height * 0.5
		box(mid, Vector3(0.34, 0.016, 0.34), DECK, 0.02)
		for side in 4:
			var axis := Basis(Y, side * PI * 0.5)
			box(mid + axis * Vector3(0, 0.03, 0.172), Vector3(0.2, 0.06, 0.012), paint, 0.004, axis)


func _equipment_room() -> void:
	var room := Vector3(0.12, 0.28, 0.335)
	box(room - Y * 0.135, Vector3(0.55, 0.035, 0.27), FOUNDATION, 0.01)
	box(room, Vector3(0.52, 0.25, 0.24), SHEET, 0.01)
	for x in [-0.255, -0.085, 0.085, 0.255]:
		box(room + Vector3(x, 0, 0.12), Vector3(0.016, 0.25, 0.014), STEEL)
	box(room + Y * 0.132, Vector3(0.55, 0.03, 0.27), paint, 0.012)
	box(room + Y * 0.151, Vector3(0.51, 0.012, 0.23), kit_coat(Color("55575a"), FINISH_MATTE), 0.008)
	kit_door(room + Vector3(-0.17, -0.12, 0.123))
	kit_window(room + Vector3(0.0, 0.045, 0.123), 0.13, 0.055, 3, Z, TEAL)
	grate(room + Vector3(0.17, 0.02, 0.122), 0.12, 0.13, 5, Basis(X, PI * 0.5))
	kit_cooler(room + Vector3(-0.17, 0.156, -0.02), Vector3(0.12, 0.06, 0.13))
	livery(room + Vector3(-0.03, 0.161, 0.025), 0.5)
	# Ladder rack takes the shielded cable bundle from the roof to the mast.
	var start := room + Vector3(-0.075, 0.18, -0.06)
	for i in 3:
		var shift := X * (i - 1) * 0.026
		_run([room + Vector3(-0.075, 0.14, -0.06) + shift, start + shift, Vector3(0.045, 0.46, 0.02) + shift,
			Vector3(0.045, 0.62, -0.055) + shift], 0.009, RUBBER if i != 1 else COPPER)
	box(Vector3(0.045, 0.445, 0.15), Vector3(0.1, 0.012, 0.25), STEEL)
	if rank < 3:
		aerial(room + Vector3(0.21, 0.17, 0.05), 0.24)


func _control_housings() -> void:
	# Weatherproof cabinets with conduits, status lamps and a shared rain hood.
	for i in 2:
		var at := Vector3(-0.405 + i * 0.125, 0.235, 0.275 + i * 0.075)
		box(at, Vector3(0.112, 0.21, 0.12), PALE if i else DECK.lightened(0.1), 0.008)
		box(at + Y * 0.112, Vector3(0.128, 0.018, 0.14), paint, 0.005)
		box(at + Z * 0.062, Vector3(0.088, 0.16, 0.008), SHEET)
		box(at + Vector3(0.032, 0, 0.069), Vector3(0.008, 0.035, 0.008), ALLOY)
		for j in 3:
			box(at + Vector3(-0.026 + j * 0.022, 0.055, 0.068), Vector3(0.013, 0.011, 0.006),
				lens(Color("7fbf7a")) if j < rank else BLACK)
		_run([at + Vector3(0, -0.07, -0.05), Vector3(at.x, 0.145, 0.12), Vector3(-0.13, 0.145, 0.05)], 0.011, RUBBER)
	box(Vector3(-0.2, 0.139, 0.09), Vector3(0.15, 0.014, 0.05), BRASS, 0.004, Basis(Y, 0.45))


func _generator_set() -> void:
	# Tier two brings independent power, fuel and a silenced exhaust.
	var at := Vector3(-0.41, 0.24, -0.08)
	box(at - Y * 0.095, Vector3(0.21, 0.03, 0.33), DARK, 0.01)
	box(at, Vector3(0.18, 0.17, 0.29), paint, 0.014)
	box(at + Y * 0.092, Vector3(0.19, 0.016, 0.3), PALE, 0.012)
	grate(at - X * 0.093 + Z * 0.05, 0.12, 0.13, 4, Basis(Z, PI * 0.5))
	drum(at + Vector3(0, 0.105, 0.07), 0.06, 0.018, STEEL, 14)
	drum(at + Vector3(0, 0.115, 0.07), 0.05, 0.006, BLACK, 14)
	for angle in [0.3, 1.87]:
		box(at + Vector3(0, 0.12, 0.07), Vector3(0.1, 0.005, 0.016), ALLOY, 0, Basis(Y, angle))
	tube(at + Vector3(0.03, 0.1, -0.08), at + Vector3(0.03, 0.19, -0.08), 0.026, STEEL, 10)
	tube(at + Vector3(0.03, 0.19, -0.08), at + Vector3(0.03, 0.24, -0.08), 0.013, DARK, 8)
	tube(Vector3(-0.31, 0.19, -0.35), Vector3(-0.1, 0.19, -0.47), 0.052, PALE, 14)
	for t in [0.2, 0.8]:
		var strap := Vector3(-0.31, 0.19, -0.35).lerp(Vector3(-0.1, 0.19, -0.47), t)
		box(strap - Y * 0.03, Vector3(0.022, 0.09, 0.12), STEEL, 0, Basis(Y, 0.52))
	_run([Vector3(-0.32, 0.155, -0.12), Vector3(-0.24, 0.15, -0.12), Vector3(-0.15, 0.17, -0.12)], 0.013, RUBBER)


func _relay_dome() -> void:
	# Tier three links the network through a sealed radome and stay-braced mast.
	var at := Vector3(0.405, 0.13, -0.12)
	drum(at + Y * 0.03, 0.135, 0.06, CAST, 16)
	drum(at + Y * 0.105, 0.09, 0.1, DECK, 16)
	drum(at + Y * 0.158, 0.125, 0.018, paint, 20)
	lathe(at + Y * 0.166, [Vector2(0.105, 0), Vector2(0.124, 0.04), Vector2(0.128, 0.085), Vector2(0.115, 0.135),
		Vector2(0.083, 0.177), Vector2(0.042, 0.201), Vector2(0.006, 0.207)], [kit_coat(WHITE, FINISH_MATTE)], 20)
	for i in 6:
		var spin := Basis(Y, i * TAU / 6)
		box(at + spin.x * 0.092 + Y * 0.1, Vector3(0.02, 0.1, 0.02), STEEL, 0, spin)
	_run([at + Vector3(-0.08, 0.08, 0), Vector3(0.24, 0.15, -0.12), Vector3(0.15, 0.17, -0.12)], 0.012, RUBBER)
	# Stays land in clear ground between the plant and the equipment room.
	for anchor: Vector3 in [Vector3(-0.42, 0.14, -0.38), Vector3(0.3, 0.14, -0.47), Vector3(0.5, 0.14, 0.17)]:
		var out := ((anchor - MAST) * Vector3(1, 0, 1)).normalized()
		tube(anchor, MAST + out * 0.125 + Y * 0.62, 0.005, DARK, 5)
		box(anchor, Vector3(0.05, 0.03, 0.05), BRASS, 0.008)


func _dish(u: float, v: float, back := 0.0) -> Vector3:
	return REFLECTOR + Basis(X, REFLECTOR_TILT) * Vector3(u, v, CURVE * (u * u + v * v) - back)


func antenna() -> void:
	# Open parabolic search reflector: a wide oval of slats on curved ribs.
	var half := Vector2(0.45 + rank * 0.03, 0.27 + rank * 0.01)
	drum(Y * 0.012, 0.085, 0.045, DARK, 18)
	drum(Y * 0.045, 0.07, 0.03, STEEL, 18)
	box(Vector3(0, 0.085, -0.02), Vector3(0.2, 0.06, 0.16), DECK, 0.014)
	for s in [-1, 1]:
		bar(Vector3(s * 0.088, 0.09, -0.03), Vector3(s * 0.088, 0.33, -0.145), 0.03, paint, 0.022)
		drum(Vector3(s * 0.088, 0.33, -0.145), 0.026, 0.03, STEEL, 10)
	# Motor and gearbox balance the reflector's forward overhang.
	box(Vector3(0, 0.15, -0.19), Vector3(0.16, 0.12, 0.13), paint, 0.014)
	box(Vector3(0, 0.15, -0.262), Vector3(0.13, 0.085, 0.02), DARK, 0.006)
	tube(Vector3(0.08, 0.15, -0.19), Vector3(0.14, 0.15, -0.19), 0.035, STEEL, 12)
	var slats := 15
	for row in slats:
		var v := half.y * (2.0 * (row + 0.5) / slats - 1.0)
		var reach := half.x * pow(1.0 - pow(absf(v) / half.y, 2.6), 1.0 / 2.6)
		var steps := 10
		for i in steps:
			bar(_dish(reach * (2.0 * i / steps - 1.0), v), _dish(reach * (2.0 * (i + 1) / steps - 1.0), v),
				0.017, WHITE, 0.006)
	for i in 11:
		var u := half.x * (i - 5) / 5.5
		var reach := half.y * pow(1.0 - pow(absf(u) / half.x, 2.6), 1.0 / 2.6)
		for j in 6:
			bar(_dish(u, reach * (j / 3.0 - 1.0), 0.012), _dish(u, reach * ((j + 1) / 3.0 - 1.0), 0.012), 0.012, STEEL)
	var rim := 36
	for i in rim:
		var ends := []
		for k in 2:
			var angle := (i + k) * TAU / rim
			var c := cos(angle)
			var d := sin(angle)
			ends.append(_dish(signf(c) * pow(absf(c), 2.0 / 2.6) * half.x, signf(d) * pow(absf(d), 2.0 / 2.6) * half.y))
		bar(ends[0], ends[1], 0.024, paint, 0.026)
	# Triangulated backing truss carries wind load into the yoke.
	var tilt := Basis(X, REFLECTOR_TILT)
	for s in [-1, 1]:
		var chord: float = s * 0.105
		for side in [-1, 1]:
			var inner := REFLECTOR + tilt * Vector3(side * 0.09, chord, -0.085)
			var outer := _dish(side * half.x * 0.82, chord, 0.02)
			bar(inner, outer, 0.016, STEEL)
			for j in 4:
				var u: float = side * half.x * (0.18 + j * 0.17)
				bar(inner.lerp(outer, j * 0.24), _dish(u, chord, 0.012), 0.009, ALLOY)
				bar(inner.lerp(outer, j * 0.24), REFLECTOR + tilt * Vector3(side * 0.09, -chord, -0.085).lerp(
					tilt.inverse() * (_dish(side * half.x * 0.82, -chord, 0.02) - REFLECTOR), (j + 1) * 0.24), 0.008, ALLOY)
		bar(REFLECTOR + tilt * Vector3(-0.09, chord, -0.085), REFLECTOR + tilt * Vector3(0.09, chord, -0.085), 0.018, STEEL)
	# The feed horn looks back into the bowl from its focus.
	var focus := REFLECTOR + tilt * Vector3(0, -0.02, 0.3)
	for s in [-1, 1]:
		tube(_dish(s * 0.17, -half.y * 0.93), focus, 0.009, STEEL, 6)
	tube(_dish(0, half.y * 0.97), focus, 0.007, STEEL, 6)
	box(focus, Vector3(0.1, 0.06, 0.055), DECK, 0.01, tilt)
	box(focus - tilt.z * 0.036, Vector3(0.13, 0.08, 0.02), BRASS, 0, tilt)
	box(focus + tilt.z * 0.034, Vector3(0.06, 0.035, 0.016), paint, 0.004, tilt)
	var crest := _dish(0, half.y)
	if rank >= 2:
		# Interrogator array rides above the main reflector.
		for s in [-1, 1]:
			bar(_dish(s * 0.13, half.y * 0.98), crest + Vector3(s * 0.13, 0.065, 0), 0.012, STEEL)
		box(crest + Y * 0.075, Vector3(0.54, 0.05, 0.035), PALE, 0.008)
		box(crest + Y * 0.075 + Z * 0.019, Vector3(0.52, 0.03, 0.006), DARK)
		for i in 9:
			box(crest + Vector3((i - 4) * 0.057, 0.075, 0.026), Vector3(0.012, 0.036, 0.012), BRASS)
		for s in [-1, 1]:
			box(crest + Vector3(s * 0.262, 0.075, 0), Vector3(0.02, 0.056, 0.042), paint, 0.004)
	if rank >= 3:
		for s in [-1, 1]:
			drum(crest + Vector3(s * 0.2, 0.125, 0), 0.007, 0.05, ALLOY, 6)
	drum(crest + Y * (0.112 if rank > 1 else 0.022), 0.012, 0.025, lens(BEACON), 8)


func finder() -> void:
	# Sector-scanning flat array on the equipment room roof.
	drum(Y * 0.012, 0.06, 0.035, DARK, 14)
	drum(Y * 0.06, 0.03, 0.07, STEEL, 10)
	var tilt := Basis(X, -0.32)
	var at := Vector3(0, 0.185, 0.01)
	for s in [-1, 1]:
		bar(Vector3(s * 0.03, 0.08, 0), at + tilt * Vector3(s * 0.06, -0.02, -0.03), 0.018, STEEL)
	box(at, Vector3(0.21, 0.21, 0.04), paint, 0.012, tilt)
	box(at + tilt.z * 0.022, Vector3(0.18, 0.18, 0.008), DARK, 0, tilt)
	for x in 6:
		for y in 6:
			box(at + tilt * Vector3((x - 2.5) * 0.028, (y - 2.5) * 0.028, 0.029), Vector3(0.019, 0.019, 0.006), PALE, 0, tilt)
	for i in 4:
		box(at + tilt * Vector3((i - 1.5) * 0.04, 0, -0.027), Vector3(0.012, 0.15, 0.018), STEEL, 0, tilt)


# Shield ----------------------------------------------------------------------

func shield_plant() -> void:
	# Armored revetment, sloped blue glacis plates and a grated machine deck.
	drum(Y * 0.025, 0.66, 0.09, FOUNDATION, 16, 0.65)
	lathe(Vector3.ZERO, [Vector2(0.64, 0.06), Vector2(0.63, 0.115), Vector2(0.585, 0.19), Vector2(0.555, 0.205)], [CAST], 16)
	drum(Y * 0.2, 0.55, 0.03, DECK, 24)
	_hoop(Y * 0.208, 0.545, 0.022, 0.026, STEEL, 24)
	for i in 16:
		var spin := Basis(Y, i * TAU / 16)
		if i % 4 == 0:
			continue
		var lean := spin * Basis(Z, -1.03)
		box(spin.x * 0.607 + Y * 0.156, Vector3(0.085, 0.022, 0.195), paint if i % 2 else trim, 0.012, lean)
		for s in [-1, 1]:
			box(spin.x * 0.607 + Y * 0.156 + lean * Vector3(0, 0.014, s * 0.075), Vector3(0.016, 0.01, 0.016), ALLOY, 0, lean)
	_stator()
	_column()
	var count := _fins(rank)
	for i in count:
		_sleeve(Basis(Y, _fin_angle(i, rank)))
		_service_bay(i, Basis(Y, -PI * 0.5 + i * TAU / count))


func _stator() -> void:
	# Copper field windings held in an armored yoke.
	drum(Y * 0.235, 0.315, 0.05, DARK, 24)
	drum(Y * 0.268, 0.3, 0.02, STEEL, 24)
	for i in 6:
		drum(Y * (0.292 + i * 0.03), 0.258 - i * 0.006, 0.022, COPPER, 24)
		drum(Y * (0.307 + i * 0.03), 0.236 - i * 0.006, 0.01, BLACK, 24)
	drum(Y * 0.474, 0.235, 0.026, STEEL, 24, 0.215)
	var clamps := 6 + rank * 2
	for i in clamps:
		var spin := Basis(Y, i * TAU / clamps)
		var lean := spin * Basis(Z, 0.2)
		box(spin.x * 0.262 + Y * 0.37, Vector3(0.05, 0.22, 0.075), paint, 0.012, lean)
		box(spin.x * 0.287 + Y * 0.375, Vector3(0.012, 0.13, 0.03), DARK, 0, lean)
		box(spin.x * 0.225 + Y * 0.488, Vector3(0.09, 0.022, 0.06), trim, 0.006, spin)
		drum(spin.x * 0.235 + Y * 0.503, 0.009, 0.012, ALLOY, 6)


func _column() -> void:
	# The plasma column glows between ceramic collars and slim tie rods.
	drum(Y * 0.505, 0.12, 0.05, DARK, 18, 0.1)
	drum(Y * 0.66, 0.062, 0.3, lens(PLASMA), 18)
	for y in [0.565, 0.63, 0.695, 0.76]:
		drum(Y * y, 0.075, 0.014, PORCELAIN if y < 0.7 else STEEL, 18)
	for i in 4:
		var out := Basis(Y, (i + 0.5) * PI * 0.5).x
		tube(out * 0.092 + Y * 0.5, out * 0.092 + Y * 0.8, 0.0085, ALLOY, 6)
	drum(Y * 0.802, 0.13, 0.03, DARK, 20)
	drum(Y * 0.824, 0.118, 0.018, STEEL, 20)
	# Claws cradle the emitter; higher tiers close the cradle and add tips.
	var claws := 2 + rank * 2
	for i in claws:
		var out := Basis(Y, (i + 0.5) * TAU / claws)
		bar(out.x * 0.118 + Y * 0.81, out.x * 0.156 + Y * 0.89, 0.022, paint, 0.03)
		bar(out.x * 0.156 + Y * 0.885, out.x * 0.122 + Y * (0.965 + rank * 0.012), 0.018, STEEL, 0.024)
		if rank >= 3:
			box(out.x * 0.12 + Y * 1.008, Vector3(0.018, 0.02, 0.018), lens(PLASMA), 0, out)


func core() -> void:
	# Faceted containment lens. Dark meridians make its slow turn readable.
	lathe(Y * -0.03, [Vector2(0.06, 0), Vector2(0.09, 0.03), Vector2(0.104, 0.065), Vector2(0.1, 0.1),
		Vector2(0.078, 0.135), Vector2(0.042, 0.16), Vector2(0.012, 0.168)],
		[lens(PLASMA_DEEP), lens(PLASMA), lens(PLASMA), lens(PLASMA), lens(CYAN), lens(CYAN)], 20)
	for i in 6:
		var spin := Basis(Y, i * TAU / 6)
		bar(spin.x * 0.102 + Y * 0.02, spin.x * 0.104 + Y * 0.075, 0.009, DARK)
		bar(spin.x * 0.104 + Y * 0.075, spin.x * 0.078 + Y * 0.11, 0.009, DARK)
		bar(spin.x * 0.078 + Y * 0.11, spin.x * 0.03 + Y * 0.138, 0.009, DARK)
	drum(Y * 0.145, 0.034, 0.018, STEEL, 12)
	# The discharge spire lengthens with every tier.
	var spire := 0.01 + rank * 0.015
	drum(Y * (0.15 + spire * 0.5), 0.014, spire, ALLOY, 8, 0.006)


func rotor() -> void:
	# Open flywheel carrying magnet shoes around the exposed column.
	_hoop(Vector3.ZERO, 0.205, 0.03, 0.036, STEEL)
	_hoop(Y * 0.002, 0.108, 0.018, 0.028, DARK, 16)
	for i in 6:
		var spin := Basis(Y, i * TAU / 6)
		bar(spin.x * 0.11, spin.x * 0.2, 0.018, ALLOY, 0.022)
		var shoe := Basis(Y, (i + 0.5) * TAU / 6)
		box(shoe.x * 0.228, Vector3(0.055, 0.062, 0.115), paint if i % 2 else DECK, 0.01, shoe)
		box(shoe.x * 0.228 + Y * 0.034, Vector3(0.03, 0.01, 0.075), lens(PLASMA), 0, shoe)
		box(shoe.x * 0.258, Vector3(0.008, 0.022, 0.08), BRASS, 0, shoe)


func counter() -> void:
	# Tier two adds a faster counter-rotating field ring above the flywheel.
	_hoop(Vector3.ZERO, 0.168, 0.022, 0.028, ALLOY, 20)
	for i in 4:
		var spin := Basis(Y, i * PI * 0.5)
		bar(spin.x * 0.1, spin.x * 0.165, 0.014, STEEL)
		box(spin.x * 0.186, Vector3(0.034, 0.05, 0.075), trim, 0.008, spin)
		box(spin.x * 0.186 + Y * 0.027, Vector3(0.018, 0.008, 0.05), lens(PLASMA), 0, spin)
	_hoop(Vector3.ZERO, 0.1, 0.014, 0.022, DARK, 14)


func _sleeve(spin: Basis) -> void:
	# Hollow guide box: the fin rises through the slot between its two cheeks.
	var root := spin.x * FIN_RADIUS + Y * DECK_TOP
	var lean := spin * Basis(Z, FIN_LEAN)
	box(root + Y * 0.012, Vector3(0.16, 0.035, 0.235), STEEL, 0.014, spin)
	box(root + lean * Vector3(0.042, 0.125, 0), Vector3(0.026, 0.23, 0.205), paint, 0.01, lean)
	box(root + lean * Vector3(-0.042, 0.105, 0), Vector3(0.022, 0.19, 0.2), DECK, 0.006, lean)
	for s in [-1, 1]:
		box(root + lean * Vector3(0, 0.11, s * 0.098), Vector3(0.08, 0.2, 0.022), trim, 0.006, lean)
		# Outboard hydraulic ram drives the telescoping stage.
		tube(root + lean * Vector3(0.066, 0.0, s * 0.07), root + lean * Vector3(0.066, 0.14, s * 0.07), 0.014, DARK, 8)
		tube(root + lean * Vector3(0.066, 0.14, s * 0.07), root + lean * Vector3(0.066, 0.215, s * 0.07), 0.008, ALLOY, 8)
		box(root + lean * Vector3(0.062, 0.215, s * 0.07), Vector3(0.024, 0.02, 0.03), STEEL, 0, lean)
	box(root + lean * Vector3(0.057, 0.09, 0), Vector3(0.008, 0.09, 0.07), DARK, 0, lean)
	box(root + lean * Vector3(0.058, 0.17, 0), Vector3(0.008, 0.022, 0.09), BRASS, 0, lean)


func fin() -> void:
	# Two nested stages ending in a hooked armor tip with a luminous inner edge.
	var lean := Basis(Z, FIN_LEAN)
	box(lean * Vector3(0, 0.15, 0), Vector3(0.046, 0.23, 0.162), STEEL, 0.006, lean)
	box(lean * Vector3(0, 0.3, 0), Vector3(0.034, 0.12, 0.138), ALLOY, 0.006, lean)
	for s in [-1, 1]:
		box(lean * Vector3(0.024, 0.19, s * 0.05), Vector3(0.006, 0.17, 0.012), DARK, 0, lean)
	var tip := lean * Vector3(0, 0.36, 0)
	var hook := Basis(Z, FIN_LEAN + 0.45)
	box(tip + hook * Vector3(0.004, 0.055, 0), Vector3(0.052, 0.15, 0.17), paint, 0.014, hook, 0.008)
	box(tip + hook * Vector3(-0.026, 0.05, 0), Vector3(0.01, 0.115, 0.06), lens(PLASMA), 0, hook)
	box(tip + hook * Vector3(0.004, 0.133, 0), Vector3(0.022, 0.01, 0.11), lens(PLASMA), 0, hook)
	box(tip + hook * Vector3(0.033, 0.04, 0), Vector3(0.01, 0.07, 0.09), trim, 0.003, hook)


func _service_bay(index: int, spin: Basis) -> void:
	var at := spin.x * 0.468 + Y * DECK_TOP
	# Every bay feeds the stator through a jacketed supply line.
	_run([at + Y * 0.04, spin.x * 0.36 + Y * (DECK_TOP + 0.04), spin.x * 0.3 + Y * (DECK_TOP + 0.075)], 0.014, RUBBER)
	match index % 4:
		0:
			# Operator console, or a switch cabinet on the far side.
			box(at + Y * 0.08, Vector3(0.09, 0.16, 0.16), PALE, 0.008, spin)
			box(at + Y * 0.165, Vector3(0.108, 0.016, 0.178), paint, 0.005, spin)
			box(at + spin.x * 0.047 + Y * 0.105, Vector3(0.008, 0.055, 0.1), lens(TEAL), 0, spin)
			for j in 4:
				box(at + spin * Vector3(0.048, 0.045, (j - 1.5) * 0.026), Vector3(0.008, 0.014, 0.014),
					lens(Color("7fbf7a")) if j <= rank else BLACK, 0, spin)
		1:
			# Coolant accumulator with banding, valve wheel and return pipe.
			lathe(at, [Vector2(0.056, 0), Vector2(0.06, 0.02), Vector2(0.06, 0.15), Vector2(0.044, 0.18),
				Vector2(0.014, 0.193)], [kit_coat(WHITE, FINISH_MATTE)], 16)
			drum(at + Y * 0.105, 0.0615, 0.03, paint, 16)
			drum(at + Y * 0.04, 0.0625, 0.01, STEEL, 16)
			drum(at + Y * 0.205, 0.026, 0.008, BRASS, 10)
			_run([at + Y * 0.165, spin.x * 0.385 + Y * 0.385, spin.x * 0.28 + Y * 0.36], 0.013, ALLOY)
		2:
			# Capacitor stack with porcelain bushings.
			box(at + Y * 0.055, Vector3(0.12, 0.11, 0.17), DECK.lightened(0.08), 0.01, spin)
			for s in [-1, 1]:
				var post: Vector3 = at + spin.z * s * 0.045 + Y * 0.11
				lathe(post, [Vector2(0.02, 0), Vector2(0.025, 0.012), Vector2(0.014, 0.022), Vector2(0.022, 0.036),
					Vector2(0.012, 0.046), Vector2(0.018, 0.06), Vector2(0.008, 0.076)], [PORCELAIN], 10)
				drum(post + Y * 0.08, 0.009, 0.014, COPPER, 8)
			for j in 5:
				box(at + spin * Vector3(0.063, 0.055, (j - 2) * 0.028), Vector3(0.018, 0.08, 0.008), STEEL, 0, spin)
		3:
			# Heat exchanger with an extract fan.
			box(at + Y * 0.06, Vector3(0.12, 0.12, 0.16), SHEET, 0.008, spin)
			for j in 4:
				box(at + spin.x * 0.062 + Y * (0.03 + j * 0.022), Vector3(0.01, 0.009, 0.13), DARK, 0, spin)
			drum(at + Y * 0.126, 0.052, 0.016, STEEL, 14)
			drum(at + Y * 0.136, 0.043, 0.006, BLACK, 14)
			for angle in [0.4, 1.97]:
				box(at + Y * 0.141, Vector3(0.084, 0.005, 0.014), ALLOY, 0, Basis(Y, angle))
