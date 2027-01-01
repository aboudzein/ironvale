extends "res://client/models/machinery.gd"
## Barracks. A long two-storey block looks over its drill square. A squad marches
## there and forms up at the porch as training ends, when the doors slide apart.
## The plan grows around the square: an armoury wing at level two closes the
## right side, and a second block at level three closes the left.
##
## Positive Z faces the parade ground.

const HEIGHT := [0.74, 0.92, 1.10]
## The Union's flag stands at the back, past the end of the block.
const MAST := [Vector3(0.665, 0.10, -0.555), 0.98, Vector2(0.42, 0.25)]
## Gone from a building site and a ruin.
const LOOSE := ["Squad", "StepA", "StepB"]
const GROUND := 0.124
const RENDERED := Color("b3a98f", 0.96)
const DADO := Color("7b7362", 0.96)
const ROOF := Color("62654f", 0.92)
const DRILL := Color("57544e", 0.93)
const SAND := Color("a8946a", 0.93)
const TIMBER := Color("8a6b45", 0.93)
const KHAKI := Color("5d6045", 0.98)
const OLIVE := Color("4f5a3c", 0.99)
const GREEN := Color("72804d", 0.99)
const SKIN := Color("a87c5c", 0.93)
const ROOM := Color("d9a866")

const BLOCK := Vector3(0.06, 0, -0.40)
const DOOR := Vector3(0.06, 0.245, -0.118)
const PARADE := Vector3(0.02, 0, 0.27)
## Hip height of a marching figure. Legs shear about it, so boots stay down.
const HIP := 0.066
const MUSTER := Vector3(0.06, 0, 0.135)


static func parts(level: int, team: Color) -> Array:
	var list := []
	var body = new(team, level)
	body._barracks()
	add(list, "Body", body)
	for i in 2:
		var leaf = new(team, level)
		leaf._leaf(i * 2 - 1)
		add(list, "Door%d" % i, leaf, DOOR)
	var squad = new(team, level)
	var left = new(team, level)
	var right = new(team, level)
	for post: Vector3 in _ranks(level):
		squad._soldier(post)
		left._leg(post, -1)
		right._leg(post, 1)
	add(list, "Squad", squad)
	add(list, "StepA", left)
	add(list, "StepB", right)
	if level == 3:
		for i in 2:
			var lamp = new(team, level)
			lamp._searchlight()
			add(list, "Light%d" % i, lamp, _lamps()[i])
	return list


## Places in the squad around its own center, which faces +Z.
static func _ranks(level: int) -> Array:
	var posts := []
	for row in 2 if level == 1 else 3:
		for file in 3:
			posts.append(Vector3((file - 1) * 0.088, 0, ((1 if level == 1 else 2) * 0.5 - row) * 0.095))
	return posts


## One watch light on its own mast, one on the lookout's roof.
static func _lamps() -> Array[Vector3]:
	return [Vector3(-0.655, 0.99, 0.575), Vector3(0.12, 1.088, -0.19)]


static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	var training := not str(state.get("busy", "")).is_empty()
	var progress: float = state.get("progress", 0.0)
	# They fall in at the porch for the last stretch. The doors wait for 0.9.
	var fall_in := smoothstep(0.78, 0.88, progress) if training else 0.0
	var open := smoothstep(0.90, 0.95, progress)
	for i in 2:
		put(model, "Door%d" % i, DOOR + X * ((i * 2 - 1) * open * 0.088))
	_march(model, time if active(state) else 0.0, active(state), fall_in)
	for i in 2:
		var sweep := 0.55 * sin(time * 0.5 + i * 2.1) if active(state) else 0.0
		put(model, "Light%d" % i, _lamps()[i], Basis(Y, (2.3 if i == 0 else 0.1) + sweep))


