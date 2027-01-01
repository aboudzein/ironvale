extends "res://client/models/machinery.gd"
## Signals Bureau. An operations room under a raking glass front: a wall of light
## with a map on it, and one desk with a hacker for every seat. Two sit here at
## level one, three at level two and four at level three. Each level also raises
## the wall and puts one more mast with a turning antenna on the roof.
##
## For every hacker who is connected, a ring of light climbs the tallest mast, a
## target opens on the map and the screens at one desk change color.
##
## Positive Z faces the street.

const Lumen = preload("res://client/models/lumen.gd")
const HEIGHT := [0.86, 0.98, 1.10]
## The Union's flag stands behind the far corner and flies clear of the masts.
const MAST := [Vector3(0.700, 0.10, -0.655), 1.16, Vector2(0.42, 0.25)]
## Gone from a building site and a ruin.
const LOOSE := ["Crew", "Head*", "Hands*", "Vane*"]
## Operators leave through the lobby on the left.
const DOOR := Vector3(-0.585, 0, 0.50)
const SEATS := [2, 3, 4]

const GROUND := 0.124
const FLOOR := 0.150
const SHELL := Color("3c434a", 0.92)
const GRAPHITE := Color("2b3036", 0.97)
const CARPET := Color("20262d", 0.93)
const FRAME := Color("c3c6c2")
const PAVING := Color("77756d", 0.96)
const DESK := Color("50565b", 0.97)
const POOL := Color("465768", 0.93)
const SHIRTS := [Color("d8cdb2", 0.93), Color("b7663c", 0.93), Color("8fb0b4", 0.93), Color("d0a646", 0.93)]
const SKIN := Color("c8977a", 0.93)
const HAIR := [Color("2b211b", 0.93), Color("5d3a20", 0.93), Color("1d1b1d", 0.93), Color("8a6a3e", 0.93)]

## The room, from the wall of light to the street.
const LEFT := -0.47
const RIGHT := 0.69
const WALL := -0.285
const STREET := 0.47
const SILL := 0.285
## Top of the glass and of the wall of light.
const TOP := [0.74, 0.86, 0.98]
const PITCH := 0.285
## Foot of each mast on the roof. The first is the tallest and carries the rings.
const POLES := [Vector2(0.43, 0.66), Vector2(-0.02, 0.44), Vector2(-0.36, 0.56)]
const ROOF_Z := -0.475
const VANES: Array[StringName] = [&"Vane0", &"Vane1", &"Vane2"]
const HEADS: Array[StringName] = [&"Head0", &"Head1", &"Head2", &"Head3"]
const HANDS: Array[StringName] = [&"Hands0", &"Hands1"]
const RINGS: Array[StringName] = [&"Ring0", &"Ring1", &"Ring2", &"Ring3"]


static func parts(level: int, team: Color) -> Array:
	var list := []
	var body = new(team, level)
	body._bureau()
	add(list, "Body", body)
	var crew = new(team, level)
	for i in SEATS[level - 1]:
		crew._hacker(_seat(i, level), i)
	add(list, "Crew", crew)
	# Everyone looks around in their own time. Hands go up and down in two sets.
	for i in SEATS[level - 1]:
		var head = new(team, level)
		head._head(i)
		add(list, HEADS[i], head, _neck(_seat(i, level), i))
	for side in 2:
		var hands = new(team, level)
		for i in SEATS[level - 1]:
			hands._hand(_seat(i, level), side * 2 - 1)
		add(list, HANDS[side], hands)
	var lit := Lumen.new()
	_screens(lit, level)
	list.append({"name": "Screens", "mesh": lit.finish(Lumen.screens(team)), "pos": Vector3.ZERO, "yaw": 0.0})
	var glass := Lumen.new()
	_glazing(glass, level)
	list.append({"name": "Glass", "mesh": glass.finish(Lumen.gleam()), "pos": Vector3.ZERO, "yaw": 0.0})
	var vane = new(team, level)
	vane._vane()
	add(list, "Vane0", vane, _tip(0, level))
	for i in range(1, level):
		list.append({"name": VANES[i], "mesh": list[-1].mesh, "pos": _tip(i, level), "yaw": i * 1.1})
	var hoop := Lumen.new()
	hoop.ring(Vector3.ZERO, 0.12, 0.0085, Color(Lumen.beam(team), Lumen.LIGHT))
	var ring := hoop.finish(Lumen.gleam())
	for i in SEATS[level - 1]:
		list.append({"name": RINGS[i], "mesh": ring, "pos": _tip(0, level), "yaw": 0.0})
	return list


