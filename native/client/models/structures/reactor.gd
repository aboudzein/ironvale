extends "res://client/models/machinery.gd"
## Fusion Reactor. A dark bulb of a core hangs between four cooling arms that close over
## it like the fingers of a hand. Rings of light are born at its foot, climb it and go out
## under the crown, slowly while little power is used and fast when the whole base draws
## on it. There are two of them at first and one more with each level, and each level is
## taller.
##
## A Power Plant has white towers and steam. This has no smoke, no door and no window.
## The sign in front says what burns inside, and that one had better not stand close.
##
##   state.load   0 to 1, how much of its side's power is in use

const Emblem = preload("res://client/models/emblem.gd")
const HEIGHT := [1.10, 1.32, 1.56]
## The Union's flag stands behind, between two arms.
const MAST := [Vector3(-0.300, 0.10, -0.800), 1.00, Vector2(0.42, 0.25)]
const CONTACT := 0.98
const LOOSE := ["Ring*", "Fan*"]
const GROUND := 0.124
const NOON := 0.47
## Where the core begins, and how high it is by level.
const ROOT := 0.300
const TALL := [0.620, 0.840, 1.080]
## Outline of the core: height as a share of TALL, and radius.
const OUTLINE: Array[Vector2] = [Vector2(0.0, 0.200), Vector2(0.12, 0.262), Vector2(0.32, 0.300), Vector2(0.55, 0.272), Vector2(0.78, 0.196), Vector2(1.0, 0.120)]
## Rings per second from one place to the next, idle and at full load.
const SLOW := 0.10
const FAST := 0.95
const FEET := 0.800
const CASK := Color("2b3036", 0.99)
const SHADOW := Color("1b1f24", 0.99)
const BONE := Color("c9c4b2", 0.93)
const FLOORING := Color("7c7a72", 0.96)
const HAZARD := Color("dba230", 0.93)
const PLASMA := Color("58e6ff")
const HEART := Color("c9fbff")


static func parts(level: int, team: Color) -> Array:
	var list := []
	var body = new(team, level)
	body._plant()
	add(list, "Body", body)
	var ring = new(team, level)
	ring._ring()
	var mesh: ArrayMesh = ring.finish()
	for i in level + 1:
		list.append({"name": "Ring%d" % i, "mesh": mesh, "pos": Y * ROOT, "yaw": 0.0})
	for i in 4:
		var fan = new(team, level)
		fan._fan()
		add(list, "Fan%d" % i, fan, _foot(i) + Y * 0.140)
	var iris = new(team, level)
	iris._iris()
	add(list, "Iris", iris, Y * (ROOT + TALL[level - 1] + 0.052))
	return list


static func _foot(i: int) -> Vector3:
	return Basis(Y, NOON + (i + 0.5) * PI * 0.5).z * (FEET - 0.030) + Y * GROUND


## Radius of the core at a share of its height.
static func girth(u: float) -> float:
	for i in range(1, OUTLINE.size()):
		if u <= OUTLINE[i].x:
			var a := OUTLINE[i - 1]
			var b := OUTLINE[i]
			return lerpf(a.y, b.y, smoothstep(0.0, 1.0, (u - a.x) / (b.x - a.x)) * 0.35 + (u - a.x) / (b.x - a.x) * 0.65)
	return OUTLINE[-1].y


class Rig:
	var level := 1
	var rings: Array[Node3D] = []
	var fans: Array[Node3D] = []
	var iris: Node3D
	# The rings have climbed `from` at time 0 and `speed` in every second since.
	var speed := -1.0
	var from := 0.0

	func _init(model: Node3D) -> void:
		while model.has_node("Ring%d" % rings.size()):
			rings.append(model.get_node("Ring%d" % rings.size()))
		level = rings.size() - 1
		for i in 4:
			fans.append(model.get_node("Fan%d" % i))
		iris = model.get_node("Iris")


	## Another load changes the speed from this moment on, and no ring jumps.
	func climbed(time: float, now: float) -> float:
		if now != speed:
			from = fposmod(from + (speed - now) * time, float(rings.size())) if speed >= 0.0 else 0.0
			speed = now
		return from + speed * time


static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	if not model.has_meta(&"rig"):
		model.set_meta(&"rig", Rig.new(model))
	var rig: Rig = model.get_meta(&"rig")
	var load := clampf(state.get("load", 0.3), 0.0, 1.0)
	# In steps, because a side's demand trembles all the time.
	var speed := lerpf(SLOW, FAST, snappedf(load, 0.05)) if state.get("working", false) else 0.0
	var way := rig.climbed(time, speed)
	var tall: float = TALL[rig.level - 1]
	for i in rig.rings.size():
		var u := fposmod((way + i) / rig.rings.size(), 1.0)
		# It opens at the foot and closes under the crown.
		var life := smoothstep(0.0, 0.07, u) * (1.0 - smoothstep(0.90, 1.0, u))
		var r := girth(lerpf(0.04, 0.96, u)) + 0.022
		rig.rings[i].transform = Transform3D(Basis.from_scale(Vector3(r * lerpf(0.86, 1.0, life), lerpf(0.30, 1.0, life), r * lerpf(0.86, 1.0, life))), Vector3(0, ROOT + tall * lerpf(0.04, 0.96, u), 0))
		rig.rings[i].visible = life > 0.02
	for i in 4:
		rig.fans[i].rotation.y = way * TAU * 2.0
	var beat := 1.0 + (0.06 + 0.10 * load) * sin(time * 1.6) if speed > 0.0 else 0.8
	rig.iris.scale = Vector3(beat, 1.0, beat)


