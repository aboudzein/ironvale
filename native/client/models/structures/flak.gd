extends "res://client/models/defense.gd"
## Flak Battery. Two long barrels side by side on an open mount, low in a wide ring
## of sandbags, with a gunner in the seat and belts that run in from both drums. It
## watches the sky: at rest the barrels stand high, and they come down together only
## as far as a target needs.
##
## Level two takes larger drums and fires faster, level three longer barrels.

const HEIGHT := [0.72, 0.72, 0.84]
## Radius of the soiled ground around it, in metres.
const CONTACT := 0.62
const LOOSE := ["Gunner"]
const SAFETY := Color("d9a02c", 0.93)
const ZINC := Color("8a949b")
const OLIVE := Color("5f6a48", 0.98)
const GUNMETAL := Color("3b4144", 0.98)
const ROUND := Color("c9983f", 0.93)
const BORE := Color("737c80", 0.98)
const TIP := Color("d8722c", 0.93)
const BLACKED := Color("23282d")
const SKIN := Color("c8977a", 0.93)
const SUIT := Color("6a6f58", 0.93)
## The bore is +X, as for every turret. Trunnions sit above the turntable here.
const MOUNT := 0.150
const PIVOT := Vector3(-0.050, 0.172, 0)
const GAUGE := 0.088
const LENGTH := [0.52, 0.52, 0.70]
const REST := 0.82
const PARTS: Array[StringName] = [&"Cradle", &"Barrel0", &"Barrel1", &"Belt0", &"Belt1", &"Gunner"]
## Shells lie this far apart on a belt.
const LINK := 0.030


static func parts(level: int, team: Color) -> Array:
	var list := []
	for label in ["Body", "Turret", "Cradle", "Barrel0", "Barrel1", "Belt0", "Belt1", "Gunner"]:
		var piece := new(team, level)
		var at := Vector3.ZERO
		match label:
			"Body": piece._ring()
			"Turret":
				piece._mount()
				at.y = MOUNT
			"Cradle": piece._cradle()
			"Barrel0", "Barrel1": piece._barrel()
			"Belt0": piece._belt(-1.0)
			"Belt1": piece._belt(1.0)
			"Gunner": piece._gunner()
		list.append({"name": label, "mesh": piece.finish(), "pos": at, "yaw": 0.0})
	return list


class Rig:
	var turret: Node3D
	var moving: Array[Node3D] = []

	func _init(model: Node3D) -> void:
		turret = model.get_node("Turret")
		for label in PARTS:
			moving.append(model.get_node(NodePath(label)))


## `pitch` is how high it aims, in radians. Without one it watches the sky. Whoever
## owns the field turns the mount, and everything on it follows from there.
static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	if not model.has_meta(&"rig"):
		model.set_meta(&"rig", Rig.new(model))
	var rig: Rig = model.get_meta(&"rig")
	var age: float = state.get("shot_age", 100.0)
	var slow := 0.05 * sin(time * 0.43) if state.get("working", false) and age > 3.0 else 0.0
	var pitch := clampf(state.get("pitch", REST) + slow, 0.05, 1.35)
	var base := rig.turret.transform
	var bore := Basis(Vector3.BACK, pitch)
	rig.moving[0].transform = base * Transform3D(bore, PIVOT)
	for i in 2:
		# One barrel after the other, several times for each burst.
		var beat := fposmod(age * 6.0 + i * 0.5, 1.0)
		var back := 0.045 * (1.0 - smoothstep(0.0, 0.7, beat)) if age < 0.45 else 0.0
		rig.moving[1 + i].transform = base * Transform3D(bore, PIVOT + bore * Vector3(-back, 0, (i * 2 - 1) * GAUGE))
		# A belt only ever moves by one shell, then it looks the same again.
		var run := fposmod(age * 9.0, 1.0) * LINK if age < 0.45 else 0.0
		rig.moving[3 + i].transform = base * Transform3D(Basis.IDENTITY, Vector3(0, run * 0.55, -(i * 2 - 1) * run * 0.83))
	rig.moving[5].transform = base


static func vents(_level: int) -> Array:
	return []


static func fires(_level: int) -> Array[Vector3]:
	return [Vector3(0.34, 0.20, 0.26), Vector3(-0.36, 0.20, 0.10), Vector3(0.0, 0.30, 0.0)]


# Emplacement ---------------------------------------------------------------------------

