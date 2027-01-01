extends "res://client/models/defense.gd"
## Skyguard Battery. Wide launch tubes stand almost upright in a tilting frame, like
## organ pipes, under a large dish on a mast that sweeps the sky while there is power. A
## spent tube sinks back with an open mouth, so the shots left can be counted. After
## the last one the empty tubes go down, the locker behind them opens and a fresh pod
## swings up over the back. In front stands the sign of all air defense.
##
## Four, six and eight tubes. Missiles lie level and the Rocket Rack is a closed box,
## and neither has a dish, so those two things tell this one apart.

const Emblem = preload("res://client/models/emblem.gd")
## The sign it carries, so that a test can hold it against what it shoots at.
const SIGN := &"aircraft"
const HEIGHT := [1.08, 1.08, 1.08]
## Radius of the soiled ground around it, in metres.
const CONTACT := 0.64
## The Union's flag flies on the other side, clear of the dish.
const MAST := [Vector3(0.475, 0.098, -0.475), 0.60, Vector2(0.34, 0.20)]
const LOOSE := ["Tube*", "Pod"]
const COUNT := [4, 6, 8]
const CASE := Color("b0a987", 0.93)
const BAND := Color("555a4b", 0.97)
const NOSE := Color("dba230", 0.93)
const INSIDE := Color("23282d")
## The bore is +X, as for every turret.
const MOUNT := 0.150
const HINGE := Vector3(0.090, 0.150, 0)
const REST := 1.34
const LONG := 0.460
const WIDE := 0.056
const PITCH := 0.126
## How far a spent tube sinks, and how far it goes when the pod is changed.
const SPENT := 0.110
const GONE := 0.560
## Middle of the locker behind the frame, at the height of its lids.
const LID := Vector3(-0.168, 0.276, 0)
## Where the sign stands: the side that faces the player, whatever the gun does.
const FRONT := 0.47
## The middle of the arc the dish sweeps, which shows the player its bowl.
const FACING := -1.1
## The mast stands in the far corner, where no tube can hide the dish.
const DISH := Vector3(-0.440, 0.770, -0.440)
## Dull enough in tone for the Union to leave it pale.
const PEARL := Color("e2dcc4", 0.93)


static func parts(level: int, team: Color) -> Array:
	var list := []
	var tubes: int = COUNT[level - 1]
	var names := ["Body", "Turret", "Frame", "Pod", "Lid0", "Lid1", "Dish"]
	for label: String in names:
		var piece := new(team, level)
		var at := Vector3.ZERO
		match label:
			"Body": piece._pad()
			"Turret":
				piece._deck()
				at.y = MOUNT
			"Frame": piece._frame()
			"Pod":
				for i in tubes:
					piece._tube(slot(i, tubes))
			"Lid0": piece._lid(-1.0)
			"Lid1": piece._lid(1.0)
			"Dish": piece._dish()
		list.append({"name": label, "mesh": piece.finish(), "pos": at, "yaw": 0.0})
	var single := new(team, level)
	single._tube(Vector3.ZERO)
	var mesh := single.finish()
	for i in tubes:
		list.append({"name": "Tube%d" % i, "mesh": mesh, "pos": Vector3.ZERO, "yaw": 0.0})
	return list


## Place of a tube in the frame, across its bore. Two rows, filled from the front.
static func slot(index: int, tubes: int) -> Vector3:
	@warning_ignore("integer_division")
	var columns := tubes / 2
	@warning_ignore("integer_division")
	var row := index / columns
	return Vector3(0, (row - 0.5) * PITCH, ((index % columns) - (columns - 1) * 0.5) * PITCH)


class Rig:
	var turret: Node3D
	var frame: Node3D
	var pod: Node3D
	var dish: Node3D
	var lids: Array[Node3D] = []
	var tubes: Array[Node3D] = []
	var slots: Array[Vector3] = []

	func _init(model: Node3D) -> void:
		turret = model.get_node("Turret")
		frame = model.get_node("Frame")
		pod = model.get_node("Pod")
		dish = model.get_node("Dish")
		for label in ["Lid0", "Lid1"]:
			lids.append(model.get_node(label))
		while model.has_node("Tube%d" % tubes.size()):
			tubes.append(model.get_node("Tube%d" % tubes.size()))


