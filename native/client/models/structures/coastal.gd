extends "res://client/models/defense.gd"
## Coastal Battery. A long low casemate like the back of a whale, turning on a ring of
## rails behind a breakwater of concrete tripods. Its barrel sleeps under two shutters.
## They slide apart, the barrel rises, fires far out to sea and sinks back. From level
## two a great concrete ear listens over the water for submarines, and level three has a
## second barrel beside the first and a tower with a long rangefinder.
##
## A Bunker is a ring of slits, a Cannon has its barrels out in the open and a mortar
## looks up from a pit. None of them lies down and closes its eyes.
##
##   state.open       0 shut, 1 with the barrel up. Raise it as soon as there is a target.
##                    Without it the barrel is up for a while after each shot
##   state.shot_age   seconds since the last shot

const Emblem = preload("res://client/models/emblem.gd")
## The sign it carries, so that a test can hold it against what it shoots at.
const SIGN := &"ship"
const HEIGHT := [0.52, 0.80, 1.04]
## Radius of the soiled ground around it, in metres.
const CONTACT := 0.68
## The Union's flag stands beside the ear, not in front of it.
const MAST := [Vector3(-0.590, 0.08, 0.130), 0.92, Vector2(0.38, 0.23)]
const LOOSE := ["Barrel*"]
const MOUNT := 0.128
## Where the barrels turn, in the frame of the turret, whose bore is +X.
const BREECH := Vector3(-0.250, 0.175, 0)
const LONG := 0.840
## Asleep, a barrel has drawn back and down, so that it clears the ear as it turns.
const DRAWN := Vector3(-0.100, -0.050, 0)
## Half the width of the slot it lies in.
const SLOT := 0.118
const SIDES := [[0.0], [0.0], [-0.062, 0.062]]
## How high a raised barrel points, in radians, and how long it stays up after a shot.
const RAISED := 0.42
const ASLEEP := -0.055
const HOLD := 5.6
const SINKS := 1.6
## Where the sign stands: the side that faces the player, whatever the gun does.
const FRONT := 0.47
## The ear stands at the back, beside the ring, and does not turn with the gun.
const EAR := Vector3(-0.440, 0.0, -0.440)
## And the rangefinder on the other side.
const TOWER := Vector3(0.465, 0.0, -0.465)
const SHELL := Color("9c978a", 0.96)
const SEAWORN := Color("7d8076", 0.96)
const BORE := Color("50585d", 0.98)
const DARKNESS := Color("15191c")
const WARNING := Color("d9a02c", 0.93)


static func parts(level: int, team: Color) -> Array:
	var body := new(team, level)
	body._ground()
	var house := new(team, level)
	house._casemate()
	var list := [{"name": "Body", "mesh": body.finish(), "pos": Vector3.ZERO, "yaw": 0.0},
		{"name": "Turret", "mesh": house.finish(), "pos": Vector3(0, MOUNT, 0), "yaw": 0.0}]
	for i in 2:
		var lid := new(team, level)
		lid._shutter(i * 2.0 - 1.0)
		list.append({"name": "Shutter%d" % i, "mesh": lid.finish(), "pos": Vector3.ZERO, "yaw": 0.0})
	var gun := new(team, level)
	gun._barrel()
	var mesh := gun.finish()
	for i in SIDES[level - 1].size():
		list.append({"name": "Barrel%d" % i, "mesh": mesh, "pos": Vector3.ZERO, "yaw": 0.0})
	return list


class Rig:
	var turret: Node3D
	var shutters: Array[Node3D] = []
	var barrels: Array[Node3D] = []

	func _init(model: Node3D) -> void:
		turret = model.get_node("Turret")
		for label in ["Shutter0", "Shutter1"]:
			shutters.append(model.get_node(label))
		while model.has_node("Barrel%d" % barrels.size()):
			barrels.append(model.get_node("Barrel%d" % barrels.size()))


