extends "res://client/models/machinery.gd"
## Airfield. A runway down the middle, aircraft pads on both sides of it, a vaulted
## hangar across one end and a control tower behind. Two pads are paved at level
## one, four at level two and six at level three. Ground that waits for a pad is
## staked out in the grass.
##
## Aircraft are models of their own and stand on the pads, so nothing else may. Each
## pad has a ring of lamps, red while its aircraft is armed and green when it is
## ready, and a tug that brings the bombs along the service road outside.
##
## The runway lies along X with the hangar at its negative end. Positive Z is the
## near side.

const Lumen = preload("res://client/models/lumen.gd")
const HEIGHT := [0.82, 0.98, 1.14]
## The Union's flag flies off the far corner, over nobody's wings.
const MAST := [Vector3(1.075, 0.10, -0.905), 0.92, Vector2(0.44, 0.26)]
const LOOSE := ["Tug*", "Folk", "Sock", "Door*"]
## New aircraft come out here, onto the runway.
const DOOR := Vector3(-0.44, 0, 0)
## Middle of every pad in metres, as the contract places them.
const SPOTS: Array[Vector3] = [Vector3(-0.22, 0, 0.48), Vector3(-0.22, 0, -0.48), Vector3(0.30, 0, 0.48), Vector3(0.30, 0, -0.48),
	Vector3(0.82, 0, 0.48), Vector3(0.82, 0, -0.48)]
const PADS := [2, 4, 6]
const PAD := 0.46

## Aircraft are drawn standing at this height, as on every other building's slab. Pads
## and runway reach it, and the grass between them lies a little lower.
const DECK_TOP := 0.124
const GROUND := 0.112
const GRASS := Color("59663b", 0.93)
const EARTH := Color("7d6c4d", 0.93)
## Field markings. Warm enough that the Union repaint leaves them as they are, or its
## pilots would land by scarlet lines on black.
const CHALK := Color("ddd3bd", 0.93)
const SLAB := Color("9a978d", 0.96)
const ROAD := Color("66655f", 0.96)
const PAVED := Color("43464a", 0.93)
const WALL := Color("8f9691", 0.92)
const VAULT := Color("798286", 0.92)
const ORANGE := Color("d0662a")
const READY := Color("58e26a")
const VEST := Color("e9a52c", 0.93)
const OVERALL := Color("4d5a66", 0.93)
const SKIN := Color("c8977a", 0.93)

## Ends of the runway and half its width.
const WEST := -0.52
const EAST := 1.05
const HALF := 0.18
## The hangar: its back and front, half its width by level, eaves and rise.
const BACK := -1.00
const FRONT := -0.53
const WIDE := [0.36, 0.43, 0.50]
const EAVES := [0.25, 0.27, 0.29]
const RISE := [0.24, 0.31, 0.38]
const GATE := 0.27
const SOCK := Vector3(-1.010, 0, 0.895)
const TOWER := Vector3(-0.83, 0, -0.775)
## Where tugs drive, and where they stop beside a pad.
const LANE := 0.895
const KERB := 0.775


static func parts(level: int, team: Color) -> Array:
	var list := []
	var body = new(team, level)
	body._airfield()
	add(list, "Body", body)
	for i in 2:
		var leaf = new(team, level)
		leaf._leaf()
		add(list, "Door%d" % i, leaf, _hinge(i))
	for i: int in PADS[level - 1]:
		var lamps = new(team, level)
		lamps._lamps()
		add(list, "Lamps%d" % i, lamps, SPOTS[i] + Y * (DECK_TOP + 0.006))
	var tug = new(team, level)
	tug._tug()
	var train: ArrayMesh = tug.finish()
	for i: int in PADS[level - 1]:
		var at := _route(i, 0.0)
		list.append({"name": "Tug%d" % i, "mesh": train, "pos": Vector3(at.x, GROUND, at.y), "yaw": 0.0})
	var beacon = new(team, level)
	beacon._beacon()
	add(list, "Beacon", beacon, TOWER + Y * (HEIGHT[level - 1] + 0.045))
	var sock = new(team, level)
	sock._sock()
	add(list, "Sock", sock, SOCK + Y * 0.50)
	var folk = new(team, level)
	folk._folk()
	add(list, "Folk", folk)
	return list


