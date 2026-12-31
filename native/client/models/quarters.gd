extends "res://client/models/forge.gd"
## Crew quarters. Three residential lots share a garden, footpaths and lighting.
## Rendered walls, recessed glazing and planted ground keep a domestic scale.

const PLASTER := Color("a39a86", 0.93)
const BRICK := Color("7d4d3b", 0.93)
const TILES := Color("8b877c", 0.96)
const LAWN := Color("4f5c33", 0.93)
const NEEDLES := Color("324a30", 0.93)
const LIME := Color("596b38", 0.93)
const LAMP := Color("d9a35c")
const BARK := Color("55432f", 0.93)
const GRAVEL := Color("5f5f5b", 0.93)
const SHEET_TANK := Color("7b7c78", 0.99)
const WATER := Color("2d4a4c", 0.95)


func district() -> void:
	box(Y * 0.032, Vector3(1.346, 0.094, 1.244), TILES.darkened(0.35), 0.06)
	box(Y * 0.085, Vector3(1.314, 0.064, 1.204), TILES, 0.05)
	box(Y * 0.121, Vector3(1.234, 0.031, 1.124), LAWN, 0.035)
	box(Y * 0.143, Vector3(0.115, 0.015, 1.132), TILES)
	box(Y * 0.143, Vector3(1.213, 0.014, 0.09), TILES)
	box(Vector3(0, 0.122, 0.594), Vector3(0.243, 0.047, 0.09), STONE, 0.006)
	for s in [-1, 1]:
		_street_light(Vector3(s * 0.085, 0.14, 0.5), -s)
		_street_light(Vector3(s * 0.085, 0.14, -0.5), -s)
		_tree(Vector3(s * 0.565, 0.123, -0.026), 0.296)
		_tree(Vector3(s * 0.565, 0.125, -0.48), 0.271)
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
		# Glazed bridge joining the two larger blocks.
		var link := Vector3(0, 0.798, -0.256)
		box(link, Vector3(0.224, 0.1, 0.12), GLASS)
		for s in [-1, 1]:
			box(link + Y * s * 0.056, Vector3(0.224, 0.018, 0.142), STONE)
			for i in 5:
				box(link + Vector3((i - 2) * 0.045, 0, s * 0.062), Vector3(0.007, 0.1, 0.008), DARK)
		box(link + Vector3(0.022, 0, 0.061), Vector3(0.036, 0.07, 0.004), lens(LAMP))


func _street_light(at: Vector3, reach: int) -> void:
	drum(at + Y * 0.01, 0.014, 0.024, DARK, 8)
	tube(at, at + Y * 0.23, 0.007, DECK, 6, 0.005)
	bar(at + Y * 0.23, at + Vector3(reach * 0.045, 0.238, 0), 0.007, DECK)
	box(at + Vector3(reach * 0.045, 0.236, 0), Vector3(0.032, 0.008, 0.016), DARK)
	box(at + Vector3(reach * 0.045, 0.23, 0), Vector3(0.024, 0.005, 0.012), lens(WHITE_LIGHT))


func _garden() -> void:
	# The park stays open even when every residential lot is at capacity.
	drum(Vector3(0.265, 0.14, 0.228), 0.19, 0.012, TILES, 20)
	drum(Vector3(0.265, 0.155, 0.228), 0.128, 0.034, STONE, 20)
	drum(Vector3(0.265, 0.171, 0.228), 0.112, 0.006, WATER, 20)
	drum(Vector3(0.265, 0.19, 0.228), 0.02, 0.05, STONE, 12, 0.014)
	drum(Vector3(0.265, 0.217, 0.228), 0.046, 0.009, STONE, 14)
	box(Vector3(0.265, 0.141, 0.42), Vector3(0.06, 0.01, 0.24), TILES)
	for x in [0.13, 0.4]:
		# Slatted bench on two cast supports.
		var bench := Vector3(x, 0.139, 0.43)
		for i in 3:
			box(bench + Vector3(0, 0.034, (i - 1) * 0.014), Vector3(0.12, 0.006, 0.01), BARK.lightened(0.15))
		box(bench + Vector3(0, 0.054, 0.024), Vector3(0.12, 0.02, 0.005), BARK.lightened(0.15))
		for s in [-1, 1]:
			box(bench + Vector3(s * 0.045, 0.016, 0), Vector3(0.008, 0.032, 0.04), DARK)
	_tree(Vector3(0.503, 0.124, 0.35), 0.438)
	_tree(Vector3(0.526, 0.121, 0.135), 0.264)
	_tree(Vector3(-0.553, 0.124, 0.447), 0.344)
	for i in 8:
		var hedge := Vector3(0.17 + 0.05 * i, 0.158 + sin(i * 2.7) * 0.004, 0.531)
		box(hedge, Vector3(0.056, 0.05, 0.052), NEEDLES if i % 3 else LIME, 0.015, Basis(Y, sin(i * 1.9) * 0.12))


