extends "res://client/models/machinery.gd"
## Missile Silo. Two heavy doors lie over a shaft in the middle of a wide concrete field,
## and twelve lamps stand around them like the hours of a clock. One after the other they
## come on while the missile is built, the one in turn blinking. In the last ten seconds
## all of them flash, the doors slide apart and the missile rises on its lift.
##
## Fuel spheres come with the second level, and a service tower with the third. Its arm
## lies over the doors and swings aside when they open.
##
##   state.progress   0 to 1 of the clock
##   state.doors      0 shut, 1 open
##   state.rise       0 in the shaft, 1 standing on STAND, from where it is fired
##   state.empty      true right after a launch, until the doors are shut again
##
## The ground hides whatever is below it, so the missile needs no shaft to wait in. The
## doors lie a little above the field, and one looks down that far between them.

const Emblem = preload("res://client/models/emblem.gd")
const Rocketry = preload("res://client/models/rocketry.gd")
const HEIGHT := [0.56, 0.58, 1.40]
## The Union's flag stands on the landward corner, away from the lamps and the arm.
const MAST := [Vector3(0.610, 0.10, -0.590), 1.00, Vector2(0.42, 0.25)]
const CONTACT := 0.98
const LOOSE := ["Missile", "Lift", "Arm"]
const GROUND := 0.124
## Where the tail of the missile stands when it is ready.
const STAND := Vector3(0, 0.300, 0)
## Half the width of the square shaft.
const SHAFT := 0.240
## Half of the raised block around it, at its foot and on top.
const FOOT := Vector2(0.700, 0.560)
const TOP := Vector2(0.580, 0.300)
const LID := 0.064
const HOURS := 12
const RING := 0.715
## The first hour is the one furthest from the player.
const NOON := 0.47
## Whatever is tall stands behind the ring, in the gap between two lamps, so that nothing
## ever hides an hour.
const TOWER := Vector3(0.040, 0.124, -0.760)
const BUNKER := Vector3(-0.700, 0.124, -0.450)
const SPHERES := [Vector3(0.440, 0.124, -0.680), Vector3(-0.370, 0.124, -0.715)]
const ARM := 1.02
const TILES := Color("8f8b80", 0.96)
const BLOCK := Color("a39e91", 0.96)
const HAZARD := Color("dba230", 0.93)
const PITCH := Color("23262a", 0.93)
const AMBER := Color("ffb02e")
const TANK := Color("d6cfb8", 0.93)


static func parts(level: int, team: Color) -> Array:
	var list := []
	var body = new(team, level)
	body._field()
	add(list, "Body", body)
	for i in 2:
		var door = new(team, level)
		door._door(i * 2.0 - 1.0)
		add(list, "Door%d" % i, door, Vector3(0, STAND.y, 0))
	list.append({"name": "Missile", "mesh": Rocketry.strategic(team), "pos": STAND, "yaw": 0.0})
	var lift = new(team, level)
	lift._lift()
	add(list, "Lift", lift, STAND)
	var lamp = new(team, level)
	lamp._lamp()
	var mesh: ArrayMesh = lamp.finish()
	for i in HOURS:
		list.append({"name": "Hour%d" % i, "mesh": mesh, "pos": hour(i), "yaw": 0.0})
	for i in 2:
		var fan = new(team, level)
		fan._fan()
		add(list, "Fan%d" % i, fan, _vent(i * 2.0 - 1.0))
	if level > 2:
		var arm = new(team, level)
		arm._arm()
		add(list, "Arm", arm, Vector3(TOWER.x, ARM, TOWER.z))
	return list


## Where each lamp stands, clockwise as the player sees it.
static func hour(index: int) -> Vector3:
	return Basis(Y, NOON + PI - (index + 0.5) * TAU / HOURS).z * RING + Y * (GROUND + 0.062)


class Rig:
	var doors: Array[Node3D] = []
	var hours: Array[Node3D] = []
	var fans: Array[Node3D] = []
	var missile: Node3D
	var lift: Node3D
	var arm: Node3D

	func _init(model: Node3D) -> void:
		for i in 2:
			doors.append(model.get_node("Door%d" % i))
			fans.append(model.get_node("Fan%d" % i))
		for i in HOURS:
			hours.append(model.get_node("Hour%d" % i))
		missile = model.get_node("Missile")
		lift = model.get_node("Lift")
		arm = model.get_node_or_null("Arm")


