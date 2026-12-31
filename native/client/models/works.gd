extends "res://client/models/forge.gd"
## Vehicle Works. The assembling bay faces +Z, with the raised shipping gantry
## on its roof and the foreman's office observing the line from the right.

const BAY := -0.149
const LINE := Vector3(BAY, 0, 0)


func factory() -> void:
	pad(1.68, 1.50)
	# Recessed hangar, including the interior which is exposed by the rising gate.
	box(Vector3(BAY, 0.369, -0.263), Vector3(1.119, 0.512, 0.79), DECK, 0.061)
	box(Vector3(BAY, 0.343, 0.127), Vector3(0.847, 0.441, 0.024), BLACK)
	for side in [-1, 1]:
		_jamb(side)
	_line()
	_roof()
	_workshop()
	if rank == 1:
		# Low skylights are replaced by a working hoist on the second tier.
		for i in 3:
			var center := LINE + Vector3(0, 0.794, -0.446 + i * 0.26)
			box(center, Vector3(0.794, 0.09, 0.163), DECK, 0.021)
			box(center + Y * 0.041, Vector3(0.741, 0.05, 0.137), ALLOY, 0.018)
			for j in 4:
				box(center + Vector3((j - 1.5) * 0.182, 0.071, 0), Vector3(0.161, 0.019, 0.092), TEAL)
	else:
		_gantry()
	if rank == 3:
		_control_tower()


func _jamb(s: int) -> void:
	var p := LINE + X * (s * 0.497)
	box(p + Vector3(0, 0.354, 0.239), Vector3(0.185, 0.534, 0.621), trim, 0.036)
	box(p + Vector3(0, 0.363, 0.517), Vector3(0.193, 0.516, 0.182), BRASS, 0.034)
	box(p + Vector3(0, 0.382, 0.606), Vector3(0.12, 0.341, 0.028), DECK, 0.012)
	for i in 3:
		box(p + Vector3(0, 0.28 + 0.076 * i, 0.624), Vector3(0.115, 0.033, 0.015), OCHRE, 0, Basis(Z, -s * 0.37))
	box(p + Vector3(0, 0.504, 0.626), Vector3(0.089, 0.049, 0.021), lens(WHITE_LIGHT))
	box(p + Vector3(0, 0.178, 0.528), Vector3(0.231, 0.123, 0.195), STEEL, 0.028)
	for j in 3:
		var bracket := p + Vector3(s * 0.074, 0.397, 0.298 - j * 0.398)
		box(bracket, Vector3(0.101, 0.483, 0.111), PALE, 0.024)
		box(bracket + X * (s * 0.04), Vector3(0.061, 0.309, 0.082), paint, 0.015)
	# Two rows of factory glazing on the long outside walls.
	for i in 2:
		for j in 2:
			var glass := p + Vector3(s * 0.09, 0.393 + i * 0.097, 0.092 - j * 0.395)
			box(glass, Vector3(0.042, 0.082, 0.279), DARK)
			box(glass + X * (s * 0.02), Vector3(0.01, 0.053, 0.225), TEAL)


func _line() -> void:
	var at := LINE + Z * 0.472
	box(at + Y * 0.114, Vector3(0.845, 0.091, 0.707), BLACK, 0.014)
	for i in 10:
		var center := at + Vector3(0, 0.162, 0.297 - i * 0.066)
		tube(center - X * 0.36, center + X * 0.36, 0.029, ALLOY if i % 2 else STEEL, 8)
	for side in [-1, 1]:
		var track := at + Vector3(side * 0.359, 0.174, 0)
		box(track, Vector3(0.079, 0.092, 0.68), OCHRE, 0.012)
		box(track + Y * 0.048, Vector3(0.074, 0.022, 0.68), BRASS)
		for i in 4:
			box(track + Vector3(0, 0.064, 0.288 - i * 0.076), Vector3(0.073, 0.012, 0.036), DARK, 0, Basis(Y, side * 0.43))
		box(track + Vector3(-side * 0.093, 0.014, 0.093), Vector3(0.055, 0.021, 0.482), BRASS)
		# Weld lights run along the inside of the bay at chassis height.
		box(track + Vector3(-side * 0.007, 0.191, -0.314), Vector3(0.036, 0.269, 0.026), lens(CYAN))