## `rounds` is how many tubes are still loaded, all of them without it. `reload` runs
## from 0 to 1 while there are none. `pitch` is how high the frame aims, in radians.
static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	if not model.has_meta(&"rig"):
		var fresh := Rig.new(model)
		for i in fresh.tubes.size():
			fresh.slots.append(slot(i, fresh.tubes.size()))
		model.set_meta(&"rig", fresh)
	var rig: Rig = model.get_meta(&"rig")
	var rounds: int = state.get("rounds", rig.tubes.size())
	var age: float = state.get("shot_age", 100.0)
	var change: float = clampf(state.get("reload", 0.0), 0.0, 1.0) if rounds <= 0 else 0.0
	var base := rig.turret.transform
	var tilt := Basis(Vector3.BACK, lerpf(clampf(state.get("pitch", REST), 0.6, 1.45), REST, smoothstep(0.0, 0.1, change)))
	rig.frame.transform = base * Transform3D(tilt, HINGE)
	var drop := smoothstep(0.02, 0.22, change)
	for i in rig.tubes.size():
		var node := rig.tubes[i]
		node.visible = drop < 1.0
		var back := 0.0
		if i >= rounds:
			back = SPENT * (smoothstep(0.0, 0.5, age) if i == rounds else 1.0)
			back = lerpf(back, GONE, drop)
		var at := HINGE + tilt * (rig.slots[i] - Vector3(back, 0, 0))
		# The far end of every tube is an open mouth. Turned around, it is a spent one.
		if i >= rounds:
			node.transform = base * Transform3D(tilt * Basis(Vector3.UP, PI), at + tilt * Vector3(LONG, 0, 0))
		else:
			node.transform = base * Transform3D(tilt, at)
	# The pod lies on its back in the locker and comes up over the hinge.
	var swing := smoothstep(0.34, 0.86, change)
	rig.pod.visible = change > 0.18
	rig.pod.transform = base * Transform3D(Basis(Vector3.BACK, lerpf(PI, REST, swing)), HINGE + Vector3(0.090 * (1.0 - swing), 0, 0))
	var open := smoothstep(0.18, 0.34, change) * (1.0 - smoothstep(0.84, 0.98, change))
	for i in 2:
		var s := i * 2.0 - 1.0
		rig.lids[i].transform = base * Transform3D(Basis(Vector3.RIGHT, s * 1.9 * open), Vector3(0, LID.y, s * half(rig.tubes.size())))
	rig.dish.transform = Transform3D(Basis(Vector3.UP, FACING + (1.05 * sin(time * 0.9) if state.get("working", false) else 0.0)), DISH)


static func vents(_level: int) -> Array:
	return []


static func fires(_level: int) -> Array[Vector3]:
	return [Vector3(0.30, 0.18, 0.10), Vector3(-0.20, 0.42, 0.06), Vector3(0.14, 0.60, 0.0)]


## Half the width of the locker behind the frame.
static func half(tubes: int) -> float:
	return tubes * 0.25 * PITCH + 0.016


# Ground ----------------------------------------------------------------------------------

## A square pad. Every other gun stands on a round one.
func _pad() -> void:
	box(Y * 0.030, Vector3(1.140, 0.070, 1.140), FOOTING, 0.120)
	box(Y * 0.078, Vector3(1.060, 0.040, 1.060), BUNKER, 0.110)
	drum(Y * 0.106, 0.462, 0.022, paint, 28)
	drum(Y * 0.126, 0.446, 0.026, DARK, 28)
	# The mast: a stout foot, a tapering pipe and two stays.
	var foot := Vector3(DISH.x, 0, DISH.z)
	box(foot + Y * 0.125, Vector3(0.150, 0.070, 0.150), paint, 0.020)
	tube(foot + Y * 0.150, DISH - Y * 0.030, 0.036, PEARL, 10, 0.026)
	for y: float in [0.28, 0.50]:
		tube(foot + Y * y, foot + Y * (y + 0.060), 0.040, paint, 10)
	drum(DISH - Y * 0.030, 0.046, 0.030, DARK, 12)
	bar(foot + Vector3(0.220, 0.100, 0.0), foot + Y * 0.38, 0.014, DARK)
	bar(foot + Vector3(0.0, 0.100, 0.220), foot + Y * 0.38, 0.014, DARK)
	for s: float in [-1.0, 1.0]:
		var at := Vector3(0.500, 0.104, s * 0.440)
		drum(at, 0.026, 0.024, paint, 8)
		drum(at + Y * 0.018, 0.016, 0.016, lens(WHITE_LIGHT), 8)
	var turn := Basis(Y, FRONT)
	Emblem.aircraft(self, Emblem.board(self, turn.z * 0.665 + Y * 0.106, 0.370, 0.345, paint, turn, 0.86), 0.157)


# Launcher --------------------------------------------------------------------------------

