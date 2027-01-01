extends "res://client/models/machinery.gd"
## Satellite Station. Three deep white bowls on the arms of a tall white tower. While the
## next scan is far off each looks at a stretch of sky of its own. Shortly before it is
## ready they turn together, and during a scan all three sweep the sky as one. On the
## roof below lies the sign of a satellite inside a ring of lamps, which fills as the wait
## runs out, and a globe with a small satellite around it turns beside the door.
##
## The Radar Station has one wide dish of open mesh on a lattice, and the Skyguard a
## small one beside its tubes. Neither has three, and neither has a tower.
##
##   state.ready   0 to 1 until it can scan again. Ready without it
##   state.busy    true while it scans
##
## When the bowls last changed their mind is remembered with the model. One that is
## first seen ready has them together already.
const Emblem = preload("res://client/models/emblem.gd")
const HEIGHT := [1.34, 1.52, 1.70]
## Radius of the soiled ground around it, in metres.
const CONTACT := 0.84
## The Union's flag stands at the back, clear of the bowls.
const MAST := [Vector3(-0.560, 0.10, 0.470), 0.62, Vector2(0.34, 0.20)]
const LOOSE := ["Moon", "Lamp*"]
const LAMPS := 10
## Height of the crown, length of its arms and radius of the bowls.
const TOP := [0.90, 1.06, 1.22]
const ARM := 0.345
const BOWL := [0.220, 0.240, 0.262]
## Behind the middle, so that the roof in front stays in sight.
const TOWER := Vector3(0.060, 0.0, -0.170)
## The hall in front of it: its middle, and the height of its roof.
const HALL := Vector3(-0.100, 0.0, 0.300)
const ROOF := 0.300
const SIGN_AT := Vector3(-0.190, ROOF, 0.300)
const RING := 0.236
const GLOBE := Vector3(0.440, 0.330, 0.330)
## Where the bowls look together: toward the player, and high.
const FRONT := 0.47
const TILT := 0.62
const APART := 0.92
const TURNS := 2.4
const GATHERS := 0.86
## Radians a second during a scan.
const SWEEP := 0.85
## Dull enough for the Union to leave it pale.
const PEARL := Color("e2dcc4", 0.93)
const SKIN := Color("d4d1c4")
const NOSE := Color("dba230", 0.93)
const SEA := Color("4fb4d8")


static func parts(level: int, team: Color) -> Array:
	var list := []
	var body := new(team, level)
	body._ground()
	body._hall()
	body._tower()
	add(list, "Body", body)
	var crown := new(team, level)
	crown._crown()
	add(list, "Crown", crown, TOWER + Y * TOP[level - 1])
	var bowl := new(team, level)
	bowl._bowl(BOWL[level - 1])
	var mesh: ArrayMesh = bowl.finish()
	for i in 3:
		list.append({"name": "Dish%d" % i, "mesh": mesh, "pos": Vector3.ZERO, "yaw": 0.0})
	var globe := new(team, level)
	globe._globe()
	add(list, "Globe", globe, GLOBE)
	var moon := new(team, level)
	moon._moon()
	add(list, "Moon", moon, GLOBE)
	var lamp := new(team, level)
	lamp.box(Vector3.ZERO, Vector3(0.060, 0.014, 0.026), lamp.lens(SEA), 0.006)
	mesh = lamp.finish()
	for i in LAMPS:
		var turn := Basis(Y, lamp_turn(i))
		list.append({"name": "Lamp%d" % i, "mesh": mesh, "pos": SIGN_AT + Y * 0.018 + turn.z * RING, "yaw": lamp_turn(i)})
	return list


## The ring fills clockwise from the far side.
static func lamp_turn(index: int) -> float:
	return PI - (index + 0.5) * TAU / LAMPS


static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	if not model.has_meta(&"rig"):
		model.set_meta(&"rig", Rig.new(model))
	model.get_meta(&"rig").pose(time, state)


## In the dark everything stays as the power left it.
static func rests(state: Dictionary) -> bool:
	return not state.get("working", false)


## The tower lets go of its crown as it comes down, from nothing at 0 to where everything
## lies at 1. Otherwise the bowls would hang in the air over the ruin.
static func fall(model: Node3D, amount: float) -> void:
	if model.has_meta(&"rig"):
		model.get_meta(&"rig").drop(amount)


static func vents(_level: int) -> Array:
	return []


static func fires(level: int) -> Array[Vector3]:
	return [Vector3(0.10, ROOF, 0.20), TOWER + Y * TOP[level - 1] * 0.75, Vector3(-0.38, 0.22, -0.34)]


