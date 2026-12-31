extends "res://client/models/forge.gd"
## Weapon platforms share a turntable. Each moving armament has a +X bore.
## Cast emplacements anchor plated steel weapons with exposed service parts.

const BUNKER := Color("89867d", 0.96)
const FOOTING := Color("65635e", 0.96)
const SANDBAG := Color("8a7c5f", 0.93)
const COPPER := Color("8a5136", 0.99)
const PORCELAIN := Color("7a4a38")


func platform() -> void:
	# Faceted blast ring around a bolted slewing race.
	drum(Vector3(0, 0.03, 0), 0.558, 0.096, FOOTING, 12, 0.545)
	lathe(Vector3.ZERO, [Vector2(0.535, 0.07), Vector2(0.525, 0.15), Vector2(0.455, 0.255),
		Vector2(0.4, 0.262)], [BUNKER], 12)
	drum(Vector3(0, 0.272, 0), 0.405, 0.03, trim, 24)
	drum(Vector3(0, 0.3, 0), 0.375, 0.04, paint, 24, 0.365)
	drum(Vector3(0, 0.33, 0), 0.345, 0.05, DARK, 24)
	drum(Vector3(0, 0.363, 0), 0.317, 0.031, STEEL, 24)
	for i in 20:
		var radial := Basis(Y, i * TAU / 20).x
		drum(radial * 0.386 + Y * 0.324, 0.008, 0.012, STEEL, 6)
	for i in 8:
		var axis := Basis(Y, (i + 0.5) * TAU / 8)
		var radial := axis.x
		if i % 2 == 0:
			# Cast buttress with lifting eye and stencilled clearance mark.
			box(radial * 0.462 + Y * 0.165, Vector3(0.16, 0.18, 0.15), BUNKER, 0.012, axis * Basis(Z, -0.46))
			box(radial * 0.503 + Y * 0.235, Vector3(0.05, 0.008, 0.11), BRASS, 0, axis * Basis(Z, -0.46))
			tube(radial * 0.43 + Y * 0.262, radial * 0.43 + Y * 0.288, 0.008, STEEL, 6)
		else:
			# Weathertight ready-use ammunition locker.
			box(radial * 0.475 + Y * 0.19, Vector3(0.1, 0.13, 0.19), DECK, 0.008, axis)
			box(radial * 0.475 + Y * 0.26, Vector3(0.115, 0.014, 0.205), trim, 0.004, axis)
			for s in [-1, 1]:
				box(radial * 0.527 + axis.z * s * 0.05 + Y * 0.2, Vector3(0.008, 0.026, 0.014), ALLOY, 0, axis)
			if rank > 1:
				drum(radial * 0.455 + Y * 0.3, 0.032, 0.075, PALE, 12)
				drum(radial * 0.455 + Y * 0.31, 0.033, 0.012, BRASS, 12)
	for ring in (2 if rank > 2 else 1):
		for i in 9:
			var bag := Basis(Y, 2.2 + i * 0.17 + ring * 0.08)
			box(bag.x * 0.54 + Y * (0.105 + ring * 0.042), Vector3(0.06, 0.044, 0.094), SANDBAG, 0.018, bag * Basis(X, 0.06))


func cannon() -> void:
	# Welded splinter shield, trunnion cheeks, optics and an ejection port.
	drum(Vector3(-0.02, 0.012, 0), 0.24, 0.035, DARK, 20)
	box(Vector3(-0.032, 0.105, 0), Vector3(0.53, 0.2, 0.42), trim, 0.06, Basis.IDENTITY, 0.02)
	box(Vector3(-0.05, 0.234, 0), Vector3(0.475, 0.11, 0.39), paint, 0.055, Basis.IDENTITY, 0.045)
	for s in [-1, 1]:
		box(Vector3(-0.011, 0.142, s * 0.222), Vector3(0.39, 0.17, 0.06), paint, 0.016, Basis(X, s * 0.12))
		box(Vector3(-0.1, 0.142, s * 0.26), Vector3(0.15, 0.09, 0.05), DECK, 0.008)
		for i in 2:
			box(Vector3(-0.135 + i * 0.07, 0.142, s * 0.287), Vector3(0.01, 0.09, 0.006), STEEL)
		for i in 4:
			tube(Vector3(0.03 + i * 0.04, 0.2, s * 0.24), Vector3(0.03 + i * 0.04, 0.2, s * 0.257), 0.007, STEEL, 6)
		box(Vector3(0.2, 0.17, s * 0.213), Vector3(0.05, 0.045, 0.05), DARK, 0.006)
		box(Vector3(0.227, 0.17, s * 0.213), Vector3(0.006, 0.03, 0.036), lens(WHITE_LIGHT))
		var z: float = s * (0.093 if rank < 3 else 0.122)
		_bore(z)
	if rank >= 3:
		_bore(0)
	grate(Vector3(-0.2, 0.291, 0), 0.09, 0.17, 4)
	# Commander's hatch and periscopes, offset beside the insignia.
	drum(Vector3(-0.075, 0.294, 0.085), 0.053, 0.018, DECK, 16)
	drum(Vector3(-0.075, 0.306, 0.085), 0.044, 0.012, paint, 16)
	box(Vector3(-0.075, 0.316, 0.085), Vector3(0.03, 0.008, 0.008), STEEL)
	box(Vector3(0.035, 0.302, -0.115), Vector3(0.05, 0.04, 0.045), DARK, 0.006)
	box(Vector3(0.062, 0.306, -0.115), Vector3(0.005, 0.022, 0.032), lens(TEAL))
	livery(Vector3(0.065, 0.291, 0.01), 0.55, Basis(Y, PI * 0.5))
	aerial(Vector3(-0.198, 0.263, 0.143), 0.2)


