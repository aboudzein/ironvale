extends "res://client/models/machinery.gd"
## Bastion Projector. Three great curved arms lean over a black lens, like claws that are
## about to close. While it charges, light climbs the first arm, then the second, then the
## third. Charged, all three glow and the lens begins to shimmer. When it holds a shield
## somewhere on the map, the arms open, the lens burns and a beam stands over it.
##
## The Shield Array is a low dome full of small windows. This has three arms, nothing
## between them and a hole in the middle that looks back.
##
##   state.ready   0 to 1 until it can be used again
##   state.busy    true, or any name, while its shield stands
##   state.open    0 to 1, how far the arms have opened. Without it they follow `busy`

const Emblem = preload("res://client/models/emblem.gd")
const HEIGHT := [0.98, 1.14, 1.32]
## The Union's flag stands at the side and flies away from the arms.
const MAST := [Vector3(0.690, 0.10, -0.200), 1.00, Vector2(0.42, 0.25)]
const CONTACT := 0.84
const LOOSE := ["Beam"]
const GROUND := 0.124
const NOON := 0.47
## Where each arm is hinged, and its line from there, as distance from the middle and
## height, in shares of its size.
const HINGE := Vector2(0.560, 0.230)
const LINE: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.10, 0.22), Vector2(0.115, 0.46), Vector2(0.03, 0.70), Vector2(-0.16, 0.90), Vector2(-0.38, 0.98)]
const SIZE := [0.700, 0.840, 0.990]
## Lamps that climb each arm.
const CELLS := 5
const LEAN := 0.30
const GLASS_BLACK := Color("14171c", 0.99)
const SHADOW := Color("1b1f24", 0.99)
const PALE_STONE := Color("c9c4b2", 0.93)
const FLOORING := Color("77766f", 0.96)
const HAZARD := Color("dba230", 0.93)
const VIOLET := Color("9a7bff")
const WARD := Color("7fd8ff")
const BLAZE := Color("e4f6ff")


static func parts(level: int, team: Color) -> Array:
	var list := []
	var body = new(team, level)
	body._base()
	add(list, "Body", body)
	var claw = new(team, level)
	claw._arm()
	var mesh: ArrayMesh = claw.finish()
	var cell = new(team, level)
	cell._cell()
	var lit: ArrayMesh = cell.finish()
	for i in 3:
		list.append({"name": "Arm%d" % i, "mesh": mesh, "pos": Vector3.ZERO, "yaw": 0.0})
	for i in 3 * CELLS:
		list.append({"name": "Cell%d" % i, "mesh": lit, "pos": Vector3.ZERO, "yaw": 0.0})
	var ring = new(team, level)
	ring._ring()
	add(list, "Ring", ring, Y * 0.262)
	var eye = new(team, level)
	eye._eye()
	add(list, "Eye", eye, Y * 0.262)
	var beam = new(team, level)
	beam._beam()
	add(list, "Beam", beam, Y * 0.290)
	return list


## Which way arm `i` stands. The front stays open, so that one can look at the lens.
static func bearing(i: int) -> Basis:
	return Basis(Y, NOON + PI + i * TAU / 3)


class Rig:
	var arms: Array[Node3D] = []
	var cells: Array[Node3D] = []
	var ring: Node3D
	var eye: Node3D
	var beam: Node3D
	# Where lamp `k` of an arm sits, in the frame of the arm.
	var seats: Array[Transform3D] = []

	func _init(model: Node3D) -> void:
		for i in 3:
			arms.append(model.get_node("Arm%d" % i))
		for i in 3 * CELLS:
			cells.append(model.get_node("Cell%d" % i))
		ring = model.get_node("Ring")
		eye = model.get_node("Eye")
		beam = model.get_node("Beam")


