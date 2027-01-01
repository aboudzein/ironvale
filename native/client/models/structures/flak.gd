extends "res://client/models/defense.gd"
## Flak Battery. Two long pale barrels with black mouths stand steeply over a low, plain
## ring, like those of the Flak Track. Guns against the ground are dark and level, so
## the pair against the sky is what one knows it by. A gunner sits behind the breeches
## and belts run in from both sides. In front stands the sign of all air defense.
##
## Level two takes larger drums and fires faster, level three longer barrels.

const Emblem = preload("res://client/models/emblem.gd")
## The sign it carries, so that a test can hold it against what it shoots at.
const SIGN := &"aircraft"
const HEIGHT := [0.86, 0.86, 1.00]
## Radius of the soiled ground around it, in metres.
const CONTACT := 0.62
const LOOSE := ["Gunner"]
const OLIVE := Color("5f6a48", 0.98)
const GUNMETAL := Color("3b4144", 0.98)
const ROUND := Color("c9983f", 0.93)
## Left alone by the Union, which would paint anything whiter.
const BORE := Color("dcd3b4", 0.93)
const TIP := Color("d8722c", 0.93)
const BLACKED := Color("23282d")
const SKIN := Color("c8977a", 0.93)
const SUIT := Color("6a6f58", 0.93)
## The bore is +X, as for every turret. Trunnions sit above the turntable here.
const MOUNT := 0.130
const PIVOT := Vector3(-0.045, 0.200, 0)
const GAUGE := 0.080
const LENGTH := [0.62, 0.62, 0.78]
const REST := 1.02
const PARTS: Array[StringName] = [&"Cradle", &"Barrel0", &"Barrel1", &"Belt0", &"Belt1", &"Gunner"]
## Where the sign stands: the side that faces the player, whatever the gun does.
const FRONT := 0.47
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
	return [Vector3(0.40, 0.16, 0.10), Vector3(-0.40, 0.16, 0.06), Vector3(0.0, 0.30, 0.0)]


# Emplacement ---------------------------------------------------------------------------

## A shallow pit with a plain floor. Nothing in it competes with the gun.
func _ring() -> void:
	drum(Y * 0.026, 0.585, 0.086, FOOTING, 16, 0.572)
	drum(Y * 0.078, 0.548, 0.026, BUNKER, 16, 0.540)
	drum(Y * 0.094, 0.420, 0.012, kit_coat(Color("6b6960"), FINISH_CONCRETE), 24)
	drum(Y * 0.104, 0.270, 0.024, paint, 24)
	drum(Y * 0.116, 0.238, 0.020, DARK, 24)
	# One even course of sandbags, open in front where the sign stands.
	for i in 13:
		var turn := Basis(Y, FRONT + 0.62 + (i + 0.5) * (TAU - 1.24) / 13.0)
		box(turn.z * 0.482 + Y * 0.122, Vector3(0.196, 0.066, 0.092), SANDBAG.darkened(0.05 * (i % 2)), 0.020, turn)
	# Ammunition waits at the back, where the gunner can reach it.
	for i in 1 if rank == 1 else 3:
		var turn := Basis(Y, FRONT + PI + [0.0, 0.46, -0.46][i])
		box(turn.z * 0.372 + Y * 0.128, Vector3(0.130, 0.060, 0.076), OLIVE, 0.008, turn)
		box(turn.z * 0.372 + Y * 0.161, Vector3(0.134, 0.010, 0.080), OLIVE.darkened(0.2), 0, turn)
	var turn := Basis(Y, FRONT)
	Emblem.aircraft(self, Emblem.board(self, turn.z * 0.610 + Y * 0.028, 0.400, 0.380, paint, turn), 0.172)


# Gun -------------------------------------------------------------------------------------