static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	if not model.has_meta(&"rig"):
		model.set_meta(&"rig", Rig.new(model))
	var rig: Rig = model.get_meta(&"rig")
	var on: bool = state.get("working", false)
	var progress: float = clampf(state.get("progress", 0.0), 0.0, 1.0)
	var open: float = clampf(state.get("doors", 0.0), 0.0, 1.0)
	var rise: float = clampf(state.get("rise", 0.0), 0.0, 1.0)
	for i in 2:
		rig.doors[i].position.x = (i * 2.0 - 1.0) * (SHAFT + 0.050) * smoothstep(0.0, 1.0, open)
		rig.fans[i].rotation.y = time * 5.0
	# Its tip waits right under the doors.
	rig.lift.position.y = STAND.y - (1.0 - smoothstep(0.0, 1.0, rise)) * (Rocketry.TALL + 0.030)
	rig.missile.position.y = rig.lift.position.y
	rig.lift.visible = open > 0.0
	rig.missile.visible = open > 0.0 and not state.get("empty", false)
	if rig.arm:
		# The arm is out of the way before anything comes up.
		rig.arm.rotation.y = 1.9 * smoothstep(0.0, 0.45, open)
	var lit := floori(progress * HOURS + 0.001)
	var flash := fposmod(time, 0.5) < 0.25
	for i in HOURS:
		var bright := i < lit
		if open > 0.0 and progress < 1.0:
			bright = flash
		elif i == lit:
			bright = on and fposmod(time, 1.2) < 0.6
		# Every lamp is a disc with a bright and a dark side.
		rig.hours[i].rotation.x = 0.0 if bright else PI


## Without power the fans stand, and no lamp is waiting to come on.
static func rests(state: Dictionary) -> bool:
	return not state.get("working", false) and state.get("doors", 0.0) <= 0.0


## A card shows what it is all about.
static func portrait(model: Node3D) -> void:
	animate(model, 0.1, {"working": true, "progress": 1.0, "doors": 1.0, "rise": 0.86})


static func _vent(s: float) -> Vector3:
	return Vector3(s * 0.812, GROUND + 0.060, s * 0.040)


static func vents(_level: int) -> Array:
	return [[_vent(-1.0) + Y * 0.03, 0.35], [_vent(1.0) + Y * 0.03, 0.35]]


static func fires(level: int) -> Array[Vector3]:
	var list: Array[Vector3] = [Vector3(0.10, 0.37, 0.10), BUNKER + Y * 0.20, Vector3(0.45, GROUND, 0.560)]
	if level > 1:
		list.append(SPHERES[0] + Y * 0.26)
	return list


# Field -----------------------------------------------------------------------------------

func _field() -> void:
	_slab()
	_block()
	_ring()
	_bunker()
	for s: float in [-1.0, 1.0]:
		# Shafts for air, whose fans turn.
		var at := _vent(s)
		box(at - Y * 0.030, Vector3(0.130, 0.070, 0.130), BLOCK, 0.014)
		drum(at + Y * 0.006, 0.062, 0.010, DARK, 14)
	if rank > 1:
		_spheres()
	if rank > 2:
		_tower()


## Large tiles with a hole for the shaft, whose floor is almost the bare ground.
func _slab() -> void:
	var half := Vector2(0.900, 0.850)
	var cut := 0.430
	var rim := [Vector2(half.x, cut - half.y), Vector2(half.x, half.y - cut), Vector2(half.x - cut, half.y), Vector2(cut - half.x, half.y),
		Vector2(-half.x, half.y - cut), Vector2(-half.x, cut - half.y), Vector2(cut - half.x, -half.y), Vector2(half.x - cut, -half.y)]
	for i in 8:
		var a: Vector2 = rim[i]
		var b: Vector2 = rim[(i + 1) % 8]
		var out := Vector3(a.x + b.x, 0, a.y + b.y)
		_plate([Vector3(a.x, -0.02, a.y), Vector3(b.x, -0.02, b.y), Vector3(b.x, 0.100, b.y), Vector3(a.x, 0.100, a.y)], out, PLINTH)
		var c := a * 0.975
		var d := b * 0.975
		_plate([Vector3(a.x, 0.100, a.y), Vector3(b.x, 0.100, b.y), Vector3(d.x, GROUND, d.y), Vector3(c.x, GROUND, c.y)], out + Y, PRECAST)
		# Eight tiles around the block in the middle.
		var e := Vector2(clampf(c.x, -FOOT.x + 0.02, FOOT.x - 0.02), clampf(c.y, -FOOT.y + 0.02, FOOT.y - 0.02))
		var f := Vector2(clampf(d.x, -FOOT.x + 0.02, FOOT.x - 0.02), clampf(d.y, -FOOT.y + 0.02, FOOT.y - 0.02))
		_plate([Vector3(c.x, GROUND, c.y), Vector3(d.x, GROUND, d.y), Vector3(f.x, GROUND, f.y), Vector3(e.x, GROUND, e.y)], Y, TILES if i % 2 else TILES.darkened(0.07))
	# A service road with a dashed line leads in from the front.
	box(Vector3(0, GROUND + 0.001, 0.700), Vector3(0.300, 0.006, 0.270), TARMAC)