static func _roof(level: int) -> float:
	return TOP[level - 1] + 0.055


static func _tip(mast: int, level: int) -> Vector3:
	return Vector3(POLES[mast].x, _roof(level) + POLES[mast].y, ROOF_Z)


## Middle of a desk, on the floor.
static func _seat(index: int, level: int) -> Vector3:
	var count: int = SEATS[level - 1]
	var x := (index - (count - 1) * 0.5) * PITCH
	# The row bends around the wall of light.
	return Vector3((LEFT + RIGHT) * 0.5 + x, FLOOR, 0.13 - x * x * 0.22)


## The moving parts of one building, found once.
class Rig:
	var screens: MeshInstance3D
	var vanes: Array[Node3D] = []
	var rings: Array[Node3D] = []
	var heads: Array[Node3D] = []
	var hands: Array[Node3D] = []
	var foot := 0.0
	var climb := 0.0

	func _init(model: Node3D) -> void:
		screens = model.get_node("Screens")
		for label in VANES:
			if model.has_node(NodePath(label)):
				vanes.append(model.get_node(NodePath(label)))
		for label in RINGS:
			if model.has_node(NodePath(label)):
				rings.append(model.get_node(NodePath(label)))
		for label in HEADS:
			if model.has_node(NodePath(label)):
				heads.append(model.get_node(NodePath(label)))
		for label in HANDS:
			hands.append(model.get_node(NodePath(label)))
		climb = POLES[0].y
		foot = vanes[0].position.y - climb


static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	if not model.has_meta(&"rig"):
		model.set_meta(&"rig", Rig.new(model))
	var rig: Rig = model.get_meta(&"rig")
	var on: bool = state.get("working", false)
	var hackers := mini(state.get("hackers", 0), rig.rings.size()) if on else 0
	rig.screens.set_instance_shader_parameter(&"feed", Vector3(fmod(time, 3600.0), hackers, 1.0 if on else 0.0))
	if on:
		for i in rig.heads.size():
			# From one screen to the other, and now and then up to the wall.
			var glance := sin(time * 0.9 + i * 2.3) + sin(time * 0.37 + i * 4.1)
			rig.heads[i].rotation = Vector3(0.10 * maxf(0.0, sin(time * 0.53 + i * 1.7)), 0.34 * smoothstep(-0.5, 0.5, glance) - 0.17, 0)
		for side in 2:
			# They type in bursts.
			var burst := smoothstep(-0.2, 0.2, sin(time * 1.1 + side * 0.4) + 0.5)
			rig.hands[side].position.y = 0.007 * burst * absf(sin(time * (13.0 + side * 2.0)))
	for i in rig.vanes.size():
		rig.vanes[i].rotation.y = time * (1.15 if i % 2 == 0 else -1.55) + i * 1.1
	for i in rig.rings.size():
		var ring := rig.rings[i]
		ring.visible = i < hackers
		if ring.visible:
			# Evenly spaced, however many there are. They open on the way up.
			var u := fposmod(time * 0.42 + float(i) / hackers, 1.0)
			var wide := (0.45 + 1.0 * u) * smoothstep(0.0, 0.10, u) * (1.0 - smoothstep(0.90, 1.0, u))
			ring.position.y = rig.foot + rig.climb * u * 1.06
			ring.scale = Vector3.ONE * maxf(wide, 0.02)


static func vents(_level: int) -> Array:
	return []


static func fires(level: int) -> Array[Vector3]:
	var spots: Array[Vector3] = [Vector3(-0.60, 0.51, 0.02), Vector3(0.10, FLOOR + 0.02, 0.33), Vector3(0.20, _roof(level), ROOF_Z)]
	return spots


# Light ---------------------------------------------------------------------------

static func _screens(lit: RefCounted, level: int) -> void:
	# A shallow curve of panels. Their picture runs across all of them.
	var low := FLOOR + 0.075
	var high: float = TOP[level - 1] - 0.045
	var half := (RIGHT - LEFT) * 0.5 - 0.045
	var middle := (LEFT + RIGHT) * 0.5
	const PANELS := 8
	var aspect := half * 2.0 / (high - low)
	for i in PANELS:
		var a := float(i) / PANELS
		var b := float(i + 1) / PANELS
		var from := Vector3(middle + (a * 2.0 - 1.0) * half, 0, _bow(a))
		var to := Vector3(middle + (b * 2.0 - 1.0) * half, 0, _bow(b))
		lit.quad(from + Y * high, to + Y * high, to + Y * low, from + Y * low, Color(0, aspect / 8.0, 0), Vector2(a, 0), Vector2(b, 1))
	for i in SEATS[level - 1]:
		var seat := _seat(i, level)
		for s: float in [-1.0, 1.0]:
			var axis := _monitor(s)
			var at := seat + _stand(s) + axis.z * 0.0055
			var x := axis.x * 0.053
			var y := axis.y * 0.037
			lit.quad(at - x + y, at + x + y, at + x - y, at - x - y, Color((i + 1) / 8.0, 0, 0))


