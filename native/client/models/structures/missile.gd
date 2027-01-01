extends "res://client/models/defense.gd"
## Heavy ground-hugging missiles for groups of ground targets far away. They lie dead
## level on low rails, near the height of a tank, over a flat track. Nothing about them
## looks up: no mast, no dish, no pale paint. In front stands the sign of a tank. A
## spent rail stays empty until the next round slides up from behind.

const Emblem = preload("res://client/models/emblem.gd")
## The sign it carries, so that a test can hold it against what it shoots at.
const SIGN := &"tank"
const HEIGHT := [0.52, 0.52, 0.64]
## Radius of the soiled ground around it, in metres.
const CONTACT := 0.59
const LOOSE := ["Round*"]
## The bore is +X, as for every turret.
const PITCH := 0.0
const MOUNT := 0.118
## Sand and rust, the colors of things that fight on the ground.
const SKIN := Color("a08a58", 0.93)
const WARHEAD := Color("8c3f26", 0.93)
const CASING := Color("2b2f30", 0.93)
const STRIPE := Color("d9a02c", 0.93)
const RELOAD := 1.5
## Where the sign stands: the side that faces the player, whatever the gun does.
const FRONT := 0.47
## Height and side of every rail by level, from the turntable.
const RAILS := [
	[Vector2(0.165, -0.115), Vector2(0.165, 0.115)],
	[Vector2(0.165, -0.200), Vector2(0.165, 0.0), Vector2(0.165, 0.200)],
	[Vector2(0.155, -0.120), Vector2(0.155, 0.120), Vector2(0.315, -0.120), Vector2(0.315, 0.120)],
]


static func parts(level: int, team: Color) -> Array:
	var base := new(team, level)
	base._bed()
	var mount := new(team, level)
	mount._launcher(RAILS[level - 1])
	var list := [{"name": "Body", "mesh": base.finish(), "pos": Vector3.ZERO, "yaw": 0.0},
		{"name": "Turret", "mesh": mount.finish(), "pos": Vector3(0, MOUNT, 0), "yaw": 0.0}]
	var shell := new(team, level)
	shell._round()
	var mesh := shell.finish()
	for i in RAILS[level - 1].size():
		list.append({"name": "Round%d" % i, "mesh": mesh, "pos": Vector3.ZERO, "yaw": 0.0})
	return list


static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	var turret: Node3D = model.get_node("Turret")
	var rails: Array = RAILS[2 if model.has_node("Round3") else (1 if model.has_node("Round2") else 0)]
	var age: float = state.get("shot_age", 100.0)
	# The rail that fired follows from the moment of the shot, so a paused or
	# reloaded game empties the same one.
	var spent := posmod(floori((time - age) / 1.8 + 0.01), rails.size()) if age < RELOAD else -1
	for i in rails.size():
		var shell: Node3D = model.get_node("Round%d" % i)
		var back := 0.0
		shell.visible = i != spent or age > RELOAD * 0.5
		if i == spent:
			back = 0.34 * (1.0 - smoothstep(RELOAD * 0.5, RELOAD, age))
		var tilt := Basis(Vector3.BACK, PITCH)
		shell.transform = turret.transform * Transform3D(tilt, tilt * Vector3(-back, rails[i].x, rails[i].y))


static func vents(_level: int) -> Array:
	return []


static func fires(level: int) -> Array[Vector3]:
	return [Vector3(0.34, 0.12, 0.20), Vector3(-0.30, 0.22, -0.10), Vector3(0.04, 0.28 + 0.05 * level, 0.02)]


## A flat round bed with a rail track, sunk between blocks of concrete.
func _bed() -> void:
	drum(Y * 0.026, 0.585, 0.086, FOOTING, 12, 0.566)
	drum(Y * 0.076, 0.540, 0.022, BUNKER, 12, 0.532)
	drum(Y * 0.092, 0.455, 0.014, kit_coat(Color("5d5b53"), FINISH_CONCRETE), 24)
	drum(Y * 0.100, 0.400, 0.014, paint, 28)
	drum(Y * 0.106, 0.372, 0.012, DARK, 28)
	for i in 8:
		# Teeth of concrete that stop a tank, in front of everything but the sign.
		var turn := Basis(Y, FRONT + (i + 1.0) * TAU / 9.0)
		box(turn.z * 0.508 + Y * 0.118, Vector3(0.200, 0.072, 0.074), BUNKER, 0.016, turn, 0.012)
		if i % 2 == 0:
			box(turn.z * 0.508 + Y * 0.157, Vector3(0.130, 0.008, 0.044), paint, 0, turn)
	var turn := Basis(Y, FRONT)
	Emblem.tank(self, Emblem.board(self, turn.z * 0.625 + Y * 0.020, 0.430, 0.245, paint, turn, 0.62), 0.178)