## The raised block, its sides sloping, with the shaft through the middle.
func _block() -> void:
	var high := STAND.y
	var ring := func(half: Vector2, y: float) -> Array:
		return [Vector3(half.x, y, -half.y), Vector3(half.x, y, half.y), Vector3(-half.x, y, half.y), Vector3(-half.x, y, -half.y)]
	var low: Array = ring.call(FOOT, GROUND - 0.01)
	var top: Array = ring.call(TOP, high)
	var hole: Array = ring.call(Vector2.ONE * SHAFT, high)
	var floor_: Array = ring.call(Vector2.ONE * SHAFT, 0.012)
	for i in 4:
		var j := (i + 1) % 4
		var out: Vector3 = (low[i] + low[j]) * Vector3(1, 0, 1)
		_plate([low[i], low[j], top[j], top[i]], out.normalized() + Y, BLOCK)
		_plate([top[i], top[j], hole[j], hole[i]], Y, BLOCK.darkened(0.10))
		_plate([hole[i], hole[j], floor_[j], floor_[i]], -out, DARK)
		# Lamps and ribs go down the shaft.
		var middle: Vector3 = (hole[i] + hole[j]) * 0.5
		var turn := Basis(Y, atan2(-middle.x, -middle.z))
		for k in 3:
			box(Vector3(middle.x, high - 0.050 - k * 0.085, middle.z) + turn.z * 0.006, Vector3(SHAFT * 2.0, 0.014, 0.014), STEEL, 0, turn)
		box(Vector3(middle.x, high - 0.092, middle.z) + turn.z * 0.007, Vector3(0.120, 0.022, 0.010), lens(AMBER), 0, turn)
	_plate(floor_, Y, BLACK)
	# Rails for the doors run out to both sides, and a yellow edge warns everyone.
	for s: float in [-1.0, 1.0]:
		bar(Vector3(-TOP.x + 0.015, high + 0.004, s * 0.262), Vector3(TOP.x - 0.015, high + 0.004, s * 0.262), 0.012, STEEL, 0.018)
		for i in 14:
			var x := lerpf(-TOP.x, TOP.x, (i + 0.5) / 14.0)
			box(Vector3(x, high + 0.001, s * 0.286), Vector3(TOP.x * 2.0 / 14.0, 0.006, 0.026), HAZARD if i % 2 else PITCH)
		box(Vector3(s * (TOP.x - 0.012), high + 0.022, 0), Vector3(0.024, 0.044, 0.480), HAZARD, 0.004)
		for z: float in [-1.0, 1.0]:
			# Rams that push them.
			tube(Vector3(s * 0.600, high - 0.02, z * 0.160), Vector3(s * 0.470, high + 0.030, z * 0.160), 0.018, ALLOY, 8)
	# What this is for stands on the slope that faces the player.
	var lean := atan2(high - GROUND, FOOT.y - TOP.y)
	var slope := Basis(X, lean)
	var face := Vector3(0, (high + GROUND) * 0.5, (FOOT.y + TOP.y) * 0.5)
	box(face + slope.y * 0.006, Vector3(0.420, 0.014, 0.290), paint, 0.010, slope)
	box(face + slope.y * 0.012, Vector3(0.392, 0.012, 0.262), Emblem.INK, 0.008, slope)
	Emblem.rocket(self, Transform3D(slope, face + slope.y * 0.019), 0.122)
	for s: float in [-1.0, 1.0]:
		for i in 4:
			box(face + slope * Vector3(s * (0.265 + i * 0.070), 0.002, 0), Vector3(0.034, 0.008, 0.250), HAZARD, 0, slope * Basis(Y, s * 0.35))