class Rig:
	var crown: Node3D
	var globe: Node3D
	var moon: Node3D
	var dishes: Array[Node3D] = []
	var lamps: Array[Node3D] = []
	var hub := Vector3.ZERO
	# Together or apart, since when, and how far it was by then.
	var _goal := 0.0
	var _since := 0.0
	var _from := 0.0
	var _fresh := true
	# How far past scans have turned it, and since when this one does.
	var _swept := 0.0
	var _began := INF
	# How everything stood when the tower began to fall.
	var _standing: Array[Transform3D] = []
	# The moment the lights went out.
	var _last := 0.0


	func _init(model: Node3D) -> void:
		crown = model.get_node("Crown")
		globe = model.get_node("Globe")
		moon = model.get_node("Moon")
		for i in 3:
			dishes.append(model.get_node("Dish%d" % i))
		for i in LAMPS:
			lamps.append(model.get_node("Lamp%d" % i))
		hub = crown.position


	func pose(time: float, state: Dictionary) -> void:
		var working: bool = state.get("working", false)
		var ready: float = state.get("ready", 1.0)
		var busy: bool = working and state.get("busy", false)
		var goal := 1.0 if busy or ready >= GATHERS else 0.0
		if not working:
			time = _last
		if _fresh:
			_goal = goal
			_from = goal
			_since = time
			# A card or a building site hasn't said anything about a scan yet.
			_fresh = not state.has("working")
		elif goal != _goal and working:
			_from = _reached(time)
			_goal = goal
			_since = time
		_last = time
		if busy and _began == INF:
			_began = time
		elif not busy and _began < INF and working:
			_swept = fposmod(_swept + maxf(0.0, time - _began) * SWEEP, TAU)
			_began = INF
		var sweep := _swept + (maxf(0.0, time - _began) * SWEEP if _began < INF else 0.0)
		var near := smoothstep(0.0, 1.0, _reached(time))
		var yaw := 0.30 * sin(time * 0.31) + sweep
		crown.transform = Transform3D(Basis(Vector3.UP, yaw), hub)
		for i in 3:
			var out := i * TAU / 3 + yaw + 0.25
			# Each finds the short way around to where all of them look.
			var turn := lerp_angle(out + 0.35 * sin(time * 0.23 + i * 2.1), FRONT + sweep + 0.22 * sin(time * 0.31), near)
			var tilt := lerpf(APART + 0.12 * sin(time * 0.37 + i * 1.7), TILT, near)
			dishes[i].transform = Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, tilt), hub + Basis(Vector3.UP, out) * Vector3(0, 0.075, ARM))
		globe.transform = Transform3D(Basis(Vector3.RIGHT, 0.35) * Basis(Vector3.UP, fmod(time * 0.5, TAU)), globe.position)
		var around := Basis(Vector3.BACK, 0.42) * Basis(Vector3.UP, fmod(time * 1.1, TAU))
		moon.transform = Transform3D(around, globe.position + around * Vector3(0, 0, 0.150))
		var lit := LAMPS if busy else floori(clampf(ready, 0.0, 1.0) * LAMPS + 0.001)
		for i in LAMPS:
			lamps[i].visible = i < lit


	## Each bowl tips outward off its arm and lands on its rim beside the hall.
	func drop(amount: float) -> void:
		if _standing.is_empty():
			for part: Node3D in dishes + [crown, globe, moon]:
				_standing.append(part.transform)
		for i in 3:
			var u := clampf(amount * 1.25 - i * 0.12, 0.0, 1.0)
			var way := Basis(Vector3.UP, 0.9 + i * 2.15)
			var land := Transform3D(way * Basis(Vector3.RIGHT, 1.05 + 0.35 * i) * Basis(Vector3.UP, i * 1.3), way.z * (0.40 + 0.06 * i) + Vector3(hub.x, 0.27, hub.z))
			dishes[i].transform = _fallen(_standing[i], land, u)
		var low := Transform3D(Basis(Vector3.BACK, 1.25) * Basis(Vector3.UP, 0.6), Vector3(hub.x - 0.16, 0.25, hub.z - 0.10))
		crown.transform = _fallen(_standing[3], low, clampf(amount * 1.15, 0.0, 1.0))
		for i in 2:
			var part: Node3D = [globe, moon][i]
			part.position = _standing[4 + i].origin + Vector3(0.05, -0.10, 0.04) * amount * amount


	static func _fallen(from: Transform3D, to: Transform3D, u: float) -> Transform3D:
		var at := from.origin.lerp(to.origin, u)
		at.y = lerpf(from.origin.y, to.origin.y, u * u)
		return Transform3D(Basis(from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), smoothstep(0.0, 1.0, u))), at)


	func _reached(time: float) -> float:
		return move_toward(_from, _goal, maxf(0.0, time - _since) / TURNS)


