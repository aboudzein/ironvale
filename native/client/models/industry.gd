extends "res://client/models/forge.gd"
## Infrastructure silhouettes. Positive Z faces the front loading apron.
## Structure is precast concrete, steel cladding and exposed plant. Owner paint
## is reserved for roofs, parapets and identification bands.

const PRECAST := Color("96928a", 0.96)
const PLINTH := Color("6f6d68", 0.96)
const SHEET := Color("7d8486", 0.92)
const MEMBRANE := Color("55575a", 0.93)
const PIPE := Color("a19c8e")
const RUST := Color("6f4a36")
const EMBER := Color("f0702a")


func headquarters() -> void:
	pad(2.00, 1.78)
	_command_block()
	for side in [-1, 1]:
		_wing(side)
	_vehicle_entrance()
	_command_bridge()
	_command_roof()


func _command_block() -> void:
	# Blast-resistant ground floor under a painted parapet and gravel roof.
	box(Vector3(0, 0.165, -0.04), Vector3(1.75, 0.12, 1.41), PLINTH, 0.05)
	box(Vector3(0, 0.36, -0.04), Vector3(1.69, 0.39, 1.35), PRECAST, 0.05, Basis.IDENTITY, 0.025)
	for i in 5:
		# Pilasters and slit windows give the rear elevation a regular bay.
		var x := (i - 2) * 0.27
		box(Vector3(x, 0.355, -0.717), Vector3(0.052, 0.38, 0.05), PRECAST.darkened(0.1), 0.008)
		if i < 4:
			kit_window(Vector3(x + 0.135, 0.42, -0.713), 0.15, 0.07, 2, -Z)
	box(Vector3(0, 0.583, -0.04), Vector3(1.66, 0.075, 1.31), trim, 0.045)
	box(Vector3(0, 0.632, -0.04), Vector3(1.69, 0.034, 1.34), PRECAST, 0.045)
	box(Vector3(0, 0.652, -0.04), Vector3(1.6, 0.02, 1.25), MEMBRANE, 0.035)


func _wing(side: int) -> void:
	var s := float(side)
	var out := X * s
	for z in [-0.43, 0.36]:
		var pos := Vector3(s * 0.733, 0.373, z)
		box(pos, Vector3(0.36, 0.52, 0.54), PRECAST, 0.03, Basis.IDENTITY, 0.035)
		box(pos + Y * 0.232, Vector3(0.325, 0.052, 0.505), paint, 0.022)
		box(pos + Y * 0.263, Vector3(0.335, 0.018, 0.515), PALE, 0.024)
		grate(pos + Vector3(0, 0.28, 0.07), 0.17, 0.2, 5)
		drum(pos + Vector3(-s * 0.05, 0.305, -0.14), 0.034, 0.07, SHEET, 10)
		drum(pos + Vector3(-s * 0.05, 0.345, -0.14), 0.046, 0.014, DECK, 10, 0.018)
		# Intake louver, weather hood and cable tray on the flank.
		var louver := pos + Vector3(s * 0.172, -0.03, 0)
		box(louver, Vector3(0.03, 0.21, 0.26), DARK)
		for j in 7:
			box(louver + Vector3(s * 0.014, j * 0.028 - 0.084, 0), Vector3(0.02, 0.01, 0.24), STEEL, 0, Basis(Z, -s * 0.5))
		box(louver + Vector3(s * 0.02, 0.122, 0), Vector3(0.06, 0.012, 0.29), trim, 0, Basis(Z, -s * 0.25))
	# Service recess between the wings carries risers and a personnel door.
	box(Vector3(s * 0.838, 0.33, -0.037), Vector3(0.03, 0.4, 0.21), DECK)
	kit_door(Vector3(s * 0.856, 0.125, -0.037), out)
	for dz in [-0.092, 0.092]:
		tube(Vector3(s * 0.862, 0.13, dz - 0.037), Vector3(s * 0.862, 0.6, dz - 0.037), 0.013, PIPE, 6)
		for y in [0.24, 0.46]:
			drum(Vector3(s * 0.862, y, dz - 0.037), 0.019, 0.014, STEEL, 6)
	# Gate towers either side of the vehicle entrance.
	var shoulder := Vector3(s * 0.513, 0.366, 0.548)
	box(shoulder, Vector3(0.21, 0.52, 0.43), PRECAST, 0.02, Basis.IDENTITY, 0.018)
	box(shoulder + Y * 0.226, Vector3(0.2, 0.05, 0.42), trim, 0.014)
	box(shoulder + Vector3(0, 0.02, 0.21), Vector3(0.12, 0.3, 0.02), paint, 0.006)
	kit_window(shoulder + Vector3(0, 0.1, 0.223), 0.084, 0.05, 2, Z, WHITE_LIGHT.darkened(0.25))
	for j in 4:
		box(shoulder + Vector3(0, -0.13 + j * 0.026, 0.222), Vector3(0.1, 0.01, 0.014), DARK, 0, Basis(X, 0.4))
	for i in 2:
		var rail := Vector3(s * (0.69 - i * 0.06), 0.684, -0.036)
		tube(rail - Z * 0.17, rail + Z * 0.17, 0.018, PIPE if i else STEEL, 8)
	kit_rail(Vector3(s * 0.55, 0.66, -0.66), Vector3(s * 0.2, 0.66, -0.66), STEEL, 0.075)
	if rank >= 2:
		# Hardened communications plant, then point masts at full strength.
		var plant := Vector3(s * 0.727, 0.655, 0.363)
		box(plant + Y * 0.105, Vector3(0.25, 0.2, 0.32), SHEET, 0.012)
		box(plant + Y * 0.212, Vector3(0.27, 0.022, 0.34), paint, 0.014)
		kit_cooler(plant + Vector3(0, 0.222, 0.06), Vector3(0.14, 0.07, 0.14))
		kit_ladder(plant + Vector3(s * 0.134, 0.01, -0.07), 0.23, out)
	if rank >= 3:
		var mast := Vector3(s * 0.706, 0.875, 0.25)
		for leg in [-1, 1]:
			bar(mast + Vector3(leg * 0.035, 0, -0.02), mast + Vector3(0, 0.36, 0), 0.009, STEEL)
		bar(mast + Z * 0.04, mast + Y * 0.36, 0.009, STEEL)
		aerial(mast + Y * 0.1, 0.42)
		for y in [0.2, 0.3]:
			box(mast + Vector3(0, y, 0.028), Vector3(0.05, 0.07, 0.016), PALE, 0.004)