## Sockets for the lamps, and a painted circle that ties them together.
func _ring() -> void:
	for i in HOURS:
		var at := hour(i)
		drum(at - Y * 0.040, 0.082, 0.050, PLINTH, 12, 0.074)
		drum(at - Y * 0.012, 0.070, 0.010, PITCH, 14)
		if i % 3 == 0:
			box(Vector3(at.x, GROUND + 0.003, at.z) * Vector3(1.155, 1, 1.155), Vector3(0.026, 0.006, 0.050), HAZARD, 0, Basis(Y, atan2(at.x, at.z)))


## Half in the ground, with one slit toward the doors. From here it is done.
func _bunker() -> void:
	var at := BUNKER
	var turn := Basis(Y, 0.999)
	box(at + Y * 0.090, Vector3(0.300, 0.200, 0.190), BLOCK, 0.040, turn, 0.030)
	box(at + Y * 0.196, Vector3(0.260, 0.024, 0.150), paint, 0.030, turn)
	box(at + Y * 0.120 + turn.z * 0.084, Vector3(0.190, 0.034, 0.012), lens(CYAN), 0, turn * Basis(X, -0.27))
	box(at + Y * 0.222 + turn.x * 0.060, Vector3(0.070, 0.036, 0.070), DARK, 0.006, turn)
	aerial(at + Y * 0.205 - turn.x * 0.075, 0.200)


## Two spheres of fuel on legs, with a pipe to the shaft.
func _spheres() -> void:
	for i in 2:
		var at: Vector3 = SPHERES[i]
		var r := 0.116
		var curve := []
		for k in 9:
			var a := lerpf(-PI * 0.48, PI * 0.48, k / 8.0)
			curve.append(Vector2(cos(a) * r, 0.170 + sin(a) * r))
		lathe(at, curve, [TANK, TANK, TANK, accent, accent, TANK, TANK, TANK], 18)
		for k in 5:
			var leg := Basis(Y, k * TAU / 5).x
			bar(at + leg * 0.106, at + leg * 0.102 + Y * 0.160, 0.016, DECK)
		drum(at + Y * 0.296, 0.026, 0.020, DARK, 10)
		tube(at + Vector3(0, 0.030, 0.06), Vector3(at.x * 0.9, GROUND + 0.030, -FOOT.y + 0.02), 0.014, HAZARD, 7)


## A lattice tower behind the shaft, with a hoist and a red lamp on top.
func _tower() -> void:
	var tall := 1.220
	box(TOWER + Y * 0.020, Vector3(0.220, 0.050, 0.170), PRECAST, 0.020)
	var half := 0.062
	for i in 4:
		var a := Vector3(half if i in [0, 1] else -half, 0, half if i in [0, 3] else -half)
		var b := Vector3(half if i in [0, 3] else -half, 0, half if i in [2, 3] else -half)
		b = [Vector3(half, 0, -half), Vector3(-half, 0, -half), Vector3(-half, 0, half), Vector3(half, 0, half)][i]
		bar(TOWER + a + Y * 0.030, TOWER + a + Y * tall, 0.018, paint)
		for k in 7:
			var y := lerpf(0.05, tall - 0.02, k / 7.0)
			var z := lerpf(0.05, tall - 0.02, (k + 1) / 7.0)
			bar(TOWER + a + Y * (y if k % 2 else z), TOWER + b + Y * (z if k % 2 else y), 0.009, trim)
			if k % 2:
				bar(TOWER + a + Y * y, TOWER + b + Y * y, 0.010, trim)
	box(TOWER + Y * tall, Vector3(0.170, 0.020, 0.170), DECK, 0.006)
	box(TOWER + Y * (tall + 0.030), Vector3(0.090, 0.050, 0.110), accent, 0.010)
	drum(TOWER + Y * (tall + 0.066), 0.014, 0.024, lens(BEACON), 8)
	drum(Vector3(TOWER.x, ARM - 0.012, TOWER.z), 0.100, 0.018, DECK, 14)


# What moves ------------------------------------------------------------------------------