static func animate(model: Node3D, _time: float, state: Dictionary) -> void:
	if not model.has_meta(&"rig"):
		model.set_meta(&"rig", Rig.new(model))
	var rig: Rig = model.get_meta(&"rig")
	var age: float = state.get("shot_age", 100.0)
	var open := clampf(maxf(state.get("open", 0.0), 1.0 - smoothstep(HOLD, HOLD + SINKS, age)), 0.0, 1.0)
	# First the shutters, then the barrel, and the other way round.
	var apart := smoothstep(0.0, 0.42, open)
	var rise := smoothstep(0.34, 1.0, open)
	var base := rig.turret.transform
	for i in 2:
		var s := i * 2.0 - 1.0
		rig.shutters[i].transform = base * Transform3D(Basis(Vector3.RIGHT, s * 0.24 * apart), Vector3(0, -0.020 * apart, s * 0.112 * apart))
	var lift := lerpf(ASLEEP, RAISED, rise)
	var axis := Basis(Vector3.BACK, lift)
	var sides: Array = SIDES[2 if rig.barrels.size() > 1 else 0]
	for i in rig.barrels.size():
		# One after the other: volley says which one it was.
		var kick := 0.0
		if age < 1.4 and (rig.barrels.size() == 1 or i == posmod(int(state.get("volley", 0)), 2)):
			kick = 0.130 * smoothstep(0.0, 0.05, age) * (1.0 - smoothstep(0.16, 1.4, age))
		rig.barrels[i].transform = base * Transform3D(axis, BREECH + DRAWN * (1.0 - rise) + Vector3(0, 0, sides[i]) - axis.x * kick)


## Shut, it lies still whatever the time is.
static func rests(state: Dictionary) -> bool:
	return state.get("open", 0.0) <= 0.0 and state.get("shot_age", 100.0) > HOLD + SINKS


## The mouth that fires shot number `volley`, in the frame of the turret.
static func muzzle(level: int, volley: int) -> Vector3:
	var sides: Array = SIDES[level - 1]
	return BREECH + Vector3(0, 0, sides[posmod(volley, sides.size())]) + Basis(Vector3.BACK, RAISED).x * LONG


static func vents(_level: int) -> Array:
	return []


static func fires(level: int) -> Array[Vector3]:
	var list: Array[Vector3] = [Vector3(0.30, 0.20, 0.22), Vector3(-0.28, 0.34, 0.06), Vector3(0.02, 0.36, -0.05)]
	if level > 1:
		list.append(EAR + Vector3(0.10, 0.10, 0.10))
	return list


# Ground ----------------------------------------------------------------------------------

func _ground() -> void:
	drum(Y * 0.026, 0.600, 0.086, FOOTING, 16, 0.586)
	drum(Y * 0.078, 0.566, 0.026, SEAWORN, 16, 0.558)
	drum(Y * 0.096, 0.500, 0.014, kit_coat(Color("62615a"), FINISH_CONCRETE), 24)
	# Two rails that the casemate rolls on.
	drum(Y * 0.104, 0.455, 0.012, STEEL, 32)
	drum(Y * 0.106, 0.437, 0.014, DARK, 32)
	drum(Y * 0.110, 0.215, 0.014, STEEL, 24)
	drum(Y * 0.112, 0.198, 0.014, DECK, 24)
	# Tripods of concrete, tumbled against the edge as on a breakwater.
	for i in 11:
		var turn := Basis(Y, FRONT + 0.62 + i * (TAU - 1.24) / 10.0)
		var at := turn.z * (0.605 - 0.018 * (i % 2)) + Y * (0.085 + 0.018 * (i * 3 % 4))
		if (rank > 1 and at.distance_to(EAR + Y * 0.1) < 0.30) or (rank > 2 and at.distance_to(TOWER + Y * 0.1) < 0.20):
			continue
		_tripod(at, Basis(Y, i * 1.9) * Basis(X, 0.5 + i * 0.7))
	if rank > 1:
		_ear()
	if rank > 2:
		_rangefinder()
	var front := Basis(Y, FRONT)
	Emblem.ship(self, Emblem.board(self, front.z * 0.690 + Y * 0.022, 0.440, 0.290, paint, front, 0.66).translated_local(Z * 0.022), 0.172)


func _tripod(at: Vector3, turn: Basis) -> void:
	# Four blunt arms, as from the middle of a pyramid to its corners.
	for way: Vector3 in [Vector3(0, 1, 0), Vector3(0.94, -0.33, 0), Vector3(-0.47, -0.33, 0.82), Vector3(-0.47, -0.33, -0.82)]:
		tube(at, at + turn * way * 0.092, 0.037, SHELL if way.y > 0 else SEAWORN, 7, 0.026)


