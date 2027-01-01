extends "res://client/models/machinery.gd"
## Veil Tower. A slim dark mast with long panels folded against it. With power
## they open like a flower, and their inner faces turn out to be veined with cold
## light. Each level has more and longer panels, and from level two a second,
## steeper whorl stands above the first.
##
## It stands on three legs in a bed of black gravel, without the pale drum every
## gun, coil and generator has. What it does is written in front of it: a cabin
## with an eye on its roof, struck out, and a truck nobody is meant to see under a
## camouflage net. Both lie flat enough to read from every side, and need no power.
##
## How far the panels are open depends on when the power last changed, so each
## model remembers that moment. One that is first seen working is already open.

const HEIGHT := [1.10, 1.36, 1.62]
## The Union's flag flies low, in front, where no open panel can hide it.
const MAST := [Vector3(-0.37, 0.03, 0.37), 0.56, Vector2(0.34, 0.20)]
const CONTACT := 0.60
const LOOSE := ["Glow"]
const GRAVEL := Color("3b3d40", 0.93)
const PITCH := Color("2c3038", 0.98)
const SLATE := Color("424854", 0.98)
const LINING := Color("302a4a", 0.99)
const RIM := Color("9aa0ad", 0.99)
const VEIN := Color("7a5fe0")
const PALE_VEIN := Color("b09cff")
## Yellow enough to be left alone by the Union, which paints over anything white.
const CHALK := Color("ece0b6", 1.0)
const NET: Array[Color] = [Color("5d6a3c", 0.93), Color("7d7a4d", 0.93), Color("3f4a30", 0.93)]
## The cabin's middle, and the roof's length, depth and slope to the front.
const CABIN := Vector3(0.035, 0.0, 0.355)
const ROOF := Vector2(0.44, 0.31)
const SLOPE := 0.30

## Panels to a whorl, where they are hinged, how long and wide they are, and how
## far they lean out when open. Folded, they stand straight up along the mast.
const WHORLS := [
	[{"count": 6, "at": 0.55, "long": 0.46, "wide": 0.150, "lean": 1.32}],
	[{"count": 7, "at": 0.62, "long": 0.53, "wide": 0.160, "lean": 1.34}, {"count": 5, "at": 0.92, "long": 0.34, "wide": 0.120, "lean": 0.84}],
	[{"count": 9, "at": 0.70, "long": 0.60, "wide": 0.165, "lean": 1.36}, {"count": 7, "at": 1.06, "long": 0.44, "wide": 0.130, "lean": 0.90}],
]
const COLLAR := 0.058
## Seconds to open and to fold. Machinery coasts for less than that after a cut,
## so folding has to be done while there is still some way on it.
const OPENS := 2.2
const FOLDS := 0.62
## The last panel starts this far behind the first.
const RIPPLE := 0.45


static func parts(level: int, team: Color) -> Array:
	var list := []
	var body = new(team, level)
	body._tower()
	add(list, "Body", body)
	var glow = new(team, level)
	glow._lights()
	add(list, "Glow", glow)
	var tip = new(team, level)
	tip._rotor()
	add(list, "Rotor", tip, Y * (HEIGHT[level - 1] - 0.05))
	var whorls: Array = WHORLS[level - 1]
	for w in whorls.size():
		var plan: Dictionary = whorls[w]
		var panel = new(team, level)
		panel._panel(plan.long, plan.wide)
		var mesh: ArrayMesh = panel.finish()
		for i: int in plan.count:
			list.append({"name": ("Bud%d" if w else "Panel%d") % i, "mesh": mesh, "pos": Vector3.ZERO, "yaw": 0.0})
	return list


static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	if not model.has_meta(&"bloom"):
		model.set_meta(&"bloom", Bloom.new(model))
	model.get_meta(&"bloom").pose(time, state.get("working", false), state.has("working"))


## Let the panels drop as the tower comes down, from nothing at 0 to where they lie
## at 1. The last ones to open are the first to go.
static func fall(model: Node3D, amount: float) -> void:
	if model.has_meta(&"bloom"):
		model.get_meta(&"bloom").drop(amount)


## Without power nothing moves once the panels are folded.
static func rests(state: Dictionary) -> bool:
	return not state.get("working", false)


static func vents(_level: int) -> Array:
	return []


static func fires(level: int) -> Array[Vector3]:
	return [Vector3(0.16, 0.14, 0.12), Vector3(0.0, WHORLS[level - 1][0].at, 0.05)]