## Half of the lid, a slab as thick as a man is tall. Teeth of warning paint meet where the
## two come together.
func _door(s: float) -> void:
	var wide := SHAFT + 0.020
	var at := Vector3(s * wide * 0.5, 0.010 + LID * 0.5, 0)
	box(at, Vector3(wide - 0.004, LID, 0.560), BLOCK.darkened(0.12), 0.006)
	box(at + Y * (LID * 0.5 + 0.004), Vector3(wide - 0.070, 0.014, 0.500), paint, 0.008)
	for i in 8:
		var z := (i - 3.5) * 0.070
		box(Vector3(s * 0.022, 0.010 + LID + 0.002, z), Vector3(0.040, 0.007, 0.036), HAZARD if (i % 2 == 0) == (s > 0.0) else PITCH)
		box(Vector3(s * 0.002, 0.010 + LID * 0.5, z), Vector3(0.006, LID * 0.9, 0.036), HAZARD if i % 2 else PITCH)
	for z: float in [-0.150, 0.150]:
		box(at + Vector3(s * 0.020, LID * 0.5 + 0.014, z), Vector3(wide - 0.110, 0.016, 0.040), trim, 0.005)
	for z: float in [-0.262, 0.262]:
		for x: float in [0.060, 0.200]:
			tube(Vector3(s * x, 0.014, z - 0.012), Vector3(s * x, 0.014, z + 0.012), 0.014, SOOT, 8)


## The platform that carries the missile, and the mast that pushes it.
func _lift() -> void:
	drum(Y * -0.016, 0.205, 0.030, DECK, 20)
	drum(Y * -0.003, 0.185, 0.008, PITCH, 20)
	for i in 4:
		# Clamps that hold it by the skirt, between its fins.
		var turn := Basis(Y, i * TAU / 4)
		box(turn.z * 0.122 + Y * 0.024, Vector3(0.040, 0.052, 0.036), HAZARD, 0.006, turn)
	tube(Y * -0.90, Y * -0.03, 0.070, STEEL, 12)


## Bright above and dark below.
func _lamp() -> void:
	drum(Y * 0.007, 0.058, 0.014, lens(AMBER), 14, 0.046)
	drum(Y * -0.007, 0.046, 0.014, Color("2c2a27"), 14, 0.058)


func _fan() -> void:
	drum(Y * 0.012, 0.014, 0.014, STEEL, 8)
	for i in 4:
		box(Basis(Y, i * PI * 0.5) * Vector3(0.032, 0.012, 0), Vector3(0.042, 0.005, 0.022), ALLOY, 0, Basis(Y, i * PI * 0.5) * Basis(X, 0.5))


## The arm of the tower, pointing at the shaft: a walkway with two claws at its end.
func _arm() -> void:
	drum(Y * 0.014, 0.080, 0.036, DECK, 14)
	for s: float in [-1.0, 1.0]:
		bar(Vector3(s * 0.034, 0.020, 0.040), Vector3(s * 0.034, 0.020, 0.560), 0.018, paint)
		bar(Vector3(s * 0.034, 0.085, 0.060), Vector3(s * 0.034, 0.085, 0.570), 0.008, HAZARD)
		for i in 6:
			bar(Vector3(s * 0.034, 0.020, 0.060 + i * 0.102), Vector3(s * 0.034, 0.085, 0.060 + i * 0.102), 0.008, HAZARD)
		bar(Vector3(s * 0.034, 0.020, 0.585), Vector3(s * 0.110, 0.020, 0.690), 0.016, HAZARD)
	box(Vector3(0, 0.026, 0.300), Vector3(0.060, 0.008, 0.500), DECK)
	box(Vector3(0, 0.040, -0.120), Vector3(0.100, 0.090, 0.090), PLINTH, 0.010)


## Corners facing one way, whichever way round they come. What has shrunk to a line is
## left out.
func _plate(corners: Array, outward: Vector3, color: Color) -> void:
	var points := PackedVector3Array()
	for p: Vector3 in corners:
		if points.is_empty() or (p.distance_to(points[-1]) > 0.0005 and p.distance_to(points[0]) > 0.0005):
			points.append(p)
	if points.size() < 3:
		return
	if (points[2] - points[0]).cross(points[1] - points[0]).dot(outward) < 0.0:
		points.reverse()
	_face(points, color)
