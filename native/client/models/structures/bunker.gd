extends "res://client/models/defense.gd"
## A half-buried strongpoint. Eight battered faces each carry a firing slit behind
## a steel shutter hinged at its foot, so an open one drops flat and shows from
## above. Level 2 adds a fighting tier and bolted plate, and level 3 a bastion
## with a double front. One lamp on the roof is lit for each squad inside.
##
## state.aim is the yaw of a gun whose bore is +X, in the model's own frame, as
## for every turret. Only shutters near that bearing open.

const HEIGHT := [0.43, 0.60, 0.72]
## Foot, free height and cloth of the Union's flagpole.
const MAST := [Vector3(-0.37, 0.09, -0.37), 0.98, Vector2(0.40, 0.24)]
## Radius of the soiled ground around it, in metres.
const CONTACT := 0.62
const EARTH := Color("6b5f41", 0.93)
const ARMOR := Color("5d666b", 0.99)
const HAZARD := Color("d9a02c")
const OCCUPIED := Color("8dffc4")
const TIERS := [
	{"foot": 0.07, "roof": 0.265, "wide": 0.535, "narrow": 0.445, "faces": 8, "slit": 0.19, "sill": 0.155},
	{"foot": 0.33, "roof": 0.455, "wide": 0.315, "narrow": 0.262, "faces": 4, "slit": 0.13, "sill": 0.377},
]
const LID := 0.064
## Shutters stay down between shots, then close together.
const HOLD := 1.3


static func parts(level: int, team: Color) -> Array:
	var body := new(team, level)
	body._body()
	var list := [{"name": "Body", "mesh": body.finish(), "pos": Vector3.ZERO, "yaw": 0.0}]
	for tier in mini(level, 2):
		var plan: Dictionary = TIERS[tier]
		var lid := new(team, level)
		lid._lid(plan.slit)
		var mesh := lid.finish()
		for face: int in plan.faces:
			list.append({"name": "Shutter%d%d" % [tier, face], "mesh": mesh, "pos": Vector3.ZERO, "yaw": 0.0})
	var scope := new(team, level)
	scope._periscope()
	list.append({"name": "Scope", "mesh": scope.finish(), "pos": _scope_at(level), "yaw": 0.0})
	var lamp := new(team, level)
	lamp.drum(Vector3.ZERO, 0.029, 0.018, lamp.lens(OCCUPIED), 12, 0.021)
	var glass := lamp.finish()
	for i in level + 1:
		list.append({"name": "Lamp%d" % i, "mesh": glass, "pos": _lamp_at(level, i), "yaw": 0.0})
	return list


static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	var garrison: int = state.get("garrison", 0)
	var age: float = state.get("shot_age", 100.0)
	var aim: float = state.get("aim", 0.0)
	var alert := 1.0 - smoothstep(HOLD, HOLD + 0.6, age) if garrison > 0 else 0.0
	var bearing := Vector3(cos(aim), 0, -sin(aim))
	for tier in TIERS.size():
		for face: int in TIERS[tier].faces:
			var lid := model.get_node_or_null("Shutter%d%d" % [tier, face]) as Node3D
			if lid == null:
				break
			var frame := _face_frame(tier, face)
			var out := Basis(Vector3.UP, face * TAU / TIERS[tier].faces).z
			# The slit facing the target drops fully. Its neighbours crack open.
			var open := alert * smoothstep(0.45, 0.88, out.dot(bearing))
			lid.transform = Transform3D(frame * Basis(Vector3.RIGHT, open * 1.78),
				_sill(tier, face) + frame.z * 0.011)
	for i in 4:
		var lamp := model.get_node_or_null("Lamp%d" % i) as Node3D
		if lamp:
			lamp.visible = i < garrison
	# The periscope watches the target, then drifts back to its slow sweep.
	var sweep := 0.5 + 1.4 * sin(time * 0.31) + 0.35 * sin(time * 0.83)
	model.get_node("Scope").rotation.y = lerp_angle(aim, sweep, smoothstep(1.5, 3.5, age)) if garrison > 0 else 0.5


## Nobody looks through the periscope of an empty one.
static func rests(state: Dictionary) -> bool:
	return state.get("garrison", 0) == 0