func _vehicle_entrance() -> void:
	# Deep portal, sectional doors and a non-slip loading ramp.
	box(Vector3(0, 0.35, 0.643), Vector3(0.86, 0.45, 0.105), BLACK)
	for j in 7:
		box(Vector3(0, 0.15 + j * 0.052, 0.703), Vector3(0.763, 0.047, 0.03), SHEET.darkened(0.2 if j % 2 else 0.14))
	box(Vector3(0, 0.309, 0.72), Vector3(0.012, 0.37, 0.012), BLACK)
	for s in [-1, 1]:
		box(Vector3(s * 0.392, 0.33, 0.715), Vector3(0.034, 0.41, 0.05), STEEL)
		kit_window(Vector3(s * 0.19, 0.4, 0.722), 0.2, 0.034, 4, Z, TEAL)
		box(Vector3(s * 0.05, 0.25, 0.727), Vector3(0.014, 0.05, 0.014), ALLOY)
		box(Vector3(s * 0.36, 0.53, 0.76), Vector3(0.05, 0.022, 0.04), lens(WHITE_LIGHT))
	# Lintel with a narrow hazard band, then the concrete ramp and handrails.
	box(Vector3(0, 0.556, 0.705), Vector3(0.82, 0.05, 0.05), DECK)
	for i in 15:
		box(Vector3(i * 0.053 - 0.371, 0.556, 0.733), Vector3(0.024, 0.036, 0.006), BRASS, 0, Basis(Z, -0.45))
	var angle := Basis(X, 0.24)
	box(Vector3(0, 0.079, 0.925), Vector3(0.93, 0.07, 0.456), PRECAST, 0.01, angle)
	for i in 11:
		box(Vector3(0, 0.1525 - i * 0.0079, 0.768 + i * 0.033), Vector3(0.74, 0.007, 0.01), PLINTH, 0, angle)
	for s in [-1, 1]:
		box(Vector3(s * 0.4, 0.121, 0.93), Vector3(0.02, 0.01, 0.42), BRASS, 0, angle)
		box(Vector3(s * 0.45, 0.13, 0.93), Vector3(0.035, 0.05, 0.44), PLINTH, 0, angle)
		kit_rail(Vector3(s * 0.45, 0.185, 0.76), Vector3(s * 0.45, 0.09, 1.12), STEEL)
	# Painted canopy: standing seams and stencilled unit insignia.
	box(Vector3(0, 0.655, 0.412), Vector3(1.0, 0.075, 0.6), trim, 0.02)
	box(Vector3(0, 0.695, 0.412), Vector3(1.03, 0.022, 0.63), paint, 0.022)
	for i in 9:
		if i not in [3, 4, 5]:
			box(Vector3((i - 4) * 0.118, 0.711, 0.412), Vector3(0.008, 0.012, 0.6), paint.lightened(0.08))
	livery(Vector3(0, 0.713, 0.488), 1.25)