func _tree(at: Vector3, height: float) -> void:
	# Branching trunk under several irregular crowns.
	var turn := at.x * 17.0 + at.z * 9.0
	var fork := at + Y * height * 0.42
	tube(at, fork, height * 0.04, BARK, 7, height * 0.026)
	for i in 6:
		var spin := Basis(Y, turn + i * 2.4)
		var reach := height * (0.13 if i < 4 else 0.04)
		var crown := at + spin.x * reach + Y * height * (0.42 + i * 0.075)
		if i < 3:
			tube(fork - Y * height * 0.06, crown + Y * height * 0.1, height * 0.018, BARK, 5, height * 0.009)
		var r := height * (0.165 - i * 0.009)
		var leaf := NEEDLES.lerp(LIME, 0.12 + 0.14 * i)
		var lean := spin * Basis(X, 0.28 + sin(turn + i) * 0.2)
		lathe(crown, [Vector2(r * 0.45, 0), Vector2(r * 0.94, r * 0.4), Vector2(r, r * 0.8),
			Vector2(r * 0.7, r * 1.35), Vector2(r * 0.2, r * 1.62)],
			[leaf.darkened(0.3), leaf.darkened(0.12), leaf, leaf.lightened(0.05)], 7, lean)


func _cottage(at: Vector3) -> void:
	box(at + Y * 0.02, Vector3(0.417, 0.04, 0.425), TILES, 0.01)
	box(at + Y * 0.055, Vector3(0.376, 0.05, 0.365), BRICK, 0.004)
	box(at + Y * 0.182, Vector3(0.366, 0.225, 0.355), PLASTER, 0.004)
	for s in [-1, 1]:
		# The ridge runs along Z. Close the triangular gable under each eave.
		var end: Vector3 = at + Z * (s * 0.176)
		var gable: PackedVector3Array = [end + Y * 0.418, end + Vector3(s * 0.179, 0.289, 0),
			end + Vector3(-s * 0.179, 0.289, 0)]
		_face(gable, PLASTER)
		box(end + Vector3(0, 0.345, s * 0.004), Vector3(0.05, 0.036, 0.012), DARK)
		for i in 3:
			box(end + Vector3(0, 0.335 + i * 0.01, s * 0.011), Vector3(0.044, 0.004, 0.006), PALE)
		for i in 2:
			kit_window(at + Vector3(s * 0.186, 0.2, -0.078 + i * 0.155), 0.075, 0.09, 2, X * s,
				LAMP if (i + s) % 3 == 0 else Color.TRANSPARENT)
			box(at + Vector3(s * 0.19, 0.148, -0.078 + i * 0.155), Vector3(0.026, 0.008, 0.094), TILES)
		kit_window(at + Vector3(s * 0.115, 0.2, 0.182), 0.066, 0.085, 2, Z, LAMP if s > 0 else Color.TRANSPARENT)
		kit_window(at + Vector3(s * 0.09, 0.2, -0.182), 0.075, 0.085, 2, -Z)
		var angle := Basis(Z, s * -0.592)
		var roof := at + Vector3(s * 0.107, 0.345, 0)
		box(roof, Vector3(0.273, 0.018, 0.441), DARK, 0, angle)
		# Overlapping courses give the painted shingles a real roof thickness.
		for j in 6:
			var course := roof + angle * Vector3(s * ((j + 0.5) / 6.0 - 0.5) * 0.268, 0.015, 0)
			box(course, Vector3(0.054, 0.011, 0.446), kit_coat(paint.darkened(0.14 + 0.14 * (j % 2)), FINISH_MATTE), 0,
				angle * Basis(Z, s * 0.13))
		tube(at + Vector3(s * 0.222, 0.267, -0.22), at + Vector3(s * 0.222, 0.267, 0.22), 0.009, PALE, 6)
		tube(at + Vector3(s * 0.194, 0.04, 0.19), at + Vector3(s * 0.194, 0.265, 0.19), 0.006, PALE, 6)
	tube(at + Vector3(0, 0.434, -0.223), at + Vector3(0, 0.434, 0.223), 0.013, trim, 8)
	kit_door(at + Vector3(0, 0.05, 0.184))
	box(at + Vector3(0, 0.292, 0.222), Vector3(0.135, 0.01, 0.09), trim, 0, Basis(X, 0.2))
	for i in 2:
		box(at + Vector3(0, 0.044 - i * 0.02, 0.21 + i * 0.026), Vector3(0.13, 0.02, 0.04), TILES)
	var stack := at + Vector3(0.089, 0.384, -0.099)
	box(stack, Vector3(0.058, 0.18, 0.062), BRICK)
	box(stack + Y * 0.09, Vector3(0.07, 0.014, 0.074), TILES)
	for s in [-1, 1]:
		drum(stack + Vector3(0, 0.111, s * 0.014), 0.01, 0.03, BRICK, 8)