static func vents(_level: int) -> Array:
	return []


static func fires(level: int) -> Array[Vector3]:
	return [Vector3(0.30, 0.30, 0.10), Vector3(-0.26, 0.31, -0.14),
		Vector3(0.05, HEIGHT[level - 1] - 0.10, -0.06)]


# Layout shared by the body and its shutters -----------------------------------

static func _lean(plan: Dictionary) -> float:
	return atan2((plan.wide - plan.narrow) * cos(PI / 8.0), plan.roof - plan.foot)


## X runs along a face, Y climbs it and Z points out of it.
static func _face_frame(tier: int, face: int) -> Basis:
	var plan: Dictionary = TIERS[tier]
	return Basis(Vector3.UP, face * TAU / plan.faces) * Basis(Vector3.RIGHT, -_lean(plan))


static func _on_face(tier: int, face: int, height: float) -> Vector3:
	var plan: Dictionary = TIERS[tier]
	var t := inverse_lerp(plan.foot, plan.roof, height)
	var out := Basis(Vector3.UP, face * TAU / plan.faces).z
	return out * lerpf(plan.wide, plan.narrow, t) * cos(PI / 8.0) + Vector3.UP * height


static func _sill(tier: int, face: int) -> Vector3:
	return _on_face(tier, face, TIERS[tier].sill)


static func _scope_at(level: int) -> Vector3:
	return [Vector3(0.13, 0.318, -0.12), Vector3(0.09, 0.50, -0.08), Vector3(0.155, 0.50, -0.165)][level - 1]


static func _lamp_at(level: int, index: int) -> Vector3:
	var along := (index - level * 0.5) * 0.074
	return Vector3(along, 0.345, 0.235) if level == 1 else Vector3(along, 0.352, 0.338)


# Modelling --------------------------------------------------------------------

func _body() -> void:
	_berm()
	_casemate(0)
	_roof()
	_sandbags()
	_entrance()
	if rank > 1:
		_casemate(1)
		_cupola()
		_armour()
	if rank > 2:
		_bastion()
	# The lamp board faces the sky, so it reads from every camera angle.
	var middle := (_lamp_at(rank, 0) + _lamp_at(rank, rank)) * 0.5
	var board := 0.074 * rank + 0.088
	box(middle - Y * 0.016, Vector3(board, 0.026, 0.084), DARK, 0.012)
	box(middle - Y * 0.005, Vector3(board - 0.014, 0.008, 0.07), BLACK)
	for i in rank + 1:
		drum(_lamp_at(rank, i) - Y * 0.001, 0.032, 0.01, STEEL, 12)
		drum(_lamp_at(rank, i) + Y * 0.005, 0.026, 0.006, Color("1d2b27", 0.95), 12)


func _berm() -> void:
	# Spoil from the pit is banked against the walls. Its foot wanders, so it
	# settles into the soil around it instead of ending in a drawn circle.
	var rings: Array[PackedVector3Array] = []
	for ring: Vector3 in [Vector3(0.60, -0.012, 0.030), Vector3(0.555, 0.062, 0.016), Vector3(0.49, 0.116, 0.004), Vector3(0.44, 0.122, 0.0)]:
		var points := PackedVector3Array()
		for i in 24:
			var wander := sin(i * 2.9) * 0.6 + sin(i * 1.7 + 1.0) * 0.4
			points.append(Basis(Y, -i * TAU / 24).x * (ring.x + ring.z * wander) + Y * (ring.y + ring.z * 0.25 * sin(i * 4.1)))
		rings.append(points)
	for k in 3:
		for i in 24:
			var j := (i + 1) % 24
			var soil := EARTH.darkened(0.06 + 0.06 * sin(i * 3.7 + k))
			# Two triangles each, because the wandering rings aren't flat.
			_face([rings[k][i], rings[k][j], rings[k + 1][j]], soil)
			_face([rings[k][i], rings[k + 1][j], rings[k + 1][i]], soil)
	for i in 18:
		var spin := Basis(Y, i * 2.4)
		var at := spin.x * (0.545 + 0.03 * sin(i * 5.1)) + Y * (0.05 + 0.02 * sin(i * 3.3))
		box(at, Vector3(0.05 + 0.02 * sin(i * 1.7), 0.03, 0.042), EARTH.darkened(0.2) if i % 3 else STONE, 0.014,
			spin * Basis(Z, -0.6))


