extends "res://client/models/forge.gd"
## Vehicle local +X points forward. Gun assembly and hull can turn separately.


func chassis(kind: String, friendly: bool) -> void:
	if kind == "scout":
		_scout(friendly)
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
			if friendly:
				for i in 3:
					var skirt := track + Vector3(0.235 * (i - 1), 0.15, sign_ * 0.099)
					box(skirt, Vector3(0.204, 0.107, 0.031), paint, 0.015)
					box(skirt + Z * (sign_ * 0.018), Vector3(0.112, 0.033, 0.011), BRASS)
				# Rear recoil struts and a pair of flared exhaust stacks.
				var brace := track + Vector3(-0.398, 0.194, 0)
				box(brace, Vector3(0.158, 0.212, 0.164), DECK, 0.022, Basis(Z, -0.275))
				box(brace + Vector3(-0.084, -0.101, 0), Vector3(0.103, 0.061, 0.188), ALLOY, 0.012)
				drum(brace + Y * 0.152, 0.053, 0.162, STEEL, 8, 0.064)
				drum(brace + Y * 0.207, 0.069, 0.038, BRASS, 8)
				drum(brace + Y * 0.236, 0.049, 0.019, BLACK, 8)
	box(Vector3(0.003, 0.225, 0), Vector3(length * 0.957, 0.142, width * 0.672), paint, 0.053, Basis.IDENTITY, 0.056)
	grate(Vector3(-0.676 * span, 0.299, 0), 0.116, width * 0.411, 4)
	drum(Vector3(-0.022, 0.306, 0), width * 0.308, 0.046, DARK, 10)
	for sign_ in [-1, 1]:
		box(Vector3(span * 0.655, 0.302, sign_ * 0.085), Vector3(0.102, 0.025, 0.067), DECK, 0.009)
		box(Vector3(span * 0.659, 0.315, sign_ * 0.085), Vector3(0.063, 0.011, 0.039), lens(TEAL))
		box(Vector3(span * 0.854, 0.241, sign_ * 0.096), Vector3(0.116, 0.033, 0.021), PALE, 0, Basis(Z, -0.71))
	box(Vector3(span * 0.659, 0.302, 0), Vector3(0.095, 0.015, 0.026), PALE)


func turret(kind: String, friendly: bool = false) -> void:
	if friendly and kind == "siege":
		_mortar()
		return
	if kind == "scout":
		if friendly:
			_optics()
			return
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


func _scout(friendly: bool) -> void:
	box(Y * 0.128, Vector3(0.592, 0.143, 0.326), trim, 0.047)
	box(Y * 0.189, Vector3(0.551, 0.109, 0.332), paint, 0.047, Basis.IDENTITY, 0.04)
	box(Vector3(0.003, 0.266, 0), Vector3(0.295, 0.125, 0.265), GLASS, 0.033, Basis.IDENTITY, 0.04)
	box(Vector3(-0.019, 0.338, 0), Vector3(0.252, 0.047, 0.24), paint, 0.024)
	for s in [-1, 1]:
		for j in [-1, 1]:
			var p := Vector3(s * 0.189, 0.093, j * 0.114)
			tube(p, p + Z * j * 0.108, 0.096, RUBBER, 10)
			tube(p + Z * j * 0.108, p + Z * j * 0.118, 0.055, ALLOY, 8)
			if friendly:
				tube(p + Z * j * 0.118, p + Z * j * 0.125, 0.034, DARK, 8)
				var wing := p + Vector3(0, 0.122, j * 0.081)
				box(wing, Vector3(0.169, 0.048, 0.085), paint, 0.018)
				box(wing + Y * 0.023, Vector3(0.039, 0.016, 0.081), PALE, 0, Basis(Y, s * j * 0.24))
		box(Vector3(0.28, 0.178, s * 0.096), Vector3(0.056, 0.056, 0.058), lens(WHITE_LIGHT))
		box(Vector3(0.148, 0.26, s * 0.056), Vector3(0.014, 0.07, 0.088), TEAL, 0, Basis(Z, 0.35))
		box(Vector3(-0.032, 0.266, s * 0.13), Vector3(0.167, 0.072, 0.014), TEAL, 0, Basis(X, s * -0.29))
		box(Vector3(-0.044, 0.227, s * 0.163), Vector3(0.105, 0.032, 0.023), PALE)
	grate(Vector3(-0.202, 0.247, 0), 0.096, 0.183, 3)
	if friendly:
		# Recon horns, bumper and a pair of amber roof lamps.
		box(Vector3(0.308, 0.119, 0), Vector3(0.057, 0.046, 0.344), DECK, 0.017)
		for s in [-1, 1]:
			var corner := Vector3(-0.146, 0.224, s * 0.133)
			bar(corner, corner + Vector3(-0.067, 0.241, 0), 0.014, STEEL)
			box(Vector3(0.076, 0.369, s * 0.07), Vector3(0.031, 0.036, 0.064), lens(WHITE_LIGHT))
			box(Vector3(0.317, 0.129, s * 0.102), Vector3(0.042, 0.047, 0.062), BRASS)
		box(Vector3(0.201, 0.245, 0), Vector3(0.096, 0.015, 0.049), PALE)