func _apartments(at: Vector3, floors: int, penthouse := false) -> void:
	box(at + Y * 0.02, Vector3(0.445, 0.04, 0.432), TILES, 0.01)
	var height := 0.209 * floors + 0.045
	box(at + Y * (height * 0.5), Vector3(0.377, height, 0.361), PLASTER, 0.006)
	box(at + Y * 0.075, Vector3(0.384, 0.09, 0.368), BRICK, 0.006)
	# Painted stairwell spine identifies the block without coloring every wall.
	box(at + Vector3(-0.166, height * 0.5 + 0.02, 0.176), Vector3(0.05, height + 0.04, 0.03), paint, 0.004)
	box(at + Vector3(0.166, height * 0.5 + 0.02, -0.176), Vector3(0.05, height + 0.04, 0.03), paint, 0.004)
	tube(at + Vector3(0.196, 0.03, 0.18), at + Vector3(0.196, height, 0.18), 0.006, STEEL, 6)
	for story in floors:
		_story(at + Y * (0.149 + 0.209 * story), story, floors)
	kit_door(at + Vector3(0.02, 0.04, 0.188))
	box(at + Vector3(0.02, 0.272, 0.222), Vector3(0.15, 0.012, 0.09), trim)
	# Parapet, coping and gravel roof with ordinary building services.
	var top := at + Y * height
	box(top + Y * 0.012, Vector3(0.39, 0.05, 0.374), PLASTER, 0.004)
	box(top + Y * 0.034, Vector3(0.402, 0.014, 0.386), paint, 0.006)
	box(top + Y * 0.0385, Vector3(0.35, 0.012, 0.334), GRAVEL)
	kit_cooler(top + Vector3(-0.09, 0.044, 0.075), Vector3(0.1, 0.055, 0.1))
	if penthouse:
		var tank := top + Vector3(0.067, 0.138, -0.067)
		for i in 4:
			var leg := Basis(Y, (i + 0.5) * PI / 2).x * 0.07
			bar(top + Vector3(0.067, 0.04, -0.067) + leg, tank + leg - Y * 0.05, 0.009, STEEL)
		drum(tank + Y * 0.01, 0.079, 0.12, SHEET_TANK, 16)
		for y in [-0.03, 0.05]:
			drum(tank + Y * y, 0.081, 0.007, STEEL, 16)
		drum(tank + Y * 0.083, 0.084, 0.028, STEEL, 16, 0.014)
		aerial(at + Vector3(-0.119, height + 0.04, -0.127), 0.292)
	else:
		box(top + Vector3(0.095, 0.085, -0.075), Vector3(0.13, 0.09, 0.14), PLASTER, 0.004)
		box(top + Vector3(0.095, 0.135, -0.075), Vector3(0.144, 0.012, 0.154), DARK)
		box(top + Vector3(0.095, 0.075, -0.002), Vector3(0.05, 0.07, 0.008), DECK)
	for i in 2:
		var panel := top + Vector3(0.06 + i * 0.075, 0.066, 0.09)
		box(panel, Vector3(0.066, 0.007, 0.12), ALLOY, 0, Basis(X, 0.32))
		box(panel + Vector3(0, 0.005, 0.001), Vector3(0.06, 0.004, 0.112), GLASS, 0, Basis(X, 0.32))


func _story(center: Vector3, story: int, floors: int) -> void:
	for side in [-1, 1]:
		var out: Vector3 = Z * side
		for i in 3:
			# Irregular occupancy avoids an evenly glowing toy facade.
			var lit: bool = (story * 5 + i * 3 + floors + side) % 7 < 2
			var pane: Vector3 = center + out * 0.182 + X * ((i - 1) * 0.094 + side * 0.022)
			kit_window(pane, 0.066, 0.1, 2, out, LAMP if lit else Color.TRANSPARENT)
		for i in 2:
			var lit: bool = (story * 3 + i * 5 + side + floors) % 6 == 0
			kit_window(center + Vector3(side * 0.19, 0, (i - 0.5) * 0.15), 0.08, 0.1, 2, X * side,
				LAMP if lit else Color.TRANSPARENT)
	# Thin slab edge and a projecting balcony with a steel balustrade.
	box(center + Y * 0.094, Vector3(0.39, 0.012, 0.374), TILES)
	if story > 0:
		var deck := center + Vector3(0.022, -0.068, 0.218)
		box(deck, Vector3(0.29, 0.014, 0.075), TILES)
		box(deck + Vector3(0, 0.03, 0.036), Vector3(0.29, 0.038, 0.005), paint)
		bar(deck + Vector3(-0.145, 0.062, 0.036), deck + Vector3(0.145, 0.062, 0.036), 0.007, DARK)
		for x in [-0.143, 0, 0.143]:
			box(deck + Vector3(x, 0.03, 0.036), Vector3(0.007, 0.065, 0.007), DARK)
		for x in [-0.143, 0.143]:
			bar(deck + Vector3(x, 0.062, -0.034), deck + Vector3(x, 0.062, 0.036), 0.007, DARK)
	box(center + Vector3(-0.207, -0.075, -0.13), Vector3(0.032, 0.035, 0.05), PALE)