## The panels of one tower, and when they were last told to move. Once they are
## open only the rotor at the tip turns, so a standing tower costs one node.
class Bloom:
	var _panels: Array[Node3D] = []
	# Where each panel folds to, its turn around the mast, its lean and its delay.
	var _seats := PackedVector3Array()
	var _turns := PackedFloat32Array()
	var _leans := PackedFloat32Array()
	var _delays := PackedFloat32Array()
	var _rotor: Node3D
	var _glow: Node3D
	var _on := false
	var _fresh := true
	var _since := 0.0
	var _last := 0.0
	var _from := 0.0
	var _open := -1.0
	var _high := 1.0


	func _init(model: Node3D) -> void:
		_rotor = model.get_node("Rotor")
		_glow = model.get_node("Glow")
		var level := 1 if not model.has_node("Bud0") else (2 if not model.has_node("Bud5") else 3)
		_high = HEIGHT[level - 1]
		for w in WHORLS[level - 1].size():
			var plan: Dictionary = WHORLS[level - 1][w]
			for i: int in plan.count:
				var turn: float = (i + 0.5 * w) * TAU / plan.count
				_panels.append(model.get_node(("Bud%d" if w else "Panel%d") % i))
				_turns.append(turn)
				_seats.append(Basis(Vector3.UP, turn).z * (COLLAR - 0.012 * w) + Vector3.UP * plan.at)
				_leans.append(plan.lean)
				# The lower whorl leads and the upper one follows it around.
				_delays.append(RIPPLE * (0.65 * i / plan.count + 0.35 * w))


	func pose(time: float, on: bool, known: bool) -> void:
		if not known or _fresh:
			# A card, a building site or a tower that just came into view.
			_on = on
			_from = 1.0 if on else 0.0
			_since = time
			_fresh = not known
		elif on != _on:
			# It happened some time after the last look. Nobody may have been watching,
			# and the current that is left has to be enough to fold on.
			_from = _reached(_last)
			_on = on
			_since = minf(_last, time)
		_last = time
		var open := _reached(time)
		if open != _open:
			_open = open
			_unfold(open)
		if _on:
			_rotor.rotation.y = fmod(time * 0.8, TAU)


	func _reached(time: float) -> float:
		var goal := 1.0 if _on else 0.0
		return move_toward(_from, goal, maxf(0.0, time - _since) / (OPENS if _on else FOLDS))


	## They break off at the hinge, tip over and come to rest across the rubble with
	## their tips outward. A ruin sinks by a tenth of its height, and they don't.
	func drop(amount: float) -> void:
		for i in _panels.size():
			var u := clampf(amount * (1.0 + RIPPLE) - (RIPPLE - _delays[i]), 0.0, 1.0)
			var spread := 0.5 + 0.5 * sin(i * 2.4)
			var lean := _leans[i] * maxf(_open, 0.0)
			var out := Basis(Vector3.UP, _turns[i] + 0.3 * sin(i * 1.7) * u)
			var seat := out * Vector3(0, 0, COLLAR + (0.05 + 0.10 * spread) * u)
			seat.y = lerpf(_seats[i].y, 0.27 + 0.13 * spread + _high * 0.1, u * u)
			_panels[i].transform = Transform3D(out * Basis(Vector3.RIGHT, lerpf(lean, 1.95 + 0.25 * spread, smoothstep(0.0, 1.0, u)))
				* Basis(Vector3.UP, 0.5 * sin(i * 3.1) * u), seat)


	func _unfold(open: float) -> void:
		_glow.visible = open > 0.0
		for i in _panels.size():
			var u := smoothstep(0.0, 1.0, clampf((open * (1.0 + RIPPLE) - _delays[i]), 0.0, 1.0))
			_panels[i].transform = Transform3D(Basis(Vector3.UP, _turns[i]) * Basis(Vector3.RIGHT, _leans[i] * u), _seats[i])


# Modelling --------------------------------------------------------------------

