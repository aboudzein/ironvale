extends "res://client/models/defense.gd"
## Skyguard Battery. Wide launch tubes stand steeply in a tilting frame, like organ
## pipes, next to a small dish that follows what flies. A spent tube sinks back with
## an open mouth, so the shots left can be counted. After the last one the empty tubes
## go down, the locker behind them opens and a fresh pod swings up over the back.
##
## Four, six and eight tubes. Missiles lie almost level on open rails and the Rocket
## Rack is a closed box, so the steep tubes are what tells this one apart.

const HEIGHT := [0.80, 0.80, 0.80]
## Radius of the soiled ground around it, in metres.
const CONTACT := 0.64
const LOOSE := ["Tube*", "Pod"]
const COUNT := [4, 6, 8]
const CASE := Color("b0a987", 0.93)
const BAND := Color("555a4b", 0.97)
const NOSE := Color("dba230", 0.93)
const INSIDE := Color("23282d")
## The bore is +X, as for every turret.
const MOUNT := 0.150
const HINGE := Vector3(-0.060, 0.150, 0)
const REST := 1.08
const LONG := 0.460
const WIDE := 0.056
const PITCH := 0.126
## How far a spent tube sinks, and how far it goes when the pod is changed.
const SPENT := 0.110
const GONE := 0.560
## Middle of the locker behind the frame, at the height of its lids.
const LID := Vector3(-0.318, 0.276, 0)
const DISH := Vector3(0.190, 0.030, 0.395)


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
	var tilt := Basis(Vector3.BACK, lerpf(clampf(state.get("pitch", REST), 0.6, 1.35), REST, smoothstep(0.0, 0.1, change)))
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
	var look := 0.7 * sin(time * 0.8) + 0.25 * sin(time * 2.1) if state.get("working", false) else 0.0
	rig.dish.transform = base * Transform3D(Basis(Vector3.UP, look), DISH + Vector3(0, 0.150, 0))


static func vents(_level: int) -> Array:
	return []


static func fires(_level: int) -> Array[Vector3]:
	return [Vector3(0.30, 0.20, 0.10), Vector3(-0.30, 0.42, 0.06), Vector3(0.02, 0.62, 0.0)]


## Half the width of the locker behind the frame.
static func half(tubes: int) -> float:
	return tubes * 0.25 * PITCH + 0.016


# Ground ----------------------------------------------------------------------------------

## A square pad. Every other gun stands on a round one.
func _pad() -> void:
	box(Y * 0.030, Vector3(1.140, 0.070, 1.140), FOOTING, 0.150)
	box(Y * 0.078, Vector3(1.060, 0.040, 1.060), BUNKER, 0.140)
	drum(Y * 0.106, 0.515, 0.022, trim, 28)
	drum(Y * 0.126, 0.500, 0.026, STEEL, 28)
	for i in 4:
		var turn := Basis(Y, i * PI * 0.5 + PI * 0.25)
		var at := turn.x * 0.620
		box(at + Y * 0.112, Vector3(0.080, 0.050, 0.150), paint, 0.010, turn)
		box(at + Y * 0.140, Vector3(0.086, 0.010, 0.156), trim, 0, turn)
		drum(at + Y * 0.152, 0.016, 0.018, lens(WHITE_LIGHT), 8)


# Launcher --------------------------------------------------------------------------------

func _deck() -> void:
	var side := half(COUNT[rank - 1])
	drum(Y * 0.010, 0.490, 0.028, DECK, 28)
	drum(Y * 0.026, 0.455, 0.008, DARK, 28)
	# Yoke in the owner's color, with the trunnions the frame tilts on.
	for s: float in [-1.0, 1.0]:
		var z := s * (side + 0.026)
		box(Vector3(-0.045, 0.110, z), Vector3(0.190, 0.190, 0.036), paint, 0.030)
		box(Vector3(-0.045, 0.040, z), Vector3(0.290, 0.030, 0.050), trim, 0.008)
		tube(HINGE + Z * (z - s * 0.01), HINGE + Z * (z + s * 0.032), 0.034, STEEL, 12)
		# Rams that hold the frame up.
		tube(Vector3(0.220, 0.040, s * side * 0.72), Vector3(0.140, 0.165, s * side * 0.72), 0.022, DARK, 8)
		tube(Vector3(0.140, 0.165, s * side * 0.72), Vector3(0.085, 0.250, s * side * 0.72), 0.013, ALLOY, 8)
	# Locker for the fresh pod.
	var floor_ := Vector3(LID.x, 0.034, 0)
	box(floor_, Vector3(0.340, 0.016, side * 2.0), INSIDE)
	for s: float in [-1.0, 1.0]:
		box(Vector3(LID.x, 0.150, s * side), Vector3(0.345, 0.240, 0.014), paint, 0.004)
		box(Vector3(LID.x, 0.066, s * (side + 0.008)), Vector3(0.335, 0.022, 0.006), NOSE)
	box(Vector3(LID.x - 0.172, 0.150, 0), Vector3(0.014, 0.240, side * 2.0), trim, 0.004)
	# Foot of the tracking dish, and a cable to it.
	drum(DISH + Y * 0.018, 0.058, 0.036, trim, 12)
	tube(DISH + Y * 0.030, DISH + Y * 0.145, 0.018, STEEL, 8)
	box(Vector3(0.330, 0.062, 0.180), Vector3(0.090, 0.070, 0.110), DECK, 0.008)
	box(Vector3(0.330, 0.100, 0.180), Vector3(0.060, 0.006, 0.030), lens(TEAL))
	bar(Vector3(0.300, 0.036, 0.230), DISH + Vector3(0.050, 0.008, -0.040), 0.014, INSIDE)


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


## Faces the same way as the tubes and looks a little up.
func _dish() -> void:
	var up := Basis(Z, 0.55)
	box(Y * 0.004, Vector3(0.044, 0.040, 0.060), DARK, 0.006)
	tube(Y * 0.030, up * (X * 0.030) + Y * 0.040, 0.016, STEEL, 8)
	var centre := Y * 0.050
	tube(centre + up * (X * 0.014), centre + up * (X * 0.052), 0.036, paint, 16, 0.108)
	tube(centre + up * (X * 0.0521), centre + up * (X * 0.0540), 0.100, ALLOY, 16, 0.096)
	tube(centre + up * (X * 0.054), centre + up * (X * 0.112), 0.006, STEEL, 6)
	tube(centre + up * (X * 0.108), centre + up * (X * 0.126), 0.016, NOSE, 8)