func _command_bridge() -> void:
	var bridge := Vector3(-0.094, 0.0, -0.212)
	box(bridge + Y * 0.735, Vector3(1.11, 0.17, 0.77), SHEET, 0.05)
	box(bridge + Y * 0.82, Vector3(1.145, 0.04, 0.805), PRECAST, 0.055)
	box(bridge + Y * 0.922, Vector3(1.09, 0.17, 0.765), GLASS, 0.055)
	for side in [-1, 1]:
		# Raked mullions and only a few occupied desks behind dark glazing.
		for i in 11:
			box(bridge + Vector3((i - 5) * 0.099, 0.922, side * 0.386), Vector3(0.011, 0.165, 0.02), DARK)
		for i in [1, 2, 6, 8]:
			box(bridge + Vector3((i - 4.5) * 0.099, 0.9, side * 0.384), Vector3(0.082, 0.075, 0.006), lens(TEAL if i % 3 else Color("b08a55")))
		for i in 7:
			box(bridge + Vector3(side * 0.549, 0.922, (i - 3) * 0.106), Vector3(0.02, 0.165, 0.011), DARK)
		for i in 2:
			box(bridge + Vector3(side * 0.547, 0.9, (i - 0.5) * 0.212 + 0.053), Vector3(0.006, 0.075, 0.09), lens(TEAL))
		box(bridge + Vector3(0, 0.957, side * 0.392), Vector3(1.05, 0.008, 0.016), DARK)
		# Maintenance walkway around the glazing.
		kit_rail(bridge + Vector3(-0.53, 0.84, side * 0.395), bridge + Vector3(0.53, 0.84, side * 0.395), STEEL, 0.06)
	box(bridge + Y * 1.03, Vector3(1.18, 0.045, 0.85), DARK, 0.055)
	box(bridge + Y * 1.07, Vector3(1.16, 0.06, 0.83), paint, 0.055)
	box(bridge + Y * 1.104, Vector3(1.175, 0.014, 0.845), PALE, 0.058)
	box(bridge + Y * 1.109, Vector3(1.09, 0.018, 0.76), MEMBRANE, 0.045)


func _command_roof() -> void:
	var roof := Vector3(-0.094, 1.118, -0.212)
	for s in [-1, 1]:
		var lamp := roof + Vector3(s * 0.52, 0, 0.34)
		drum(lamp + Y * 0.012, 0.017, 0.03, DARK, 8)
		drum(lamp + Y * 0.036, 0.012, 0.022, lens(BEACON), 8)
	kit_cooler(roof + Vector3(-0.38, 0, 0.17), Vector3(0.17, 0.085, 0.2))
	kit_cooler(roof + Vector3(-0.38, 0, -0.12), Vector3(0.17, 0.085, 0.2))
	# Duct runs from the coolers into the bridge riser.
	box(roof + Vector3(-0.2, 0.035, 0.17), Vector3(0.2, 0.045, 0.055), SHEET)
	box(roof + Vector3(-0.115, 0.035, 0.04), Vector3(0.055, 0.045, 0.3), SHEET)
	box(roof + Vector3(0.36, 0.03, 0.2), Vector3(0.16, 0.06, 0.12), PRECAST, 0.008)
	box(roof + Vector3(0.36, 0.064, 0.2), Vector3(0.13, 0.01, 0.09), DECK, 0.006)
	# White satellite domes and radio equipment beside the radar turntable.
	for i in 2:
		var dome := roof + Vector3(0.44, 0.0, -0.05 - i * 0.18)
		lathe(dome, [Vector2(0.05, 0), Vector2(0.055, 0.03), Vector2(0.06, 0.05), Vector2(0.052, 0.082),
			Vector2(0.031, 0.104), Vector2(0.006, 0.112)], [DECK, PALE, WHITE, WHITE, WHITE], 12)
	drum(Vector3(0.033, 1.135, -0.244), 0.2, 0.05, PRECAST, 20)
	drum(Vector3(0.033, 1.178, -0.244), 0.155, 0.05, DECK, 20)
	drum(Vector3(0.033, 1.21, -0.244), 0.13, 0.026, STEEL, 20)
	for i in 10:
		var spin := Basis(Y, i * TAU / 10)
		drum(Vector3(0.033, 1.164, -0.244) + spin.x * 0.177, 0.008, 0.012, STEEL, 6)
	aerial(Vector3(-0.732, 0.69, -0.54), 0.745)
	aerial(Vector3(-0.643, 0.69, -0.4), 0.442)
	# Cloth flag, pleated by the wind, on a tapered pole.
	tube(Vector3(0.769, 0.655, -0.208), Vector3(0.769, 1.411, -0.208), 0.012, ALLOY, 8, 0.007)
	var cloth := kit_coat(paint, FINISH_MATTE)
	var previous := Vector3(0.776, 1.285, -0.208)
	for i in 6:
		var next := Vector3(0.776 + (i + 1) * 0.049, 1.285 - i * 0.004, -0.208 + sin(i * 1.5 + 0.8) * 0.017)
		bar(previous, next, 0.19, kit_coat(WHITE, FINISH_MATTE) if i == 1 else cloth, 0.006)
		previous = next


