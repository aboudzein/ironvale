extends "res://client/models/forge.gd"
## Vehicle local +X points forward. Gun assembly and hull can turn separately.


func chassis(kind: String, friendly: bool) -> void:
	if kind == "scout":
		_scout()
		return
	var heavy := kind == "siege"
	var length := 0.957 if heavy else (0.812 if friendly else 0.739)
	var width := 0.693 if heavy else (0.584 if friendly else 0.536)
	var span := length * 0.5
	box(Vector3(0, 0.124, 0), Vector3(length * 0.94, 0.187, width * 0.719), DARK, 0.046)
	for sign_ in [-1, 1]:
		var track: Vector3 = Z * sign_ * (width * 0.5 - 0.063)
		box(track + Y * 0.103, Vector3(length, 0.199, 0.141), RUBBER, 0.032)
		for i in 5:
			var wheel := track + X * ((i - 2) * length * 0.184) + Y * 0.099
			tube(wheel, wheel + Z * sign_ * 0.076, length * 0.088, STEEL)
			tube(wheel + Z * sign_ * 0.075, wheel + Z * sign_ * 0.087, length * 0.056, DARK)
			tube(wheel + Z * sign_ * 0.087, wheel + Z * sign_ * 0.093, length * 0.025, STEEL, 6)
		# Each tread is a pair of long metal-backed links over the road wheels.
		for i in 11:
			var pin: Vector3 = track + Vector3(length * ((i + 0.5) / 11.0 - 0.5), 0.028, sign_ * 0.055)
			box(pin, Vector3(length * 0.067, 0.031, 0.052), STEEL if i % 3 else DECK)
		for i in 3:
			box(track + Vector3(0, 0.051 + i * 0.058, 0) + X * span, Vector3(0.022, 0.026, 0.141), STEEL)
		box(track + Y * 0.196, Vector3(length * 0.936, 0.076, 0.157), trim, 0.023)
		for j in 4:
			var section := track + X * ((j - 1.5) * length * 0.225) + Y * 0.221
			box(section, Vector3(length * 0.215, 0.057, 0.151), paint if j != 1 else trim, 0.017)
			box(section + Y * 0.03, Vector3(length * 0.137, 0.012, 0.082), trim, 0.006)
			box(section + Y * 0.035, Vector3(length * 0.112, 0.01, 0.061), paint, 0.004)
			box(section + Z * sign_ * 0.079, Vector3(length * 0.185, 0.048, 0.017), DARK)
			box(section + Z * sign_ * 0.088, Vector3(length * 0.122, 0.037, 0.013), STEEL if j % 3 else BRASS)
		box(track + Vector3(span * 0.818, 0.252, 0), Vector3(0.054, 0.024, 0.137), PALE)
		box(track + Vector3(span * 0.943, 0.208, 0), Vector3(0.042, 0.053, 0.095), lens(WHITE_LIGHT))
		if heavy:
			box(track + Y * 0.147 + Z * sign_ * 0.079, Vector3(0.735, 0.14, 0.037), trim, 0.017)
	box(Vector3(0.003, 0.225, 0), Vector3(length * 0.957, 0.142, width * 0.672), paint, 0.053, Basis.IDENTITY, 0.056)
	grate(Vector3(-0.676 * span, 0.299, 0), 0.116, width * 0.411, 4)
	drum(Vector3(-0.022, 0.306, 0), width * 0.308, 0.046, DARK, 10)
	for sign_ in [-1, 1]:
		box(Vector3(span * 0.655, 0.302, sign_ * 0.085), Vector3(0.102, 0.025, 0.067), DECK, 0.009)
		box(Vector3(span * 0.659, 0.315, sign_ * 0.085), Vector3(0.063, 0.011, 0.039), lens(TEAL))
		box(Vector3(span * 0.854, 0.241, sign_ * 0.096), Vector3(0.116, 0.033, 0.021), PALE, 0, Basis(Z, -0.71))
	box(Vector3(span * 0.659, 0.302, 0), Vector3(0.095, 0.015, 0.026), PALE)