func _casemate(tier: int) -> void:
	var plan: Dictionary = TIERS[tier]
	lathe(Vector3.ZERO, [Vector2(plan.wide, plan.foot - 0.06), Vector2(plan.wide, plan.foot), Vector2(plan.narrow, plan.roof)],
		[FOOTING, BUNKER], 8)
	for face: int in plan.faces:
		var frame := _face_frame(tier, face)
		var sill := _sill(tier, face)
		var wide: float = plan.slit
		var middle := sill + frame.y * LID * 0.5
		# A cast hood and splayed cheeks around a black slot, lit from inside.
		box(middle + frame.z * 0.002, Vector3(wide + 0.06, LID + 0.042, 0.022), FOOTING, 0.006, frame)
		box(middle + frame.z * 0.0125, Vector3(wide, LID - 0.008, 0.003), BLACK, 0, frame)
		box(middle + frame * Vector3(0, LID * 0.28, 0.0145), Vector3(wide * 0.9, 0.009, 0.003), lens(Color("ffb45a")), 0, frame)
		box(sill + frame * Vector3(0, LID + 0.017, 0.017), Vector3(wide + 0.064, 0.02, 0.034), BUNKER, 0.005, frame)
		for s: float in [-1.0, 1.0]:
			box(middle + frame * Vector3(s * (wide * 0.5 + 0.016), -0.003, 0.014), Vector3(0.018, LID + 0.016, 0.026), BUNKER, 0.004, frame)


func _lid(wide: float) -> void:
	# The inside face is safety yellow. It only shows when the shutter is down.
	box(Vector3(0, LID * 0.5, 0.007), Vector3(wide - 0.006, LID - 0.006, 0.011), ARMOR, 0.006)
	box(Vector3(0, LID * 0.5, 0.0005), Vector3(wide - 0.018, LID - 0.016, 0.003), HAZARD)
	box(Vector3(0, LID * 0.5, 0.0138), Vector3(wide * 0.62, LID * 0.5, 0.004), paint, 0.004)
	tube(Vector3(-wide * 0.47, 0, 0.006), Vector3(wide * 0.47, 0, 0.006), 0.007, STEEL, 8)
	for s: float in [-1.0, 1.0]:
		box(Vector3(s * wide * 0.39, LID * 0.5, 0.015), Vector3(0.012, LID * 0.8, 0.006), DECK)


func _roof() -> void:
	# A thick shell-proof slab carries the team's colour where the camera looks.
	lathe(Vector3.ZERO, [Vector2(0.472, 0.262), Vector2(0.478, 0.285), Vector2(0.452, 0.312), Vector2(0.43, 0.318)], [FOOTING, BUNKER, BUNKER, BUNKER], 8)
	lathe(Vector3.ZERO, [Vector2(0.405, 0.312), Vector2(0.395, 0.327)], [trim], 8)
	for i in 8:
		var facing := Basis(Y, i * TAU / 8)
		box(facing.z * 0.316 + Y * 0.327, Vector3(0.196, 0.012, 0.086), paint, 0.01, facing)
		var corner := Basis(Y, (i + 0.5) * TAU / 8)
		tube(corner.z * 0.425 + Y * 0.312, corner.z * 0.425 + Y * 0.334, 0.012, STEEL, 8)
	if rank > 1:
		return
	# Hatch, ventilators and stencil fill the open roof of the first level.
	drum(Vector3(-0.02, 0.333, -0.06), 0.15, 0.016, DARK, 20)
	drum(Vector3(-0.02, 0.344, -0.06), 0.132, 0.016, ARMOR, 20, 0.124)
	livery(Vector3(-0.02, 0.356, -0.055), 0.62)
	for s: float in [-1.0, 1.0]:
		box(Vector3(-0.02 + s * 0.062, 0.353, -0.175), Vector3(0.03, 0.016, 0.03), STEEL, 0.003)
	_ventilator(Vector3(-0.235, 0.327, -0.10))
	_ventilator(Vector3(-0.235, 0.327, 0.04))
	box(Vector3(0.235, 0.345, 0.05), Vector3(0.07, 0.036, 0.13), DECK, 0.008)
	box(Vector3(0.235, 0.366, 0.05), Vector3(0.078, 0.008, 0.138), trim, 0.004)