func radar() -> void:
	# Ribbed concave reflector, yoke, counterweight and receiver at the focus.
	drum(Vector3(0, 0.03, 0), 0.075, 0.08, DECK, 14)
	for s in [-1, 1]:
		bar(Vector3(s * 0.066, 0.03, 0), Vector3(s * 0.066, 0.18, 0), 0.026, STEEL, 0.05)
	tube(Vector3(-0.08, 0.155, 0), Vector3(0.08, 0.155, 0), 0.02, DARK, 8)
	var center := Vector3(0, 0.155, 0)
	var tilt := Basis(X, 0.99)
	lathe(center, [Vector2(0.056, -0.068), Vector2(0.15, -0.035), Vector2(0.235, 0.012),
		Vector2(0.286, 0.056), Vector2(0.279, 0.061), Vector2(0.225, 0.021), Vector2(0.14, -0.021),
		Vector2(0.029, -0.04)], [SHEET, SHEET, SHEET, STEEL, PALE, PALE, PALE], 24, tilt)
	for i in 12:
		var spoke := Basis(Y, i * TAU / 12).x
		bar(center + tilt * (spoke * 0.07 - Y * 0.066), center + tilt * (spoke * 0.277 + Y * 0.038), 0.009, STEEL)
	box(center - tilt.y * 0.1, Vector3(0.085, 0.06, 0.07), DECK, 0.01, tilt)
	var receiver := center + tilt.y * 0.212
	for i in 3:
		var a := i * TAU / 3
		tube(center + tilt * Vector3(cos(a) * 0.248, 0.044, sin(a) * 0.248), receiver, 0.0065, STEEL, 5)
	tube(receiver - tilt.y * 0.02, receiver + tilt.y * 0.034, 0.022, DARK, 8, 0.015)


func power() -> void:
	pad(1.243, 1.113)
	box(Vector3(0, 0.165, -0.025), Vector3(1.1, 0.1, 0.84), PLINTH, 0.02)
	box(Vector3(0, 0.225, -0.105), Vector3(1.07, 0.06, 0.6), PRECAST, 0.02)
	for s in [-1, 1]:
		_cooling_tower(Vector3(s * 0.269, 0.215, -0.105))
		# Lagged feed pipe, flanges and an isolation valve wheel.
		var pipe := Vector3(s * 0.462, 0.36, 0.267)
		tube(pipe - Z * 0.22, pipe, 0.033, PIPE, 10)
		tube(pipe, pipe - Y * 0.21, 0.033, PIPE, 10)
		drum(pipe, 0.036, 0.066, PIPE, 10)
		for y in [0.08, 0.16]:
			drum(pipe - Y * y, 0.043, 0.012, STEEL, 10)
		tube(pipe + Z * 0.03 - Y * 0.12, pipe + Z * 0.064 - Y * 0.12, 0.007, STEEL, 6)
		tube(pipe + Z * 0.06 - Y * 0.12, pipe + Z * 0.067 - Y * 0.12, 0.022, BRASS, 10)
	_turbine_hall()
	_switchyard()