static func _bow(u: float) -> float:
	return WALL + 0.018 + pow(u * 2.0 - 1.0, 2.0) * 0.045


## Two screens a desk, angled toward whoever sits there and tipped at the sky.
static func _monitor(side: float) -> Basis:
	return Basis(Y, -side * 0.30) * Basis(X, -0.42)


static func _stand(side: float) -> Vector3:
	return Vector3(side * 0.057, 0.158, -0.082 + 0.008)


static func _glazing(glass: RefCounted, level: int) -> void:
	var tint := Color(0.78, 0.92, 1.0, Lumen.PANE)
	var top := Vector3(0, TOP[level - 1], WALL)
	var eaves := Vector3(0, SILL, STREET)
	for i in 4:
		var a := lerpf(LEFT, RIGHT, i / 4.0)
		var b := lerpf(LEFT, RIGHT, (i + 1) / 4.0)
		glass.quad(top + X * a, top + X * b, eaves + X * b, eaves + X * a, tint, Vector2(i * 0.37, 0), Vector2(i * 0.37 + 0.8, 1))
	glass.quad(eaves + X * LEFT, eaves + X * RIGHT, Vector3(RIGHT, FLOOR + 0.05, STREET), Vector3(LEFT, FLOOR + 0.05, STREET), tint, Vector2.ZERO, Vector2(3, 0.3))
	# The right flank closes the wedge.
	glass.quad(eaves + X * RIGHT, top + X * RIGHT, Vector3(RIGHT, FLOOR + 0.05, WALL), Vector3(RIGHT, FLOOR + 0.05, STREET), tint)


# Building ------------------------------------------------------------------------

func _bureau() -> void:
	lot(1.48, 1.34, PAVING)
	_room()
	_ribs()
	for i in SEATS[rank - 1]:
		_desk(_seat(i, rank))
	_core()
	_lobby()
	for i in rank:
		_pole(i)
	_street()


func _room() -> void:
	var middle := (LEFT + RIGHT) * 0.5
	var wide := RIGHT - LEFT
	var deep := STREET - WALL
	box(Vector3(middle, (GROUND + FLOOR) * 0.5, (STREET + WALL) * 0.5), Vector3(wide + 0.05, FLOOR - GROUND, deep + 0.05), GRAPHITE, 0.012)
	box(Vector3(middle, FLOOR + 0.002, (STREET + WALL) * 0.5), Vector3(wide, 0.008, deep), CARPET)
	# Lit edges follow the row of desks and the foot of the wall.
	for i in 8:
		var a := (i / 8.0 - 0.5) * wide * 0.94
		var b := ((i + 1) / 8.0 - 0.5) * wide * 0.94
		bar(Vector3(middle + a, FLOOR + 0.008, 0.285 - a * a * 0.22), Vector3(middle + b, FLOOR + 0.008, 0.285 - b * b * 0.22), 0.006, lens(TEAL.lightened(0.25)), 0.012)
	box(Vector3(middle, FLOOR + 0.030, WALL + 0.03), Vector3(wide - 0.03, 0.055, 0.07), GRAPHITE)
	# Parapets hold the glass: a low one to the street, a low one to the right.
	box(Vector3(middle, FLOOR + 0.025, STREET), Vector3(wide + 0.03, 0.055, 0.03), accent, 0.004)
	box(Vector3(RIGHT, FLOOR + 0.025, (STREET + WALL) * 0.5), Vector3(0.03, 0.055, deep), accent, 0.004)
	# A solid flank on the left, toward the lobby.
	box(Vector3(LEFT, (FLOOR + SILL) * 0.5 + 0.03, (STREET + WALL) * 0.5), Vector3(0.026, SILL - FLOOR + 0.06, deep), SHELL)