func _bore(z: float) -> void:
	# Mantlet, recoil sleeve, stepped barrel and vented muzzle brake.
	var p := Vector3(0.151, 0.154, z)
	var direction := Vector3(1, 0.095, 0)
	box(p + direction * 0.05, Vector3(0.12, 0.13, 0.11), DARK, 0.016, Basis(Z, 0.095))
	tube(p, p + direction * 0.2, 0.052, DECK, 14, 0.046)
	tube(p + direction * 0.19, p + direction * 0.205, 0.052, STEEL, 14)
	tube(p + direction * 0.2, p + direction * 0.34, 0.034, STEEL, 14, 0.031)
	tube(p + direction * 0.33, p + direction * 0.5, 0.026, DECK, 14, 0.024)
	tube(p + direction * 0.465, p + direction * 0.55, 0.036, DARK, 14)
	for i in 2:
		tube(p + direction * (0.485 + i * 0.026), p + direction * (0.495 + i * 0.026), 0.0365, BLACK, 14)
	tube(p + direction * 0.55, p + direction * 0.553, 0.021, BLACK, 12)
	tube(p + Vector3(0.02, 0.055, 0), p + direction * 0.23 + Y * 0.05, 0.012, ALLOY, 8)


func missiles() -> void:
	# Twin elevated canisters with four sealed launch cells apiece.
	drum(Vector3(0, 0.03, 0), 0.24, 0.06, DARK, 20)
	drum(Vector3(0, 0.1, 0), 0.17, 0.13, DECK, 20, 0.14)
	box(Vector3(0, 0.24, 0), Vector3(0.2, 0.25, 0.12), DECK.lightened(0.08), 0.014)
	tube(Vector3(0, 0.312, -0.2), Vector3(0, 0.312, 0.2), 0.042, STEEL, 14)
	for s in [-1, 1]:
		# Elevation rams make the raised pods mechanically plausible.
		tube(Vector3(0.12, 0.05, s * 0.09), Vector3(0.14, 0.2, s * 0.11), 0.024, DARK, 10)
		tube(Vector3(0.14, 0.2, s * 0.11), Vector3(0.155, 0.31, s * 0.125), 0.013, ALLOY, 10)
		var p := Vector3(0, 0.312, s * 0.181)
		var axis := Basis(Z, 0.544)
		box(p, Vector3(0.54, 0.272, 0.3), paint, 0.012, axis)
		for i in 5:
			box(p + axis.x * (-0.23 + i * 0.115), Vector3(0.014, 0.284, 0.312), trim, 0.012, axis)
		box(p - axis.x * 0.275, Vector3(0.02, 0.24, 0.27), DARK, 0, axis)
		box(p + axis.x * 0.272, Vector3(0.03, 0.282, 0.31), DECK, 0.01, axis)
		for row in [-1, 1]:
			for col in [-1, 1]:
				var q: Vector3 = p + axis * Vector3(0.282, row * 0.064, col * 0.069)
				tube(q, q + axis.x * 0.022, 0.056, STEEL, 16)
				tube(q + axis.x * 0.022, q + axis.x * 0.024, 0.048, BLACK, 16)
				tube(q + axis.x * 0.022, q + axis.x * 0.048, 0.034, PALE, 14, 0.022)
				tube(q + axis.x * 0.048, q + axis.x * 0.066, 0.022, CRIMSON, 12, 0.005)
		# Cable conduit, lifting lugs and data plates.
		box(p + axis * Vector3(-0.02, 0.146, s * 0.09), Vector3(0.44, 0.016, 0.026), DARK, 0, axis)
		for x in [-0.17, 0.17]:
			box(p + axis * Vector3(x, 0.15, -s * 0.06), Vector3(0.036, 0.022, 0.012), STEEL, 0, axis)
		box(p + axis * Vector3(0.08, 0, s * 0.153), Vector3(0.09, 0.055, 0.006), kit_coat(WHITE, FINISH_MATTE), 0, axis)
		if rank > 1:
			box(p + axis * Vector3(0.05, 0.158, -s * 0.01), Vector3(0.13, 0.036, 0.075), DECK, 0.006, axis)
			box(p + axis * Vector3(0.117, 0.16, -s * 0.01), Vector3(0.005, 0.022, 0.055), lens(TEAL), 0, axis)
		if rank > 2:
			tube(p + axis * Vector3(-0.2, 0.16, -s * 0.1), p + axis * Vector3(0.2, 0.16, -s * 0.1), 0.015, STEEL, 8)
	aerial(Vector3(-0.151, 0.217, 0), 0.413)