func _cooling_tower(base: Vector3) -> void:
	# A hyperbolic concrete shell on raking legs, with a dark throat for the fan.
	lathe(base, [Vector2(0.236, 0.02), Vector2(0.236, 0.075)], [BLACK], 20)
	for i in 14:
		var here := Basis(Y, i * TAU / 14).x
		var next := Basis(Y, (i + 0.5) * TAU / 14).x
		bar(base + here * 0.264 + Y * 0.012, base + next * 0.25 + Y * 0.085, 0.013, PRECAST)
	lathe(base, [Vector2(0.257, 0.078), Vector2(0.244, 0.155), Vector2(0.221, 0.26), Vector2(0.199, 0.37),
		Vector2(0.183, 0.48), Vector2(0.177, 0.57), Vector2(0.183, 0.655), Vector2(0.197, 0.74),
		Vector2(0.206, 0.782), Vector2(0.206, 0.802), Vector2(0.184, 0.802), Vector2(0.169, 0.74), Vector2(0.162, 0.7)],
		[PRECAST, PRECAST, PRECAST, PRECAST, PRECAST, PRECAST, kit_coat(paint, FINISH_MATTE), kit_coat(paint, FINISH_MATTE),
			PRECAST, PRECAST, DARK, BLACK], 24)
	drum(base + Y * 0.708, 0.158, 0.012, DARK, 20)
	drum(base + Y * 0.739, 0.122, 0.006, BLACK, 20)
	for i in 4:
		var spoke := Basis(Y, i * PI / 4)
		box(base + Y * 0.757, Vector3(0.33, 0.01, 0.014), STEEL, 0, spoke)
	for h in [0.262, 0.482]:
		drum(base + Y * h, 0.224 if h < 0.3 else 0.186, 0.01, PRECAST.darkened(0.16), 24)
	# Low, regular inspection lights replace a glowing throat.
	for i in 4:
		var spin := Basis(Y, i * PI / 2 + 0.4)
		box(base + spin.x * 0.209 + Y * 0.792, Vector3(0.01, 0.014, 0.014), lens(BEACON), 0, spin)
	kit_ladder(base + Vector3(0, 0.1, 0.262), 0.17)


func _turbine_hall() -> void:
	box(Vector3(0, 0.275, 0.291), Vector3(0.67, 0.27, 0.35), SHEET, 0.012)
	box(Vector3(0, 0.398, 0.291), Vector3(0.69, 0.034, 0.37), paint, 0.014)
	box(Vector3(0, 0.42, 0.291), Vector3(0.65, 0.016, 0.33), MEMBRANE, 0.01)
	# Ridge ventilator over the generator floor.
	box(Vector3(0, 0.445, 0.291), Vector3(0.52, 0.05, 0.11), DECK)
	box(Vector3(0, 0.476, 0.291), Vector3(0.55, 0.014, 0.15), SHEET, 0.004)
	for i in 5:
		drum(Vector3((i - 2) * 0.1, 0.488, 0.291), 0.03, 0.016, STEEL, 10)
	kit_window(Vector3(0.07, 0.335, 0.468), 0.4, 0.06, 8)
	for i in 3:
		box(Vector3(0.126 * (i - 1) + 0.07, 0.228, 0.475), Vector3(0.09, 0.1, 0.03), DECK, 0.006)
		box(Vector3(0.126 * (i - 1) + 0.07, 0.25, 0.493), Vector3(0.05, 0.014, 0.008),
			lens(Color("7fbf7a")) if rank > i else BLACK)
		for j in 3:
			box(Vector3(0.126 * (i - 1) + 0.07, 0.196 + j * 0.012, 0.492), Vector3(0.06, 0.005, 0.006), BLACK)
	kit_door(Vector3(-0.23, 0.14, 0.47))


func _switchyard() -> void:
	# Oil-cooled transformers gain bushings and line masts with each upgrade.
	for i in rank:
		var at := Vector3(-0.35 + i * 0.35, 0.21, -0.455)
		box(at + Y * 0.07, Vector3(0.17, 0.13, 0.1), DECK.lightened(0.08), 0.01)
		for j in 6:
			box(at + Vector3((j - 2.5) * 0.026, 0.07, -0.062), Vector3(0.007, 0.11, 0.03), STEEL)
		for j in 3:
			var insulator := at + Vector3((j - 1) * 0.05, 0.135, 0)
			lathe(insulator, [Vector2(0.012, 0), Vector2(0.015, 0.012), Vector2(0.008, 0.024),
				Vector2(0.013, 0.036), Vector2(0.006, 0.055)], [RUST], 8)
	if rank > 1:
		for side in [-1, 1]:
			var foot := Vector3(0.5 * side, 0.2, -0.36)
			var peak := foot + Y * (0.36 + 0.09 * rank)
			for leg in [-1, 1]:
				bar(foot + Z * leg * 0.045, peak, 0.012, STEEL)
			for i in 3:
				bar(foot.lerp(peak, 0.2 + i * 0.2) - Z * 0.03 * (1 - i * 0.25), foot.lerp(peak, 0.32 + i * 0.2) + Z * 0.02, 0.007, STEEL)
			bar(peak - Z * 0.08, peak + Z * 0.08, 0.013, STEEL)
			drum(peak + Y * 0.012, 0.009, 0.018, lens(BEACON), 6)