# Ground ---------------------------------------------------------------------------------

func _ground() -> void:
	# An octagon with a broad owner's edge, paved in pale slabs.
	var pale := kit_coat(Color("8f8c83"), FINISH_CONCRETE)
	drum(Y * 0.022, 0.860, 0.084, kit_coat(STONE.darkened(0.45), FINISH_CONCRETE), 8)
	drum(Y * 0.072, 0.842, 0.040, PRECAST, 8)
	drum(Y * 0.088, 0.800, 0.020, pale, 8)
	for i in 8:
		var turn := Basis(Y, i * TAU / 8)
		box(turn.z * 0.716 + Y * 0.100, Vector3(0.596, 0.012, 0.034), accent, 0, turn)
	# Cabinets with the receivers stand on the left. Each level brings one more.
	for i in rank:
		var at := Vector3(-0.560 + 0.020 * i, 0, -0.080 - i * 0.190)
		box(at + Y * 0.190, Vector3(0.170, 0.190, 0.150), SKIN, 0.012)
		box(at + Y * 0.291, Vector3(0.182, 0.014, 0.162), accent, 0.006)
		box(at + Vector3(0.0, 0.190, 0.077), Vector3(0.120, 0.120, 0.006), DARK)
		for k in 3:
			box(at + Vector3(-0.030 + k * 0.030, 0.222, 0.081), Vector3(0.014, 0.010, 0.004), lens(SEA if k < 2 else WHITE_LIGHT))
		tube(at + Vector3(0.085, 0.112, 0), Vector3(TOWER.x - 0.130, 0.112, TOWER.z), 0.013, RUBBER, 6)
	if rank > 1:
		# Helium for the receivers of the better stations.
		for i in rank:
			var at := Vector3(0.540, 0.100, -0.060 - i * 0.150)
			drum(at + Y * 0.100, 0.060, 0.190, PEARL, 12)
			drum(at + Y * 0.204, 0.060, 0.022, accent, 12, 0.026)
			tube(at + Y * 0.030, Vector3(TOWER.x + 0.120, 0.120, TOWER.z), 0.009, COPPER_PIPE, 6)


const COPPER_PIPE := Color("8a5136", 0.99)


## Low and long, with a band of windows toward the player and the sign on its roof.
func _hall() -> void:
	var size := Vector3(0.780, ROOF - 0.100, 0.500)
	box(HALL + Y * (0.100 + size.y * 0.5), size, SKIN, 0.050)
	box(HALL + Y * (ROOF - 0.004), Vector3(size.x + 0.030, 0.026, size.z + 0.030), accent, 0.056)
	box(HALL + Y * 0.116, Vector3(size.x + 0.012, 0.030, size.z + 0.012), trim, 0.050)
	for i in 6:
		box(HALL + Vector3((i - 2.5) * 0.098 - 0.050, 0.215, size.z * 0.5 + 0.001), Vector3(0.084, 0.068, 0.010), lens(Color("ffd9a0")) if i in [1, 2, 4] else GLASS, 0.004)
	# The door, and steps down from it.
	box(HALL + Vector3(0.310, 0.180, size.z * 0.5 + 0.004), Vector3(0.090, 0.140, 0.012), trim, 0.004)
	box(HALL + Vector3(0.310, 0.262, size.z * 0.5 + 0.030), Vector3(0.120, 0.010, 0.070), accent)
	box(HALL + Vector3(0.310, 0.108, size.z * 0.5 + 0.040), Vector3(0.120, 0.020, 0.070), PRECAST)
	# A plinth for the globe grows out of the right end of the hall.
	drum(Vector3(GLOBE.x, 0.150, GLOBE.z), 0.100, 0.110, SKIN, 12, 0.082)
	drum(Vector3(GLOBE.x, 0.212, GLOBE.z), 0.094, 0.018, accent, 12)
	# The sign lies on the roof, turned to the camera.
	drum(SIGN_AT + Y * 0.012, RING + 0.026, 0.016, DARK, 24)
	Emblem.satellite(self, Transform3D(Basis(Y, FRONT), SIGN_AT + Y * 0.0200), 0.204)
	if rank > 2:
		box(HALL + Vector3(0.280, ROOF + 0.040, -0.110), Vector3(0.130, 0.070, 0.110), SHEET, 0.008)
		drum(HALL + Vector3(0.280, ROOF + 0.080, -0.110), 0.040, 0.012, DARK, 12)