## A sound mirror: a thick leaning wall of concrete, taller than the gun, hollowed out in
## the middle, with a microphone on a stalk where all sound meets. A dish on a mast would
## be radar. This only listens.
func _ear() -> void:
	var look := Basis(Y, -PI * 0.25 + 0.22 - 0.35)
	var lean := look * Basis(Z, 0.16)
	box(EAR + Y * 0.050, Vector3(0.300, 0.100, 0.560), SEAWORN, 0.040, look)
	var wall := Transform3D(lean, EAR + Y * 0.420)
	# Straight below, with shoulders cut off above, like a tombstone for submarines.
	box(wall * (Y * -0.120), Vector3(0.130, 0.440, 0.520), SHELL, 0.012, lean)
	box(wall * (Y * 0.160), Vector3(0.130, 0.130, 0.470), SHELL, 0.012, lean)
	box(wall * (Y * 0.255), Vector3(0.130, 0.080, 0.350), SHELL, 0.012, lean)
	for s: float in [-1.0, 1.0]:
		box(wall * Vector3(-0.100, -0.150, s * 0.180), Vector3(0.130, 0.360, 0.040), SEAWORN, 0.010, lean * Basis(Z, -0.25))
		box(wall * Vector3(0.067, -0.290, s * 0.190), Vector3(0.006, 0.080, 0.100), paint, 0, lean)
	var mouth := wall * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.040, 0))
	for i in 5:
		var tone := SHELL.lightened(0.10) if i == 0 else SHELL.darkened(0.16 * i)
		tube(mouth * (X * (0.060 + i * 0.0016)), mouth * (X * (0.0676 + i * 0.0016)), [0.222, 0.200, 0.152, 0.104, 0.056][i], tone, 22)
	tube(mouth * Vector3(0.060, -0.190, 0), mouth * (X * 0.150), 0.010, DARK, 6)
	tube(mouth * (X * 0.110), mouth * (X * 0.185), 0.034, WARNING, 10)


## Two eyes far apart measure how far away a ship is. The third level has it.
func _rangefinder() -> void:
	var look := Basis(Y, -PI * 0.25 - 0.25)
	drum(TOWER + Y * 0.070, 0.120, 0.140, SEAWORN, 10, 0.104)
	for i in 3:
		var turn := Basis(Y, i * TAU / 3)
		bar(TOWER + turn.x * 0.090 + Y * 0.120, TOWER + turn.x * 0.040 + Y * 0.820, 0.022, trim)
		for k in 3:
			var low := TOWER + turn.x * lerpf(0.086, 0.046, k / 3.0) + Y * (0.16 + k * 0.215)
			bar(low, TOWER + Basis(Y, (i + 1) * TAU / 3).x * lerpf(0.076, 0.040, k / 3.0) + Y * (0.355 + k * 0.215), 0.010, DARK)
	drum(TOWER + Y * 0.835, 0.078, 0.030, DECK, 12)
	box(TOWER + Y * 0.890, Vector3(0.110, 0.080, 0.130), paint, 0.014, look)
	tube(TOWER + Y * 0.950 + look * (Z * -0.240), TOWER + Y * 0.950 + look * (Z * 0.240), 0.030, paint, 12)
	for s: float in [-1.0, 1.0]:
		tube(TOWER + Y * 0.950 + look * (Z * s * 0.200), TOWER + Y * 0.950 + look * (Z * s * 0.250), 0.040, trim, 12)
		tube(TOWER + Y * 0.950 + look * Vector3(-0.036, 0, s * 0.226), TOWER + Y * 0.950 + look * Vector3(-0.046, 0, s * 0.226), 0.022, lens(TEAL), 10)
	drum(TOWER + Y * 0.995, 0.012, 0.022, lens(BEACON), 8)


# Casemate ----------------------------------------------------------------------------------