func turbine() -> void:
	for i in 7:
		var spin := Basis(Y, i * TAU / 7)
		box(spin * Vector3(0.079, 0, 0), Vector3(0.122, 0.008, 0.04), ALLOY, 0.004, spin * Basis(X, 0.42))
	drum(Y * 0.012, 0.036, 0.04, DECK, 12, 0.03)
	drum(Y * 0.036, 0.018, 0.014, STEEL, 8)


func refinery() -> void:
	pad(1.417, 1.287)
	# Loading bay, flued smelter and a cross-braced ore gantry.
	box(Vector3(0.052, 0.2, -0.031), Vector3(1.22, 0.19, 1.038), PLINTH, 0.02)
	box(Vector3(0.052, 0.3, -0.031), Vector3(1.24, 0.026, 1.058), PRECAST, 0.02)
	_smelter()
	_tap_bay()
	_flues()
	_ore_gantry()
	_process_plant()


func _smelter() -> void:
	# Steel-framed furnace hall: ribbed walls, bracing columns, painted eaves.
	var hall := Vector3(0.227, 0.459, 0.015)
	box(hall, Vector3(0.71, 0.3, 0.7), SHEET, 0.01)
	for i in 5:
		for s in [-1, 1]:
			box(hall + Vector3(s * 0.36, -0.005, (i - 2) * 0.165), Vector3(0.022, 0.3, 0.026), RUST if i % 2 else STEEL)
	kit_window(hall + Vector3(0.362, 0.07, 0.08), 0.13, 0.05, 3, X)
	kit_window(hall + Vector3(0.362, 0.07, -0.085), 0.13, 0.05, 3, X, Color("a8793f"))
	box(hall + Y * 0.142, Vector3(0.74, 0.045, 0.73), paint, 0.014)
	box(hall + Y * 0.168, Vector3(0.7, 0.014, 0.69), MEMBRANE, 0.01)
	# Monitor roof lets heat escape above the ladle crane.
	var ridge := hall + Vector3(0.065, 0.2, 0.02)
	box(ridge, Vector3(0.3, 0.07, 0.56), DECK)
	for s in [-1, 1]:
		for i in 9:
			box(ridge + Vector3(s * 0.152, 0, (i - 4) * 0.06), Vector3(0.012, 0.06, 0.012), STEEL)
		box(ridge + Vector3(s * 0.088, 0.048, 0), Vector3(0.2, 0.014, 0.6), SHEET, 0, Basis(Z, -s * 0.2))
	kit_rail(hall + Vector3(-0.33, 0.176, 0.33), hall + Vector3(0.34, 0.176, 0.33))
	kit_rail(hall + Vector3(-0.33, 0.176, -0.2), hall + Vector3(-0.33, 0.176, 0.33))
	for i in 3:
		var seam := hall + Vector3(-0.28, 0.2, 0.2 - i * 0.12)
		tube(seam, seam + X * 0.2, 0.017, PIPE, 8)
		drum(seam, 0.022, 0.05, STEEL, 8)


func _tap_bay() -> void:
	# Refractory mouth behind a guarded casting door.
	var door := Vector3(0.183, 0.298, 0.446)
	box(door + Y * 0.03, Vector3(0.612, 0.35, 0.151), DECK, 0.012)
	box(door + Z * 0.072, Vector3(0.45, 0.23, 0.02), BLACK)
	box(door + Vector3(0, -0.045, 0.083), Vector3(0.4, 0.09, 0.008), lens(EMBER))
	box(door + Vector3(0, 0.025, 0.083), Vector3(0.4, 0.05, 0.006), lens(Color("8a3216")))
	for j in 10:
		box(door + Vector3((j - 4.5) * 0.045, -0.005, 0.094), Vector3(0.01, 0.21, 0.01), DARK)
	for y in [-0.105, 0.02, 0.105]:
		box(door + Vector3(0, y, 0.096), Vector3(0.45, 0.012, 0.014), STEEL)
	box(door + Vector3(0, 0.2, 0.11), Vector3(0.65, 0.02, 0.17), trim, 0, Basis(X, 0.2))
	for i in 12:
		box(Vector3(-0.081 + i * 0.048, 0.448, 0.528), Vector3(0.022, 0.026, 0.008), BRASS, 0, Basis(Z, -0.45))
	box(Vector3(0.183, 0.14, 0.575), Vector3(0.42, 0.03, 0.09), RUST, 0.006)