## Turntable, two raking arms and a drum of ammunition outside each.
func _mount() -> void:
	drum(Y * 0.010, 0.200, 0.022, DECK, 18)
	box(Vector3(-0.050, 0.028, 0), Vector3(0.300, 0.016, 0.190), paint, 0.010)
	for s: float in [-1.0, 1.0]:
		var side := s * 0.140
		bar(Vector3(0.060, 0.030, side), PIVOT + Z * side, 0.046, paint, 0.022)
		bar(Vector3(-0.150, 0.030, side), PIVOT + Z * side, 0.046, paint, 0.022)
		tube(PIVOT + Z * (s * 0.124), PIVOT + Z * (s * 0.160), 0.032, STEEL, 10)
		# Drums lie on their sides, so their size shows from every angle.
		var r := 0.052 if rank == 1 else 0.082
		var hub := Vector3(-0.075, 0.190 - r * 0.5, s * 0.200)
		tube(hub - Z * (s * 0.036), hub + Z * (s * 0.036), r, ROUND, 16)
		tube(hub + Z * (s * 0.036), hub + Z * (s * 0.042), r * 0.78, BLACKED, 16)
		tube(hub + Z * (s * 0.042), hub + Z * (s * 0.046), r * 0.34, ROUND, 8)
	# Seat on an arm behind the breeches, with a rest.
	bar(Vector3(-0.180, 0.028, 0), Vector3(-0.262, 0.080, 0), 0.030, DECK)
	box(Vector3(-0.275, 0.094, 0), Vector3(0.080, 0.016, 0.094), DARK, 0.006)
	box(Vector3(-0.322, 0.142, 0), Vector3(0.014, 0.088, 0.094), DARK, 0.006, Basis(Z, 0.18))


## Breeches, sleeves, the shields and the ring sight. Everything here tilts with the
## barrels, and the shields say which way is forward.
func _cradle() -> void:
	box(Vector3(-0.040, 0, 0), Vector3(0.200, 0.088, 0.220), GUNMETAL, 0.014)
	box(Vector3(-0.030, 0.050, 0), Vector3(0.150, 0.014, 0.170), paint, 0.008)
	for s: float in [-1.0, 1.0]:
		tube(Vector3(0.050, 0, s * GAUGE), Vector3(0.170, 0, s * GAUGE), 0.044, paint, 12, 0.038)
		tube(Vector3(-0.138, 0, s * GAUGE), Vector3(-0.176, 0, s * GAUGE), 0.028, BLACKED, 8)
		box(Vector3(0.100, 0.010, s * 0.172), Vector3(0.014, 0.170, 0.110), paint, 0.005)
		box(Vector3(0.108, 0.010, s * 0.172), Vector3(0.006, 0.040, 0.110), trim)
	var eye := Vector3(0.030, 0.132, 0)
	bar(Vector3(0.020, 0.054, 0), Vector3(0.028, 0.090, 0), 0.009, BLACKED)
	for i in 10:
		bar(eye + Basis(X, i * TAU / 10).y * 0.044, eye + Basis(X, (i + 1) * TAU / 10).y * 0.044, 0.008, BLACKED)
	bar(eye - Z * 0.044, eye + Z * 0.044, 0.005, BLACKED)
	bar(eye - Y * 0.044, eye + Y * 0.044, 0.005, BLACKED)


## One long plain barrel, pale up to its wide black mouth.
func _barrel() -> void:
	var long: float = LENGTH[rank - 1]
	tube(X * 0.060, X * (long - 0.090), 0.0290, BORE, 12, 0.0220)
	tube(X * 0.250, X * 0.285, 0.0330, paint, 12)
	if rank > 2:
		tube(X * 0.430, X * 0.465, 0.0310, paint, 12)
	tube(X * (long - 0.090), X * long, 0.0270, BLACKED, 12, 0.0480)
	tube(X * long, X * (long + 0.002), 0.0340, BLACK, 10)


## Shells on their way from a drum into the breech, over a curved chute.
func _belt(s: float) -> void:
	var from := Vector3(-0.060, 0.228, s * 0.196)
	for i in 4:
		var u := i / 3.0
		var at := from + Vector3(0, 0.016 + 0.026 * sin(u * PI * 0.8), -s * 0.084 * u)
		tube(at - X * 0.036, at + X * 0.016, 0.0125, ROUND, 6)
		tube(at + X * 0.016, at + X * 0.046, 0.0125, TIP, 6, 0.004)


func _gunner() -> void:
	var seat := Vector3(-0.275, 0.103, 0)
	box(seat + Vector3(0.010, 0.060, 0), Vector3(0.048, 0.104, 0.076), SUIT, 0.010, Basis(Z, 0.10))
	box(seat + Vector3(0.006, 0.141, 0), Vector3(0.040, 0.044, 0.040), SKIN)
	lathe(seat + Vector3(0.004, 0.150, 0), [Vector2(0.032, 0), Vector2(0.031, 0.014), Vector2(0.018, 0.028)], [paint], 8)
	for s: float in [-1.0, 1.0]:
		bar(seat + Vector3(0.016, 0.094, s * 0.044), seat + Vector3(0.094, 0.100, s * 0.052), 0.021, SUIT)
		bar(seat + Vector3(0.014, 0.014, s * 0.024), seat + Vector3(0.080, 0.004, s * 0.034), 0.027, SUIT.darkened(0.2))
