extends "res://client/models/forge.gd"
## Crew quarters. Three residential lots share a garden, footpaths and lighting.

const PLASTER := Color("e9d6b5")
const BRICK := Color("b46443")
const TILES := Color("c3b599")
const LAWN := Color("6e983f")
const NEEDLES := Color("31724d")
const LIME := Color("83b749")
const LAMP := Color("fa9b42")


func district() -> void:
	box(Y * 0.032, Vector3(1.346, 0.094, 1.244), DECK, 0.142)
	box(Y * 0.085, Vector3(1.314, 0.064, 1.204), TILES, 0.124)
	box(Y * 0.121, Vector3(1.214, 0.031, 1.104), LAWN, 0.095)
	box(Y * 0.143, Vector3(0.125, 0.015, 1.132), TILES)
	box(Y * 0.143, Vector3(1.213, 0.014, 0.104), TILES)
	box(Vector3(0, 0.122, 0.594), Vector3(0.243, 0.047, 0.128), STONE, 0.015)
	for s in [-1, 1]:
		var light := Vector3(s * 0.121, 0.164, 0.545)
		drum(light, 0.033, 0.095, DECK, 6)
		drum(light + Y * 0.066, 0.029, 0.063, lens(WHITE_LIGHT), 8)
		drum(light + Y * 0.098, 0.043, 0.022, paint, 8)
		_tree(Vector3(s * 0.554, 0.123, -0.026), 0.296)
		_tree(Vector3(s * 0.547, 0.125, -0.431), 0.271)
	_garden()
	var north := Vector3(-0.275, 0.135, -0.267)
	var east := Vector3(0.276, 0.135, -0.267)
	var west := Vector3(-0.271, 0.135, 0.266)
	if rank == 1:
		_cottage(north)
		_cottage(east)
		_cottage(west)
	elif rank == 2:
		_apartments(north, 3)
		_apartments(east, 2)
		_cottage(west)
	else:
		_apartments(north, 5, true)
		_apartments(east, 4)
		_apartments(west, 2)
		# Elevated corridor joining the two larger blocks.
		var link := Vector3(0, 0.798, -0.256)
		box(link, Vector3(0.224, 0.109, 0.142), GLASS)
		box(link + Y * 0.065, Vector3(0.218, 0.042, 0.166), paint)
		for i in 3:
			box(link + Vector3((i - 1) * 0.052, 0, 0.073), Vector3(0.037, 0.059, 0.009), lens(TEAL))


func _garden() -> void:
	# The park stays open even when every residential lot is at capacity.
	drum(Vector3(0.265, 0.15, 0.228), 0.136, 0.045, STONE, 12)
	drum(Vector3(0.265, 0.179, 0.228), 0.114, 0.023, TEAL, 12)
	drum(Vector3(0.265, 0.212, 0.228), 0.044, 0.084, PALE, 8, 0.02)
	drum(Vector3(0.265, 0.254, 0.228), 0.064, 0.021, CYAN, 8)
	for i in 3:
		box(Vector3(0.262, 0.158 + i * 0.009, 0.43 + i * 0.028),
			Vector3(0.201, 0.023, 0.024), BRICK)
	for x in [0.196, 0.324]:
		box(Vector3(x, 0.159, 0.469), Vector3(0.026, 0.064, 0.091), DARK)
	_tree(Vector3(0.483, 0.124, 0.35), 0.438)
	_tree(Vector3(0.506, 0.121, 0.155), 0.264)
	_tree(Vector3(-0.543, 0.124, 0.407), 0.344)
	for i in 4:
		var hedge := Vector3(0.207 + 0.089 * i, 0.174, 0.531)
		box(hedge, Vector3(0.093, 0.089, 0.061), NEEDLES if i % 2 else LIME, 0.022)


func _tree(at: Vector3, height: float) -> void:
	drum(at + Y * (0.185 * height), height * 0.069, 0.38 * height, OCHRE, 6)
	lathe(at, [Vector2(0.167, 0.238) * height, Vector2(0.276, 0.456) * height,
		Vector2(0.233, 0.754) * height, Vector2(0.126, 0.994) * height],
		[NEEDLES.darkened(0.17), NEEDLES, LIME], 7)