func _ribs() -> void:
	var top: float = TOP[rank - 1]
	for i in 5:
		var x := lerpf(LEFT, RIGHT, i / 4.0)
		var outer := i in [0, 4]
		bar(Vector3(x, SILL, STREET), Vector3(x, top, WALL), 0.020 if outer else 0.011, FRAME if outer else STEEL, 0.022 if outer else 0.012)
		bar(Vector3(x, FLOOR + 0.05, STREET), Vector3(x, SILL, STREET), 0.016, FRAME)
	bar(Vector3(LEFT, SILL, STREET), Vector3(RIGHT, SILL, STREET), 0.018, FRAME)
	var half := Vector3(0, (SILL + top) * 0.5, (STREET + WALL) * 0.5)
	bar(half + X * LEFT, half + X * RIGHT, 0.010, STEEL)
	for u: float in [0.33, 0.67]:
		var z := lerpf(STREET, WALL, u)
		bar(Vector3(RIGHT, FLOOR + 0.05, z), Vector3(RIGHT, lerpf(SILL, top, u), z), 0.012, FRAME)


func _desk(at: Vector3) -> void:
	# A curved console: a middle top and two wings that reach toward the chair.
	# It stands on a lighter round of carpet, so the seats can be counted from afar.
	drum(at + Vector3(0, 0.008, 0.015), 0.122, 0.006, POOL, 20)
	box(at + Vector3(0, 0.088, -0.045), Vector3(0.135, 0.012, 0.085), DESK, 0.003)
	box(at + Vector3(0, 0.045, -0.062), Vector3(0.120, 0.080, 0.014), accent)
	for s: float in [-1.0, 1.0]:
		var turn := Basis(Y, -s * 0.55)
		box(at + Vector3(s * 0.084, 0.088, -0.022), Vector3(0.066, 0.012, 0.082), DESK, 0.003, turn)
		box(at + Vector3(s * 0.088, 0.045, -0.034), Vector3(0.056, 0.080, 0.012), accent, 0, turn)
		var axis := _monitor(s)
		box(at + _stand(s), Vector3(0.116, 0.084, 0.009), BLACK, 0.003, axis)
		bar(at + Vector3(s * 0.05, 0.09, -0.085), at + _stand(s) - axis.z * 0.004, 0.012, DARK)
	box(at + Vector3(0, 0.096, -0.022), Vector3(0.070, 0.005, 0.024), DARK)


## Seen from behind: a chair, a back, a headset. Everyone faces the wall of light.
## They are a little larger than life, like the soldiers outside.
func _hacker(at: Vector3, index: int) -> void:
	var shirt: Color = SHIRTS[index]
	var hips := at + Vector3(0, 0.072, 0.078)
	var lean := Basis(X, -0.16 - 0.07 * (index % 2))
	drum(at + Vector3(0, 0.010, 0.082), 0.036, 0.012, DARK, 8)
	box(at + Vector3(0, 0.036, 0.082), Vector3(0.014, 0.050, 0.014), DECK)
	box(hips - Y * 0.008, Vector3(0.080, 0.014, 0.074), DARK, 0.006)
	box(hips + Vector3(0, 0.032, 0.042), Vector3(0.064, 0.056, 0.012), DARK, 0.008)
	box(hips + lean * Vector3(0, 0.054, 0.002), Vector3(0.078, 0.100, 0.044), shirt, 0.012, lean, 0.007)
	for s: float in [-1.0, 1.0]:
		var shoulder := hips + lean * Vector3(s * 0.044, 0.088, -0.004)
		bar(shoulder, hips + Vector3(s * 0.060, 0.042, -0.034), 0.022, shirt)
		bar(hips + Vector3(s * 0.021, 0.004, 0), hips + Vector3(s * 0.024, 0.0, -0.070), 0.026, CARPET.lightened(0.16))


static func _neck(at: Vector3, index: int) -> Vector3:
	return at + Vector3(0, 0.072, 0.078) + Basis(X, -0.16 - 0.07 * (index % 2)) * Vector3(0, 0.137, 0)


## Hair and a headset, around the top of the neck.
func _head(index: int) -> void:
	box(Y * -0.006, Vector3(0.044, 0.044, 0.044), SKIN, 0.010)
	box(Vector3(0, 0.012, 0.006), Vector3(0.052, 0.036, 0.046), HAIR[index], 0.012)
	bar(Vector3(-0.027, 0.032, -0.002), Vector3(0.027, 0.032, -0.002), 0.008, accent)
	for s: float in [-1.0, 1.0]:
		box(Vector3(s * 0.028, 0.004, -0.002), Vector3(0.010, 0.026, 0.024), accent, 0.003)


