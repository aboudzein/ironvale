extends "res://client/models/defense.gd"
## Interceptor Battery. Three, four or five slim launch tubes with rails along their sides
## stand upright around a low block of slanted sensor panels. When something comes they
## all lean toward it and a dart leaves. The spent tube sinks into its socket with an open black mouth, and
## comes up again with a yellow nose as the next round gets ready. So one counts the
## rounds from afar, and sees how far the next one is. In front stands a sign of its own,
## a falling missile inside a gun sight.
##
## Keep it a machine: nothing round in the middle and nothing pointed on the tubes, or it
## looks like a place of worship.
##
## The Skyguard has wide tubes in one block and a dish on a mast. Missiles lie level.
##
##   state.rounds     loaded tubes, all of them without it
##   state.reload     0 to 1, how far the next one is
##   state.shot_age   seconds since the last dart
##   state.pitch      how high it aims, in radians. Without it, it leans after a shot
const Emblem = preload("res://client/models/emblem.gd")
## The sign it carries, so that a test can hold it against what it shoots at.
const SIGN := &"missile"
const HEIGHT := [0.90, 0.90, 0.90]
## Radius of the soiled ground around it, in metres.
const CONTACT := 0.66
const MAST := [Vector3(-0.520, 0.08, -0.300), 0.66, Vector2(0.34, 0.20)]
const LOOSE := ["Tube*"]
const COUNT := [3, 4, 5]
## The bore is +X, as for every turret.
const MOUNT := 0.150
## Circle of the sockets, height of their rims, and a tube's length and radius.
const CIRCLE := 0.285
const RIM := 0.100
const LONG := 0.640
const SLIM := 0.045
## How much of a tube stands in its socket, and how far a spent one sinks.
const SEATED := 0.070
const SUNK := 0.500
const REST := 1.52
const LEANS := 1.06
const LOWEST := 0.80
## Seconds a dart needs to clear the tube, and the tube to sink. Then how long it leans.
const CLEARS := 0.10
const SINKS := 0.55
const STAYS := 1.6
## Where the sign stands: the side that faces the player, whatever the gun does.
const FRONT := 0.47
## Dull enough for the Union to leave it pale.
const CASE := Color("cfc8a8", 0.93)
const BORDER := Color("3f464b", 0.97)
const NOSE := Color("dba230", 0.93)
const MOUTH := Color("15191c")
const EYE := Color("4fb4d8")


static func parts(level: int, team: Color) -> Array:
	var body := new(team, level)
	body._ground()
	var deck := new(team, level)
	deck._deck()
	var list := [{"name": "Body", "mesh": body.finish(), "pos": Vector3.ZERO, "yaw": 0.0},
		{"name": "Turret", "mesh": deck.finish(), "pos": Vector3(0, MOUNT, 0), "yaw": 0.0}]
	var tube_ := new(team, level)
	tube_._tube()
	var mesh: ArrayMesh = tube_.finish()
	for i: int in COUNT[level - 1]:
		list.append({"name": "Tube%d" % i, "mesh": mesh, "pos": Vector3.ZERO, "yaw": 0.0})
	return list


## The rim of a socket, in the frame of the turret.
static func socket(index: int, tubes: int) -> Vector3:
	return Basis(Vector3.UP, (index + 0.5) * TAU / tubes) * Vector3(CIRCLE, 0, 0) + Vector3(0, RIM, 0)


## Where the dart of tube number `index` leaves, in the frame of the turret, and the way
## it goes. The battery fires from the highest loaded tube down.
static func mouth(index: int, tubes: int, pitch := LEANS) -> Transform3D:
	var lean := Basis(Vector3.BACK, pitch)
	return Transform3D(lean, socket(index, tubes) + lean * Vector3(LONG - SEATED, 0, 0))


static func animate(model: Node3D, _time: float, state: Dictionary) -> void:
	if not model.has_meta(&"rig"):
		var fresh := Rig.new(model)
		for i in fresh.tubes.size():
			fresh.sockets.append(socket(i, fresh.tubes.size()))
		model.set_meta(&"rig", fresh)
	model.get_meta(&"rig").pose(state)


## It only ever moves for a shot, a new round or a target.
static func rests(state: Dictionary) -> bool:
	return state.get("shot_age", 100.0) > STAYS + 1.0 and state.get("reload", 0.0) <= 0.0


static func vents(_level: int) -> Array:
	return []


static func fires(_level: int) -> Array[Vector3]:
	return [Vector3(0.30, 0.20, 0.14), Vector3(-0.28, 0.24, 0.02), Vector3(0.02, 0.34, -0.20)]