func _deck() -> void:
	var side := half(COUNT[rank - 1])
	drum(Y * 0.010, 0.430, 0.028, DECK, 28)
	# Yoke in the owner's color, with the trunnions the frame tilts on.
	for s: float in [-1.0, 1.0]:
		var z := s * (side + 0.026)
		box(Vector3(0.095, 0.110, z), Vector3(0.190, 0.190, 0.030), paint, 0.030)
		box(Vector3(0.095, 0.040, z), Vector3(0.250, 0.030, 0.040), trim, 0.008)
		tube(HINGE + Z * (z - s * 0.01), HINGE + Z * (z + s * 0.032), 0.034, STEEL, 12)
		# Rams that hold the frame up.
		tube(Vector3(0.350, 0.030, s * side * 0.60), Vector3(0.300, 0.160, s * side * 0.60), 0.022, DARK, 8)
		tube(Vector3(0.300, 0.160, s * side * 0.60), Vector3(0.250, 0.290, s * side * 0.60), 0.013, ALLOY, 8)
	# Locker for the fresh pod.
	var floor_ := Vector3(LID.x, 0.034, 0)
	box(floor_, Vector3(0.340, 0.016, side * 2.0), INSIDE)
	for s: float in [-1.0, 1.0]:
		box(Vector3(LID.x, 0.150, s * side), Vector3(0.345, 0.240, 0.014), paint, 0.004)
		box(Vector3(LID.x, 0.066, s * (side + 0.008)), Vector3(0.335, 0.022, 0.006), NOSE)
	box(Vector3(LID.x - 0.172, 0.150, 0), Vector3(0.014, 0.240, side * 2.0), trim, 0.004)


## Collars around all tubes at once, and a spine under them.
func _frame() -> void:
	var tubes: int = COUNT[rank - 1]
	var wide := tubes * 0.5 * PITCH + 0.022
	var deep := 2.0 * PITCH + 0.022
	for x: float in [0.075, 0.285]:
		for s: float in [-1.0, 1.0]:
			box(Vector3(x, s * deep * 0.5, 0), Vector3(0.050, 0.016, wide + 0.016), paint, 0.004)
			box(Vector3(x, 0, s * wide * 0.5), Vector3(0.050, deep, 0.016), paint, 0.004)
		box(Vector3(x, 0, 0), Vector3(0.040, 0.010, wide), DARK)
	for s: float in [-1.0, 1.0]:
		box(Vector3(0.180, -deep * 0.5 - 0.012, s * wide * 0.32), Vector3(0.330, 0.028, 0.028), trim, 0.006)


## One tube along +X from its foot: a loaded mouth with a pointed cap in front, and an
## open black one at the other end.
func _tube(at: Vector3) -> void:
	tube(at, at + X * LONG, WIDE, CASE, 14)
	for x: float in [0.0, LONG - 0.030]:
		tube(at + X * (x - 0.001), at + X * (x + 0.031), WIDE * 1.07, BAND, 14)
	tube(at + X * 0.180, at + X * 0.204, WIDE * 1.03, paint, 14)
	tube(at + X * (LONG + 0.001), at + X * (LONG + 0.046), WIDE * 0.84, NOSE, 12, 0.012)
	tube(at - X * 0.003, at, WIDE * 0.86, BLACK, 12)


## Hinged on the locker's side wall.
func _lid(s: float) -> void:
	var side := half(COUNT[rank - 1])
	box(Vector3(LID.x, 0.004, -s * side * 0.5), Vector3(0.352, 0.014, side - 0.003), paint, 0.004)
	box(Vector3(LID.x, 0.013, -s * side * 0.5), Vector3(0.200, 0.006, side * 0.55), trim, 0.002)
	box(Vector3(LID.x, 0.016, -s * side * 0.88), Vector3(0.060, 0.010, 0.012), STEEL)


## A wide shallow bowl on a yoke, with its feed on three legs. It looks a little up.
func _dish() -> void:
	var bowl := Transform3D(Basis(Z, 0.34), Y * 0.110)
	drum(Y * 0.006, 0.044, 0.036, paint, 12)
	box(Vector3(-0.030, 0.062, 0), Vector3(0.060, 0.110, 0.060), DARK, 0.010)
	tube(bowl * (X * -0.010), bowl * (X * 0.052), 0.050, PEARL.darkened(0.25), 20, 0.224)
	tube(bowl * (X * 0.052), bowl * (X * 0.064), 0.230, paint, 20)
	# The inside, in three steps toward the middle.
	tube(bowl * (X * 0.064), bowl * (X * 0.0655), 0.208, PEARL, 20)
	tube(bowl * (X * 0.0655), bowl * (X * 0.0670), 0.126, PEARL.darkened(0.16), 20)
	tube(bowl * (X * 0.0670), bowl * (X * 0.0685), 0.052, PEARL.darkened(0.34), 14)
	for i in 3:
		bar(bowl * (Basis(X, i * TAU / 3) * Vector3(0.060, 0.180, 0)), bowl * (X * 0.190), 0.009, DARK)
	tube(bowl * (X * 0.160), bowl * (X * 0.215), 0.028, NOSE, 10)
