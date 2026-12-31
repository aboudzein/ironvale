extends "res://client/models/forge.gd"
## Weapon platforms share a turntable. Each moving armament has a +X bore.


func platform() -> void:
	drum(Vector3(0, 0.037, 0), 0.558, 0.11, DARK, 12, 0.529)
	drum(Vector3(0, 0.112, 0), 0.531, 0.089, STONE, 12, 0.464)
	drum(Vector3(0, 0.201, 0), 0.466, 0.146, trim, 12, 0.391)
	drum(Vector3(0, 0.269, 0), 0.41, 0.084, paint, 12, 0.381)
	drum(Vector3(0, 0.313, 0), 0.357, 0.076, DARK, 16)
	drum(Vector3(0, 0.361, 0), 0.317, 0.035, ALLOY, 16)
	for i in 8:
		var axis := Basis(Y, (i + 0.5) * TAU / 8)
		var radial := axis.x
		var color := PALE if i % 2 == 0 else DECK
		box(radial * 0.449 + Y * 0.176, Vector3(0.177, 0.209, 0.167), color, 0.032, axis * Basis(Z, -0.46))
		box(radial * 0.474 + Y * 0.285, Vector3(0.093, 0.017, 0.091), BRASS, 0.008, axis * Basis(Z, -0.46))
		if rank > 1 and i % 2:
			drum(radial * 0.391 + Y * 0.321, 0.051, 0.106, BRASS, 6)


func cannon() -> void:
	box(Vector3(-0.032, 0.105, 0), Vector3(0.537, 0.263, 0.489), trim, 0.073, Basis.IDENTITY, 0.034)
	box(Vector3(-0.064, 0.232, 0), Vector3(0.462, 0.125, 0.407), paint, 0.059, Basis.IDENTITY, 0.023)
	for s in [-1, 1]:
		box(Vector3(-0.011, 0.142, s * 0.22), Vector3(0.406, 0.19, 0.125), PALE, 0.035)
		box(Vector3(0.034, 0.142, s * 0.283), Vector3(0.193, 0.121, 0.031), paint, 0.014)
		box(Vector3(0.201, 0.149, s * 0.213), Vector3(0.045, 0.076, 0.074), lens(WHITE_LIGHT))
		var z: float = s * (0.093 if rank < 3 else 0.122)
		_bore(z)
	if rank >= 3:
		_bore(0)
	grate(Vector3(-0.171, 0.296, 0), 0.126, 0.195, 4)
	livery(Vector3(0.041, 0.3, 0), 0.73, Basis(Y, PI * 0.5))
	aerial(Vector3(-0.198, 0.263, 0.163), 0.155)


func _bore(z: float) -> void:
	var p := Vector3(0.151, 0.154, z)
	var direction := Vector3(1, 0.095, 0)
	tube(p, p + direction * 0.271, 0.074, DECK, 8, 0.062)
	tube(p + direction * 0.171, p + direction * 0.206, 0.078, BRASS)
	tube(p + direction * 0.238, p + direction * 0.529, 0.043, ALLOY)
	tube(p + direction * 0.444, p + direction * 0.546, 0.061, DARK)
	tube(p + direction * 0.546, p + direction * 0.553, 0.042, BLACK)


func missiles() -> void:
	# Twin raised pods, each with four individually sleeved rocket tubes.
	drum(Vector3(0, 0.086, 0), 0.215, 0.2, DECK)
	box(Vector3(0, 0.204, 0), Vector3(0.252, 0.31, 0.18), ALLOY, 0.038)
	for s in [-1, 1]:
		var p := Vector3(0, 0.312, s * 0.181)
		var axis := Basis(Z, 0.544)
		box(p, Vector3(0.549, 0.279, 0.304), trim, 0.032, axis)
		box(p + axis.x * 0.064, Vector3(0.403, 0.29, 0.311), paint, 0.031, axis)
		for i in [-1, 1]:
			box(p + axis.x * (0.175 * i), Vector3(0.043, 0.302, 0.317), PALE, 0.027, axis)
		box(p + axis.x * 0.278, Vector3(0.05, 0.268, 0.3), DARK, 0.017, axis)
		for row in [-1, 1]:
			for col in [-1, 1]:
				var q: Vector3 = p + axis * Vector3(0.288, row * 0.064, col * 0.069)
				tube(q, q + axis.x * 0.033, 0.06, ALLOY)
				tube(q + axis.x * 0.033, q + axis.x * 0.044, 0.046, BLACK)
				tube(q + axis.x * 0.044, q + axis.x * 0.085, 0.037, BEACON, 8, 0.013)
		if rank > 1:
			box(p + axis.y * 0.149, Vector3(0.173, 0.028, 0.105), BRASS, 0.011, axis)
	aerial(Vector3(-0.151, 0.217, 0), 0.413)


func coil() -> void:
	drum(Vector3(0, 0.062, 0), 0.483, 0.161, STONE, 8, 0.427)
	drum(Vector3(0, 0.175, 0), 0.438, 0.19, trim, 8, 0.339)
	drum(Vector3(0, 0.278, 0), 0.343, 0.104, paint, 8, 0.297)
	drum(Vector3(0, 0.34, 0), 0.257, 0.049, PALE, 8)
	for i in 4:
		var axis := Basis(Y, i * PI / 2)
		var base := axis.x * 0.334
		box(base + Y * 0.209, Vector3(0.171, 0.271, 0.147), DECK, 0.033, axis * Basis(Z, -0.324))
		tube(base + Y * 0.284, axis.x * 0.146 + Y * 0.641, 0.048, ALLOY)
		tube(base + Y * 0.277, axis.x * 0.316 + Y * 0.355, 0.059, BRASS)
	drum(Vector3(0, 0.577, 0), 0.193, 0.499, DARK, 10, 0.103)
	for i in 5:
		drum(Vector3(0, 0.416 + i * 0.07, 0), 0.201 - i * 0.011, 0.04, OCHRE, 12)
	for i in 3:
		var p := Vector3(0, 0.795 + i * 0.137, 0)
		var r := 0.245 - i * 0.031 + rank * 0.01
		drum(p, r, 0.047, STEEL, 16)
		drum(p + Y * 0.032, r + 0.009, 0.043, lens(CYAN), 16)
		drum(p + Y * 0.065, r, 0.026, ALLOY, 16)
		drum(p + Y * 0.092, 0.085, 0.084, lens(TEAL), 10)

	for i in 6:
		var ring := Basis(Y, i * TAU / 6)
		bar(ring * Vector3(0.157, 1.14, 0), ring * Vector3(0.073, 1.17, 0), 0.021, STEEL)
	drum(Vector3(0, 1.177, 0), 0.091, 0.032, DARK, 10)
	drum(Vector3(0, 1.21, 0), 0.054, 0.055, lens(CYAN), 10, 0.031)