## A long rounded back, low in front and behind, with a slot from end to end. The barrel
## lies in the slot, and the front end stays open for it.
func _casemate() -> void:
	drum(Y * 0.006, 0.420, 0.020, DECK, 28)
	for i in 10:
		var turn := Basis(Y, i * TAU / 10)
		box(turn.x * 0.445 + Y * -0.006, Vector3(0.022, 0.026, 0.050), DARK, 0.004, turn)
	# Ribs of the hull along X: where, half width and height.
	var ribs := [Vector3(-0.430, 0.150, 0.080), Vector3(-0.370, 0.235, 0.190), Vector3(-0.200, 0.290, 0.255), Vector3(0.030, 0.290, 0.245), Vector3(0.250, 0.235, 0.175), Vector3(0.420, 0.150, 0.085)]
	for i in ribs.size() - 1:
		for s: float in [-1.0, 1.0]:
			var a := _rib(ribs[i], s)
			var b := _rib(ribs[i + 1], s)
			for k in a.size() - 1:
				var out := Vector3(0, a[k].y + a[k + 1].y - 0.05, a[k].z + a[k + 1].z) + X * (0.2 * signf(ribs[i].x + ribs[i + 1].x))
				var tone := SHELL if k != 1 else paint
				_sheet([a[k], b[k], b[k + 1], a[k + 1]], out, tone)
			# The wall of the slot.
			var low_a := Vector3(a[-1].x, 0.02, a[-1].z)
			var low_b := Vector3(b[-1].x, 0.02, b[-1].z)
			_sheet([a[-1], b[-1], low_b, low_a], Vector3(0, 0, -s), DARKNESS)
	for end: int in [0, ribs.size() - 1]:
		for s: float in [-1.0, 1.0]:
			var rib := _rib(ribs[end], s)
			rib.append(Vector3(rib[-1].x, 0.02, rib[-1].z))
			_sheet(rib, X if end else -X, SEAWORN)
	box(Vector3(0, 0.030, 0), Vector3(0.800, 0.016, SLOT * 2.0), DARKNESS)
	# Rails for the shutters, vents and the crew's door at the back.
	for s: float in [-1.0, 1.0]:
		for x: float in [-0.245, 0.120]:
			bar(Vector3(x, 0.262, s * 0.070), Vector3(x, 0.196, s * 0.250), 0.014, trim)
		for i in 3:
			box(Vector3(-0.235 + i * 0.030, 0.160, s * 0.292), Vector3(0.014, 0.050, 0.010), DARK, 0, Basis(X, s * 0.5))
		drum(Vector3(0.335, 0.140, s * 0.158), 0.013, 0.022, lens(WHITE_LIGHT), 8)
	box(Vector3(-0.436, 0.070, 0.085), Vector3(0.010, 0.090, 0.060), trim, 0, Basis(Z, 0.30))
	# A hooded sight on one shoulder follows the horizon.
	box(Vector3(0.105, 0.245, 0.185), Vector3(0.080, 0.050, 0.056), paint, 0.010)
	box(Vector3(0.147, 0.248, 0.185), Vector3(0.004, 0.022, 0.042), lens(TEAL))


## Half a cross section, from the foot outside up to the edge of the slot.
func _rib(at: Vector3, s: float) -> Array:
	return [Vector3(at.x, 0.016, s * at.y), Vector3(at.x, at.z * 0.52, s * at.y), Vector3(at.x, at.z * 0.90, s * lerpf(SLOT, at.y, 0.60)), Vector3(at.x, at.z, s * minf(SLOT, at.y * 0.8))]


func _sheet(corners: Array, outward: Vector3, color: Color) -> void:
	if (corners[2] - corners[0]).cross(corners[1] - corners[0]).dot(outward) < 0.0:
		corners = corners.duplicate()
		corners.reverse()
	_face(PackedVector3Array(corners), color)


## Half of the lid over the slot, in the owner's colour with teeth of hazard paint where
## the halves meet.
func _shutter(s: float) -> void:
	var stations := [Vector2(-0.385, 0.186), Vector2(-0.200, 0.266), Vector2(0.030, 0.256), Vector2(0.235, 0.190)]
	for i in stations.size() - 1:
		var a: Vector2 = stations[i]
		var b: Vector2 = stations[i + 1]
		var along := Vector3(b.x - a.x, b.y - a.y, 0)
		var turn := Basis(Z, atan2(along.y, along.x))
		var middle := Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, s * 0.062)
		box(middle, Vector3(along.length() + 0.004, 0.020, 0.122), paint, 0.003, turn)
		for k in 3:
			box(middle + turn * Vector3(along.length() * ((k + 0.5) / 3.0 - 0.5), 0.011, -s * 0.050), Vector3(along.length() / 6.0, 0.005, 0.020), WARNING, 0, turn)
		box(middle + turn * Vector3(0, 0.012, s * 0.020), Vector3(0.018, 0.010, 0.080), trim, 0, turn)


## One long naval barrel, its breech at the origin.
func _barrel() -> void:
	box(Vector3(-0.020, 0, 0), Vector3(0.120, 0.082, 0.082), DARK, 0.012)
	tube(X * 0.030, X * 0.300, 0.040, paint, 14, 0.036)
	tube(X * 0.300, X * 0.330, 0.042, trim, 14)
	tube(X * 0.330, X * (LONG - 0.040), 0.031, BORE, 14, 0.023)
	for x: float in [0.420, 0.470]:
		tube(X * x, X * (x + 0.018), 0.033, STEEL, 12)
	tube(X * (LONG - 0.050), X * LONG, 0.030, DARK, 12, 0.033)
	tube(X * LONG, X * (LONG + 0.002), 0.021, BLACK, 10)