## Up the square, wheel about, and back. At rest the squad stands easy.
static func _march(model: Node3D, time: float, on: bool, fall_in: float) -> void:
	const PACE := 0.13
	const WHEEL := 1.5
	var reach := 0.19
	var leg := reach * 2.0 / PACE
	var lap := fposmod(time + leg * 0.5, (leg + WHEEL) * 2.0)
	var back := lap >= leg + WHEEL
	var t := lap - (leg + WHEEL if back else 0.0)
	var x := clampf(t / leg, 0.0, 1.0) * reach * 2.0 - reach
	var heading := PI * 0.5 + PI * smoothstep(leg, leg + WHEEL, t)
	if back:
		x = -x
		heading += PI
	var at := PARADE + X * x
	var stride := 0.42 if on else 0.0
	if fall_in > 0.0:
		at = at.lerp(MUSTER, fall_in)
		heading = lerp_angle(heading, 0.0, fall_in)
		stride *= 1.0 - smoothstep(0.9, 1.0, fall_in)
	var turn := Basis(Y, heading)
	at.y = GROUND + 0.004
	var swing := sin(time * 5.6) * stride
	put(model, "Squad", at + Y * (HIP + absf(swing) * 0.008), turn)
	for side in 2:
		var lean := swing if side == 0 else -swing
		put(model, "StepA" if side == 0 else "StepB", at + Y * HIP, turn * Basis(X, Vector3(0, 1, lean), Z))


static func vents(_level: int) -> Array:
	return [[Vector3(0.50, 0.86, -0.47), "steam"]]


static func fires(level: int) -> Array[Vector3]:
	var spots: Array[Vector3] = [Vector3(0.40, 0.70, -0.34)]
	if level > 1:
		spots.append(Vector3(0.56, 0.42, -0.02))
	if level > 2:
		spots.append(Vector3(-0.54, 0.67, 0.10))
	spots.append(Vector3(-0.24, 0.72, -0.36))
	return spots


func _barracks() -> void:
	lot(1.46, 1.34, Color("8f8266", 0.93))
	_square()
	_long_block()
	_porch()
	lattice(Vector3(-0.625, GROUND, -0.50), 0.86 + rank * 0.14, 0.055, 7)
	for i in rank:
		var dish := Vector3(-0.625, 0.66 + i * 0.14, -0.45)
		tube(dish, dish + Vector3(0.012, 0, 0.022), 0.042, WHITE, 10, 0.034)
	if rank == 1:
		_kit_store()
	else:
		_armoury()
	if rank < 3:
		_obstacle_course()
	else:
		_second_block()
		_light_mast(_lamps()[0])


func _square() -> void:
	box(PARADE + Y * (GROUND + 0.001), Vector3(0.80, 0.008, 0.62), DRILL)
	for s in [-1, 1]:
		stripe(PARADE + Vector3(-0.37, GROUND + 0.004, s * 0.28), PARADE + Vector3(0.37, GROUND + 0.004, s * 0.28), 0.014)
		stripe(PARADE + Vector3(s * 0.37, GROUND + 0.004, -0.28), PARADE + Vector3(s * 0.37, GROUND + 0.004, 0.28), 0.014)
	for i in 5:
		for s in [-1, 1]:
			box(PARADE + Vector3((i - 2) * 0.14, GROUND + 0.006, s * 0.19), Vector3(0.045, 0.003, 0.012), MARK)
	# Path from the porch to the square.
	box(Vector3(DOOR.x, GROUND + 0.003, -0.06), Vector3(0.24, 0.008, 0.10), PRECAST)