func coil() -> void:
	# A high-voltage laboratory tower: concrete plinth, oil tank, copper
	# primary, ribbed insulator and polished field-grading rings.
	drum(Vector3(0, 0.045, 0), 0.483, 0.126, FOOTING, 8, 0.465)
	drum(Vector3(0, 0.15, 0), 0.44, 0.1, BUNKER, 8, 0.4)
	drum(Vector3(0, 0.25, 0), 0.31, 0.12, trim, 20, 0.3)
	drum(Vector3(0, 0.315, 0), 0.315, 0.018, paint, 20)
	drum(Vector3(0, 0.335, 0), 0.27, 0.03, STEEL, 20, 0.25)
	for i in 16:
		var spin := Basis(Y, i * TAU / 16)
		drum(spin.x * 0.292 + Y * 0.327, 0.009, 0.012, STEEL, 6)
		if i % 4 != 0:
			box(spin.x * 0.318 + Y * 0.245, Vector3(0.045, 0.1, 0.012), paint, 0, spin)
	for i in 4:
		var axis := Basis(Y, i * PI / 2)
		var base := axis.x * 0.37
		box(base + Y * 0.215, Vector3(0.12, 0.05, 0.13), STEEL, 0.008, axis)
		box(base + Y * 0.27, Vector3(0.08, 0.09, 0.08), DECK, 0.01, axis)
		# Tension struts terminate in insulators clear of the winding.
		tube(base + Y * 0.3, axis.x * 0.225 + Y * 0.545, 0.018, STEEL, 10)
		var tip := axis.x * 0.225 + Y * 0.545
		var towards := tip.direction_to(axis.x * 0.12 + Y * 0.72)
		for j in 5:
			tube(tip + towards * j * 0.032, tip + towards * (j * 0.032 + 0.018), 0.027, PORCELAIN, 10, 0.017)
		tube(tip, tip + towards * 0.18, 0.012, PORCELAIN, 8)
		# Feeder cable looping into the oil tank.
		var feed := Basis(Y, i * PI / 2 + 0.38)
		tube(feed.x * 0.4 + Y * 0.19, feed.x * 0.4 + Y * 0.26, 0.018, RUBBER, 8)
		tube(feed.x * 0.4 + Y * 0.26, feed.x * 0.3 + Y * 0.28, 0.018, RUBBER, 8)
		box(feed.x * 0.43 + Y * 0.12, Vector3(0.012, 0.045, 0.07), BRASS, 0, feed)
	drum(Vector3(0, 0.56, 0), 0.155, 0.45, DARK, 20, 0.098)
	for i in 11:
		var y := 0.375 + i * 0.03
		drum(Vector3(0, y, 0), 0.183 - i * 0.0052, 0.019, COPPER, 20)
	for i in 3:
		var p := Vector3(0, 0.795 + i * 0.137, 0)
		var r := 0.245 - i * 0.031 + rank * 0.01
		_toroid(p, r)
		# A thin corona at the equator keeps the charged state legible from above.
		drum(p, r + 0.0045, 0.011, lens(CYAN), 24)
		for j in 3:
			drum(p + Y * (0.05 + j * 0.026), 0.07, 0.014, PORCELAIN, 16, 0.055)
		drum(p + Y * 0.075, 0.046, 0.11, DARK, 12)
	for i in 6:
		var ring := Basis(Y, i * TAU / 6)
		bar(ring * Vector3(0.13, 1.1, 0), ring * Vector3(0.045, 1.17, 0), 0.01, STEEL)
	drum(Vector3(0, 1.175, 0), 0.062, 0.025, DARK, 16)
	lathe(Vector3(0, 1.185, 0), [Vector2(0.03, 0), Vector2(0.044, 0.018), Vector2(0.044, 0.034),
		Vector2(0.026, 0.05), Vector2(0.006, 0.055)], [ALLOY, lens(CYAN), ALLOY, ALLOY], 14)


func _toroid(at: Vector3, radius: float) -> void:
	# Spun aluminium grading ring with a closed web.
	var curve := []
	for i in 9:
		var angle := -PI * 0.5 + i * PI / 8
		curve.append(Vector2(radius - 0.034 + cos(angle) * 0.036, sin(angle) * 0.034))
	lathe(at, curve, [ALLOY], 24)
