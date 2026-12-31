extends "res://client/models/forge.gd"
## Infrastructure silhouettes. Positive Z faces the front loading apron.


func headquarters() -> void:
	pad(2.00, 1.78)
	# A low armored hangar with two projecting service blocks and a split ramp.
	box(Vector3(0, 0.33, -0.04), Vector3(1.72, 0.45, 1.38), DECK, 0.16, Basis.IDENTITY, 0.073)
	box(Vector3(0, 0.565, -0.04), Vector3(1.64, 0.14, 1.29), DARK, 0.1)
	box(Vector3(0, 0.648, -0.04), Vector3(1.59, 0.076, 1.23), ALLOY, 0.091)
	for side in [-1, 1]:
		var s := float(side)
		# Two-story armored buttresses wrap the structural frame.
		for z in [-0.43, 0.36]:
			var pos := Vector3(s * 0.733, 0.373, z)
			box(pos, Vector3(0.38, 0.523, 0.56), trim, 0.063, Basis.IDENTITY, 0.054)
			box(pos + Y * 0.26, Vector3(0.31, 0.09, 0.48), paint, 0.04)
			box(pos + Vector3(s * 0.183, -0.045, 0), Vector3(0.036, 0.32, 0.30), ALLOY, 0.018)
			for j in 3:
				box(pos + Vector3(s * 0.206, -0.12 + j * 0.077, 0), Vector3(0.018, 0.038, 0.224), DARK)
			grate(pos + Y * 0.306, 0.196, 0.267, 5)
		var shoulder := Vector3(s * 0.513, 0.366, 0.548)
		box(shoulder, Vector3(0.22, 0.535, 0.445), PALE, 0.042, Basis.IDENTITY, 0.038)
		box(shoulder + Vector3(0, 0.011, 0.193), Vector3(0.164, 0.399, 0.09), paint, 0.026)
		box(shoulder + Vector3(0, 0.095, 0.244), Vector3(0.103, 0.058, 0.018), lens(WHITE_LIGHT))
		for j in 3:
			box(shoulder + Vector3(0, -0.173 + j * 0.048, 0.243), Vector3(0.142, 0.024, 0.018), DARK)
	box(Vector3(0, 0.34, 0.643), Vector3(0.896, 0.487, 0.105), BLACK, 0.027)
	for j in 5:
		box(Vector3(0, 0.17 + j * 0.069, 0.703), Vector3(0.763, 0.054, 0.035), STEEL if j % 2 else DECK)
	box(Vector3(0, 0.309, 0.723), Vector3(0.026, 0.35, 0.013), BLACK)
	for s in [-1, 1]:
		box(Vector3(s * 0.304, 0.327, 0.73), Vector3(0.033, 0.309, 0.028), DARK)
		box(Vector3(s * 0.167, 0.405, 0.726), Vector3(0.212, 0.056, 0.014), BLACK)
		box(Vector3(s * 0.167, 0.405, 0.735), Vector3(0.161, 0.026, 0.011), lens(TEAL))
		box(Vector3(s * 0.086, 0.242, 0.729), Vector3(0.084, 0.054, 0.015), BRASS)
		box(Vector3(s * 0.086, 0.242, 0.738), Vector3(0.054, 0.024, 0.01), DARK)
		# Side service trenches and the hydraulic lines beneath the bridge.
		box(Vector3(s * 0.822, 0.322, -0.037), Vector3(0.035, 0.292, 0.207), RUBBER)
		for dz in [-0.064, 0.064]:
			tube(Vector3(s * 0.856, 0.15, dz - 0.037), Vector3(s * 0.856, 0.558, dz - 0.037), 0.022, BRASS, 6)
		for i in 2:
			var rail := Vector3(s * (0.705 - i * 0.076), 0.695, -0.036)
			tube(rail - Z * 0.186, rail + Z * 0.186, 0.024, STEEL if i else BRASS, 6)
		for i in 3:
			var pillar := Vector3(s * 0.419, 0.172 - i * 0.039, 0.78 + i * 0.165)
			bar(pillar, pillar + Y * 0.088, 0.019, DARK)
		bar(Vector3(s * 0.419, 0.261, 0.765), Vector3(s * 0.419, 0.178, 1.126), 0.025, BRASS)
	box(Vector3(0, 0.549, 0.71), Vector3(0.79, 0.063, 0.035), BRASS)
	for i in 7:
		box(Vector3(i * 0.108 - 0.327, 0.55, 0.73), Vector3(0.045, 0.065, 0.012), DARK, 0, Basis(Z, -0.38))
	var angle := Basis(X, 0.24)
	box(Vector3(0, 0.079, 0.925), Vector3(0.93, 0.07, 0.456), DECK, 0.042, angle)
	for i in 6:
		box(Vector3(0, 0.152 - i * 0.015, 0.774 + i * 0.062), Vector3(0.72, 0.016, 0.026), ALLOY, 0, angle)
	for s in [-1, 1]:
		box(Vector3(s * 0.407, 0.12, 0.93), Vector3(0.046, 0.019, 0.417), BRASS, 0, angle)
	# Blue flight strip with white unit insignia on the canopy.
	box(Vector3(0, 0.658, 0.412), Vector3(1.04, 0.111, 0.631), paint, 0.062)
	for s in [-1, 1]:
		box(Vector3(s * 0.386, 0.718, 0.441), Vector3(0.044, 0.013, 0.512), PALE)
	livery(Vector3(0, 0.723, 0.488), 1.52)
	# The bridge windows continue around the corners onto the side walls.
	var bridge := Vector3(-0.094, 0.0, -0.212)
	box(bridge + Y * 0.733, Vector3(1.13, 0.153, 0.79), trim, 0.123, Basis.IDENTITY, 0.045)
	box(bridge + Y * 0.812, Vector3(1.145, 0.086, 0.805), PALE, 0.1)
	box(bridge + Y * 0.928, Vector3(1.125, 0.175, 0.8), GLASS, 0.069)
	for side in [-1, 1]:
		for i in 5:
			box(bridge + Vector3((i - 2) * 0.172, 0.913, side * 0.402),
				Vector3(0.151, 0.099, 0.015), TEAL if i % 3 else Color("236687"))
			box(bridge + Vector3((i - 2) * 0.172, 0.883, side * 0.413),
				Vector3(0.151, 0.024, 0.011), lens(CYAN))
		for i in 3:
			box(bridge + Vector3(side * 0.565, 0.912, (i - 1) * 0.204), Vector3(0.016, 0.096, 0.178), lens(TEAL))
	box(bridge + Y * 1.043, Vector3(1.177, 0.097, 0.839), paint, 0.079)
	box(bridge + Y * 1.099, Vector3(0.971, 0.057, 0.646), DECK, 0.082)
	box(bridge + Y * 1.127, Vector3(0.913, 0.019, 0.579), ALLOY, 0.066)
	for s in [-1, 1]:
		box(bridge + Vector3(s * 0.508, 1.096, -0.042), Vector3(0.058, 0.022, 0.54), PALE, 0.018)
		drum(bridge + Vector3(s * 0.469, 1.108, 0.309), 0.038, 0.033, DARK, 8)
		drum(bridge + Vector3(s * 0.469, 1.138, 0.309), 0.024, 0.05, lens(BEACON), 8)
	box(bridge + Vector3(-0.049, 1.14, 0.009), Vector3(0.017, 0.007, 0.486), STEEL)
	box(bridge + Vector3(0.11, 1.14, 0.212), Vector3(0.243, 0.012, 0.035), BRASS)
	grate(bridge + Vector3(-0.267, 1.145, 0.026), 0.248, 0.39, 5)
	drum(Vector3(0.033, 1.149, -0.244), 0.212, 0.086, DARK, 16)
	drum(Vector3(0.033, 1.198, -0.244), 0.176, 0.06, BRASS, 16)
	aerial(Vector3(-0.732, 0.69, -0.54), 0.745)
	aerial(Vector3(-0.643, 0.69, -0.4), 0.442)
	# A cut-steel signal flag with a pale vertical flash.
	tube(Vector3(0.769, 0.655, -0.208), Vector3(0.769, 1.411, -0.208), 0.018, ALLOY)
	box(Vector3(0.942, 1.267, -0.207), Vector3(0.343, 0.212, 0.026), paint)
	box(Vector3(0.885, 1.267, -0.207), Vector3(0.06, 0.212, 0.032), WHITE)
	if rank >= 2:
		for s in [-1, 1]:
			box(Vector3(s * 0.727, 0.78, 0.363), Vector3(0.267, 0.19, 0.335), trim, 0.04)
			grate(Vector3(s * 0.727, 0.878, 0.36), 0.17, 0.24, 3)
	if rank >= 3:
		for s in [-1, 1]:
			aerial(Vector3(s * 0.706, 0.795, 0.343), 0.47)


