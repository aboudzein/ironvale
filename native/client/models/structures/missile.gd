extends "res://client/models/defense.gd"
## Long guided missiles on open rails, for groups of ground targets far away.
## The rounds lie almost level and in plain sight, so nobody takes this for a
## battery against aircraft or for the Rocket Rack's box of small tubes. A spent
## rail stays empty until the next round slides up from behind.

const HEIGHT := [0.64, 0.66, 0.80]
## Radius of the soiled ground around it, in metres.
const CONTACT := 0.59
const LOOSE := ["Round*"]
## The bore is +X, as for every turret.
const PITCH := 0.17
const RELOAD := 1.5
## Height and side of every rail by level, from the turntable.
const RAILS := [
	[Vector2(0.235, -0.115), Vector2(0.235, 0.115)],
	[Vector2(0.235, -0.215), Vector2(0.235, 0.0), Vector2(0.235, 0.215)],
	[Vector2(0.225, -0.125), Vector2(0.225, 0.125), Vector2(0.385, -0.125), Vector2(0.385, 0.125)],
]


static func parts(level: int, team: Color) -> Array:
	var base := new(team, level)
	base.platform()
	var mount := new(team, level)
	mount._launcher(RAILS[level - 1])
	var list := [{"name": "Body", "mesh": base.finish(), "pos": Vector3.ZERO, "yaw": 0.0},
		{"name": "Turret", "mesh": mount.finish(), "pos": Vector3(0, 0.378, 0), "yaw": 0.0}]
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
	return [Vector3(0.30, 0.30, 0.24), Vector3(-0.28, 0.34, -0.10), Vector3(0.04, 0.50 + 0.04 * level, 0.02)]