## White and slender, with the owner's rings and a gallery under the crown.
func _tower() -> void:
	var top: float = TOP[rank - 1]
	drum(TOWER + Y * 0.140, 0.172, 0.090, PRECAST, 16, 0.150)
	lathe(TOWER, [Vector2(0.112, 0.180), Vector2(0.078, top * 0.55), Vector2(0.070, top - 0.090), Vector2(0.104, top - 0.040), Vector2(0.104, top - 0.022)],
		[PEARL, PEARL, accent, DARK], 16)
	for i in rank + 1:
		var y := lerpf(0.300, top - 0.190, float(i) / rank)
		drum(TOWER + Y * y, lerpf(0.106, 0.078, clampf((y - 0.18) / (top * 0.55 - 0.18), 0.0, 1.0)), 0.040, accent, 16)
	# Ladder up the side.
	for s: float in [-1.0, 1.0]:
		bar(TOWER + Vector3(0.118, 0.180, s * 0.022), TOWER + Vector3(0.082, top - 0.100, s * 0.022), 0.006, DECK)
	for i in 9:
		var u := (i + 0.5) / 9.0
		box(TOWER + Vector3(lerpf(0.118, 0.082, u), lerpf(0.180, top - 0.100, u), 0), Vector3(0.005, 0.006, 0.046), DECK)


# What moves -------------------------------------------------------------------------------

## Three arms and a mast with a lamp in the middle.
func _crown() -> void:
	drum(Y * 0.000, 0.092, 0.040, DARK, 16)
	drum(Y * 0.034, 0.080, 0.034, accent, 16, 0.066)
	for i in 3:
		var turn := Basis(Y, i * TAU / 3 + 0.25)
		bar(turn.z * 0.050 + Y * 0.016, turn.z * (ARM + 0.006) + Y * 0.016, 0.040, PEARL, 0.052)
		bar(turn.z * 0.060 - Y * 0.030, turn.z * ARM * 0.72 + Y * 0.000, 0.018, DARK)
		drum(turn.z * ARM + Y * 0.042, 0.036, 0.060, accent, 12, 0.026)
	tube(Y * 0.050, Y * 0.230, 0.013, PEARL, 8, 0.008)
	if rank > 1:
		for k in rank:
			tube(Y * (0.100 + k * 0.034), Y * (0.110 + k * 0.034), 0.030, accent, 10)
	drum(Y * 0.238, 0.014, 0.020, lens(BEACON), 8)


## A deep bowl that looks along +Y from its pivot, smooth and white inside.
func _bowl(r: float) -> void:
	lathe(Vector3.ZERO, [Vector2(0.028, -0.006), Vector2(0.040, 0.020), Vector2(r * 0.60, 0.040 + r * 0.14), Vector2(r, 0.040 + r * 0.44), Vector2(r * 1.03, 0.046 + r * 0.45),
		Vector2(r * 0.97, 0.050 + r * 0.45), Vector2(r * 0.58, 0.054 + r * 0.15), Vector2(r * 0.22, 0.056 + r * 0.03)],
		[DARK, SHEET, SHEET, accent, accent, PEARL, PEARL.darkened(0.10)], 22)
	drum(Y * (0.060 + r * 0.03), r * 0.20, 0.010, accent, 14)
	var focus := Y * (0.050 + r * 0.98)
	for i in 3:
		var way := Basis(Y, i * TAU / 3).z
		bar(way * r * 0.86 + Y * (0.048 + r * 0.36), focus, 0.008, DARK)
	tube(focus - Y * 0.030, focus + Y * 0.022, 0.026, NOSE, 10, 0.018)


## The world, in glass that glows, with brighter land.
func _globe() -> void:
	const R := 0.094
	var curve := []
	for i in 9:
		var a := lerpf(-1.35, 1.35, i / 8.0)
		curve.append(Vector2(cos(a), sin(a)) * R)
	lathe(Vector3.ZERO, curve, [lens(SEA.darkened(0.45))], 16)
	for i in 6:
		var turn := Basis(Y, i * 1.05 + 0.3) * Basis(X, 0.55 * sin(i * 2.4))
		box(turn.z * R * 0.985, Vector3(0.060 + 0.018 * sin(i * 1.9), 0.050 + 0.016 * cos(i * 2.7), 0.010), lens(Color("c9f0ff")), 0.014, turn)
	tube(-Y * (R + 0.026), Y * (R + 0.018), 0.006, ALLOY, 6)


## A small satellite: a body and two wings of panels.
func _moon() -> void:
	box(Vector3.ZERO, Vector3(0.024, 0.024, 0.030), NOSE, 0.003)
	for s: float in [-1.0, 1.0]:
		box(X * s * 0.040, Vector3(0.044, 0.004, 0.026), lens(SEA))