func _flues() -> void:
	# Brick-lined steel chimneys, stiffeners, caged ladders and warning lights.
	for i in 2:
		var base := Vector3(-0.052 + i * 0.323, 0.329, -0.38)
		var h := 0.81 - i * 0.213 + 0.04 * rank
		drum(base + Y * 0.05, 0.13, 0.12, PRECAST, 16)
		drum(base + Y * h * 0.5, 0.105, h, SHEET.darkened(0.14), 18, 0.079)
		for j in 5:
			var y := h * (0.24 + j * 0.16)
			drum(base + Y * y, lerpf(0.105, 0.079, y / h) + 0.006, 0.012, STEEL, 18)
		drum(base + Y * (h - 0.035), 0.0835, 0.085, kit_coat(RUST.darkened(0.45), FINISH_MATTE), 18)
		drum(base + Y * (h + 0.005), 0.088, 0.016, STEEL, 18)
		drum(base + Y * (h + 0.0135), 0.066, 0.004, BLACK, 18)
		kit_ladder(base + Vector3(0, 0.12, 0.112), h * 0.72)
		for s in [-1, 1]:
			drum(base + Vector3(s * 0.087, h - 0.09, 0), 0.008, 0.016, lens(BEACON), 6)
	# Gas main with expansion bends links both flues.
	tube(Vector3(-0.052, 0.62, -0.38), Vector3(0.271, 0.62, -0.38), 0.042, SHEET, 12)


func _ore_gantry() -> void:
	# A lattice tower carries the slewing crane above its receiving hopper.
	var foot := Vector3(-0.389, 0.312, 0.048)
	for s in [-1, 1]:
		for dx in [-0.098, 0.098]:
			bar(foot + Vector3(dx, 0, s * 0.106), foot + Vector3(dx, 0.5, s * 0.106), 0.022, BRASS)
			box(foot + Vector3(dx, 0.008, s * 0.106), Vector3(0.05, 0.016, 0.05), STEEL)
		for i in 3:
			var y := i * 0.165
			bar(foot + Vector3(-0.098, y, s * 0.106), foot + Vector3(0.098, y + 0.16, s * 0.106), 0.011, BRASS)
			bar(foot + Vector3(0.098, y, s * 0.106), foot + Vector3(-0.098, y + 0.16, s * 0.106), 0.011, BRASS)
			bar(foot + Vector3(s * 0.098, y, -0.106), foot + Vector3(s * 0.098, y + 0.16, 0.106), 0.011, BRASS)
			bar(foot + Vector3(-0.098, y + 0.163, s * 0.106), foot + Vector3(0.098, y + 0.163, s * 0.106), 0.011, BRASS)
	box(foot + Y * 0.498, Vector3(0.27, 0.014, 0.28), DECK)
	kit_ladder(foot + Vector3(-0.114, 0, 0), 0.49, -X)
	drum(Vector3(-0.389, 0.828, 0.048), 0.115, 0.05, STEEL, 18)
	drum(Vector3(-0.389, 0.85, 0.048), 0.095, 0.02, DARK, 18)
	# Receiving hopper with a tilted ore conveyor into the hall.
	var bin := Vector3(-0.42, 0.312, 0.36)
	for s in [-1, 1]:
		box(bin + Vector3(s * 0.105, 0.075, 0), Vector3(0.012, 0.15, 0.19), RUST, 0, Basis(Z, -s * 0.22))
		box(bin + Vector3(0, 0.075, s * 0.095), Vector3(0.22, 0.15, 0.012), RUST, 0, Basis(X, s * 0.18))
	box(bin + Y * 0.08, Vector3(0.18, 0.05, 0.16), kit_coat(Color("7b5a33"), FINISH_MATTE), 0.02)
	for i in 7:
		var lump := bin + Vector3(sin(i * 2.4) * 0.06, 0.108, cos(i * 3.7) * 0.052)
		box(lump, Vector3(0.05, 0.04, 0.045), kit_coat(Color("a87a35"), FINISH_MATTE), 0.012, Basis(Y, i * 1.1) * Basis(X, 0.5))
	var belt := bin + Vector3(0.09, 0.04, -0.03)
	bar(belt, Vector3(-0.12, 0.56, 0.2), 0.03, DECK, 0.09)
	bar(belt + Y * 0.02, Vector3(-0.12, 0.58, 0.2), 0.008, RUBBER, 0.07)