func _hand(at: Vector3, side: int) -> void:
	var hips := at + Vector3(0, 0.072, 0.078)
	bar(hips + Vector3(side * 0.060, 0.042, -0.034), hips + Vector3(side * 0.026, 0.032, -0.088), 0.017, SKIN)


## The dark block behind the wall of light: machines, cooling, and the masts on top.
func _core() -> void:
	var roof := _roof(rank)
	var middle := (LEFT + RIGHT) * 0.5
	var wide := RIGHT - LEFT + 0.03
	var back := -0.625
	var deep := WALL - back
	var at := Vector3(middle, 0, (WALL + back) * 0.5)
	box(at + Y * (GROUND + 0.045), Vector3(wide + 0.03, 0.09, deep + 0.03), PLINTH, 0.008)
	box(at + Y * ((GROUND + roof) * 0.5), Vector3(wide, roof - GROUND, deep), SHELL, 0.004)
	# The owner's color frames the roof, where every camera sees it.
	box(at + Y * (roof - 0.020), Vector3(wide + 0.026, 0.060, deep + 0.026), accent, 0.010)
	box(at + Y * (roof + 0.008), Vector3(wide - 0.05, 0.010, deep - 0.05), GRAPHITE)
	box(Vector3(middle, TOP[rank - 1] - 0.020, WALL + 0.014), Vector3(wide - 0.03, 0.030, 0.050), FRAME, 0.004)
	for i in 7:
		# Louvred machine bays at the back, one in three with its lamps on.
		var x := LEFT + 0.07 + i * (RIGHT - LEFT - 0.14) / 6.0
		box(Vector3(x, (GROUND + roof) * 0.5 + 0.02, back - 0.008), Vector3(0.022, roof - GROUND - 0.12, 0.022), trim)
		if i < 6:
			for j in 2 + rank:
				box(Vector3(x + 0.085, GROUND + 0.15 + j * 0.125, back - 0.004), Vector3(0.115, 0.082, 0.010), SOOT)
				if (i + j) % 3 == 0:
					box(Vector3(x + 0.085, GROUND + 0.175 + j * 0.125, back - 0.010), Vector3(0.080, 0.010, 0.005), lens(TEAL.lightened(0.2)))
	for i in 1 + rank:
		grate(Vector3(RIGHT + 0.017, GROUND + 0.16 + i * 0.17, at.z), 0.22, 0.10, 5, Basis(-Z, X, -Y))
	kit_ladder(Vector3(LEFT - 0.022, GROUND + 0.25, -0.54), roof - GROUND - 0.25, -X)
	# Machines this busy need cold air.
	kit_cooler(Vector3(0.205, roof + 0.012, ROOF_Z), Vector3(0.13, 0.06, 0.16))
	if rank < 3:
		kit_cooler(Vector3(-0.345, roof + 0.012, ROOF_Z), Vector3(0.13, 0.06, 0.16))
	_sign(Vector3(0.580, roof + 0.016, ROOF_Z) if rank > 1 else Vector3(-0.07, roof + 0.016, ROOF_Z))


## The Bureau's own sign, flat on the roof: a keyhole in a broken ring.
func _sign(at: Vector3) -> void:
	const SIDES := 12
	for i in SIDES:
		if i % 4 == 1:
			continue
		var a := Basis(Y, (i - 0.5) * TAU / SIDES).z * 0.088
		var b := Basis(Y, (i + 0.5) * TAU / SIDES).z * 0.088
		bar(at + a, at + b, 0.006, MARK, 0.016)
	drum(at - Z * 0.018, 0.026, 0.006, MARK, 10)
	for s: float in [-1.0, 1.0]:
		bar(at + Vector3(0, 0, -0.006), at + Vector3(s * 0.012, 0, 0.050), 0.006, MARK, 0.016)


func _pole(index: int) -> void:
	var tip := _tip(index, rank)
	var tall: float = POLES[index].y
	var foot := tip - Y * tall
	box(foot + Y * 0.018, Vector3(0.11, 0.036, 0.11), DECK, 0.014)
	lathe(foot + Y * 0.03, [Vector2(0.040, 0), Vector2(0.026, 0.05), Vector2(0.018, tall * 0.55), Vector2(0.012, tall - 0.05)], [accent, FRAME, FRAME], 10)
	for i in 3:
		# Collars, the steps the rings climb by.
		drum(foot + Y * (0.16 + i * (tall - 0.22) / 2.6), 0.027 - i * 0.003, 0.016, SOOT, 10)
	drum(tip - Y * 0.016, 0.020, 0.020, SOOT, 10)