## Low rails on two long girders. Their ends are the foremost points of the turret,
## which is where the battlefield looks for the muzzles.
func _launcher(rails: Array) -> void:
	var wide := 0.0
	for rail: Vector2 in rails:
		wide = maxf(wide, absf(rail.y))
	drum(Y * 0.012, 0.330, 0.024, DECK, 24)
	for s: int in [-1, 1]:
		var side := s * (wide * 0.62 + 0.012)
		box(Vector3(-0.010, 0.058, side), Vector3(0.700, 0.056, 0.034), paint, 0.006)
		for i in 5:
			box(Vector3(-0.270 + i * 0.130, 0.058, side + s * 0.018), Vector3(0.060, 0.030, 0.004), DARK)
	for x in [-0.25, 0.0, 0.25]:
		box(Vector3(x, 0.086, 0), Vector3(0.050, 0.014, wide * 2.0 + 0.10), DECK, 0.004)
	for rail: Vector2 in rails:
		var low := rail.x - 0.062
		box(Vector3(-0.020, low, rail.y), Vector3(0.800, 0.016, 0.044), STEEL, 0.003)
		for lip: int in [-1, 1]:
			box(Vector3(-0.020, low + 0.013, rail.y + lip * 0.023), Vector3(0.800, 0.014, 0.006), ALLOY)
		# A stop at the end closes the gap, so each rail is measured as one muzzle.
		box(Vector3(0.375, low, rail.y), Vector3(0.010, 0.022, 0.026), DARK)
		if low > 0.20:
			# The upper pair stands on posts between the lower rounds.
			for x in [-0.30, 0.0, 0.26]:
				box(Vector3(x, 0.168, rail.y + signf(rail.y) * 0.074), Vector3(0.030, 0.180, 0.018), paint)
				box(Vector3(x, low - 0.010, rail.y), Vector3(0.030, 0.016, 0.160), DECK)
	# A blast plate behind the rails keeps the exhaust off the crew.
	for i in 2:
		box(Vector3(-0.440 - i * 0.022, 0.066 + i * 0.066, 0), Vector3(0.016, 0.076, wide * 2.0 + 0.170), paint if i else DARK, 0.004, Basis(Z, 0.14 + i * 0.30))
	# The operator lies low beside the rails, behind a slit toward the target.
	var post := -(wide + 0.118)
	box(Vector3(0.000, 0.070, post), Vector3(0.220, 0.100, 0.110), paint, 0.016, Basis.IDENTITY, 0.014)
	box(Vector3(0.106, 0.086, post), Vector3(0.010, 0.022, 0.070), lens(TEAL))
	box(Vector3(-0.010, 0.123, post), Vector3(0.100, 0.010, 0.070), trim, 0.004)


## One round, 0.86 m long and centred on its rail shoes: a blunt heavy body with short
## wings, more like a torpedo than like a rocket.
func _round() -> void:
	tube(X * -0.425, X * -0.385, 0.036, BLACK, 14, 0.046)
	tube(X * -0.385, X * 0.235, 0.054, SKIN, 16)
	tube(X * 0.235, X * 0.345, 0.054, WARHEAD, 16)
	tube(X * 0.345, X * 0.405, 0.054, WARHEAD, 16, 0.034)
	tube(X * 0.405, X * 0.430, 0.034, CASING, 16, 0.016)
	tube(X * 0.205, X * 0.240, 0.0552, STRIPE, 16)
	tube(X * -0.300, X * -0.265, 0.0552, CASING, 16)
	tube(X * -0.110, X * -0.050, 0.0552, paint, 16)
	for s: float in [-1.0, 1.0]:
		box(Vector3(0.020, 0.0, s * 0.072), Vector3(0.150, 0.010, 0.048), CASING, 0, Basis(Y, s * 0.25))
		box(Vector3(-0.350, 0.0, s * 0.072), Vector3(0.080, 0.010, 0.050), CASING)
	box(Vector3(-0.350, 0.076, 0), Vector3(0.080, 0.056, 0.010), CASING)