static func _hinge(side: int) -> Vector3:
	return Vector3(FRONT + 0.016, GROUND, (side * 2.0 - 1.0) * GATE * 0.5)


# Motion ------------------------------------------------------------------------------

## What moves on one Airfield, found once.
class Rig:
	var doors: Array[Node3D] = []
	var lamps: Array[Node3D] = []
	var tugs: Array[Node3D] = []
	var beacon: Node3D
	var sock: Node3D

	func _init(model: Node3D) -> void:
		for i in 2:
			doors.append(model.get_node("Door%d" % i))
		for i in 6:
			if model.has_node("Lamps%d" % i):
				lamps.append(model.get_node("Lamps%d" % i))
				tugs.append(model.get_node("Tug%d" % i))
		beacon = model.get_node("Beacon")
		sock = model.get_node("Sock")


## `pads` holds "", "away", "arming" or "ready" for each pad, `armed` how far each
## aircraft is, and `door` how far the hangar stands open.
static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	if not model.has_meta(&"rig"):
		model.set_meta(&"rig", Rig.new(model))
	var rig: Rig = model.get_meta(&"rig")
	var on: bool = state.get("working", false)
	var pads: Array = state.get("pads", NOTHING)
	var armed: Array = state.get("armed", NOTHING)
	var door := smoothstep(0.0, 1.0, state.get("door", 0.0))
	for i in 2:
		rig.doors[i].position = _hinge(i) + Z * ((i * 2.0 - 1.0) * GATE * door)
	for i in rig.lamps.size():
		var what: String = pads[i] if i < pads.size() else ""
		var lit := on and (what == "arming" or what == "ready")
		rig.lamps[i].visible = lit
		if lit:
			# Red lies on one face and green on the other.
			rig.lamps[i].rotation.x = PI if what == "ready" else 0.0
		_drive(rig.tugs[i], i, clampf(armed[i], 0.0, 1.0) if what == "arming" and i < armed.size() else 0.0)
	if on:
		rig.beacon.rotation.y = fmod(time * 1.5, TAU)
	# A breath of wind from the west.
	rig.sock.rotation = Vector3(0, 0.55 + 0.16 * sin(time * 0.9) + 0.07 * sin(time * 2.3), -0.16 + 0.05 * sin(time * 1.7))


const NOTHING := []


## Out with the bombs while the first part is done, back with empty racks at the end.
static func _drive(tug: Node3D, index: int, armed: float) -> void:
	var out := smoothstep(0.0, 0.24, armed) - smoothstep(0.80, 1.0, armed)
	var at := _route(index, out)
	tug.position = Vector3(at.x, GROUND, at.y)
	var ahead := _route(index, minf(out + 0.02, 1.0)) - _route(index, maxf(out - 0.02, 0.0))
	var bearing := -ahead.angle() if ahead.length_squared() > 1e-8 else 0.0
	# It turns on the spot beside the aircraft, and again at home.
	tug.rotation.y = bearing + PI * (smoothstep(0.76, 0.80, armed) + smoothstep(0.985, 1.0, armed))


## A tug's way from its place at the depot to the kerb of its pad, as x and z.
static func _route(index: int, along: float) -> Vector2:
	var side := signf(SPOTS[index].z)
	var place := index / 2
	var home := Vector2(-0.585, 0.625 + place * 0.115)
	var goal := Vector2(SPOTS[index].x - 0.07, KERB)
	var x := lerpf(home.x, goal.x, along)
	# Out into the lane at once, and out of it only at the end.
	var z := lerpf(home.y, LANE, smoothstep(0.0, 0.22 / (goal.x - home.x), along))
	z = lerpf(z, goal.y, smoothstep(1.0 - 0.20 / (goal.x - home.x), 1.0, along))
	return Vector2(x, z * side)