func _process_plant() -> void:
	for i in 3:
		var p := Vector3(0.628, 0.3, i * 0.15 - 0.084)
		tube(p, p + Y * 0.24, 0.024, PIPE, 10)
		drum(p + Y * 0.05, 0.032, 0.012, STEEL, 10)
		tube(p + Y * 0.24, p + Vector3(-0.08, 0.24, 0), 0.024, PIPE, 10)
	tube(Vector3(0.628, 0.35, -0.13), Vector3(0.628, 0.35, 0.27), 0.017, RUST, 8)
	grate(Vector3(-0.448, 0.32, -0.321), 0.2, 0.18, 4)
	kit_rail(Vector3(-0.54, 0.312, -0.53), Vector3(-0.2, 0.312, -0.53))
	kit_rail(Vector3(-0.54, 0.312, -0.53), Vector3(-0.54, 0.312, 0.2))
	# Each tier adds a banded pressure vessel in the clear front corner.
	if rank > 1:
		for i in rank - 1:
			var tank := Vector3(-0.585 + 0.17 * i, 0.12, 0.555)
			lathe(tank, [Vector2(0.066, 0), Vector2(0.066, 0.27), Vector2(0.054, 0.3), Vector2(0.024, 0.32)],
				[PALE], 16)
			for y in [0.06, 0.23]:
				drum(tank + Y * y, 0.069, 0.01, STEEL, 16)
			drum(tank + Y * 0.15, 0.0675, 0.035, paint, 16)
			tube(tank + Y * 0.3, tank + Y * 0.35, 0.01, STEEL, 6)


func crane() -> void:
	# Slewing machinery deck, cab, lattice jib, stays, hook block and grab.
	box(Vector3(0.007, 0.022, 0), Vector3(0.25, 0.036, 0.24), DECK, 0.012)
	box(Vector3(0.173, 0.09, 0), Vector3(0.18, 0.1, 0.19), DARK, 0.012)
	for i in 4:
		box(Vector3(0.265, 0.06 + i * 0.02, 0), Vector3(0.008, 0.008, 0.15), STEEL)
	box(Vector3(0.02, 0.1, 0), Vector3(0.14, 0.12, 0.17), BRASS, 0.01)
	var cab := Vector3(-0.09, 0.09, 0.105)
	box(cab, Vector3(0.1, 0.12, 0.08), BRASS, 0.008)
	box(cab + Vector3(-0.008, 0.02, 0.003), Vector3(0.094, 0.06, 0.082), GLASS)
	box(cab + Y * 0.065, Vector3(0.115, 0.01, 0.095), DARK)
	for s in [-1, 1]:
		var low := Vector3(0, 0.12, s * 0.045)
		bar(low + X * 0.05, low - X * 0.67, 0.016, BRASS)
		for i in 9:
			var x := -0.025 - i * 0.07
			bar(low + X * x, Vector3(x - 0.035, 0.195, 0), 0.008, BRASS)
			bar(Vector3(x - 0.035, 0.195, 0), low + X * (x - 0.07), 0.008, BRASS)
		bar(Vector3(0.07, 0.15, s * 0.05), Vector3(0.005, 0.33, 0), 0.016, BRASS)
	for i in 9:
		var x := -0.06 - i * 0.07
		bar(Vector3(x, 0.12, -0.045), Vector3(x, 0.12, 0.045), 0.008, BRASS)
	bar(Vector3(0.02, 0.195, 0), Vector3(-0.63, 0.195, 0), 0.015, BRASS)
	tube(Vector3(0.005, 0.324, 0), Vector3(-0.613, 0.2, 0), 0.005, DARK, 6)
	tube(Vector3(0.005, 0.324, 0), Vector3(-0.33, 0.2, 0), 0.005, DARK, 6)
	tube(Vector3(0.005, 0.324, 0), Vector3(0.23, 0.14, 0), 0.006, DARK, 6)
	box(Vector3(-0.586, 0.105, 0), Vector3(0.075, 0.03, 0.08), DECK, 0.006)
	for s in [-1, 1]:
		tube(Vector3(-0.586, 0.1, s * 0.014), Vector3(-0.586, -0.17, s * 0.014), 0.004, DARK, 5)
		box(Vector3(-0.586 + s * 0.022, -0.225, 0), Vector3(0.045, 0.075, 0.075), STEEL, 0.008, Basis(Z, s * 0.4))
	box(Vector3(-0.586, -0.178, 0), Vector3(0.045, 0.04, 0.05), BRASS, 0.008)