func _tower() -> void:
	# A shallow bed of black gravel inside a low kerb of steel.
	lathe(Vector3.ZERO, [Vector2(0.575, -0.01), Vector2(0.565, 0.022), Vector2(0.535, 0.030)], [PITCH, GRAVEL], 12)
	for i in 12:
		var edge := Basis(Y, i * TAU / 12)
		box(edge.z * 0.546 + Y * 0.022, Vector3(0.286, 0.048, 0.034), accent, 0.005, edge)
		# Spokes of a buried grid break up the gravel, and loose stones lie between.
		if i % 2:
			bar(edge.z * 0.21 + Y * 0.029, edge.z * 0.52 + Y * 0.029, 0.008, RIM.darkened(0.45), 0.016)
		for j in 3:
			var stone := Basis(Y, i * 0.5236 + 0.13 + j * 0.11)
			var size := 0.016 + 0.007 * sin(i * 3.1 + j * 1.9)
			box(stone.z * (0.25 + 0.085 * j + 0.03 * sin(i * 2.3)) + Y * 0.032, Vector3(size * 1.5, size, size * 1.2),
				GRAVEL.lightened(0.16 + 0.06 * sin(i + j * 2.0)), 0, stone * Basis(X, 0.4))
	_ring(0.345, 0.018)
	drum(Y * 0.055, 0.155, 0.07, PITCH, 6, 0.135)
	drum(Y * 0.095, 0.115, 0.03, accent, 6, 0.105)
	var hinge: float = WHORLS[rank - 1][0].at
	# Three raking legs carry the mast. Their feet are the only heavy thing here.
	for i in 3:
		var facing := Basis(Y, i * TAU / 3 + PI)
		var foot := facing.z * (0.33 + rank * 0.025)
		box(foot + Y * 0.045, Vector3(0.13, 0.06, 0.13), PITCH, 0.022, facing)
		box(foot + Y * 0.080, Vector3(0.095, 0.014, 0.095), accent, 0.014, facing)
		bar(foot + Y * 0.07, facing.z * 0.045 + Y * (hinge * 0.66), 0.036, SLATE, 0.030)
		bar(foot * 0.55 + Y * 0.05, facing.z * 0.05 + Y * (hinge * 0.40), 0.018, PITCH)
	# The mast narrows in three steps, with a pale ring at each joint.
	var top: float = HEIGHT[rank - 1]
	lathe(Vector3.ZERO, [Vector2(0.072, 0.09), Vector2(0.046, hinge * 0.66), Vector2(0.040, hinge - 0.05)], [SLATE, PITCH], 12)
	for y: float in [hinge * 0.36, hinge * 0.66]:
		drum(Y * y, 0.066 - y * 0.025, 0.014, RIM, 12)
	for whorl: Dictionary in WHORLS[rank - 1]:
		_collar(whorl)
	lathe(Vector3.ZERO, [Vector2(0.036, hinge), Vector2(0.024, (hinge + top) * 0.5), Vector2(0.012, top - 0.05)], [PITCH, SLATE], 10)
	# Power cells lie in the gravel, one for each level.
	for i in rank:
		var turn := Basis(Y, 1.52 + i * 0.50)
		_cell(turn.z * 0.43 + Y * 0.03, turn)
		tube(turn.z * 0.37 + Y * 0.045, turn.z * 0.13 + Y * 0.055, 0.011, RUBBER, 6)
	_cabin()
	_net(Basis(Y, -1.85))


## Low walls, a dark slit of a window, and a roof in the owner's colour that tips to
## the front. The eye on it is the sign of the whole tower.
func _cabin() -> void:
	box(CABIN + Y * 0.075, Vector3(ROOF.x - 0.05, 0.13, ROOF.y - 0.07), SLATE, 0.012)
	box(CABIN + Vector3(-0.045, 0.085, ROOF.y * 0.5 - 0.034), Vector3(0.20, 0.032, 0.006), GLASS)
	box(CABIN + Vector3(0.125, 0.070, ROOF.y * 0.5 - 0.034), Vector3(0.062, 0.100, 0.006), PITCH)
	var top := Basis(X, SLOPE)
	var middle := CABIN + Y * 0.175
	for s: float in [-1.0, 1.0]:
		_gable(CABIN + X * s * (ROOF.x * 0.5 - 0.031))
	box(middle, Vector3(ROOF.x, 0.022, ROOF.y), accent, 0.008, top)
	_eye(Transform3D(top, middle + top.y * 0.0125), ROOF.x * 0.45, ROOF.y * 0.37)


## The wedge between the walls and the sloping roof.
func _gable(at: Vector3) -> void:
	var deep := ROOF.y * 0.5 - 0.036
	box(at + Vector3(0, 0.150, -deep * 0.45), Vector3(0.012, 0.050, deep * 1.0), SLATE)


## A wide eye with a bar through it, flat on a surface. Turned about, it is the same.
func _eye(on: Transform3D, long: float, high: float) -> void:
	_leaf(on, long, high, CHALK)
	_round(on.translated_local(Y * 0.002), high * 0.72, PITCH, 14)
	_round(on.translated_local(Y * 0.004), high * 0.30, CHALK, 8)
	var across := on.basis * Basis(Y, -0.70)
	box(on * (Y * 0.004), Vector3(long * 2.16, 0.008, high * 0.60), PITCH, 0, across)
	box(on * (Y * 0.006), Vector3(long * 2.10, 0.010, high * 0.30), CHALK, 0, across)