static func vents(_level: int) -> Array:
	return []


static func fires(level: int) -> Array[Vector3]:
	return [Vector3(0.30, DECK_TOP, 0.10), Vector3(-0.925, 0.255, 0.60), Vector3(-0.76, EAVES[level - 1] + RISE[level - 1] + 0.02, 0.06)]


# Ground ------------------------------------------------------------------------------

func _airfield() -> void:
	_field()
	_runway()
	for i in 6:
		if i < PADS[rank - 1]:
			_pad(SPOTS[i], i + 1)
		else:
			_plot(SPOTS[i])
	_hangar()
	_tower()
	_depot()
	_fittings()


func _field() -> void:
	var span := 2.26
	var deep := 2.00
	var at := X * 0.02
	box(at + Y * 0.020, Vector3(span, 0.08, deep), kit_coat(STONE.darkened(0.45), FINISH_CONCRETE), 0.16)
	box(at + Y * 0.066, Vector3(span - 0.03, 0.068, deep - 0.03), PRECAST, 0.15)
	box(at + Y * 0.095, Vector3(span - 0.10, 0.034, deep - 0.10), GRASS, 0.13)
	# Service roads outside both rows, and the apron in front of the hangar.
	for s: float in [-1.0, 1.0]:
		box(Vector3(0.20, GROUND + 0.001, s * (LANE - 0.045)), Vector3(1.60, 0.008, 0.185), ROAD)
		box(Vector3(-0.72, GROUND + 0.002, s * 0.735), Vector3(0.56, 0.008, 0.42), ROAD)
	box(Vector3(-0.54, GROUND + 0.003, 0), Vector3(0.20, 0.008, 1.10), ROAD)


func _runway() -> void:
	var middle := (WEST + EAST) * 0.5
	box(Vector3(middle, GROUND + 0.004, 0), Vector3(EAST - WEST, 0.016, HALF * 2), PAVED)
	var top := GROUND + 0.0125
	for s: float in [-1.0, 1.0]:
		stripe(Vector3(WEST + 0.06, top, s * (HALF - 0.016)), Vector3(EAST - 0.02, top, s * (HALF - 0.016)), 0.010, CHALK)
		for i in 7:
			box(Vector3(WEST + 0.12 + i * 0.235, top + 0.004, s * (HALF + 0.010)), Vector3(0.022, 0.018, 0.016), lens(WHITE_LIGHT))
	for i in 6:
		box(Vector3(-0.30 + i * 0.185, top, 0), Vector3(0.100, 0.004, 0.018), CHALK)
	# Threshold bars at the far end, and the heading.
	for i in 6:
		box(Vector3(EAST - 0.075, top, (i - 2.5) * 0.052), Vector3(0.095, 0.004, 0.026), CHALK)
	for i in 2:
		numeral(Vector3(EAST - 0.190, top, (0.5 - i) * 0.090), [2, 7][i], 0.085, Basis(Y, PI * 0.5), CHALK)


func _pad(at: Vector3, number: int) -> void:
	var s := signf(at.z)
	box(at + Y * (GROUND + 0.002), Vector3(PAD, 0.020, PAD), SLAB)
	# A paved way to the runway.
	box(Vector3(at.x, GROUND + 0.002, s * (HALF + 0.04)), Vector3(0.30, 0.012, 0.10), PAVED)
	stripe(Vector3(at.x, GROUND + 0.009, s * 0.02 + s * HALF), Vector3(at.x, DECK_TOP - 0.002, s * (at.z * s - PAD * 0.5 + 0.10)), 0.010, SAFETY)
	# A wide ring and a cross, easy to see while the pad is free.
	for i in 12:
		var a := Basis(Y, i * TAU / 12).x * 0.135
		var b := Basis(Y, (i + 1) * TAU / 12).x * 0.135
		stripe(at + a + Y * (DECK_TOP - 0.0015), at + b + Y * (DECK_TOP - 0.0015), 0.016, CHALK)
	box(at + Y * DECK_TOP, Vector3(0.100, 0.004, 0.016), CHALK)
	box(at + Y * DECK_TOP, Vector3(0.016, 0.004, 0.100), CHALK)
	# Sockets for the lamps.
	for spot in _rim():
		box(at + spot[0] + Y * (DECK_TOP + 0.001), spot[1] * Vector3(1.08, 0.35, 1.25), SOOT)
	numeral(Vector3(at.x + 0.150, GROUND + 0.007, s * (KERB + 0.022)), number, 0.105, Basis.IDENTITY, CHALK)