## Two storeys under a long gable roof, with a gallery along the upper floor.
func _long_block() -> void:
	var at := BLOCK + Y * GROUND
	var half := 0.60
	box(at + Y * 0.03, Vector3(half * 2 + 0.03, 0.06, 0.37), DADO, 0.006)
	box(at + Y * 0.24, Vector3(half * 2, 0.42, 0.34), RENDERED, 0.004)
	box(at + Y * 0.235, Vector3(half * 2 + 0.014, 0.022, 0.354), DADO)
	for i in 9:
		var x := (i - 4) * 0.13
		if absf(x) < 0.15:
			continue
		for story in 2:
			var lit := (i * 3 + story * 5) % 7 < 2
			_window(at + Vector3(x, 0.145 + story * 0.20, 0.172), 0.062, 0.088, Z, lit)
	for i in 8:
		for story in 2:
			_window(at + Vector3((i - 3.5) * 0.145, 0.15 + story * 0.20, -0.172), 0.062, 0.08, -Z, false)
	for s in [-1, 1]:
		for story in 2:
			_window(at + Vector3(s * (half + 0.002), 0.145 + story * 0.20, 0.02), 0.09, 0.085, X * s, story == 1)
	_gable(at + Y * 0.45, half * 2, 0.34, 0.15)
	_gallery(at)
	# Kitchen flue at the mess-room end.
	var flue := Vector3(0.50, 0, -0.47)
	box(flue + Y * 0.72, Vector3(0.07, 0.22, 0.07), DADO)
	box(flue + Y * 0.835, Vector3(0.084, 0.018, 0.084), PRECAST)
	drum(flue + Y * 0.85, 0.02, 0.02, SOOT, 8)


func _window(at: Vector3, width: float, height: float, out: Vector3, lit: bool) -> void:
	var axis := Basis(Y.cross(out), Y, out)
	box(at, Vector3(width, height, 0.01), lens(ROOM) if lit else GLASS, 0, axis)
	box(at + axis * Vector3(0, 0, 0.005), Vector3(0.007, height, 0.008), WHITE, 0, axis)
	box(at + axis * Vector3(0, -height * 0.54, 0.008), Vector3(width + 0.018, 0.01, 0.022), PRECAST, 0, axis)


## Pitched roof along X over walls of the given depth. Painted bands cross it.
func _gable(at: Vector3, length: float, depth: float, rise: float, axis := Basis.IDENTITY, bands := [-0.45, -0.16, 0.16, 0.45]) -> void:
	var half := depth * 0.5
	for s: float in [-1.0, 1.0]:
		var end := at + axis * (X * (s * length * 0.5))
		var a := end + axis * Vector3(0, 0, half)
		var b := end + axis * Vector3(0, 0, -half)
		var peak := end + Y * rise
		_face([peak, b, a] if s > 0 else [peak, a, b], RENDERED)
		box(end + axis * Vector3(s * 0.004, rise * 0.36, 0), Vector3(0.01, 0.045, 0.05), SOOT, 0, axis)
	var slope := atan2(rise, half)
	var width := Vector2(half, rise).length() + 0.045
	for s in [-1, 1]:
		var tilt := axis * Basis(X, s * slope)
		var middle := at + axis * Vector3(0, rise * 0.5 - 0.004, s * (half * 0.5 + 0.012))
		box(middle + tilt * Y * 0.012, Vector3(length + 0.07, 0.022, width), ROOF, 0, tilt)
		for band: float in bands:
			box(middle + tilt * Vector3(band * length, 0.025, s * 0.006), Vector3(0.105, 0.007, width - 0.022), kit_coat(paint.darkened(0.1), FINISH_MATTE), 0, tilt)
		tube(at + axis * Vector3(-length * 0.5 - 0.03, -0.018, s * (half + 0.038)), at + axis * Vector3(length * 0.5 + 0.03, -0.018, s * (half + 0.038)), 0.011, DADO, 6)
	tube(at + axis * Vector3(-length * 0.5 - 0.036, rise + 0.012, 0), at + axis * Vector3(length * 0.5 + 0.036, rise + 0.016, 0), 0.019, trim, 6)