static func rests(state: Dictionary) -> bool:
	return not state.get("working", false)


static func vents(_level: int) -> Array:
	return []


static func fires(level: int) -> Array[Vector3]:
	return [Vector3(0.300, 0.30, 0.180), Vector3(-0.240, 0.34, 0.240), Vector3(0.0, ROOT + TALL[level - 1] + 0.05, 0.0), _foot(0) + Y * 0.14]


# Plant -----------------------------------------------------------------------------------

func _plant() -> void:
	# A round bed in two steps, with a moat of coolant around the core.
	drum(Y * 0.030, 0.960, 0.100, PLINTH, 20, 0.945)
	drum(Y * 0.098, 0.930, 0.040, PRECAST, 20, 0.920)
	drum(Y * 0.116, 0.890, 0.016, FLOORING, 32)
	for i in 24:
		# The edge nobody should cross.
		var turn := Basis(Y, (i + 0.5) * TAU / 24)
		box(turn.z * 0.858 + Y * (GROUND + 0.001), Vector3(0.112, 0.006, 0.040), HAZARD if i % 2 else SHADOW, 0, turn)
	drum(Y * 0.160, 0.470, 0.090, PLINTH, 24, 0.440)
	drum(Y * 0.204, 0.430, 0.014, paint, 32)
	drum(Y * 0.210, 0.385, 0.012, lens(PLASMA.darkened(0.45)), 32)
	drum(Y * 0.214, 0.335, 0.016, CASK, 32)
	_core()
	for i in 4:
		_finger(Basis(Y, NOON + (i + 0.5) * PI * 0.5))
	# Coils stand between the arms, more of them with each level.
	for i in 4:
		for k in rank:
			var turn := Basis(Y, NOON + (i + 1) * PI * 0.5 + (k - (rank - 1) * 0.5) * 0.21)
			if i == 3:
				continue
			_coil(turn.z * 0.620 + Y * GROUND)
	_desk()
	var front := Basis(Y, NOON)
	Emblem.atom(self, Emblem.board(self, front.z * 0.925 + Y * 0.100, 0.400, 0.380, accent, front, 0.80), 0.172)


## The bulb itself, nearly black, in staves with a slit of light between them.
func _core() -> void:
	var tall: float = TALL[rank - 1]
	var curve := []
	for i in 13:
		var u := i / 12.0
		curve.append(Vector2(girth(u) - 0.014, ROOT + u * tall))
	drum(Y * (ROOT - 0.045), 0.225, 0.100, trim, 24, 0.200)
	lathe(Vector3.ZERO, curve, [CASK], 24)
	for i in 8:
		var turn := Basis(Y, (i + 0.5) * TAU / 8)
		for k in 6:
			var a: Vector2 = curve[k * 2]
			var b: Vector2 = curve[k * 2 + 2]
			var low := turn.z * (a.x + 0.002) + Y * a.y
			var high := turn.z * (b.x + 0.002) + Y * b.y
			bar(low, high, 0.016, SHADOW, 0.034)
			if k < 5:
				bar(low + turn.z * 0.007, high + turn.z * 0.007, 0.012, lens(PLASMA.darkened(0.15)), 0.011)
	# The crown closes it, open in the middle for the iris.
	var top := ROOT + tall
	drum(Y * (top + 0.012), 0.150, 0.050, trim, 24, 0.135)
	drum(Y * (top + 0.040), 0.140, 0.018, BONE, 24)
	for i in 8:
		var turn := Basis(Y, i * TAU / 8)
		box(turn.z * 0.118 + Y * (top + 0.056), Vector3(0.040, 0.024, 0.040), accent, 0.005, turn)