## Eight lamps around a pad: where, and how large.
static func _rim() -> Array:
	var list := []
	var edge := PAD * 0.5 - 0.016
	for s: float in [-1.0, 1.0]:
		for k: float in [-1.0, 1.0]:
			list.append([Vector3(k * 0.135, 0, s * edge), Vector3(0.105, 0.012, 0.022)])
			list.append([Vector3(s * edge, 0, k * 0.135), Vector3(0.022, 0.012, 0.105)])
	return list


## Ground that waits for a pad: turned earth, stakes and string, a few slabs.
func _plot(at: Vector3) -> void:
	box(at + Y * (GROUND + 0.000), Vector3(PAD - 0.04, 0.008, PAD - 0.04), EARTH, 0.05)
	var h := PAD * 0.5 - 0.02
	for i in 4:
		var a := at + Basis(Y, i * PI * 0.5) * Vector3(h, GROUND, h)
		var b := at + Basis(Y, (i + 1) * PI * 0.5) * Vector3(h, GROUND, h)
		bar(a, a + Y * 0.070, 0.012, WHITE)
		bar(a + Y * 0.055, b + Y * 0.055, 0.005, ORANGE)
	for i in 3:
		box(at + Vector3(0.07, GROUND + 0.016 + i * 0.022, -0.06), Vector3(0.17, 0.018, 0.13), SLAB, 0, Basis(Y, 0.10 * i))


# Buildings -----------------------------------------------------------------------------