## Steel balcony with stairs at both ends, split by the porch.
func _gallery(at: Vector3) -> void:
	for s: float in [-1.0, 1.0]:
		var near := at + Vector3(s * 0.13, 0.235, 0.215)
		var far := at + Vector3(s * 0.50, 0.235, 0.215)
		box((near + far) * 0.5, Vector3(0.37, 0.012, 0.08), ZINC)
		kit_rail(near + Vector3(0, 0.004, 0.036), far + Vector3(0, 0.004, 0.036), KHAKI, 0.075)
		for u in [0.05, 0.55]:
			var post := near.lerp(far, u) + Z * 0.034
			bar(post, Vector3(post.x, GROUND, post.z), 0.011, KHAKI)
		var foot := at + Vector3(s * 0.60, 0.02, 0.215)
		for z in [-0.034, 0.034]:
			bar(far + Vector3(0, 0, z), foot + Z * z + X * s * 0.02, 0.012, KHAKI)
		for i in 6:
			box(far.lerp(foot, (i + 0.5) / 6.0) + X * s * 0.01, Vector3(0.03, 0.006, 0.066), ZINC)


## The entrance rises over the roof and gains a duty room, then a lookout.
func _porch() -> void:
	var at := Vector3(DOOR.x, GROUND, -0.24)
	var top: float = [0.53, 0.70, 0.84][rank - 1]
	var front := at.z + 0.11
	box(at + Y * (top * 0.5), Vector3(0.27, top, 0.20), RENDERED.darkened(0.08), 0.004)
	for s in [-1, 1]:
		box(at + Vector3(s * 0.118, top * 0.5, 0.104), Vector3(0.036, top, 0.024), accent, 0.004)
	box(at + Y * (top + 0.008), Vector3(0.30, 0.032, 0.23), accent, 0.006)
	box(at + Y * (top + 0.026), Vector3(0.26, 0.008, 0.19), DADO)
	# Lit hall behind the sliding doors.
	box(Vector3(at.x, 0.235, front - 0.012), Vector3(0.20, 0.235, 0.008), SOOT)
	box(Vector3(at.x, 0.235, front - 0.006), Vector3(0.166, 0.22, 0.006), Color("54402b", 0.75))
	box(Vector3(at.x, 0.20, front - 0.003), Vector3(0.062, 0.15, 0.004), Color("b98a50", 0.45))
	box(Vector3(at.x, 0.325, front - 0.001), Vector3(0.11, 0.014, 0.006), lens(WHITE_LIGHT))
	box(Vector3(at.x, 0.353, front + 0.010), Vector3(0.38, 0.016, 0.03), DECK)
	# A thin canopy, its brackets and the owner's chevrons over it.
	box(Vector3(at.x, 0.385, front + 0.05), Vector3(0.34, 0.02, 0.13), accent, 0.008)
	box(Vector3(at.x, 0.373, front + 0.05), Vector3(0.10, 0.008, 0.04), lens(WHITE_LIGHT))
	for s in [-1, 1]:
		bar(Vector3(at.x + s * 0.145, 0.385, front + 0.10), Vector3(at.x + s * 0.145, 0.475, front), 0.009, ZINC)
	livery(Vector3(at.x, 0.525, front + 0.004), 0.58, Basis(X, PI * 0.5))
	for s in [-1, 1]:
		# Sandbagged sentry posts beside the steps.
		for i in 6:
			var layer := i / 2
			var bag := Vector3(at.x + s * 0.18, GROUND + 0.016 + layer * 0.022, front + 0.03 + (i % 2) * 0.062 + (layer % 2) * 0.014)
			box(bag, Vector3(0.042, 0.022, 0.060), SAND.darkened(0.08 * (i % 3)), 0.008)
	if rank > 1:
		for i in 3:
			_window(at + Vector3((i - 1) * 0.07, 0.565, 0.102), 0.048, 0.07, Z, i == 1)
		for s in [-1, 1]:
			_window(at + Vector3(s * 0.137, 0.60, 0), 0.11, 0.07, X * s, true)
	if rank > 2:
		box(at + Y * (top + 0.065), Vector3(0.24, 0.075, 0.17), GLASS, 0.01)
		for s in [-1, 1]:
			for z in [-1, 1]:
				box(at + Vector3(s * 0.116, top + 0.065, z * 0.082), Vector3(0.014, 0.08, 0.014), KHAKI)
		box(at + Vector3(0.05, top + 0.055, 0.087), Vector3(0.09, 0.045, 0.005), lens(TEAL))
		box(at + Y * (top + 0.112), Vector3(0.31, 0.022, 0.24), accent, 0.01)
		aerial(at + Vector3(-0.09, top + 0.12, -0.06), 0.15)