class Rig:
	var turret: Node3D
	var tubes: Array[Node3D] = []
	var sockets: Array[Vector3] = []
	# Loaded tubes before the last shot. A strategic missile takes three at once, and
	# all three have to be seen sinking.
	var _rounds := -1
	var _before := 0


	func _init(model: Node3D) -> void:
		turret = model.get_node("Turret")
		while model.has_node("Tube%d" % tubes.size()):
			tubes.append(model.get_node("Tube%d" % tubes.size()))


	func pose(state: Dictionary) -> void:
		var rounds: int = clampi(state.get("rounds", tubes.size()), 0, tubes.size())
		var age: float = state.get("shot_age", 100.0)
		var reload: float = clampf(state.get("reload", 0.0), 0.0, 1.0)
		if _rounds < 0:
			_before = mini(rounds + 1, tubes.size())
		elif rounds < _rounds:
			_before = _rounds
		_rounds = rounds
		var leans := smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(STAYS, STAYS + 0.9, age)) if age < STAYS + 1.0 else 0.0
		var pitch: float = clampf(state.pitch, LOWEST, REST) if state.has("pitch") else lerpf(REST, LEANS, leans)
		var base := turret.transform
		var lean := Basis(Vector3.BACK, pitch)
		for i in tubes.size():
			var down := 0.0
			var fresh := true
			if i >= rounds:
				down = smoothstep(CLEARS, CLEARS + SINKS, age) if i < _before else 1.0
				if i == rounds and reload > 0.0 and down >= 1.0:
					down = 1.0 - reload
				else:
					fresh = false
			var foot := sockets[i] - lean * Vector3(SEATED + SUNK * down, 0, 0)
			# The far end of every tube is an open mouth. Turned around, it is a spent one.
			if fresh:
				tubes[i].transform = base * Transform3D(lean, foot)
			else:
				tubes[i].transform = base * Transform3D(lean * Basis(Vector3.UP, PI), foot + lean * Vector3(LONG, 0, 0))


# Ground ---------------------------------------------------------------------------------

## A six-sided block with a broad step, as no other gun has.
func _ground() -> void:
	drum(Y * 0.030, 0.640, 0.100, FOOTING, 6, 0.620)
	drum(Y * 0.092, 0.560, 0.036, BUNKER, 6, 0.545)
	for i in 6:
		var turn := Basis(Y, (i + 0.5) * TAU / 6)
		box(turn.z * 0.512 + Y * 0.082, Vector3(0.520, 0.012, 0.030), paint, 0, turn)
	drum(Y * 0.118, 0.462, 0.022, paint, 28)
	drum(Y * 0.134, 0.446, 0.018, DARK, 28)
	# Hoses and the rounds that wait, at the back.
	for i in rank + 1:
		var turn := Basis(Y, FRONT + PI + (i - rank * 0.5) * 0.36)
		box(turn.z * 0.545 + Y * 0.130, Vector3(0.150, 0.070, 0.075), paint, 0.010, turn)
		box(turn.z * 0.545 + Y * 0.168, Vector3(0.156, 0.010, 0.081), trim, 0.004, turn)
		for s: float in [-1.0, 1.0]:
			tube(turn * Vector3(s * 0.045, 0.148, 0.583), turn * Vector3(s * 0.045, 0.148, 0.590), 0.016, NOSE, 8)
	var sign_ := Basis(Y, FRONT)
	Emblem.missile(self, Emblem.board(self, sign_.z * 0.640 + Y * 0.040, 0.390, 0.370, paint, sign_, 0.80), 0.168)


# What turns -------------------------------------------------------------------------------

func _deck() -> void:
	var tubes: int = COUNT[rank - 1]
	drum(Y * 0.010, 0.424, 0.032, DECK, 28)
	drum(Y * 0.030, 0.398, 0.012, BUNKER, 28)
	# The eyes: four panels on a slanted block, each with a glowing grid, and a crest that
	# says which way it looks.
	box(Y * 0.052, Vector3(0.260, 0.036, 0.260), DARK, 0.030)
	box(Y * 0.120, Vector3(0.226, 0.110, 0.226), trim, 0.020, Basis.IDENTITY, 0.050)
	for i in 4:
		var side := Basis(Y, i * TAU / 4) * Basis(Z, 0.43)
		var face := Basis(Y, i * TAU / 4) * Vector3(0.0935, 0.120, 0)
		box(face, Vector3(0.012, 0.088, 0.124), BORDER, 0, side)
		for k in 3:
			box(face + side * Vector3(0.006, (k - 1) * 0.026, 0), Vector3(0.006, 0.017, 0.104), lens(EYE), 0, side)
	box(Y * 0.182, Vector3(0.118, 0.016, 0.118), paint, 0.010)
	box(Vector3(0.020, 0.200, 0), Vector3(0.070, 0.022, 0.022), NOSE)
	for i in tubes:
		var at := socket(i, tubes)
		at.y = 0.0
		var turn := Basis(Y, (i + 0.5) * TAU / tubes)
		# A socket with a collar in the owner's color and a cable to the eye.
		drum(at + Y * 0.052, 0.072, 0.060, DARK, 14, 0.066)
		drum(at + Y * 0.086, 0.068, 0.024, paint, 14, 0.062)
		drum(at + Y * (RIM - 0.001), 0.052, 0.004, MOUTH, 14)
		bar(turn.x * 0.120 + Y * 0.042, turn.x * (CIRCLE - 0.060) + Y * 0.042, 0.024, DARK, 0.030)


## One tube along +X from its foot: a loaded mouth with a blunt yellow cap in front, and
## an open black one at the other end. Four rails guide it through its socket.
func _tube() -> void:
	tube(Vector3.ZERO, X * LONG, SLIM, CASE, 14)
	for i in 4:
		var turn := Basis(X, (i + 0.5) * TAU / 4)
		box(turn * Vector3(LONG * 0.5, SLIM * 1.02, 0), Vector3(LONG - 0.070, 0.016, 0.018), DARK, 0, turn)
	for x: float in [0.0, LONG - 0.050]:
		tube(X * (x - 0.001), X * (x + 0.051), SLIM * 1.20, BORDER, 14)
	tube(X * (LONG - 0.190), X * (LONG - 0.090), SLIM * 1.08, paint, 14)
	tube(X * (LONG + 0.001), X * (LONG + 0.024), SLIM * 0.98, NOSE, 14, SLIM * 0.72)
	tube(X * -0.003, Vector3.ZERO, SLIM * 0.90, MOUTH, 12)