func _hangar() -> void:
	var half: float = WIDE[rank - 1]
	var eaves: float = EAVES[rank - 1]
	var rise: float = RISE[rank - 1]
	var deep := FRONT - BACK
	var x := (FRONT + BACK) * 0.5
	box(Vector3(x, GROUND + 0.004, 0), Vector3(deep + 0.04, 0.016, half * 2 + 0.05), SLAB)
	for s: float in [-1.0, 1.0]:
		box(Vector3(x, (GROUND + eaves) * 0.5, s * half), Vector3(deep, eaves - GROUND, 0.024), WALL)
		box(Vector3(x, eaves, s * (half + 0.010)), Vector3(deep + 0.03, 0.026, 0.046), accent)
		for i in 3:
			box(Vector3(x - 0.14 + i * 0.14, eaves - 0.055, s * (half + 0.013)), Vector3(0.085, 0.050, 0.006), GLASS)
	# The vault, with the owner's color on its two rims and a band over the top.
	var r := (half * half + rise * rise) / (2.0 * rise)
	var hub := Vector3(x, eaves + rise - r, 0)
	var sweep := asin(half / r)
	const SLATS := 11
	for i in SLATS:
		var axis := Basis(X, lerpf(-sweep, sweep, (i + 0.5) / SLATS))
		var width := 2.0 * r * sin(sweep / SLATS) + 0.006
		box(hub + axis.y * r, Vector3(deep, 0.018, width), VAULT if i not in [3, 7] else Color("56666c", 0.95), 0, axis)
		box(hub + axis.y * (r + 0.004) + X * (deep * 0.5 - 0.016), Vector3(0.046, 0.036, width), accent, 0, axis)
		box(hub + axis.y * (r + 0.004) - X * (deep * 0.5 - 0.016), Vector3(0.046, 0.036, width), accent, 0, axis)
		if rank > 1:
			box(hub + axis.y * (r + 0.010) + X * 0.03, Vector3(0.060, 0.010, width), paint, 0, axis)
	# Gables: a fan of panels, the front one cut for the gate.
	for end in 2:
		var at := FRONT - 0.006 if end else BACK + 0.006
		for i in 10:
			var a := lerpf(-half, half, i / 10.0)
			var b := lerpf(-half, half, (i + 1) / 10.0)
			var middle := (a + b) * 0.5
			var top := hub.y + sqrt(maxf(r * r - middle * middle, 0.0)) - 0.006
			var low := GROUND if not end or absf(middle) > GATE else GROUND + 0.285
			if top > low + 0.01:
				box(Vector3(at, (top + low) * 0.5, middle), Vector3(0.014, top - low, b - a), WALL)
	# Gate: a dark hall with its lamps on, a hazard lintel and rails for both leaves.
	box(Vector3(BACK + 0.10, GROUND + 0.145, 0), Vector3(0.010, 0.27, GATE * 2), SOOT)
	box(Vector3(BACK + 0.11, GROUND + 0.170, 0), Vector3(0.008, 0.050, 0.36), lens(Color("d9b274")))
	for s: float in [-1.0, 1.0]:
		box(Vector3(x, GROUND + 0.145, s * (GATE + 0.006)), Vector3(deep - 0.06, 0.27, 0.010), DECK)
		box(Vector3(x, GROUND + 0.265, s * 0.14), Vector3(0.28, 0.010, 0.020), lens(WHITE_LIGHT))
	box(Vector3(FRONT + 0.018, GROUND + 0.292, 0), Vector3(0.030, 0.022, GATE * 4 + 0.02), DECK)
	for i in 9:
		box(Vector3(FRONT + 0.034, GROUND + 0.292, (i - 4) * 0.060), Vector3(0.006, 0.016, 0.030), SAFETY if i % 2 == 0 else SOOT)
	livery(Vector3(FRONT + 0.006, eaves + rise * 0.52, 0), 0.55 + 0.10 * rank, Basis(Z, -PI * 0.5) * Basis(Y, PI * 0.5))
	if rank == 3:
		# Ridge ventilators over the heavy workshop.
		for i in 3:
			box(Vector3(x - 0.15 + i * 0.14, eaves + rise + 0.018, 0), Vector3(0.080, 0.040, 0.10), ZINC, 0.008)
			box(Vector3(x - 0.15 + i * 0.14, eaves + rise + 0.042, 0), Vector3(0.095, 0.010, 0.13), DECK)


## One leaf of the gate, hung from its middle.
func _leaf() -> void:
	box(Y * 0.140, Vector3(0.014, 0.270, GATE), STEEL)
	for i in 4:
		box(Vector3(0.009, 0.140, (i - 1.5) * 0.066), Vector3(0.008, 0.262, 0.010), DECK)
	box(Vector3(0.009, 0.195, 0), Vector3(0.007, 0.036, GATE - 0.03), GLASS)
	box(Vector3(0.009, 0.035, 0), Vector3(0.007, 0.030, GATE - 0.01), SAFETY)