func _ventilator(at: Vector3) -> void:
	drum(at + Y * 0.022, 0.022, 0.044, STEEL, 10)
	lathe(at + Y * 0.04, [Vector2(0.036, 0.0), Vector2(0.038, 0.008), Vector2(0.02, 0.022)], [DECK, PALE], 12)


func _periscope() -> void:
	# Modelled around its mast, looking along +X.
	drum(Vector3(0, 0.005, 0), 0.03, 0.026, DARK, 12)
	tube(Vector3(0, 0.01, 0), Vector3(0, 0.085, 0), 0.0125, ALLOY, 10)
	box(Vector3(0.006, 0.096, 0), Vector3(0.046, 0.034, 0.036), paint, 0.006)
	box(Vector3(0.03, 0.097, 0), Vector3(0.004, 0.02, 0.026), lens(CYAN))
	box(Vector3(0.012, 0.117, 0), Vector3(0.06, 0.006, 0.044), DARK)
	if rank > 1:
		tube(Vector3(-0.004, 0.09, 0.03), Vector3(0.03, 0.09, 0.03), 0.009, DECK, 8)


func _bag(at: Vector3, turn: float, tilt := 0.0) -> void:
	box(at, Vector3(0.088, 0.044, 0.056), SANDBAG.lightened(0.05 * sin(at.x * 90.0 + at.z * 70.0)), 0.014,
		Basis(Y, turn) * Basis(X, tilt))


func _sandbags() -> void:
	# Breastworks stand at the corners and leave every field of fire open.
	for i in 8:
		if rank > 2 and i in [0, 1, 6, 7]:
			continue
		for row in 3:
			var count := 3 - row if i % 2 else 2 + (2 - row) / 2
			for j in count:
				var turn := (i + 0.5) * TAU / 8 + (j - (count - 1) * 0.5) * 0.155
				_bag(Basis(Y, turn).z * (0.566 - row * 0.014) + Y * (0.075 + row * 0.039), turn + 0.07 * sin(i * 3.0 + j * 2.0 + row))


func _entrance() -> void:
	# A sunken stair and blast door at the back, out of the line of fire.
	var back := Basis(Y, PI)
	box(back * Vector3(0, 0.10, 0.535), Vector3(0.21, 0.07, 0.15), FOOTING, 0.01)
	box(back * Vector3(0, 0.137, 0.545), Vector3(0.14, 0.006, 0.13), BLACK)
	for i in 3:
		box(back * Vector3(0, 0.132 - i * 0.004, 0.592 - i * 0.032), Vector3(0.13, 0.014, 0.012), STONE)
	for s: float in [-1.0, 1.0]:
		box(back * Vector3(s * 0.088, 0.147, 0.545), Vector3(0.022, 0.03, 0.14), BUNKER, 0.005)
		box(back * Vector3(s * 0.088, 0.164, 0.545), Vector3(0.012, 0.006, 0.13), HAZARD)


func _cupola() -> void:
	# Fighting tier: a smaller octagon whose four slits look over the lower roof.
	lathe(Vector3.ZERO, [Vector2(0.345, 0.318), Vector2(0.34, 0.345), Vector2(0.31, 0.352)], [FOOTING, trim], 8)
	lathe(Vector3.ZERO, [Vector2(0.29, 0.452), Vector2(0.292, 0.47), Vector2(0.27, 0.492)], [FOOTING, BUNKER, BUNKER], 8)
	lathe(Vector3.ZERO, [Vector2(0.25, 0.488), Vector2(0.242, 0.503)], [paint], 8)
	for i in 4:
		# Armoured ribs brace the corners the slits leave blank.
		var facing := Basis(Y, (i + 0.5) * TAU / 4)
		var frame := facing * Basis(X, -_lean(TIERS[1]))
		box(facing.z * 0.272 + Y * 0.392, Vector3(0.14, 0.11, 0.022), paint, 0.014, frame)
		for s: float in [-1.0, 1.0]:
			for y: float in [-0.034, 0.034]:
				tube(facing.z * 0.272 + Y * 0.392 + frame * Vector3(s * 0.05, y, 0.008),
					facing.z * 0.272 + Y * 0.392 + frame * Vector3(s * 0.05, y, 0.016), 0.007, STEEL, 6)
	if rank > 2:
		return
	_ventilator(Vector3(-0.15, 0.50, -0.09))
	drum(Vector3(-0.03, 0.508, 0.02), 0.115, 0.014, DARK, 20)
	drum(Vector3(-0.03, 0.518, 0.02), 0.10, 0.012, ARMOR, 20, 0.094)
	livery(Vector3(-0.03, 0.528, 0.024), 0.50)