func _leaf(on: Transform3D, long: float, high: float, color: Color) -> void:
	# Two arcs that meet in the corners of the eye, drawn as strips.
	var steps := 10
	for i in steps:
		var a := lerpf(-1.0, 1.0, float(i) / steps)
		var b := lerpf(-1.0, 1.0, float(i + 1) / steps)
		var wide := Vector2(1.0 - a * a, 1.0 - b * b) * high
		var ring: Array[Vector3] = []
		for p: Vector2 in [Vector2(a * long, -wide.x), Vector2(b * long, -wide.y), Vector2(b * long, wide.y), Vector2(a * long, wide.x)]:
			var at := on * Vector3(p.x, 0, p.y)
			if ring.is_empty() or (at.distance_to(ring[-1]) > 0.0005 and at.distance_to(ring[0]) > 0.0005):
				ring.append(at)
		_plate(ring, on.basis.y, color)


func _round(on: Transform3D, r: float, color: Color, sides: int) -> void:
	tube(on.origin - on.basis.y * 0.001, on.origin + on.basis.y * 0.001, r, color, sides)


## A net on four poles, pulled down over something with wheels. Its patches are the
## colours of grass and sand, which nothing else in a base wears.
func _net(turn: Basis) -> void:
	var middle := turn.z * 0.335
	# What it hides shows a little, or there would be nothing to hide.
	box(middle + Y * 0.075, Vector3(0.20, 0.07, 0.09), SLATE, 0.008, turn)
	for s: float in [-1.0, 1.0]:
		for x: float in [-0.065, 0.065]:
			tube(middle + turn * Vector3(x, 0.042, s * 0.040), middle + turn * Vector3(x, 0.042, s * 0.056), 0.022, RUBBER, 9)
	var sheet := func(u: float, v: float) -> Vector3:
		# Highest in the middle, sagging between the poles, with a ragged hem.
		var x := u * 0.190
		var z := v * 0.130
		var hem := maxf(absf(u), absf(v))
		var y := 0.165 - 0.045 * hem * hem - 0.060 * smoothstep(0.60, 1.0, hem) + 0.010 * sin(u * 7.0 + 1.0) * cos(v * 6.0)
		return middle + turn * Vector3(x * (1.0 + 0.05 * sin(v * 9.0)), y, z * (1.0 + 0.07 * sin(u * 8.0)))
	var across := 8
	var along := 6
	for i in across:
		for j in along:
			var a := Vector2(i, j) / Vector2(across, along) * 2.0 - Vector2.ONE
			var b := Vector2(i + 1, j + 1) / Vector2(across, along) * 2.0 - Vector2.ONE
			var corners: Array[Vector3] = [sheet.call(a.x, a.y), sheet.call(b.x, a.y), sheet.call(b.x, b.y), sheet.call(a.x, b.y)]
			var tone: Color = NET[posmod(roundi(sin(i * 1.9 + j * 0.8) + sin(j * 2.3 - i * 0.7) + 1.0), 3)]
			for three: Array in [[0, 1, 2], [0, 2, 3]]:
				_plate([corners[three[0]], corners[three[1]], corners[three[2]]], Y, tone)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var peg := middle + turn * Vector3(x * 0.215, 0.032, z * 0.155)
			bar(sheet.call(x * 0.97, z * 0.97), peg, 0.004, RIM)


## A flat steel ring let into the gravel.
func _ring(radius: float, width: float) -> void:
	for i in 24:
		var turn := Basis(Y, (i + 0.5) * TAU / 24)
		box(turn.z * radius + Y * 0.0305, Vector3(radius * 0.262, 0.006, width), RIM.darkened(0.45), 0, turn)


func _collar(plan: Dictionary) -> void:
	drum(Y * (plan.at - 0.016), 0.062, 0.030, SLATE, 12)
	drum(Y * (plan.at - 0.036), 0.052, 0.014, accent, 12)


func _cell(at: Vector3, axis: Basis) -> void:
	box(at + Y * 0.045, Vector3(0.16, 0.09, 0.10), SLATE, 0.012, axis)
	box(at + Y * 0.094, Vector3(0.135, 0.012, 0.078), accent, 0.010, axis)
	for i in 4:
		box(at + axis * Vector3((i - 1.5) * 0.034, 0.045, 0.052), Vector3(0.020, 0.06, 0.008), PITCH, 0, axis)