func _launcher(rails: Array) -> void:
	var tilt := Basis(Z, PITCH)
	var wide := 0.0
	var tall := 0.0
	for rail: Vector2 in rails:
		wide = maxf(wide, absf(rail.y))
		tall = maxf(tall, rail.x)
	drum(Y * 0.026, 0.305, 0.052, DARK, 24)
	drum(Y * 0.064, 0.265, 0.030, DECK, 24, 0.250)
	for i in 12:
		drum(Basis(Y, i * TAU / 12).x * 0.283 + Y * 0.055, 0.008, 0.010, STEEL, 6)
	# Two deep girders carry every rail. Rams under the nose set the elevation.
	for s: int in [-1, 1]:
		var side := s * (wide * 0.62 + 0.012)
		box(tilt * Vector3(-0.01, 0.145, side), Vector3(0.66, 0.064, 0.030), trim, 0.006, tilt)
		for i in 5:
			box(tilt * Vector3(-0.27 + i * 0.13, 0.145, side + s * 0.017), Vector3(0.060, 0.034, 0.004), DARK, 0, tilt)
		box(Vector3(-0.17, 0.10, side), Vector3(0.10, 0.13, 0.050), DECK, 0.010)
		tube(Vector3(0.10, 0.07, side), Vector3(0.18, 0.125, side), 0.019, DARK, 10)
		tube(Vector3(0.18, 0.125, side), Vector3(0.235, 0.168, side), 0.011, ALLOY, 10)
	for x in [-0.25, 0.0, 0.25]:
		box(tilt * Vector3(x, 0.170, 0), Vector3(0.040, 0.020, wide * 2.0 + 0.10), DECK, 0.004, tilt)
	for rail: Vector2 in rails:
		var low := rail.x - 0.062
		box(tilt * Vector3(-0.02, low, rail.y), Vector3(0.80, 0.016, 0.040), STEEL, 0.003, tilt)
		for lip: int in [-1, 1]:
			box(tilt * Vector3(-0.02, low + 0.013, rail.y + lip * 0.021), Vector3(0.80, 0.014, 0.006), ALLOY, 0, tilt)
		for x in [-0.27, 0.16]:
			for lip: int in [-1, 1]:
				box(tilt * Vector3(x, low + 0.030, rail.y + lip * 0.040), Vector3(0.034, 0.052, 0.014), paint, 0.003, tilt)
		if low > 0.25:
			# The upper pair stands on posts between the lower rounds.
			for x in [-0.30, 0.0, 0.26]:
				box(tilt * Vector3(x, 0.255, rail.y + signf(rail.y) * 0.066), Vector3(0.026, 0.170, 0.018), DECK, 0, tilt)
				box(tilt * Vector3(x, low - 0.010, rail.y * 0.5), Vector3(0.026, 0.016, absf(rail.y) + 0.05), DECK, 0, tilt)
	# A curved blast plate turns the exhaust up and away from the crew.
	for i in 3:
		box(Vector3(-0.400 - i * 0.030, 0.088 + i * 0.052, 0), Vector3(0.016, 0.062, wide * 2.0 + 0.17), DECK if i else DARK, 0.004, Basis(Z, 0.18 + i * 0.30))
	for s: int in [-1, 1]:
		box(Vector3(-0.415, 0.132, s * (wide + 0.05)), Vector3(0.050, 0.120, 0.012), BRASS if s > 0 else paint, 0.003, Basis(Z, 0.42))
	# The operator's cab rides beside the rails with a window toward the target.
	var post := -(wide + 0.140)
	box(Vector3(0.015, 0.060, post * 0.94), Vector3(0.23, 0.030, 0.150), DARK, 0.006)
	box(Vector3(0.010, 0.145, post), Vector3(0.205, 0.145, 0.125), paint, 0.016, Basis.IDENTITY, 0.012)
	box(Vector3(0.100, 0.168, post), Vector3(0.016, 0.052, 0.092), lens(TEAL), 0.004, Basis(Z, 0.10))
	box(Vector3(0.005, 0.168, post - 0.061), Vector3(0.090, 0.044, 0.008), lens(TEAL), 0.003)
	box(Vector3(-0.005, 0.226, post), Vector3(0.150, 0.014, 0.095), trim, 0.005)
	box(Vector3(0.030, 0.241, post), Vector3(0.046, 0.026, 0.046), DARK, 0.006)
	tube(Vector3(0.050, 0.243, post), Vector3(0.060, 0.243, post), 0.011, lens(CYAN), 10)
	aerial(Vector3(-0.070, 0.245, post), 0.170)
	if rank > 1:
		box(Vector3(-0.150, 0.118, post), Vector3(0.090, 0.090, 0.105), DECK, 0.008)
		grate(Vector3(-0.150, 0.166, post), 0.070, 0.080, 4)


## One round, 0.86 m long and centred on its rail shoes.
func _round() -> void:
	var skin := kit_coat(WHITE, FINISH_PAINT)
	tube(X * -0.425, X * -0.385, 0.034, BLACK, 14, 0.043)
	tube(X * -0.385, X * 0.235, 0.047, skin, 16)
	tube(X * 0.235, X * 0.335, 0.047, OCHRE, 16, 0.033)
	tube(X * 0.335, X * 0.430, 0.033, kit_coat(Color("d8722c"), FINISH_PAINT), 16, 0.004)
	tube(X * -0.120, X * -0.070, 0.0482, paint, 16)
	tube(X * 0.150, X * 0.200, 0.0482, paint, 16)
	tube(X * -0.290, X * -0.278, 0.0480, DARK, 16)
	for i in 4:
		var axis := Basis(X, PI * 0.25 + i * PI * 0.5)
		box(X * -0.335 + axis * Vector3(0, 0.078, 0), Vector3(0.100, 0.074, 0.007), paint, 0, axis)
		box(X * -0.372 + axis * Vector3(0, 0.082, 0), Vector3(0.040, 0.082, 0.007), trim, 0, axis)
		box(X * 0.030 + axis * Vector3(0, 0.066, 0), Vector3(0.080, 0.044, 0.006), paint, 0, axis)