func _armour() -> void:
	# Bolted plate closes the corners between the lower embrasures.
	for i in 8:
		var facing := Basis(Y, (i + 0.5) * TAU / 8)
		var frame := facing * Basis(X, -_lean(TIERS[0]) * 1.05)
		var at := facing.z * 0.503 + Y * 0.185
		box(at, Vector3(0.085, 0.165, 0.028), ARMOR, 0.016, frame)
		box(at + frame.z * 0.0155, Vector3(0.05, 0.085, 0.008), paint, 0.008, frame)
		for y: float in [-0.066, 0.066]:
			tube(at + frame * Vector3(0, y, 0.01), at + frame * Vector3(0, y, 0.019), 0.008, STEEL, 6)


func _bastion() -> void:
	# The heavy front: a plated apron under the five forward slits, twin towers
	# beside the middle one and a steel observation dome above.
	for i in 5:
		var facing := Basis(Y, (i - 2) * TAU / 8)
		var frame := facing * Basis(X, -0.72)
		var at := facing.z * 0.55 + Y * 0.082
		box(at, Vector3(0.235, 0.125, 0.03), ARMOR, 0.02, frame)
		box(at + frame * Vector3(0, 0.0, 0.016), Vector3(0.18, 0.07, 0.01), trim if i % 2 else paint, 0.01, frame)
		for s: float in [-1.0, 1.0]:
			tube(at + frame * Vector3(s * 0.101, 0.0, 0.012), at + frame * Vector3(s * 0.101, 0.0, 0.021), 0.008, STEEL, 6)
	for s: float in [-1.0, 1.0]:
		var tower := Vector3(s * 0.222, 0, 0.385)
		box(tower + Y * 0.255, Vector3(0.125, 0.29, 0.15), BUNKER, 0.026, Basis.IDENTITY, 0.01)
		box(tower + Y * 0.409, Vector3(0.14, 0.03, 0.162), ARMOR, 0.028)
		box(tower + Y * 0.429, Vector3(0.10, 0.014, 0.12), paint, 0.02)
		box(tower + Vector3(0, 0.322, 0.069), Vector3(0.078, 0.036, 0.016), BLACK)
		box(tower + Vector3(0, 0.33, 0.0785), Vector3(0.06, 0.008, 0.003), lens(Color("ffb45a")))
		box(tower + Vector3(0, 0.295, 0.08), Vector3(0.092, 0.014, 0.02), ARMOR, 0.004)
		box(tower + Vector3(s * 0.063, 0.322, 0), Vector3(0.012, 0.036, 0.07), BLACK)
	lathe(Vector3(0, 0.50, 0), [Vector2(0.215, 0.0), Vector2(0.213, 0.034), Vector2(0.20, 0.05), Vector2(0.185, 0.052),
		Vector2(0.172, 0.10), Vector2(0.13, 0.135), Vector2(0.10, 0.142)], [ARMOR, ARMOR, DARK, ARMOR, paint, paint], 16)
	drum(Vector3(0, 0.645, 0), 0.098, 0.012, DARK, 16)
	livery(Vector3(0, 0.653, 0.004), 0.42)
	for i in 8:
		var spin := Basis(Y, (i + 0.5) * TAU / 8)
		box(spin.z * 0.181 + Y * 0.577, Vector3(0.056, 0.024, 0.016), BLACK, 0, spin)
		box(spin.z * 0.188 + Y * 0.578, Vector3(0.044, 0.009, 0.005), lens(Color("ffb45a")), 0, spin)
	aerial(Vector3(-0.20, 0.50, -0.14), 0.24)