static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	if not model.has_meta(&"rig"):
		var fresh := Rig.new(model)
		# The mesh of an arm knows how large it was built.
		var tall: float = (model.get_node("Arm0") as MeshInstance3D).mesh.get_aabb().end.y
		var size: float = SIZE.reduce(func(best: float, one: float) -> float: return one if absf(one - tall) < absf(best - tall) else best)
		for k in CELLS:
			fresh.seats.append(seat(k, size))
		model.set_meta(&"rig", fresh)
	var rig: Rig = model.get_meta(&"rig")
	var on: bool = state.get("working", false)
	# For buildings that produce, the same word is the name of what they make.
	var work: Variant = state.get("busy", false)
	var busy: bool = not work.is_empty() if work is String else bool(work)
	var ready: float = 1.0 if busy else clampf(state.get("ready", 1.0), 0.0, 1.0)
	# `open` says how far, for whoever wants it to move. Otherwise it follows `busy`.
	var open: float = clampf(state.get("open", 1.0 if busy else 0.0), 0.0, 1.0)
	var full := on and ready >= 1.0
	for i in 3:
		var turn := bearing(i)
		var nod := 0.012 * sin(time * 0.9 + i * 2.1) if full else 0.0
		var hinge := Transform3D(turn * Basis(Vector3.RIGHT, LEAN * smoothstep(0.0, 1.0, open) + nod), turn.z * HINGE.x + Y * HINGE.y)
		rig.arms[i].transform = hinge
		for k in CELLS:
			var place := i * CELLS + k
			var bright := on and ready * 3.0 * CELLS >= place + 1.0 - 0.001
			if on and not bright and ready * 3.0 * CELLS >= place:
				# The one that is filling blinks.
				bright = fposmod(time, 0.8) < 0.4
			rig.cells[place].visible = bright
			rig.cells[place].transform = hinge * rig.seats[k]
	rig.ring.rotation.y = time * (1.6 if busy else 0.25)
	# The eye opens as it charges, and is wide while it holds the shield.
	var wide := 0.28 + 0.37 * ready + (0.35 if busy else 0.0) + (0.04 * sin(time * 2.3) if full else 0.0)
	rig.eye.visible = on
	rig.eye.transform = Transform3D(Basis.from_scale(Vector3(wide, 1.0, wide)), Vector3(0, 0.262, 0))
	rig.beam.visible = on and busy
	var beat := 1.0 + 0.10 * sin(time * 9.0) + 0.05 * sin(time * 23.0)
	rig.beam.basis = Basis(Vector3.UP, time * 2.0) * Basis.from_scale(Vector3(beat, 1.0, beat))


static func rests(state: Dictionary) -> bool:
	return not state.get("working", false)


static func vents(_level: int) -> Array:
	return []


static func fires(level: int) -> Array[Vector3]:
	return [Vector3(0.12, 0.28, 0.10), bearing(1).z * 0.60 + Y * (0.24 + SIZE[level - 1] * 0.4), bearing(2).z * 0.560 + Y * 0.30, Vector3(-0.10, 0.28, -0.16)]


## Where lamp `k` goes around an arm, stretched to fit it there.
static func seat(k: int, size: float) -> Transform3D:
	var u := 0.55 + k * (LINE.size() - 1.9) / (CELLS - 1)
	var i := mini(int(u), LINE.size() - 2)
	var a := Vector3(0, LINE[i].y, LINE[i].x) * size
	var b := Vector3(0, LINE[i + 1].y, LINE[i + 1].x) * size
	var way := a.direction_to(b)
	var thick := i / (LINE.size() - 2.0)
	return Transform3D(Basis(Vector3.RIGHT * (lerpf(0.150, 0.072, thick) + 0.040), Vector3.RIGHT.cross(way) * (lerpf(0.110, 0.056, thick) + 0.026), -way), a.lerp(b, u - i))


# Base --------------------------------------------------------------------------------------