func _leaf(side: int) -> void:
	box(X * (side * 0.0425), Vector3(0.082, 0.20, 0.012), KHAKI.darkened(0.1))
	box(Vector3(side * 0.0425, 0.045, 0.0065), Vector3(0.05, 0.05, 0.004), GLASS.lightened(0.15))
	for y in [-0.05, -0.02]:
		box(Vector3(side * 0.0425, y, 0.0065), Vector3(0.066, 0.008, 0.004), ZINC)
	box(Vector3(side * 0.008, -0.01, 0.009), Vector3(0.006, 0.05, 0.008), ALLOY)


## Crates, a water trailer and a small jeep wait where the armoury will stand.
func _kit_store() -> void:
	var at := Vector3(0.575, GROUND, 0.22)
	for i in 5:
		var crate := at + Vector3(0.02 + 0.012 * (i % 2), 0.032 + (i / 3) * 0.062, -0.26 + (i % 3) * 0.085 + (i / 3) * 0.04)
		box(crate, Vector3(0.13, 0.058, 0.075), OLIVE if i % 2 else TIMBER, 0.003)
		box(crate + Y * 0.030, Vector3(0.016, 0.004, 0.077), SOOT)
	var car := at + Vector3(0.0, 0, 0.16)
	box(car + Y * 0.062, Vector3(0.13, 0.05, 0.27), OLIVE, 0.01)
	box(car + Vector3(0, 0.094, 0.085), Vector3(0.12, 0.022, 0.09), OLIVE, 0.008)
	box(car + Vector3(0, 0.118, 0.034), Vector3(0.118, 0.045, 0.008), GLASS, 0, Basis(X, -0.25))
	box(car + Vector3(0, 0.10, -0.06), Vector3(0.104, 0.05, 0.11), SAND.darkened(0.25), 0.008)
	box(car + Vector3(0, 0.106, 0.10), Vector3(0.05, 0.003, 0.03), MARK)
	for s in [-1, 1]:
		for z in [-0.085, 0.085]:
			tube(car + Vector3(s * 0.05, 0.033, z), car + Vector3(s * 0.076, 0.033, z), 0.033, RUBBER, 10)
		box(car + Vector3(s * 0.045, 0.068, 0.137), Vector3(0.02, 0.016, 0.006), lens(WHITE_LIGHT))