## A shallow pit with an open floor. Low, so that nothing stands in the barrels' way.
func _ring() -> void:
	drum(Y * 0.028, 0.585, 0.090, FOOTING, 14, 0.570)
	drum(Y * 0.080, 0.545, 0.030, BUNKER, 14, 0.535)
	drum(Y * 0.098, 0.400, 0.014, kit_coat(Color("5b5950"), FINISH_CONCRETE), 20)
	drum(Y * 0.112, 0.250, 0.030, trim, 20)
	drum(Y * 0.132, 0.222, 0.024, STEEL, 20)
	# Two courses of sandbags with a way in at the back.
	for course in 2:
		for i in 15:
			var angle := PI + 0.42 + (i + 0.5 * (course % 2)) * (TAU - 0.84) / 15.0
			var turn := Basis(Y, angle)
			box(turn.x * (0.478 - course * 0.012) + Y * (0.122 + course * 0.046), Vector3(0.080, 0.048, 0.168), SANDBAG.darkened(0.10 * ((i + course) % 3)), 0.016, turn)
	for i in 4:
		# The owner's color on four shields between the bags.
		var turn := Basis(Y, 0.55 + i * 1.33 - 0.66 * 2.0 + 0.45)
		box(turn.x * 0.545 + Y * 0.140, Vector3(0.020, 0.130, 0.200), paint, 0.006, turn * Basis(Z, 0.20))
		box(turn.x * 0.553 + Y * 0.186, Vector3(0.014, 0.018, 0.204), trim, 0, turn * Basis(Z, 0.20))
	# Ready boxes with their lids open, shells in rows. The faster gun needs more.
	for i in 2 if rank == 1 else 4:
		var turn := Basis(Y, [1.72, -1.72, 1.10, -1.10][i])
		var at := turn.x * 0.350 + Y * 0.140
		box(at, Vector3(0.090, 0.070, 0.170), OLIVE, 0, turn)
		box(at + turn * Vector3(0.050, 0.060, 0), Vector3(0.010, 0.080, 0.170), OLIVE.darkened(0.15), 0, turn * Basis(Z, -0.35))
		for k in 5:
			var foot := at + turn * Vector3(-0.010, 0.030, (k - 2) * 0.030)
			tube(foot, foot + Y * 0.040, 0.011, ROUND, 6, 0.004)
	# Spent cases lie where they fell.
	for i in 9:
		var turn := Basis(Y, 0.9 + i * 2.4)
		var at := turn.x * (0.285 + 0.011 * (i * 5 % 9)) + Y * 0.112
		tube(at - turn.z * 0.018, at + turn.z * 0.018, 0.007, ROUND, 5)


# Gun -------------------------------------------------------------------------------------

## Turntable, two tall cheeks and a drum of ammunition outside each.
func _mount() -> void:
	drum(Y * 0.010, 0.225, 0.024, DECK, 18)
	box(Vector3(-0.070, 0.032, 0), Vector3(0.380, 0.028, 0.290), DARK, 0.012)
	for s: float in [-1.0, 1.0]:
		var side := s * 0.158
		box(Vector3(-0.050, 0.104, side), Vector3(0.170, 0.150, 0.026), paint, 0.018)
		box(Vector3(-0.050, 0.178, side), Vector3(0.090, 0.060, 0.032), trim, 0.010)
		tube(PIVOT + Z * (s * 0.140), PIVOT + Z * (s * 0.184), 0.032, STEEL, 10)
		# Drums lie on their sides, so their size shows from every angle.
		var r := 0.072 if rank == 1 else 0.118
		var hub := Vector3(-0.050, 0.030 + r, s * 0.248)
		tube(hub - Z * (s * 0.052), hub + Z * (s * 0.052), r, OLIVE, 16)
		for face: float in [-1.0, 1.0]:
			tube(hub + Z * (face * 0.052), hub + Z * (face * 0.059), r * 1.05, ZINC, 16)
			tube(hub + Z * (face * 0.059), hub + Z * (face * 0.063), r * 0.42, paint, 8)
			for i in 4:
				var spoke := Basis(Z, i * PI * 0.5 + 0.4).x
				bar(hub + Z * (face * 0.060) + spoke * r * 0.42, hub + Z * (face * 0.060) + spoke * r * 0.95, 0.010, GUNMETAL)
		# A splinter shield on either side, open in the middle for the barrels.
		var turn := Basis(Y, -s * 0.30)
		box(Vector3(0.100, 0.120, s * 0.205), Vector3(0.016, 0.170, 0.110), paint, 0.006, turn * Basis(Z, 0.22))
		box(Vector3(0.081, 0.202, s * 0.205), Vector3(0.020, 0.014, 0.114), trim, 0, turn * Basis(Z, 0.22))
	# Seat on an arm behind the breeches, with a rest.
	bar(Vector3(-0.200, 0.032, 0), Vector3(-0.285, 0.080, 0), 0.032, DECK)
	box(Vector3(-0.305, 0.094, 0), Vector3(0.085, 0.018, 0.100), DARK, 0.006)
	box(Vector3(-0.356, 0.146, 0), Vector3(0.016, 0.095, 0.100), DARK, 0.006, Basis(Z, 0.18))