## A six-sided bastion with a wall around a deep round well.
func _base() -> void:
	drum(Y * 0.030, 0.840, 0.100, PLINTH, 12, 0.820)
	drum(Y * 0.098, 0.806, 0.040, PRECAST, 12, 0.796)
	drum(Y * 0.116, 0.770, 0.016, FLOORING, 12)
	lathe(Y * GROUND, [Vector2(0.500, 0.0), Vector2(0.440, 0.120), Vector2(0.400, 0.136)], [PRECAST, accent], 24)
	drum(Y * 0.262, 0.385, 0.012, trim, 32)
	# The lens: black glass in a pale setting, a little domed.
	drum(Y * 0.266, 0.330, 0.014, PALE_STONE, 32)
	lathe(Y * 0.262, [Vector2(0.300, 0.0), Vector2(0.285, 0.016), Vector2(0.200, 0.026), Vector2(0.060, 0.030)], [GLASS_BLACK], 32)
	for i in 3:
		_socket(bearing(i))
		# Between the arms stand banks of cells, more of them with each level.
		for k in rank:
			var turn := Basis(Y, NOON + PI + (i + 0.5) * TAU / 3 + (k - (rank - 1) * 0.5) * 0.30)
			# The front belongs to the sign.
			if absf(wrapf(turn.get_euler().y - NOON, -PI, PI)) < 0.40:
				continue
			_bank(turn)
	# Needles behind the arms say from afar how strong it is: none, two, four.
	for i in (rank - 1) * 2:
		var s := 1.0 if i % 2 else -1.0
		_needle(Basis(Y, NOON + PI + s * (0.56 if i < 2 else 1.50)), 0.62 if i < 2 else 0.46)
	for i in 12:
		var turn := Basis(Y, (i + 0.5) * TAU / 12)
		box(turn.z * 0.738 + Y * (GROUND + 0.001), Vector3(0.150, 0.006, 0.030), HAZARD if i % 2 else SHADOW, 0, turn)
	var front := Basis(Y, NOON)
	Emblem.ward(self, Emblem.board(self, front.z * 0.825 + Y * 0.100, 0.380, 0.360, accent, front, 0.80), 0.160)


## The block that carries an arm, with its axle and the ram that leans it out.
func _socket(turn: Basis) -> void:
	var at := turn.z * HINGE.x
	box(at + Y * 0.165, Vector3(0.250, 0.110, 0.230), PLINTH, 0.030, turn, 0.016)
	for s: float in [-1.0, 1.0]:
		box(at + turn.x * s * 0.092 + Y * 0.225, Vector3(0.034, 0.110, 0.120), paint, 0.016, turn)
		tube(at + turn.x * s * 0.072 + Y * HINGE.y, at + turn.x * s * 0.122 + Y * HINGE.y, 0.028, STEEL, 10)
		tube(turn.z * 0.715 + turn.x * s * 0.045 + Y * 0.140, turn.z * 0.640 + turn.x * s * 0.045 + Y * 0.300, 0.020, ALLOY, 8)
	tube(turn.z * 0.470 + Y * 0.150, turn.z * 0.395 + Y * 0.262, 0.026, HAZARD, 8)


func _bank(turn: Basis) -> void:
	var at := turn.z * 0.620 + Y * GROUND
	box(at + Y * 0.060, Vector3(0.130, 0.120, 0.110), SHADOW, 0.010, turn)
	box(at + Y * 0.126, Vector3(0.140, 0.014, 0.120), accent, 0.010, turn)
	for i in 2:
		drum(at + turn.x * (i - 0.5) * 0.060 + Y * 0.146, 0.022, 0.030, PALE_STONE, 10)
		drum(at + turn.x * (i - 0.5) * 0.060 + Y * 0.164, 0.010, 0.010, lens(VIOLET), 6)
	box(at + Y * 0.066 + turn.z * 0.056, Vector3(0.090, 0.040, 0.006), lens(VIOLET.darkened(0.3)), 0, turn)


func _needle(turn: Basis, tall: float) -> void:
	var at := turn.z * 0.730 + Y * GROUND
	if rank == 3:
		tall += 0.18
	drum(at + Y * 0.030, 0.062, 0.060, PLINTH, 8, 0.050)
	lathe(at, [Vector2(0.036, 0.05), Vector2(0.030, tall * 0.55), Vector2(0.012, tall)], [PALE_STONE, accent], 8)
	drum(at + Y * tall * 0.55, 0.040, 0.022, trim, 8)
	drum(at + Y * (tall + 0.010), 0.024, 0.044, lens(VIOLET), 8, 0.006)


# What moves ----------------------------------------------------------------------------------