## Blast-walled magazine. Its front stands open over two racks of launchers.
func _armoury() -> void:
	var at := Vector3(0.575, GROUND, -0.02)
	box(at + Y * 0.13, Vector3(0.235, 0.26, 0.34), PRECAST, 0.012, Basis.IDENTITY, 0.014)
	box(at + Y * 0.27, Vector3(0.25, 0.03, 0.36), accent, 0.012)
	box(at + Y * 0.288, Vector3(0.20, 0.012, 0.31), DADO)
	for i in 2:
		drum(at + Vector3((i - 0.5) * 0.10, 0.315, -0.07), 0.026, 0.05, ZINC, 10)
		drum(at + Vector3((i - 0.5) * 0.10, 0.342, -0.07), 0.034, 0.012, DECK, 10, 0.012)
	livery(at + Vector3(0, 0.298, 0.085), 0.55)
	# Steel shutter and the yellow line no one crosses.
	box(at + Vector3(0, 0.10, 0.172), Vector3(0.15, 0.17, 0.012), DECK)
	for i in 5:
		box(at + Vector3(0, 0.036 + i * 0.032, 0.179), Vector3(0.144, 0.020, 0.006), ZINC)
	var rack := at + Vector3(0, 0, 0.35)
	box(rack + Y * 0.004, Vector3(0.25, 0.01, 0.34), PLINTH)
	hazard(rack + Vector3(0, 0.011, 0.155), 0.24, 0.018, 7)
	for s in [-1, 1]:
		bar(rack + Vector3(s * 0.108, 0.01, 0.10), rack + Vector3(s * 0.108, 0.20, -0.07), 0.016, KHAKI)
		bar(rack + Vector3(s * 0.108, 0.01, -0.13), rack + Vector3(s * 0.108, 0.20, -0.07), 0.014, KHAKI)
	for u in [0.18, 0.86]:
		bar(rack + Vector3(-0.12, lerpf(0.01, 0.20, u), lerpf(0.10, -0.07, u)), rack + Vector3(0.12, lerpf(0.01, 0.20, u), lerpf(0.10, -0.07, u)), 0.018, KHAKI)
	var lean := Basis(X, -0.73)
	for i in 4:
		_launcher(rack + Vector3((i - 1.5) * 0.056, 0.135, 0.018), lean)


func _launcher(at: Vector3, axis: Basis) -> void:
	tube(at - axis.y * 0.125, at + axis.y * 0.085, 0.019, GREEN, 8)
	tube(at + axis.y * 0.085, at + axis.y * 0.10, 0.012, SAFETY, 8, 0.026)
	tube(at + axis.y * 0.10, at + axis.y * 0.165, 0.026, accent, 8, 0.005)
	tube(at - axis.y * 0.15, at - axis.y * 0.125, 0.025, SOOT, 8, 0.019)
	box(at + axis * Vector3(0, -0.005, 0.024), Vector3(0.012, 0.035, 0.018), SOOT, 0, axis)


## Wall, hurdles, beam and tyres laid out in sand.
func _obstacle_course() -> void:
	var at := Vector3(-0.545, GROUND, 0.20)
	box(at + Y * 0.001, Vector3(0.25, 0.008, 0.80), SAND)
	# Climbing wall with two ropes.
	var wall := at + Vector3(0, 0, -0.245)
	for i in 4:
		box(wall + Y * (0.028 + i * 0.05), Vector3(0.20, 0.046, 0.022), TIMBER.darkened(0.1 * (i % 2)))
	for s in [-1, 1]:
		bar(wall + Vector3(s * 0.106, 0, 0), wall + Vector3(s * 0.106, 0.225, 0), 0.018, DADO)
		bar(wall + Vector3(s * 0.106, 0, -0.09), wall + Vector3(s * 0.106, 0.19, 0), 0.012, DADO)
		bar(wall + Vector3(s * 0.045, 0.205, 0.012), wall + Vector3(s * 0.045, 0.02, 0.03), 0.007, WHITE)
	for i in 2:
		var hurdle := at + Vector3(0, 0, -0.11 + i * 0.10)
		for s in [-1, 1]:
			bar(hurdle + X * (s * 0.09), hurdle + Vector3(s * 0.09, 0.07, 0), 0.014, TIMBER)
		bar(hurdle + Vector3(-0.105, 0.068, 0), hurdle + Vector3(0.105, 0.068, 0), 0.014, WHITE if i else accent)
	for i in 6:
		var tyre := at + Vector3((i % 2 - 0.5) * 0.085, 0.012, 0.10 + (i / 2) * 0.068)
		drum(tyre, 0.036, 0.022, RUBBER, 10)
		drum(tyre + Y * 0.0115, 0.019, 0.003, SAND.darkened(0.3), 8)
	for i in 2:
		box(at + Vector3((i - 0.5) * 0.09, 0.045, 0.325), Vector3(0.022, 0.09, 0.022), TIMBER)
	box(at + Vector3(0, 0.094, 0.325), Vector3(0.21, 0.018, 0.03), TIMBER)