func _optics() -> void:
	drum(Y * 0.028, 0.091, 0.064, DARK, 10)
	box(Y * 0.077, Vector3(0.169, 0.094, 0.178), trim, 0.019)
	box(Y * 0.122, Vector3(0.173, 0.035, 0.182), PALE, 0.015)
	box(Vector3(0.079, 0.085, -0.041), Vector3(0.043, 0.051, 0.063), lens(CYAN))
	tube(Vector3(0.077, 0.074, 0.043), Vector3(0.289, 0.094, 0.043), 0.023, DECK, 8)
	tube(Vector3(0.226, 0.088, 0.043), Vector3(0.266, 0.092, 0.043), 0.026, BRASS, 8)


func _mortar() -> void:
	# Paired high-angle guns distinguish the siege chassis from a tank at distance.
	box(Y * 0.057, Vector3(0.478, 0.158, 0.465), trim, 0.058, Basis.IDENTITY, 0.022)
	box(Vector3(-0.105, 0.174, 0), Vector3(0.299, 0.182, 0.414), paint, 0.047)
	livery(Vector3(-0.107, 0.268, 0), 0.83, Basis(Y, PI * 0.5))
	var axis := Basis(Z, 0.386)
	for s in [-1, 1]:
		var drum_center := Vector3(0.101, 0.163, s * 0.123)
		var pod := Vector3(-0.042, 0.136, s * 0.239)
		box(pod, Vector3(0.449, 0.206, 0.124), DECK, 0.031)
		box(pod + Y * 0.099, Vector3(0.372, 0.074, 0.103), BRASS, 0.019)
		for i in 3:
			box(pod + Vector3(-0.109 + 0.073 * i, 0.139, 0), Vector3(0.038, 0.011, 0.086), DARK, 0, Basis(Y, s * 0.296))
		tube(drum_center, drum_center + Z * s * 0.201, 0.096, STEEL, 10)
		tube(drum_center + Z * s * 0.202, drum_center + Z * s * 0.221, 0.059, trim)
		tube(drum_center, drum_center + axis.x * 0.248, 0.094, paint, 10, 0.071)
		tube(drum_center + axis.x * 0.205, drum_center + axis.x * 0.554, 0.054, STEEL, 10)
		tube(drum_center + axis.x * 0.342, drum_center + axis.x * 0.382, 0.061, BRASS, 10)
		box(drum_center + axis.x * 0.557, Vector3(0.167, 0.137, 0.148), DECK, 0.026, axis)
		for i in 2:
			var slit := Vector3(0.534 + i * 0.048, 0.071, 0)
			box(drum_center + axis * slit, Vector3(0.029, 0.014, 0.113), BLACK, 0, axis)
		tube(drum_center + axis.x * 0.63, drum_center + axis.x * 0.647, 0.052, BLACK)