func radar() -> void:
	# Concave reflector, rim, truss legs and a separate receiver at the focus.
	drum(Vector3(0, 0.063, 0), 0.086, 0.166, DECK, 10)
	var center := Vector3(0, 0.155, 0)
	var tilt := Basis(X, 0.99)
	lathe(center, [Vector2(0.066, -0.078), Vector2(0.244, -0.013),
		Vector2(0.285, 0.055), Vector2(0.261, 0.064), Vector2(0.164, 0.006),
		Vector2(0.029, -0.029)], [DECK, STEEL, WHITE, PALE, ALLOY, DARK], 16, tilt)
	var receiver := center + tilt.y * 0.212
	for i in 3:
		var a := i * TAU / 3
		tube(center + tilt * Vector3(cos(a) * 0.248, 0.044, sin(a) * 0.248), receiver, 0.011, STEEL, 5)
	tube(receiver, receiver + tilt.y * 0.044, 0.037, BRASS, 8)


func power() -> void:
	pad(1.243, 1.113)
	box(Vector3(0, 0.23, -0.025), Vector3(1.112, 0.249, 0.848), trim, 0.073, Basis.IDENTITY, 0.036)
	for s in [-1, 1]:
		var base := Vector3(s * 0.269, 0.215, -0.105)
		# Paired cooling towers with a pinched chimney and recessed hot core.
		lathe(base, [Vector2(0.272, 0), Vector2(0.259, 0.163), Vector2(0.242, 0.207),
			Vector2(0.183, 0.427), Vector2(0.17, 0.561), Vector2(0.184, 0.657),
			Vector2(0.211, 0.747), Vector2(0.225, 0.753), Vector2(0.221, 0.799),
			Vector2(0.191, 0.81), Vector2(0.159, 0.756), Vector2(0.154, 0.702)],
			[DARK, paint, STEEL, ALLOY, PALE, paint, trim, paint, PALE, DECK, BLACK, lens(TEAL)], 16)
		drum(base + Y * 0.729, 0.141, 0.013, lens(TEAL), 16)
		drum(base + Y * 0.743, 0.115, 0.009, lens(CYAN), 16)
		for h in [0.443, 0.581, 0.656]:
			drum(base + Y * h, 0.188 if h != 0.581 else 0.177, 0.021, paint if h == 0.656 else DECK, 16)
		# Six armored collars and six thin warning ribs on the tower rims.
		for j in 6:
			var rib := Basis(Y, j * TAU / 6)
			box(base + rib * Vector3(0.205, 0.797, 0), Vector3(0.061, 0.045, 0.032), DARK, 0, rib)
			bar(base + rib * Vector3(0.191, 0.43, 0), base + rib * Vector3(0.167, 0.572, 0), 0.022, STEEL)
		drum(base + Y * 0.166, 0.258, 0.027, BRASS, 16)
		for j in range(-2, 3):
			var clip := base + Vector3(j * 0.05, 0.105, 0.239)
			box(clip, Vector3(0.018, 0.133, 0.025), ALLOY)
		for i in 10:
			var a := i * TAU / 10
			var radial := Vector3(cos(a), 0, sin(a))
			tube(base + radial * 0.242 + Y * 0.212, base + radial * 0.184 + Y * 0.43, 0.013, DECK, 5)
		var pipe := Vector3(s * 0.449, 0.39, 0.267)
		tube(pipe - Z * 0.25, pipe, 0.048, BRASS)
		tube(pipe, pipe - Y * 0.243, 0.048, OCHRE)
		drum(pipe - Y * 0.14, 0.059, 0.035, DECK)
	box(Vector3(0, 0.269, 0.291), Vector3(0.691, 0.304, 0.373), PALE, 0.039)
	box(Vector3(0, 0.31, 0.466), Vector3(0.54, 0.191, 0.087), paint, 0.027)
	grate(Vector3(0, 0.429, 0.309), 0.487, 0.212, 8)
	for i in 3:
		box(Vector3(0.126 * (i - 1), 0.302, 0.516), Vector3(0.077, 0.068, 0.031),
			lens(CYAN) if rank > i else DARK)
	if rank > 1:
		for side in [-1, 1]:
			aerial(Vector3(0.45 * side, 0.319, 0.372), 0.278 + 0.087 * rank)