func _cottage(at: Vector3) -> void:
	box(at + Y * 0.037, Vector3(0.417, 0.075, 0.425), STONE, 0.026)
	box(at + Y * 0.164, Vector3(0.366, 0.261, 0.355), PLASTER, 0.017)
	for s in [-1, 1]:
		# The ridge runs along Z. Close the triangular gable under each eave.
		var end: Vector3 = at + Z * (s * 0.176)
		_face([end + Y * 0.418, end + Vector3(s * 0.179, 0.289, 0),
			end + Vector3(-s * 0.179, 0.289, 0)], PLASTER)
		box(end + Vector3(0, 0.335, s * 0.006), Vector3(0.063, 0.039, 0.017), trim)
		for i in 2:
			var window := at + Vector3(s * 0.184, 0.191, -0.078 + i * 0.155)
			box(window, Vector3(0.025, 0.124, 0.109), DECK)
			box(window + X * (s * 0.011), Vector3(0.017, 0.089, 0.077), lens(LAMP))
		var frame := at + Vector3(s * 0.11, 0.192, 0.183)
		box(frame, Vector3(0.089, 0.109, 0.022), DECK)
		box(frame + Z * 0.012, Vector3(0.059, 0.079, 0.011), lens(LAMP))
		var angle := Basis(Z, s * -0.592)
		var roof := at + Vector3(s * 0.107, 0.348, 0)
		box(roof, Vector3(0.273, 0.042, 0.441), trim, 0.015, angle)
		for j in 4:
			var tile := roof + Vector3(0, 0, (j - 1.5) * 0.106) + angle.y * 0.022
			box(tile, Vector3(0.262, 0.027, 0.096), paint, 0.007, angle)
	box(at + Vector3(0, 0.436, 0), Vector3(0.051, 0.043, 0.442), trim, 0.009)
	box(at + Vector3(0, 0.132, 0.189), Vector3(0.077, 0.161, 0.028), trim)
	box(at + Vector3(0, 0.234, 0.206), Vector3(0.127, 0.031, 0.078), paint)
	box(at + Vector3(0, 0.046, 0.213), Vector3(0.122, 0.042, 0.057), TILES)
	box(at + Vector3(0.089, 0.384, -0.099), Vector3(0.069, 0.176, 0.071), BRICK)
	box(at + Vector3(0.089, 0.472, -0.099), Vector3(0.086, 0.023, 0.085), DECK)


func _apartments(at: Vector3, floors: int, penthouse := false) -> void:
	box(at + Y * 0.04, Vector3(0.445, 0.08, 0.432), DECK, 0.037)
	var height := 0.209 * floors + 0.045
	box(at + Y * (height * 0.5), Vector3(0.377, height, 0.361), PLASTER, 0.028)
	for side in [-1, 1]:
		box(at + Vector3(side * 0.166, height * 0.5, 0.172),
			Vector3(0.036, height, 0.051), trim)
		box(at + Vector3(side * 0.166, height * 0.5, -0.17),
			Vector3(0.036, height, 0.046), STEEL)
	for story in floors:
		var center := at + Y * (0.149 + 0.209 * story)
		for side in [-1, 1]:
			var pane: Vector3 = center + Z * (side * 0.182)
			box(pane, Vector3(0.311, 0.137, 0.019), GLASS)
			for i in 3:
				var color := TEAL if (story + i * 2 + floors) % 4 == 0 else LAMP
				box(pane + Vector3((i - 1) * 0.099, 0, side * 0.011),
					Vector3(0.078, 0.094, 0.014), lens(color))
			var side_wall: Vector3 = center + X * (side * 0.193)
			box(side_wall, Vector3(0.018, 0.132, 0.262), DARK)
			for i in 2:
				box(side_wall + Vector3(side * 0.009, 0, (i - 0.5) * 0.126),
					Vector3(0.017, 0.091, 0.091), lens(TEAL if (story + i) % 2 else LAMP))
		box(center + Y * 0.094, Vector3(0.426, 0.029, 0.416), PALE, 0.018)
		box(center + Vector3(0, -0.061, 0.217), Vector3(0.315, 0.056, 0.05), paint)
	box(at + Y * (height + 0.02), Vector3(0.437, 0.065, 0.431), paint, 0.027)
	box(at + Y * (height + 0.058), Vector3(0.338, 0.036, 0.329), trim, 0.017)
	grate(at + Vector3(-0.073, height + 0.075, 0.022), 0.128, 0.212, 4)
	if penthouse:
		var tank := at + Vector3(0.067, height + 0.138, -0.067)
		drum(tank, 0.089, 0.166, PALE, 10)
		drum(tank + Y * 0.066, 0.092, 0.035, paint, 10)
		drum(tank + Y * 0.096, 0.091, 0.031, ALLOY, 10, 0.024)
		aerial(at + Vector3(-0.119, height + 0.066, -0.127), 0.292)
	else:
		box(at + Vector3(0.086, height + 0.097, -0.04), Vector3(0.11, 0.083, 0.191), PALE, 0.015)