func _tower() -> void:
	var top: float = HEIGHT[rank - 1]
	var at := TOWER
	# Operations room at the foot.
	box(at + Vector3(0.02, 0.20, 0), Vector3(0.30, 0.17, 0.25), WALL, 0.006)
	box(at + Vector3(0.02, 0.290, 0), Vector3(0.32, 0.020, 0.27), accent, 0.006)
	kit_window(at + Vector3(0.03, 0.215, 0.129), 0.18, 0.06, 3, Z, WHITE_LIGHT.darkened(0.2))
	kit_door(at + Vector3(0.174, GROUND, 0.02), X)
	# Shaft and a cab that widens upward, glazed all round.
	box(at + Y * (top * 0.5 + 0.03), Vector3(0.130, top - 0.20, 0.130), PRECAST, 0.022)
	box(at + Vector3(0.067, top * 0.52, 0), Vector3(0.008, top * 0.42, 0.046), accent)
	lathe(at + Y * (top - 0.165), [Vector2(0.085, 0), Vector2(0.145, 0.035), Vector2(0.150, 0.045)], [PRECAST], 8)
	lathe(at + Y * (top - 0.120), [Vector2(0.122, 0), Vector2(0.148, 0.092)], [GLASS], 8)
	for i in 8:
		var out := Basis(Y, (i + 0.5) * TAU / 8).x
		bar(at + out * 0.123 + Y * (top - 0.120), at + out * 0.150 + Y * (top - 0.028), 0.012, WHITE)
		if i % 3 != 2:
			var face := Basis(Y, i * TAU / 8).x
			box(at + face * 0.123 + Y * (top - 0.085), Vector3(0.006, 0.042, 0.062), lens(Color("8fc4cc").darkened(0.15)), 0, Basis(Y, i * TAU / 8) * Basis(Z, -0.27))
	lathe(at + Y * (top - 0.028), [Vector2(0.172, 0), Vector2(0.172, 0.022), Vector2(0.120, 0.036)], [accent, trim], 8)
	drum(at + Y * (top + 0.022), 0.028, 0.032, SOOT, 8)
	aerial(at + Vector3(-0.085, top + 0.005, -0.06), 0.20)
	if rank == 3:
		lathe(at + Vector3(0.02, 0.300, -0.075), [Vector2(0.050, 0), Vector2(0.074, 0.035), Vector2(0.070, 0.085), Vector2(0.040, 0.122), Vector2(0.006, 0.130)], [DECK, WHITE, WHITE, WHITE], 12)


## A green and a white lamp, back to back on a turning head.
func _beacon() -> void:
	box(Vector3.ZERO, Vector3(0.050, 0.036, 0.040), SOOT, 0.006)
	box(X * 0.029, Vector3(0.012, 0.030, 0.034), lens(WHITE_LIGHT))
	box(X * -0.029, Vector3(0.012, 0.030, 0.034), lens(Color("54e07a")))


## Fuel and bombs, at the near corner where the tugs load.
func _depot() -> void:
	for i in rank:
		var tank := Vector3(-0.925, GROUND + 0.085, 0.60 + i * 0.145)
		tube(tank - X * 0.115, tank + X * 0.115, 0.058, WHITE, 12)
		tube(tank - X * 0.030, tank + X * 0.030, 0.0595, accent, 12)
		for s: float in [-1.0, 1.0]:
			box(tank + Vector3(s * 0.075, -0.058, 0), Vector3(0.024, 0.060, 0.090), DECK)
			tube(tank + X * (s * 0.115), tank + X * (s * 0.130), 0.058, WHITE, 12, 0.036)
	# Racks of bombs behind the tower's side as well.
	for side: float in [1.0, -1.0]:
		var rack := Vector3(-0.745, GROUND, side * 0.935)
		box(rack + Y * 0.012, Vector3(0.20, 0.016, 0.075), DECK)
		for row in 2:
			for i in 4 - row:
				_bomb(rack + Vector3((i - (3 - row) * 0.5) * 0.046, 0.040 + row * 0.036, 0), Basis(Y, PI * 0.5))


func _bomb(at: Vector3, axis: Basis) -> void:
	tube(at - axis.x * 0.040, at + axis.x * 0.020, 0.019, Color("66704c", 0.98), 8)
	tube(at + axis.x * 0.020, at + axis.x * 0.048, 0.019, ORANGE, 8, 0.003)