## Two bowed panels on a crossarm. It looks nothing like the Radar Station's dish.
func _vane() -> void:
	drum(Y * 0.006, 0.022, 0.030, SOOT, 10)
	bar(X * -0.135, X * 0.135, 0.016, FRAME)
	bar(Vector3(-0.10, 0.0, 0), Vector3(0, 0.055, 0), 0.007, ZINC)
	bar(Vector3(0.10, 0.0, 0), Vector3(0, 0.055, 0), 0.007, ZINC)
	bar(Vector3(0, 0.01, 0), Vector3(0, 0.07, 0), 0.010, ZINC)
	box(Y * 0.078, Vector3(0.018, 0.018, 0.018), lens(BEACON))
	for s: float in [-1.0, 1.0]:
		for i in 3:
			# Each panel curves along the circle it sweeps.
			var turn := Basis(Y, s * (i - 1) * 0.42)
			box(Vector3(s * (0.140 - absf(i - 1.0) * 0.008), 0.0, (i - 1) * 0.047), Vector3(0.010, 0.125, 0.050), WHITE, 0, turn)
		box(Vector3(s * 0.147, 0, 0), Vector3(0.006, 0.030, 0.09), accent)


## Where people and Field Operators come and go.
func _lobby() -> void:
	var tall := 0.36
	var at := Vector3(-0.595, GROUND, 0.045)
	box(at + Y * 0.03, Vector3(0.235, 0.06, 0.56), PLINTH, 0.008)
	box(at + Y * (tall * 0.5), Vector3(0.215, tall, 0.54), SHELL, 0.004)
	box(at + Y * (tall - 0.008), Vector3(0.235, 0.044, 0.56), accent, 0.008)
	box(at + Y * (tall + 0.014), Vector3(0.195, 0.008, 0.52), GRAPHITE)
	var front := at + Z * 0.27
	box(front + Y * 0.115, Vector3(0.130, 0.215, 0.010), SOOT)
	for s: float in [-1.0, 1.0]:
		box(front + Vector3(s * 0.030, 0.108, 0.006), Vector3(0.052, 0.195, 0.006), lens(Color("d9a866").darkened(0.12)))
		bar(front + Vector3(s * 0.085, 0, 0.085), front + Vector3(s * 0.085, 0.245, 0.085), 0.012, FRAME)
	box(front + Vector3(0, 0.250, 0.050), Vector3(0.205, 0.016, 0.115), accent, 0.005)
	for i in 3:
		kit_window(at + Vector3(-0.108, 0.20, -0.15 + i * 0.15), 0.09, 0.10, 1, -X)
	kit_cooler(at + Vector3(0.0, tall + 0.016, -0.14), Vector3(0.13, 0.055, 0.15))
	# Cables leave the lobby roof for the masts.
	for i in 3:
		tube(at + Vector3(0.02 + i * 0.022, tall + 0.03, -0.24), at + Vector3(0.02 + i * 0.022, tall + 0.03, 0.16), 0.007, [SAFETY, ZINC, SOOT][i], 5)
	if rank > 1:
		lathe(at + Vector3(-0.03, tall + 0.016, 0.10), [Vector2(0.055, 0), Vector2(0.060, 0.03), Vector2(0.052, 0.065), Vector2(0.030, 0.088), Vector2(0.006, 0.096)],
			[DECK, WHITE, WHITE, WHITE], 12)


func _street() -> void:
	# A paved walk to the door, and a dark pool of cable hatches before the glass.
	box(Vector3(-0.595, GROUND + 0.002, 0.475), Vector3(0.20, 0.008, 0.29), PRECAST)
	for i in 4:
		var x := LEFT + 0.16 + i * 0.285
		box(Vector3(x, GROUND + 0.003, 0.565), Vector3(0.20, 0.008, 0.075), DECK)
		box(Vector3(x, GROUND + 0.006, 0.565), Vector3(0.17, 0.006, 0.012), SOOT)
	for i in 5:
		drum(Vector3(LEFT + 0.02 + i * 0.285, GROUND + 0.035, 0.605), 0.012, 0.07, FRAME, 8)
		drum(Vector3(LEFT + 0.02 + i * 0.285, GROUND + 0.072, 0.605), 0.0125, 0.008, lens(TEAL.lightened(0.3)), 8)