## One arm, its hinge at 0 and its tip over the lens, toward -Z.
func _arm() -> void:
	var size: float = SIZE[rank - 1]
	tube(X * -0.070, X * 0.070, 0.050, DARK, 14)
	for i in LINE.size() - 1:
		var a := Vector3(0, LINE[i].y, LINE[i].x) * size
		var b := Vector3(0, LINE[i + 1].y, LINE[i + 1].x) * size
		var way := a.direction_to(b)
		var out := X.cross(way).normalized()
		if out.z + out.y * 0.5 < 0.0:
			out = -out
		var u := i / (LINE.size() - 2.0)
		var wide := lerpf(0.150, 0.072, u)
		var deep := lerpf(0.110, 0.056, u)
		var axis := Basis(X, out, X.cross(out))
		var long := a.distance_to(b) + 0.036
		box((a + b) * 0.5, Vector3(wide, deep, long), paint, 0.012, axis)
		for s: float in [-1.0, 1.0]:
			box((a + b) * 0.5 + X * s * wide * 0.5, Vector3(0.018, deep * 0.62, long - 0.02), PALE_STONE, 0.004, axis)
		box((a + b) * 0.5 - out * deep * 0.5, Vector3(wide * 0.40, 0.012, long), SHADOW, 0, axis)
	# A prong of black glass at the end looks down into the lens.
	var tip := Vector3(0, LINE[-1].y, LINE[-1].x) * size
	box(tip + Vector3(0, -0.010, -0.010), Vector3(0.092, 0.080, 0.080), HAZARD, 0.012)
	tube(tip + Vector3(0, -0.040, -0.020), tip + Vector3(0, -0.150, -0.060), 0.026, GLASS_BLACK, 8, 0.004)
	# Dark collars, where each lamp lies when it is out.
	for k in CELLS:
		var at := seat(k, size)
		box(at.origin, Vector3(at.basis.x.length() - 0.010, at.basis.y.length() - 0.008, 0.050), SHADOW, 0, at.basis.orthonormalized())


## A band of light around an arm, one wide and one deep, to be stretched.
func _cell() -> void:
	box(Vector3.ZERO, Vector3(1.0, 1.0, 0.042), lens(WARD))


## A cogged hoop that turns around the lens.
func _ring() -> void:
	for i in 12:
		var turn := Basis(Y, i * TAU / 12)
		box(turn.z * 0.352 + Y * 0.010, Vector3(0.120, 0.014, 0.022), SHADOW, 0.003, turn)
		if i % 2 == 0:
			box(turn.z * 0.352 + Y * 0.020, Vector3(0.050, 0.012, 0.030), HAZARD, 0.003, turn)


## The light in the lens. Three rings and a point, one metre across at the most.
func _eye() -> void:
	for ring: Array in [[0.290, 0.262, WARD], [0.205, 0.187, VIOLET], [0.085, 0.0, BLAZE]]:
		for i in 28:
			var a := Basis(Y, i * TAU / 28).z
			var b := Basis(Y, (i + 1) * TAU / 28).z
			var y := Y * (0.034 if ring[1] else 0.037)
			var corners := PackedVector3Array([a * ring[0] + y, b * ring[0] + y, b * ring[1] + y, a * ring[1] + y]) if ring[1] else PackedVector3Array([a * ring[0] + y, b * ring[0] + y, y])
			if (corners[2] - corners[0]).cross(corners[1] - corners[0]).y < 0.0:
				corners.reverse()
			_face(corners, lens(ring[2]))


## A needle of light between the open arms, with hoops that run around it.
func _beam() -> void:
	var tall: float = SIZE[rank - 1] * 1.35
	lathe(Vector3.ZERO, [Vector2(0.050, 0.0), Vector2(0.016, tall * 0.10), Vector2(0.012, tall * 0.75), Vector2(0.001, tall)], [lens(WARD), lens(BLAZE), lens(WARD)], 8)
	for i in 3:
		var r := 0.110 - i * 0.026
		var y := Y * tall * (0.20 + i * 0.19)
		for k in 18:
			var a := Basis(Y, k * TAU / 18).z * r
			var b := Basis(Y, (k + 1) * TAU / 18).z * r
			bar(a + y, b + y, 0.010, lens(VIOLET), 0.014)