## One panel, folded: its hinge is the origin, +Y runs along it and +Z away from
## the mast. Opening tips it forward, which turns the lined side to the sky.
func _panel(long: float, wide: float) -> void:
	# Half width and bow along the length, like a willow leaf.
	var steps := [Vector3(0.0, 0.16, 0.0), Vector3(0.14, 0.60, 0.018), Vector3(0.42, 1.0, 0.034), Vector3(0.72, 0.78, 0.026), Vector3(1.0, 0.07, -0.036)]
	var thick := 0.012
	for k in steps.size() - 1:
		var a: Vector3 = steps[k]
		var b: Vector3 = steps[k + 1]
		var low := Vector3(0, a.x * long, a.z)
		var high := Vector3(0, b.x * long, b.z)
		var near := X * (a.y * wide * 0.5)
		var far := X * (b.y * wide * 0.5)
		var back := Z * thick
		_plate([low - near, low + near, high + far, high - far], -Z, LINING)
		_plate([low - near + back, low + near + back, high + far + back, high - far + back], Z, SLATE if k % 2 == 0 else PITCH)
		for s: float in [-1.0, 1.0]:
			# A pale rim keeps the outline clear against dark ground.
			bar(low + near * s + back * 0.5, high + far * s + back * 0.5, 0.010, RIM, 0.016)
			# Side veins climb from the rib toward the edge.
			if k in [1, 2]:
				bar(low - Z * 0.003, high.lerp(high + far * s, 0.72) - Z * 0.003, 0.004, lens(VEIN), 0.0045)
	for k in steps.size() - 1:
		var low := Vector3(0, steps[k].x * long, steps[k].z - 0.005)
		var high := Vector3(0, steps[k + 1].x * long, steps[k + 1].z - 0.005)
		bar(low, high, 0.006, lens(PALE_VEIN if k < 2 else VEIN), 0.008)
		# A broad spine in the owner's colour, on both faces, under the thread of light.
		var half := wide * lerpf(0.27, 0.10, steps[k].x)
		var then := wide * lerpf(0.27, 0.10, steps[k + 1].x)
		for face: float in [-0.0035, thick + 0.0075]:
			_plate([low + Vector3(-half, 0, face + 0.003), low + Vector3(half, 0, face + 0.003), high + Vector3(then, 0, face + 0.003), high + Vector3(-then, 0, face + 0.003)],
				Z * signf(face), accent)
	# The owner's colour, on the back while folded and on the inner face while open.
	var tip := Vector3(0, long * 0.58, 0.030)
	var slope := Basis(X, 0.03)
	box(tip + Z * (thick + 0.002), Vector3(wide * 0.52, long * 0.17, 0.006), accent, 0, slope)
	for s: float in [-1.0, 1.0]:
		box(Vector3(s * wide * 0.27, long * 0.66, 0.026), Vector3(wide * 0.15, long * 0.16, 0.006), accent, 0, slope * Basis(Z, s * 0.16))
	tube(Vector3(-wide * 0.16, 0, 0.004), Vector3(wide * 0.16, 0, 0.004), 0.011, STEEL, 7)


## Four corners facing one way, whichever way round they come.
func _plate(corners: Array, outward: Vector3, color: Color) -> void:
	var n: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0])
	if n.dot(outward) < 0.0:
		corners.reverse()
	_face(PackedVector3Array(corners), color)


## What only shines while the tower works: seams in the mast and lamps in the bed.
func _lights() -> void:
	var hinge: float = WHORLS[rank - 1][0].at
	for i in 3:
		var facing := Basis(Y, i * TAU / 3 + 0.35 + PI / 3)
		bar(facing.z * 0.072 + Y * 0.13, facing.z * 0.046 + Y * (hinge - 0.07), 0.009, lens(VEIN), 0.005)
	for i in 12:
		if i % 2 == 0:
			var edge := Basis(Y, i * TAU / 12)
			box(edge.z * 0.546 + Y * 0.0435, Vector3(0.10, 0.006, 0.012), lens(VEIN), 0, edge)
	drum(Y * (hinge + 0.004), 0.050, 0.012, lens(PALE_VEIN), 12)


func _rotor() -> void:
	# A three-armed spindle, too slight to be taken for an antenna.
	tube(Vector3.ZERO, Y * 0.05, 0.010, RIM, 7, 0.003)
	for i in 3:
		var way := Basis(Y, i * TAU / 3).x
		bar(way * 0.006 - Y * 0.01, way * 0.050 + Y * 0.012, 0.007, RIM)
		box(way * 0.052 + Y * 0.014, Vector3(0.012, 0.016, 0.012), SLATE, 0, Basis(Y, i * TAU / 3))