func _fittings() -> void:
	# Pole for the windsock.
	tube(SOCK + Y * GROUND, SOCK + Y * 0.515, 0.010, WHITE, 6)
	drum(SOCK + Y * (GROUND + 0.006), 0.040, 0.012, PRECAST, 10)
	if rank == 1:
		return
	# Floodlights between the rows from level two.
	for i in rank - 1:
		for s: float in [-1.0, 1.0]:
			# The near ones stand outside the road, so they never cross a wing.
			var foot := Vector3(0.04 + i * 0.52, GROUND, 0.962 if s > 0 else -0.765)
			tube(foot, foot + Y * 0.34, 0.009, ZINC, 6)
			box(foot + Vector3(0, 0.345, 0), Vector3(0.080, 0.030, 0.024), SOOT, 0, Basis(X, s * 0.5))
			box(foot + Vector3(0, 0.338, -s * 0.014), Vector3(0.070, 0.022, 0.008), lens(WHITE_LIGHT), 0, Basis(X, s * 0.5))


# Crew ----------------------------------------------------------------------------------

## The lamps of a pad, red above and green below. Turned over, they say ready.
func _lamps() -> void:
	var green := READY if accent.b > accent.r else WHITE_LIGHT
	for spot in _rim():
		box(spot[0] + Y * 0.004, spot[1] * Vector3(1, 0.7, 1), lens(Color("ff3b22")))
		box(spot[0] - Y * 0.004, spot[1] * Vector3(1, 0.7, 1), lens(green))


## An electric tug with its driver, and two bombs on a dolly. It drives along +X.
func _tug() -> void:
	box(Vector3(0.060, 0.030, 0), Vector3(0.100, 0.030, 0.066), SAFETY)
	box(Vector3(0.088, 0.053, 0), Vector3(0.040, 0.020, 0.060), SAFETY.darkened(0.15))
	box(Vector3(0.110, 0.034, 0), Vector3(0.006, 0.012, 0.050), lens(WHITE_LIGHT))
	box(Vector3(0.040, 0.082, 0), Vector3(0.026, 0.050, 0.038), VEST)
	box(Vector3(0.042, 0.118, 0), Vector3(0.024, 0.024, 0.024), ORANGE)
	box(Vector3(-0.070, 0.030, 0), Vector3(0.115, 0.010, 0.064), DECK)
	bar(Vector3(0.010, 0.026, 0), Vector3(-0.014, 0.026, 0), 0.008, SOOT)
	for x: float in [0.085, 0.030, -0.035, -0.105]:
		for s: float in [-1.0, 1.0]:
			box(Vector3(x, 0.014, s * 0.032), Vector3(0.026, 0.026, 0.010), RUBBER)
	for s: float in [-1.0, 1.0]:
		_bomb(Vector3(-0.072, 0.054, s * 0.020), Basis.IDENTITY)


func _sock() -> void:
	var at := Vector3.ZERO
	for i in 5:
		var next := at + Vector3(0.046, -0.003 * i, 0)
		tube(at, next, 0.034 - i * 0.004, kit_coat(ORANGE, FINISH_MATTE) if i % 2 == 0 else MARK, 8, 0.030 - i * 0.004)
		at = next


## Mechanics at the edges of the field, out of every wing's way.
func _folk() -> void:
	for row in [[Vector3(-0.47, 0, 0.36), 1.2], [Vector3(-0.47, 0, -0.33), 2.0], [Vector3(-0.66, 0, 0.56), 0.3], [Vector3(-0.60, 0, -0.93), -0.4], [Vector3(0.56, 0, -0.80), 2.9]]:
		var at: Vector3 = row[0] + Y * (GROUND + 0.006)
		var turn := Basis(Y, row[1])
		box(at + Y * 0.030, Vector3(0.032, 0.060, 0.024), OVERALL, 0, turn)
		box(at + Y * 0.084, Vector3(0.050, 0.056, 0.034), VEST, 0, turn)
		box(at + Y * 0.128, Vector3(0.030, 0.030, 0.030), SKIN, 0, turn)
		box(at + Y * 0.143, Vector3(0.036, 0.016, 0.038), accent, 0, turn)