func turret(kind: String) -> void:
	if kind == "scout":
		drum(Y * 0.046, 0.087, 0.094, DARK, 8, 0.079)
		tube(Vector3(0.041, 0.075, 0), Vector3(0.269, 0.078, 0), 0.024, ALLOY, 7)
		return
	var heavy := kind == "siege"
	var breadth := 0.441 if heavy else 0.352
	box(Vector3(-0.004, 0.071, 0), Vector3(0.416, 0.169, breadth), trim, 0.057, Basis.IDENTITY, 0.025)
	box(Vector3(-0.015, 0.134, 0), Vector3(0.388, 0.105, breadth * 0.927), paint, 0.053, Basis.IDENTITY, 0.028)
	for s in [-1, 1]:
		box(Vector3(-0.033, 0.098, s * breadth * 0.456), Vector3(0.261, 0.067, 0.038), PALE, 0.013)
		if heavy:
			box(Vector3(-0.019, 0.105, s * 0.239), Vector3(0.34, 0.149, 0.109), DECK, 0.026)
			box(Vector3(-0.029, 0.182, s * 0.239), Vector3(0.221, 0.022, 0.077), BRASS)
	for side in ([-1, 1] if heavy else [0]):
		var p := Vector3(0.151, 0.075, side * 0.083)
		tube(p, p + X * 0.17, 0.063, STEEL, 8, 0.049)
		tube(p + X * 0.149, p + X * 0.493, 0.031, DECK, 8, 0.029)
		tube(p + X * 0.352, p + X * 0.396, 0.036, PALE, 8)
		tube(p + X * 0.398, p + X * 0.507, 0.047, DARK, 8, 0.053)
		tube(p + X * 0.507, p + X * 0.511, 0.029, BLACK)
	drum(Vector3(-0.08, 0.194, 0.032), 0.081, 0.032, DARK, 10)
	drum(Vector3(-0.08, 0.214, 0.032), 0.064, 0.021, paint, 10)
	box(Vector3(-0.084, 0.23, 0.037), Vector3(0.062, 0.017, 0.023), ALLOY)
	box(Vector3(-0.018, 0.195, -0.089), Vector3(0.069, 0.043, 0.048), DECK, 0.009)
	box(Vector3(0.016, 0.195, -0.089), Vector3(0.011, 0.023, 0.042), lens(TEAL))
	livery(Vector3(0.069, 0.189, -0.015), 0.54, Basis(Y, PI * 0.5))
	tube(Vector3(-0.116, 0.159, -0.093), Vector3(-0.143, 0.366, -0.093), 0.009, ALLOY, 5)


func _scout() -> void:
	box(Y * 0.128, Vector3(0.592, 0.143, 0.326), trim, 0.047)
	box(Y * 0.189, Vector3(0.551, 0.109, 0.332), paint, 0.047, Basis.IDENTITY, 0.04)
	box(Vector3(0.003, 0.266, 0), Vector3(0.295, 0.125, 0.265), GLASS, 0.033, Basis.IDENTITY, 0.04)
	box(Vector3(-0.019, 0.338, 0), Vector3(0.252, 0.047, 0.24), paint, 0.024)
	for s in [-1, 1]:
		for j in [-1, 1]:
			var p := Vector3(s * 0.189, 0.093, j * 0.114)
			tube(p, p + Z * j * 0.108, 0.096, RUBBER, 10)
			tube(p + Z * j * 0.108, p + Z * j * 0.118, 0.055, ALLOY, 8)
		box(Vector3(0.28, 0.178, s * 0.096), Vector3(0.056, 0.056, 0.058), lens(WHITE_LIGHT))
		box(Vector3(0.148, 0.26, s * 0.056), Vector3(0.014, 0.07, 0.088), TEAL, 0, Basis(Z, 0.35))
		box(Vector3(-0.032, 0.266, s * 0.13), Vector3(0.167, 0.072, 0.014), TEAL, 0, Basis(X, s * -0.29))
		box(Vector3(-0.044, 0.227, s * 0.163), Vector3(0.105, 0.032, 0.023), PALE)
	grate(Vector3(-0.202, 0.247, 0), 0.096, 0.183, 3)