## One cooling arm: a foot with a fan, a back full of fins, and a claw at the crown.
func _finger(turn: Basis) -> void:
	var tall: float = TALL[rank - 1]
	var top := ROOT + tall
	var foot := turn.z * (FEET - 0.030)
	box(foot + Y * (GROUND + 0.050), Vector3(0.210, 0.110, 0.220), PLINTH, 0.030, turn, 0.014)
	drum(foot + Y * (GROUND + 0.118), 0.082, 0.030, trim, 16)
	drum(foot + Y * (GROUND + 0.132), 0.072, 0.006, SHADOW, 16)
	# Its line: up beside the core, then over it.
	var line: Array[Vector2] = [Vector2(0.640, 0.170), Vector2(0.590, ROOT + tall * 0.26), Vector2(0.520, ROOT + tall * 0.56), Vector2(0.395, ROOT + tall * 0.84), Vector2(0.215, top + 0.045)]
	for i in line.size() - 1:
		var a := turn.z * line[i].x + Y * line[i].y
		var b := turn.z * line[i + 1].x + Y * line[i + 1].y
		var way := a.direction_to(b)
		var out := turn.x.cross(way).normalized()
		if out.dot(turn.z + Y * 0.3) < 0.0:
			out = -out
		var wide := lerpf(0.120, 0.070, i / 3.0)
		var axis := Basis(turn.x, way, turn.x.cross(way))
		box((a + b) * 0.5, Vector3(wide, a.distance_to(b) + 0.030, 0.056), paint, 0.010, axis)
		box((a + b) * 0.5 + out * 0.032, Vector3(wide * 0.42, a.distance_to(b) + 0.010, 0.014), BONE, 0, axis)
		# Fins stand out on both sides of its back.
		if i < 3:
			var count := 3 + rank
			for k in count:
				var at := a.lerp(b, (k + 0.5) / count)
				for s: float in [-1.0, 1.0]:
					box(at + turn.x * s * (wide * 0.5 + 0.026) + out * 0.010, Vector3(0.060, 0.010, 0.074), BONE if k % 2 else PRECAST, 0, axis)
		# A pipe brings the heat down along the inside.
		tube(a - out * 0.040, b - out * 0.040, 0.014, accent, 8)
	tube(turn.z * 0.640 + Y * 0.180 - turn.x * 0.040, foot + Y * (GROUND + 0.10) - turn.x * 0.040, 0.020, accent, 8)
	tube(turn.z * 0.620 + Y * 0.180 + turn.x * 0.040, turn.z * 0.440 + Y * 0.180 + turn.x * 0.040, 0.020, BONE, 8)
	var tip := turn.z * 0.190 + Y * (top + 0.042)
	box(tip, Vector3(0.090, 0.070, 0.070), HAZARD, 0.010, turn)
	drum(turn.z * line[3].x + Y * (line[3].y + 0.046), 0.012, 0.020, lens(BEACON), 8)


func _coil(at: Vector3) -> void:
	var curve := [Vector2(0.056, 0.0), Vector2(0.056, 0.026)]
	for i in 3:
		curve.append_array([Vector2(0.034, 0.036 + i * 0.042), Vector2(0.049, 0.048 + i * 0.042), Vector2(0.049, 0.066 + i * 0.042)])
	lathe(at, curve, [DARK, SHADOW, SHADOW, Color("8a5136", 0.99), SHADOW, SHADOW, Color("8a5136", 0.99), SHADOW, SHADOW, Color("8a5136", 0.99)], 7)
	drum(at + Y * 0.168, 0.040, 0.020, accent, 10, 0.030)
	drum(at + Y * 0.182, 0.014, 0.012, lens(PLASMA), 6)


## Somebody has to watch it, from behind a wall.
func _desk() -> void:
	var turn := Basis(Y, NOON + 1.5 * PI)
	var at := turn.z * 0.660 + Y * GROUND
	box(at + Y * 0.070, Vector3(0.220, 0.140, 0.130), BONE, 0.016, turn)
	box(at + Y * 0.146, Vector3(0.236, 0.018, 0.146), accent, 0.014, turn)
	box(at + Y * 0.090 + turn.z * 0.066, Vector3(0.170, 0.036, 0.006), lens(CYAN), 0, turn)
	box(at + Y * 0.168 - turn.x * 0.050, Vector3(0.070, 0.030, 0.070), DARK, 0.006, turn)


# What moves ------------------------------------------------------------------------------

## A hoop of light, one metre in radius, to be drawn in to the core.
func _ring() -> void:
	var steps := 32
	for i in steps:
		var a := Basis(Y, i * TAU / steps).z
		var b := Basis(Y, (i + 1) * TAU / steps).z
		for face: Array in [[0.94, -0.022, 1.06, 0.0, HEART], [1.06, 0.0, 0.94, 0.022, PLASMA], [0.94, 0.022, 0.90, 0.0, PLASMA], [0.90, 0.0, 0.94, -0.022, PLASMA]]:
			var corners := PackedVector3Array([a * face[0] + Y * face[1], b * face[0] + Y * face[1], b * face[2] + Y * face[3], a * face[2] + Y * face[3]])
			var out := (corners[0] + corners[2]) * 0.5 - (a + b) * 0.49
			if (corners[2] - corners[0]).cross(corners[1] - corners[0]).dot(out) < 0.0:
				corners.reverse()
			_face(corners, lens(face[4]))


func _fan() -> void:
	drum(Y * 0.004, 0.016, 0.016, STEEL, 8)
	for i in 5:
		var turn := Basis(Y, i * TAU / 5)
		box(turn * Vector3(0.038, 0.004, 0), Vector3(0.052, 0.005, 0.028), ALLOY, 0, turn * Basis(X, 0.5))


## What one sees of the fire, from above.
func _iris() -> void:
	drum(Y * 0.000, 0.092, 0.012, lens(PLASMA), 20, 0.080)
	drum(Y * 0.007, 0.052, 0.012, lens(HEART), 16, 0.036)
