extends "res://client/models/forge.gd"
## Small equipment that stands against the walls of a working base. Every kind is
## one mesh, drawn many times. Positive Z faces away from the wall.
const KINDS := ["crates", "drums", "lamp", "tarpaulin", "reel", "cabinet", "pallet", "rack"]


func crates() -> void:
	for i in 3:
		var at: Vector3 = [Vector3(-0.055, 0.045, 0), Vector3(0.050, 0.040, 0.008), Vector3(-0.020, 0.123, -0.004)][i]
		var size: Vector3 = [Vector3(0.094, 0.090, 0.086), Vector3(0.086, 0.080, 0.080), Vector3(0.086, 0.066, 0.074)][i]
		var coat: Color = [OCHRE, DECK, paint][i]
		box(at, size, coat, 0.006)
		box(at + Y * size.y * 0.30, Vector3(size.x * 1.03, size.y * 0.10, size.z * 1.03), DARK)
		box(at - Y * size.y * 0.28, Vector3(size.x * 1.03, size.y * 0.10, size.z * 1.03), DARK)
		box(at + Z * size.z * 0.505, Vector3(size.x * 0.34, size.y * 0.22, 0.003), PALE)


func drums() -> void:
	for i in 5:
		var at: Vector3 = [Vector3(-0.072, 0, 0), Vector3(-0.018, 0, 0.018), Vector3(0.036, 0, -0.004),
			Vector3(0.082, 0, 0.020), Vector3(0.006, 0, -0.038)][i]
		var coat: Color = [paint, OCHRE, paint, STEEL, OCHRE][i]
		drum(at + Y * 0.041, 0.024, 0.082, coat, 10)
		drum(at + Y * 0.026, 0.0255, 0.006, DARK, 10)
		drum(at + Y * 0.056, 0.0255, 0.006, DARK, 10)
		drum(at + Y * 0.0835, 0.021, 0.004, ALLOY, 10)


func lamp() -> void:
	box(Y * 0.018, Vector3(0.088, 0.036, 0.070), STONE, 0.008)
	for side: int in [-1, 1]:
		bar(Vector3(side * 0.018, 0.03, 0), Vector3(side * 0.008, 0.56, 0), 0.010, STEEL)
	for i in 5:
		var low := 0.07 + i * 0.096
		var wide := lerpf(0.018, 0.008, low / 0.56)
		bar(Vector3(-wide, low, 0), Vector3(wide, low + 0.08, 0), 0.006, ALLOY)
	box(Vector3(0, 0.568, 0.006), Vector3(0.132, 0.016, 0.022), DARK)
	for i in 3:
		var head := Vector3((i - 1) * 0.045, 0.590, 0.016)
		box(head, Vector3(0.038, 0.032, 0.026), DARK, 0.005, Basis(X, 0.5))
		box(head + Vector3(0, -0.007, 0.0135), Vector3(0.031, 0.024, 0.006), lens(WHITE_LIGHT), 0.0, Basis(X, 0.5))
	box(Vector3(0.040, 0.085, 0.020), Vector3(0.030, 0.060, 0.022), BRASS, 0.004)


func tarpaulin() -> void:
	box(Y * 0.012, Vector3(0.190, 0.024, 0.108), OCHRE, 0.003)
	for i in 3:
		var x := (i - 1) * 0.056
		box(Vector3(x, 0.052 + 0.009 * (i % 2), 0), Vector3(0.060, 0.072, 0.092), TEAL if i == 1 else Color("4d5a45"), 0.020)
	box(Y * 0.055, Vector3(0.196, 0.006, 0.102), BLACK)
	for side: int in [-1, 1]:
		box(Vector3(side * 0.045, 0.060, 0.050), Vector3(0.008, 0.078, 0.008), BRASS)


func reel() -> void:
	for side: int in [-1, 1]:
		tube(Vector3(side * 0.040, 0.066, 0), Vector3(side * 0.050, 0.066, 0), 0.064, OCHRE, 14)
	tube(Vector3(-0.040, 0.066, 0), Vector3(0.040, 0.066, 0), 0.044, BLACK, 12)
	tube(Vector3(-0.056, 0.066, 0), Vector3(0.056, 0.066, 0), 0.013, ALLOY, 8)
	box(Vector3(0.0, 0.006, 0.058), Vector3(0.120, 0.012, 0.022), DECK)


func cabinet() -> void:
	box(Y * 0.010, Vector3(0.166, 0.020, 0.084), STONE, 0.004)
	box(Vector3(-0.030, 0.076, 0), Vector3(0.090, 0.112, 0.062), PALE, 0.006)
	box(Vector3(0.050, 0.060, 0), Vector3(0.056, 0.080, 0.056), STEEL, 0.006)
	for i in 4:
		box(Vector3(0.050, 0.036 + i * 0.016, 0.0295), Vector3(0.044, 0.005, 0.004), DARK)
	box(Vector3(-0.030, 0.076, 0.032), Vector3(0.003, 0.100, 0.004), DARK)
	box(Vector3(-0.052, 0.100, 0.032), Vector3(0.016, 0.016, 0.003), BRASS)
	drum(Vector3(-0.030, 0.139, 0), 0.007, 0.014, lens(BEACON), 8)


func pallet() -> void:
	for i in 3:
		box(Vector3((i - 1) * 0.052, 0.008, 0), Vector3(0.014, 0.016, 0.100), OCHRE)
	box(Y * 0.019, Vector3(0.126, 0.007, 0.104), OCHRE)
	for row in 2:
		for i in 4 - row:
			var x := (i - (3 - row) * 0.5) * 0.030
			tube(Vector3(x, 0.037 + row * 0.027, -0.046), Vector3(x, 0.037 + row * 0.027, 0.046), 0.0135, STEEL if row else ALLOY, 8)


func rack() -> void:
	for side: int in [-1, 1]:
		bar(Vector3(side * 0.090, 0, -0.018), Vector3(side * 0.090, 0.130, -0.018), 0.010, paint)
		bar(Vector3(side * 0.090, 0, 0.030), Vector3(side * 0.090, 0.130, -0.018), 0.008, DARK)
	for i in 3:
		var y := 0.030 + i * 0.044
		for j in 3 - i % 2:
			bar(Vector3(-0.098, y, -0.004 + j * 0.013), Vector3(0.098, y, -0.004 + j * 0.013), 0.010, [ALLOY, OCHRE, STEEL][i])


static func build(kind: String, team: Color) -> ArrayMesh:
	# A static function cannot name its own script, so load the cached one.
	var forge = load("res://client/models/props.gd").new(team)
	forge.call(kind)
	return forge.finish()