func _roof() -> void:
	var top := LINE + Vector3(0, 0.64, -0.075)
	box(top, Vector3(1.26, 0.151, 1.246), trim, 0.065)
	box(top + Y * 0.074, Vector3(1.234, 0.097, 1.203), paint, 0.047)
	for s in [-1, 1]:
		box(top + Vector3(0.537 * s, 0.118, 0.011), Vector3(0.061, 0.024, 1.067), PALE, 0.01)
	# Overhead gold lintel and team insignia.
	box(top + Z * 0.626, Vector3(1.199, 0.144, 0.154), BRASS, 0.029)
	box(top + Z * 0.706, Vector3(0.748, 0.091, 0.021), DARK)
	for i in 8:
		box(top + Vector3((i - 3.5) * 0.09, 0.001, 0.724), Vector3(0.044, 0.084, 0.017), BRASS, 0, Basis(Z, -0.48))
	livery(top + Vector3(0, 0.129, 0.41), 1.19)
	for s in [-1, 1]:
		var stop := top + Vector3(s * 0.472, 0.097, 0.618)
		drum(stop, 0.043, 0.044, DARK, 8)
		drum(stop + Y * 0.04, 0.026, 0.043, lens(BEACON), 8)


func _workshop() -> void:
	# Outboard compressor and battery rack.
	box(Vector3(0.598, 0.307, -0.046), Vector3(0.363, 0.414, 1.032), DECK, 0.047)
	box(Vector3(0.607, 0.538, 0.08), Vector3(0.337, 0.171, 0.774), paint, 0.041)
	box(Vector3(0.636, 0.637, 0.069), Vector3(0.286, 0.062, 0.643), PALE, 0.023)
	grate(Vector3(0.643, 0.672, 0.054), 0.207, 0.433, 5)
	for i in 4:
		var port := Vector3(0.778, 0.313, i * 0.211 - 0.352)
		box(port, Vector3(0.062, 0.311, 0.151), ALLOY, 0.017)
		box(port + X * 0.031, Vector3(0.013, 0.224, 0.105), trim)
		for j in 3:
			box(port + Vector3(0.042, j * 0.058 - 0.061, 0), Vector3(0.017, 0.022, 0.106), DARK)
	for i in 2:
		var start := Vector3(0.548 + i * 0.125, 0.218, 0.409)
		tube(start, start + Z * 0.125, 0.041, OCHRE)
		tube(start + Z * 0.125, start + Vector3(0, 0.265, 0.125), 0.041, BRASS)
		tube(start + Vector3(0, 0.265, 0.125), start + Y * 0.265, 0.041, OCHRE)
	for i in (2 if rank > 1 else 1):
		var stack := Vector3(0.593, 0.467, -0.464 + 0.241 * i)
		var height := 0.435 + (rank - 1) * 0.211 - i * 0.084
		drum(stack + Y * height * 0.5, 0.11, height, STEEL, 10, 0.085)
		for j in 2:
			drum(stack + Y * (height - 0.123 * j), 0.103, 0.056, BRASS if j else DECK, 10)
		drum(stack + Y * (height + 0.03), 0.072, 0.018, BLACK, 10)


func _gantry() -> void:
	for x_sign in [-1, 1]:
		var base := LINE + Vector3(x_sign * 0.43, 0.74, -0.09)
		for z_sign in [-1, 1]:
			box(base + Vector3(0, 0.128, z_sign * 0.323), Vector3(0.087, 0.259, 0.095), OCHRE, 0.012)
		bar(base - Z * 0.323, base + Y * 0.238, 0.042, BRASS)
		bar(base + Z * 0.323, base + Y * 0.238, 0.042, BRASS)
		box(base + Y * 0.276, Vector3(0.103, 0.074, 0.922), BRASS, 0.015)
		box(base + Y * 0.316, Vector3(0.061, 0.021, 0.916), STEEL)
		box(base - X * (x_sign * 0.251) + Y * 0.035, Vector3(0.105, 0.024, 0.649), DARK)
	grate(LINE + Vector3(0, 0.778, -0.078), 0.223, 0.61, 5)