## Breeches, sleeves and the ring sight. Everything here tilts with the barrels.
func _cradle() -> void:
	box(Vector3(-0.060, 0, 0), Vector3(0.220, 0.104, 0.256), GUNMETAL, 0.016)
	box(Vector3(-0.050, 0.057, 0), Vector3(0.170, 0.016, 0.210), paint, 0.008)
	for s: float in [-1.0, 1.0]:
		tube(Vector3(0.040, 0, s * GAUGE), Vector3(0.175, 0, s * GAUGE), 0.050, paint, 12, 0.043)
		tube(Vector3(0.175, 0, s * GAUGE), Vector3(0.190, 0, s * GAUGE), 0.047, trim, 12)
		tube(Vector3(-0.168, 0, s * GAUGE), Vector3(-0.212, 0, s * GAUGE), 0.032, BLACKED, 8)
	box(Vector3(0.110, -0.044, 0), Vector3(0.120, 0.018, 0.200), DECK)
	# A spider's web of a sight, for leading what flies.
	bar(Vector3(0.000, 0.060, 0), Vector3(0.010, 0.112, 0), 0.010, BLACKED)
	var eye := Vector3(0.012, 0.158, 0)
	for ring in 2:
		var r := 0.054 - ring * 0.027
		for i in 8:
			bar(eye + Basis(X, i * TAU / 8).y * r, eye + Basis(X, (i + 1) * TAU / 8).y * r, 0.007, BLACKED)
	bar(eye - Z * 0.054, eye + Z * 0.054, 0.005, BLACKED)
	bar(eye - Y * 0.054, eye + Y * 0.054, 0.005, BLACKED)


## One long barrel with cooling rings and a flared muzzle.
func _barrel() -> void:
	var long: float = LENGTH[rank - 1]
	tube(X * 0.060, X * (long - 0.060), 0.0290, BORE, 10, 0.0230)
	for i in 4 if rank < 3 else 7:
		tube(X * (0.215 + i * 0.045), X * (0.231 + i * 0.045), 0.0380, GUNMETAL, 10)
	tube(X * (long - 0.118), X * (long - 0.092), 0.0320, SAFETY, 10)
	tube(X * (long - 0.080), X * long, 0.0300, BLACKED, 10, 0.0460)
	tube(X * long, X * (long + 0.002), 0.0300, BLACK, 8)


## Shells on their way from a drum into the breech, over a curved chute.
func _belt(s: float) -> void:
	var from := Vector3(-0.060, 0.190, s * 0.236)
	for i in 5:
		var u := i / 4.0
		var at := from + Vector3(0, 0.022 + 0.040 * sin(u * PI * 0.8), -s * 0.120 * u)
		tube(at - X * 0.044, at + X * 0.020, 0.0150, ROUND, 6)
		tube(at + X * 0.020, at + X * 0.058, 0.0150, TIP, 6, 0.004)


func _gunner() -> void:
	var seat := Vector3(-0.305, 0.103, 0)
	box(seat + Vector3(0.010, 0.066, 0), Vector3(0.052, 0.112, 0.082), SUIT, 0.010, Basis(Z, 0.10))
	box(seat + Vector3(0.006, 0.152, 0), Vector3(0.042, 0.046, 0.042), SKIN)
	lathe(seat + Vector3(0.004, 0.162, 0), [Vector2(0.033, 0), Vector2(0.032, 0.014), Vector2(0.018, 0.028)], [paint], 8)
	for s: float in [-1.0, 1.0]:
		bar(seat + Vector3(0.016, 0.100, s * 0.046), seat + Vector3(0.100, 0.082, s * 0.056), 0.022, SUIT)
		bar(seat + Vector3(0.014, 0.016, s * 0.026), seat + Vector3(0.082, 0.004, s * 0.036), 0.028, SUIT.darkened(0.2))