## Quarters for the second squad, gable toward the gate.
func _second_block() -> void:
	var at := Vector3(-0.545, GROUND, 0.165)
	box(at + Y * 0.03, Vector3(0.27, 0.06, 0.63), DADO, 0.006)
	box(at + Y * 0.215, Vector3(0.245, 0.37, 0.60), RENDERED, 0.004)
	box(at + Y * 0.215, Vector3(0.259, 0.02, 0.614), DADO)
	for i in 4:
		for story in 2:
			if story == 0 and i == 2:
				continue
			_window(at + Vector3(0.124, 0.13 + story * 0.18, (i - 1.5) * 0.14), 0.062, 0.082, X, (i + story * 2) % 4 == 0)
			_window(at + Vector3(-0.124, 0.13 + story * 0.18, (i - 1.5) * 0.14), 0.062, 0.082, -X, false)
	kit_door(at + Vector3(0.126, 0.02, 0.07), X)
	box(at + Vector3(0.155, 0.255, 0.07), Vector3(0.08, 0.012, 0.15), accent)
	for story in 2:
		_window(at + Vector3(0, 0.13 + story * 0.18, 0.302), 0.09, 0.085, Z, story == 0)
	_gable(at + Y * 0.40, 0.60, 0.245, 0.12, Basis(Y, PI * 0.5), [-0.38, 0.0, 0.38])


func _light_mast(at: Vector3) -> void:
	var foot := Vector3(at.x, GROUND, at.z)
	box(foot + Y * 0.02, Vector3(0.07, 0.04, 0.07), PRECAST, 0.008)
	tube(foot, at - Y * 0.012, 0.016, ZINC, 8, 0.010)
	box(at - Y * 0.014, Vector3(0.09, 0.012, 0.09), DECK)


## Twin floodlights on a turning yoke. The beam leaves along +Z.
func _searchlight() -> void:
	bar(Vector3.ZERO, Y * 0.03, 0.014, SOOT)
	var tilt := Basis(X, 0.5)
	for s in [-1, 1]:
		var head := Vector3(s * 0.038, 0.04, 0.01)
		box(head, Vector3(0.062, 0.058, 0.035), SOOT, 0.006, tilt)
		box(head + tilt.z * 0.0185, Vector3(0.05, 0.046, 0.005), lens(WHITE_LIGHT), 0, tilt)


## Helmet, pack and shouldered rifle. The origin is at the hips.
func _soldier(at: Vector3) -> void:
	box(at + Y * 0.027, Vector3(0.036, 0.054, 0.024), OLIVE, 0.004)
	box(at + Vector3(0, 0.032, -0.019), Vector3(0.028, 0.034, 0.016), SAND.darkened(0.2))
	box(at + Vector3(0, 0.064, 0.002), Vector3(0.016, 0.022, 0.018), SKIN)
	tube(at + Y * 0.068, at + Y * 0.086, 0.0165, accent, 6, 0.009)
	box(at + Vector3(-0.022, 0.026, 0.004), Vector3(0.010, 0.044, 0.014), OLIVE)
	bar(at + Vector3(0.021, 0.046, 0), at + Vector3(0.019, 0.018, 0.022), 0.011, OLIVE)
	bar(at + Vector3(0.016, 0.014, 0.022), at + Vector3(0.018, 0.088, -0.018), 0.007, SOOT)


func _leg(at: Vector3, side: int) -> void:
	box(at + Vector3(side * 0.010, -0.028, 0), Vector3(0.013, 0.058, 0.016), OLIVE.darkened(0.15))
	box(at + Vector3(side * 0.010, -0.060, 0.003), Vector3(0.015, 0.012, 0.024), SOOT)