func _control_tower() -> void:
	var center := Vector3(0.605, 0, 0.176)
	box(center + Y * 0.803, Vector3(0.263, 0.432, 0.418), trim, 0.034)
	box(center + Y * 0.988, Vector3(0.39, 0.081, 0.57), BRASS, 0.028)
	box(center + Y * 1.1, Vector3(0.343, 0.201, 0.509), GLASS, 0.025)
	for side in [-1, 1]:
		for i in 3:
			box(center + Vector3(side * 0.174, 1.103, (i - 1) * 0.146), Vector3(0.014, 0.108, 0.123), lens(TEAL))
		box(center + Vector3(0, 1.103, side * 0.258), Vector3(0.267, 0.108, 0.014), lens(TEAL))
	box(center + Y * 1.221, Vector3(0.387, 0.098, 0.56), paint, 0.049)
	grate(center + Y * 1.27, 0.26, 0.233, 5)
	aerial(center + Vector3(0.105, 1.27, -0.18), 0.204)


func shutter() -> void:
	for i in 5:
		var slat := LINE + Vector3(0, 0.237 + i * 0.069, 0.517)
		box(slat, Vector3(0.838, 0.06, 0.048), STEEL if i % 2 else ALLOY)
		for s in [-1, 1]:
			box(slat + Vector3(s * 0.323, 0, 0.026), Vector3(0.045, 0.054, 0.013), DARK)
	# Two thin viewports make the idle production line read at a glance.
	for s in [-1, 1]:
		var port := LINE + Vector3(s * 0.164, 0.414, 0.55)
		box(port, Vector3(0.248, 0.072, 0.026), BLACK)
		box(port + Z * 0.018, Vector3(0.193, 0.042, 0.014), lens(TEAL))
	box(LINE + Vector3(0, 0.199, 0.514), Vector3(0.836, 0.047, 0.058), BRASS)


func carrier() -> void:
	# A moving tracked chassis on the shipping rollers while a unit is in production.
	box(LINE + Y * 0.232, Vector3(0.524, 0.061, 0.263), BRASS, 0.018)
	box(LINE + Y * 0.284, Vector3(0.371, 0.087, 0.23), trim, 0.025)
	box(LINE + Y * 0.329, Vector3(0.286, 0.067, 0.214), paint, 0.028)
	for s in [-1, 1]:
		var track := LINE + Vector3(s * 0.198, 0.291, 0)
		box(track, Vector3(0.091, 0.093, 0.236), RUBBER, 0.016)
		for i in 4:
			box(track + Vector3(0, 0.05, (i - 1.5) * 0.055), Vector3(0.074, 0.016, 0.027), STEEL)
	drum(LINE + Y * 0.372, 0.085, 0.038, DARK, 10)
	drum(LINE + Y * 0.392, 0.057, 0.017, lens(CYAN), 10)


func hoist() -> void:
	box(LINE + Y * 1.093, Vector3(0.963, 0.08, 0.135), OCHRE, 0.018)
	for s in [-1, 1]:
		box(LINE + Vector3(s * 0.43, 1.108, 0), Vector3(0.135, 0.107, 0.177), BRASS, 0.015)
		box(LINE + Vector3(s * 0.43, 1.17, 0), Vector3(0.061, 0.033, 0.074), lens(WHITE_LIGHT))
		box(LINE + Vector3(s * 0.164, 1.014, 0), Vector3(0.047, 0.17, 0.052), STEEL)
	box(LINE + Y * 1.132, Vector3(0.347, 0.144, 0.184), BRASS, 0.021)
	grate(LINE + Y * 1.208, 0.249, 0.143, 5)