func turbine() -> void:
	for i in 5:
		var spin := Basis(Y, i * TAU / 5)
		box(spin * Vector3(0.079, 0, 0), Vector3(0.115, 0.018, 0.049), DECK, 0.009, spin * Basis(X, 0.47))
	drum(Y * 0.017, 0.051, 0.054, ALLOY, 10, 0.039)
	drum(Y * 0.046, 0.031, 0.024, BRASS, 8)


func refinery() -> void:
	pad(1.417, 1.287)
	# Loading bay, flued smelter and a cross-braced ore gantry.
	box(Vector3(0.052, 0.24, -0.031), Vector3(1.22, 0.279, 1.038), DECK, 0.091)
	box(Vector3(0.227, 0.459, 0.015), Vector3(0.738, 0.313, 0.733), paint, 0.07)
	box(Vector3(0.227, 0.618, 0.015), Vector3(0.675, 0.058, 0.662), PALE, 0.05)
	grate(Vector3(0.324, 0.653, 0.038), 0.327, 0.371, 6)
	for i in 3:
		var seam := Vector3(0.105, 0.666, 0.153 - i * 0.11)
		tube(seam, seam + X * 0.103, 0.02, BRASS, 6)
		tube(seam, seam - Z * 0.157, 0.02, STEEL, 6)
	grate(Vector3(-0.448, 0.386, -0.321), 0.231, 0.192, 5)
	for i in 2:
		var base := Vector3(-0.052 + i * 0.323, 0.329, -0.38)
		var h := 0.81 - i * 0.213 + 0.04 * rank
		drum(base + Y * h * 0.5, 0.123, h, STEEL, 12, 0.088)
		for dy in [0.18, h - 0.194, h - 0.049]:
			drum(base + Y * dy, 0.116, 0.067, OCHRE if dy < 0.3 else BRASS, 12)
		drum(base + Y * h, 0.078, 0.017, BLACK, 12)
	for i in 3:
		var p := Vector3(0.583, 0.24, i * 0.164 - 0.084)
		tube(p, p + Y * 0.319, 0.045, ALLOY)
		tube(p + Y * 0.319, p + Vector3(-0.151, 0.319, 0), 0.045, BRASS)
	var door := Vector3(0.183, 0.298, 0.446)
	box(door, Vector3(0.612, 0.393, 0.151), DARK, 0.028)
	box(door + Z * 0.078, Vector3(0.473, 0.256, 0.042), BLACK)
	box(door + Z * 0.101, Vector3(0.372, 0.185, 0.013), lens(Color("ff7c22")))
	for j in 4:
		box(door + Vector3((j - 1.5) * 0.105, 0, 0.112), Vector3(0.024, 0.201, 0.018), DARK)
	for i in 6:
		var sill := Vector3(-0.084 + i * 0.106, 0.47, 0.53)
		box(sill, Vector3(0.099, 0.039, 0.032), DARK if i % 2 else BRASS, 0, Basis(Z, 0.06))
	for s in [-1, 1]:
		var tower := Vector3(-0.389, 0.369, 0.048 + s * 0.106)
		for dx in [-0.098, 0.098]:
			bar(tower + X * dx, tower + X * dx + Y * 0.47, 0.035, BRASS)
		bar(tower - X * 0.098, tower + X * 0.098 + Y * 0.456, 0.028, OCHRE)
		bar(tower + X * 0.098, tower - X * 0.098 + Y * 0.456, 0.028, BRASS)
	drum(Vector3(-0.389, 0.826, 0.048), 0.176, 0.067, DARK)
	if rank > 1:
		for i in rank - 1:
			drum(Vector3(-0.55 + 0.184 * i, 0.249, 0.443), 0.084, 0.274, BRASS)


func crane() -> void:
	box(Vector3(0.007, 0.054, 0), Vector3(0.281, 0.133, 0.271), BRASS, 0.023)
	box(Vector3(0.173, 0.096, 0), Vector3(0.197, 0.16, 0.212), DECK, 0.029)
	box(Vector3(-0.215, 0.148, 0), Vector3(0.922, 0.062, 0.135), OCHRE, 0.016)
	for s in [-1, 1]:
		var corner := Vector3(0, 0.208, s * 0.061)
		bar(corner + X * 0.133, corner - X * 0.67, 0.032, BRASS)
		for i in 6:
			var end := -0.657 + i * 0.127
			bar(corner + X * end - Y * 0.059, corner + X * (end + 0.113), 0.018, BRASS)
	bar(Vector3(0.005, 0.21, 0), Vector3(0.005, 0.324, 0), 0.047, BRASS)
	tube(Vector3(0.005, 0.324, 0), Vector3(-0.613, 0.222, 0), 0.011, STEEL, 6)
	tube(Vector3(-0.586, 0.151, 0), Vector3(-0.586, -0.202, 0), 0.012, DARK, 6)
	box(Vector3(-0.586, -0.232, 0), Vector3(0.081, 0.11, 0.081), BRASS, 0.018)
