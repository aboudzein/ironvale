extends "res://client/models/machinery.gd"
## Freight Terminal. Shipping containers in coloured stacks, a warehouse with
## truck docks at the front, and forklifts that take pallets from a covered store
## across the yard and in through the side door. A lit board on the roof shows the
## trade: a green arrow up for goods going out, a blue one down for goods coming
## in, and while nothing moves a crate between both, dimmed. It has a face to either side.
##
## Level two adds a dock, a forklift and another row of boxes. Level three piles
## the yard high and puts a second floor on the warehouse.
##
## Positive Z faces the road.

const HEIGHT := [0.82, 0.90, 1.08]
const MAST := [Vector3(-0.765, 0.10, -0.68), 1.24, Vector2(0.42, 0.25)]
const LOOSE := ["Fork*", "Load*", "Sell", "Buy", "Hold"]
## Where the tail of a truck meets each dock, by level, with its bed along Z.
const DOCKS := [[Vector3(0.45, 0, 0.17)], [Vector3(0.30, 0, 0.17), Vector3(0.61, 0, 0.17)], [Vector3(0.30, 0, 0.17), Vector3(0.61, 0, 0.17)]]
const GROUND := 0.124
const YARD := Color("5f6163", 0.96)
const WALL := Color("a9aba4", 0.92)
const TERRACOTTA := Color("b5562f", 0.92)
const CREAM := Color("cbc3ad", 0.92)
const SEA := Color("3d8279", 0.92)
const SLATE := Color("59636b", 0.92)
const TIMBER := Color("94724a", 0.93)
const GREEN := Color("7dff8a")
const BLUE_LIGHT := Color("6fc6ff")
const AMBER := Color("ffb52e")

## A shipping container, lying along X.
const BOX := Vector3(0.345, 0.128, 0.126)
## The warehouse: its sides, its back and front, and its eaves by level.
const LEFT := 0.15
const RIGHT := 0.755
const BACK := -0.655
const FRONT := 0.13
const EAVES := [0.42, 0.50, 0.68]
## The forklifts' round: two straight lanes joined by half circles, out of sight
## in the store at one end and in the warehouse at the other.
const WEST := -0.665
const EAST := 0.24
const LANE := -0.030
const TURN := 0.085
const PACE := 0.26
## Without power they pull over to the edge of their lane, while the current that is
## left still moves them, and pull out again when it returns.
const SHOULDER := 0.078
const PULLS_OVER := 0.60
const PULLS_OUT := 1.1
## Stacks behind the lanes, as containers on top of each other.
const STACKS := [
	[[1, 2, 1], [2, 1, 1]],
	[[3, 2, 1], [2, 3, 2]],
	[[4, 3, 2], [3, 4, 3]],
]


static func parts(level: int, team: Color) -> Array:
	var list := []
	var body = new(team, level)
	body._terminal()
	add(list, "Body", body)
	for trade in ["Hold", "Sell", "Buy"]:
		var sign = new(team, level)
		sign._symbol(trade)
		add(list, trade, sign, _board_at(level))
	var fork = new(team, level)
	fork._forklift()
	var truck: ArrayMesh = fork.finish()
	for i in mini(level, 2):
		list.append({"name": "Fork%d" % i, "mesh": truck, "pos": Vector3.ZERO, "yaw": 0.0})
		var cargo = new(team, level)
		cargo._pallet(i)
		add(list, "Load%d" % i, cargo)
	return list


static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	# The board goes dark with the power. Forklifts stop wherever they are.
	var trade: String = state.get("trade", "hold")
	var lit: bool = state.get("working", false)
	var selling := lit and trade == "sell"
	var buying := lit and trade == "buy"
	(model.get_node(^"Sell") as Node3D).visible = selling
	(model.get_node(^"Buy") as Node3D).visible = buying
	(model.get_node(^"Hold") as Node3D).visible = lit and not selling and not buying
	if not model.has_meta(&"drivers"):
		model.set_meta(&"drivers", Drivers.new(model))
	model.get_meta(&"drivers").pose(time, lit, state.has("working"))


static func rests(state: Dictionary) -> bool:
	return not state.get("working", false)


## The forklifts of one terminal, and when they were last told to stop or go on.
class Drivers:
	var _forks: Array[Node3D] = []
	var _loads: Array[Node3D] = []
	var _on := false
	var _fresh := true
	var _since := 0.0
	var _last := 0.0
	var _from := 1.0


	func _init(model: Node3D) -> void:
		for i in 2:
			if model.has_node("Fork%d" % i):
				_forks.append(model.get_node("Fork%d" % i))
				_loads.append(model.get_node("Load%d" % i))


	func pose(time: float, on: bool, known: bool) -> void:
		if not known or _fresh:
			_on = on
			_from = 0.0 if on else 1.0
			_since = time
			_fresh = not known
		elif on != _on:
			# Count from the last look, as nobody may have been watching.
			_from = _aside(_last)
			_on = on
			_since = minf(_last, time)
		_last = time
		var aside := _aside(time)
		for i in _forks.size():
			_round(_forks[i], _loads[i], time * PACE + i * (EAST - WEST + PI * TURN + 0.17), aside)


	func _aside(time: float) -> float:
		return move_toward(_from, 0.0 if _on else 1.0, maxf(0.0, time - _since) / (PULLS_OUT if _on else PULLS_OVER))


	## Put one forklift on the round. It carries a pallet on the lane to the warehouse
	## and returns with empty forks.
	static func _round(fork: Node3D, cargo: Node3D, travelled: float, aside: float) -> void:
		var run := EAST - WEST
		var bend := PI * TURN
		var s := fposmod(travelled, 2.0 * (run + bend))
		var at := Vector3(WEST + s, GROUND + 0.002, LANE - TURN)
		var turn := 0.0
		if s >= 2.0 * run + bend:
			turn = (s - 2.0 * run - bend) / TURN + PI
			at.x = WEST
		elif s >= run + bend:
			turn = PI
			at.x = EAST - (s - run - bend)
		elif s >= run:
			turn = (s - run) / TURN
			at.x = EAST
		if turn > 0.0:
			at.x += sin(turn) * TURN
			at.z = LANE - cos(turn) * TURN
		if aside > 0.0:
			# There is no shoulder under a roof, so those keep to their lane.
			var clear := smoothstep(-0.56, -0.46, at.x) * (1.0 - smoothstep(0.02, 0.12, at.x))
			at.z += signf(at.z - LANE) * SHOULDER * clear * smoothstep(0.0, 1.0, aside)
			turn -= 0.45 * clear * sin(aside * PI)
		fork.transform = Transform3D(Basis(Vector3.UP, -turn), at)
		cargo.transform = fork.transform
		cargo.visible = s < run + bend * 0.5 or s > 2.0 * run + bend * 1.5


static func _board_at(level: int) -> Vector3:
	return Vector3((LEFT + RIGHT) * 0.5, HEIGHT[level - 1] - 0.145, -0.11)


static func vents(_level: int) -> Array:
	return []


static func fires(level: int) -> Array[Vector3]:
	return [Vector3(-0.50, GROUND + BOX.y * STACKS[level - 1][0][0], -0.56), Vector3(-0.14, GROUND + BOX.y * STACKS[level - 1][1][1], -0.42),
		Vector3(0.46, EAVES[level - 1] + 0.04, -0.34)]


# Yard -------------------------------------------------------------------------

func _terminal() -> void:
	lot(1.66, 1.50, YARD)
	_stacks()
	_store()
	_lanes()
	_warehouse()
	_board()
	_forecourt()
	_light(Vector3(-0.77, GROUND, 0.19))
	if rank > 1:
		_light(Vector3(0.795, GROUND, 0.66))


func _stacks() -> void:
	var colours := [accent, TERRACOTTA, CREAM, SEA, accent, SLATE, TERRACOTTA, accent, CREAM, SEA]
	var plan: Array = STACKS[rank - 1]
	for column in 2:
		for row in 3:
			var at := Vector3(-0.555 + column * 0.385, GROUND, -0.610 + row * 0.150)
			_frame_on_ground(at)
			for story: int in plan[column][row]:
				# Nobody stacks them perfectly square.
				var askew := 0.012 * sin(column * 3.1 + row * 2.3 + story * 1.9)
				_container(at + Vector3(askew, story * BOX.y, askew * 0.4), colours[(column * 4 + row * 3 + story * 2 + rank) % colours.size()])


## Painted corners of a stacking place.
func _frame_on_ground(at: Vector3) -> void:
	for s: float in [-1.0, 1.0]:
		stripe(at + Vector3(s * 0.182, 0, -0.066), at + Vector3(s * 0.182, 0, 0.066), 0.007)


func _container(at: Vector3, colour: Color, axis := Basis.IDENTITY) -> void:
	var middle := at + Y * (BOX.y * 0.5 + 0.002)
	box(middle, BOX - Vector3(0.012, 0.010, 0.010), colour, 0, axis)
	var dark := kit_coat(Color(colour, 1.0).darkened(0.30), FINISH_METAL)
	for s: float in [-1.0, 1.0]:
		# Corner posts, the door end and a rail along either edge of the roof.
		for z: float in [-1.0, 1.0]:
			box(middle + axis * Vector3(s * (BOX.x * 0.5 - 0.007), 0, z * (BOX.z * 0.5 - 0.006)), Vector3(0.014, BOX.y - 0.004, 0.012), dark, 0, axis)
		box(middle + axis * Vector3(0, BOX.y * 0.5 - 0.006, s * (BOX.z * 0.5 - 0.005)), Vector3(BOX.x - 0.02, 0.011, 0.010), dark, 0, axis)
		box(middle + axis * Vector3(BOX.x * 0.5 - 0.003, 0, s * 0.028), Vector3(0.006, BOX.y * 0.76, 0.045), dark.lightened(0.12), 0, axis)
	# A pale panel stands for the shipper's name.
	box(middle + axis * Vector3(-0.05, BOX.y * 0.5 - 0.003, 0), Vector3(0.10, 0.004, 0.055), MARK.darkened(0.08), 0, axis)
	box(middle + axis * Vector3(-0.05, 0.012, BOX.z * 0.5 - 0.003), Vector3(0.10, 0.036, 0.004), MARK.darkened(0.08), 0, axis)


## A lean-to for pallets, open toward the yard. Forklifts turn around inside.
func _store() -> void:
	var middle := Vector3(-0.690, GROUND, LANE)
	box(middle + Vector3(-0.108, 0.115, 0), Vector3(0.016, 0.23, 0.35), WALL)
	for s: float in [-1.0, 1.0]:
		box(middle + Vector3(-0.005, 0.115, s * 0.172), Vector3(0.20, 0.23, 0.014), WALL)
		box(middle + Vector3(0.098, 0.115, s * 0.172), Vector3(0.022, 0.24, 0.024), SAFETY)
	var tilt := Basis(Z, 0.14)
	box(middle + Vector3(0.002, 0.248, 0), Vector3(0.262, 0.018, 0.39), accent, 0.004, tilt)
	for i in 4:
		box(middle + Vector3(0.002, 0.259, (i - 1.5) * 0.095), Vector3(0.262, 0.008, 0.012), trim, 0, tilt)
	box(middle + Vector3(0.0, 0.004, 0), Vector3(0.20, 0.008, 0.33), SOOT)
	box(middle + Vector3(0.122, 0.222, 0), Vector3(0.008, 0.010, 0.25), lens(WHITE_LIGHT))


func _lanes() -> void:
	for z: float in [LANE - TURN - 0.062, LANE + TURN + 0.062]:
		stripe(Vector3(-0.57, GROUND, z), Vector3(LEFT - 0.01, GROUND, z), 0.009, SAFETY)
	for i in 6:
		stripe(Vector3(-0.53 + i * 0.115, GROUND, LANE), Vector3(-0.48 + i * 0.115, GROUND, LANE), 0.007, MARK)


# Warehouse ----------------------------------------------------------------------

func _warehouse() -> void:
	var eaves: float = EAVES[rank - 1]
	var middle := Vector3((LEFT + RIGHT) * 0.5, 0, (BACK + FRONT) * 0.5)
	var wide := RIGHT - LEFT
	var deep := FRONT - BACK
	box(middle + Y * (GROUND + 0.025), Vector3(wide + 0.02, 0.05, deep + 0.02), PRECAST, 0.008)
	# The side door for forklifts is left open in the western wall.
	var gap := 0.175
	var from := LANE - gap
	var to := FRONT
	var head := GROUND + 0.21
	box(Vector3(middle.x + 0.05, (GROUND + eaves) * 0.5, middle.z), Vector3(wide - 0.10, eaves - GROUND, deep), WALL)
	box(Vector3(LEFT + 0.05, (GROUND + eaves) * 0.5, (BACK + from) * 0.5), Vector3(0.10, eaves - GROUND, from - BACK), WALL)
	box(Vector3(LEFT + 0.05, (head + eaves) * 0.5, (from + to) * 0.5), Vector3(0.10, eaves - head, to - from), WALL)
	box(Vector3(LEFT + 0.103, (GROUND + head) * 0.5, (from + to) * 0.5), Vector3(0.008, head - GROUND, to - from), BLACK)
	box(Vector3(LEFT + 0.05, GROUND + 0.053, (from + to) * 0.5), Vector3(0.10, 0.004, to - from), SOOT)
	box(Vector3(LEFT - 0.006, head + 0.012, (from + to) * 0.5), Vector3(0.016, 0.028, to - from), SAFETY)
	box(Vector3(LEFT + 0.008, GROUND + 0.105, to - 0.012), Vector3(0.024, 0.21, 0.024), SAFETY)
	box(Vector3(LEFT + 0.05, head - 0.006, (from + to) * 0.5), Vector3(0.05, 0.010, 0.20), lens(WHITE_LIGHT))
	# A shallow ridge, deck ribs and the owner's colour along the whole roof.
	box(Vector3(middle.x, eaves + 0.010, middle.z), Vector3(wide + 0.045, 0.026, deep + 0.045), trim, 0.010)
	for s: float in [-1.0, 1.0]:
		var slope := Basis(Z, -s * 0.10)
		box(Vector3(middle.x + s * wide * 0.25, eaves + 0.034, middle.z), Vector3(wide * 0.515, 0.018, deep + 0.02), accent, 0, slope)
		for i in 5:
			box(Vector3(middle.x + s * wide * 0.25, eaves + 0.045, middle.z + (i - 2) * deep * 0.21), Vector3(wide * 0.50, 0.008, 0.013), trim, 0, slope)
		box(Vector3(middle.x + s * wide * 0.26, eaves + 0.045, BACK + 0.14), Vector3(wide * 0.26, 0.010, 0.11), GLASS.lightened(0.12), 0, slope)
	box(Vector3(middle.x, eaves + 0.051, middle.z), Vector3(0.030, 0.016, deep + 0.03), trim)
	if rank > 2:
		# The upper floor has a row of lit offices over the docks.
		for s: float in [-1.0, 1.0]:
			box(Vector3(middle.x, eaves - 0.20 + s * 0.055, FRONT + 0.004), Vector3(wide + 0.01, 0.012, 0.016), trim)
		kit_window(Vector3(middle.x, eaves - 0.135, FRONT + 0.006), wide - 0.08, 0.085, 6, Z, WHITE_LIGHT.darkened(0.12))
		kit_window(Vector3(RIGHT + 0.006, eaves - 0.135, middle.z + 0.05), deep * 0.72, 0.085, 7, X, WHITE_LIGHT.darkened(0.2))
	for i in 3:
		box(Vector3(RIGHT + 0.004, GROUND + 0.19, BACK + 0.16 + i * 0.22), Vector3(0.010, 0.075, 0.12), GLASS)
	var docks: Array = DOCKS[rank - 1]
	for i in docks.size():
		_dock(docks[i].x, i)
	if rank == 1:
		kit_door(Vector3(0.235, GROUND + 0.02, FRONT + 0.006))


## A loading door with its rubber shelter, leveller and bumpers, and a marked bay.
func _dock(x: float, index: int) -> void:
	var at := Vector3(x, GROUND, FRONT)
	box(at + Vector3(0, 0.155, 0.006), Vector3(0.185, 0.185, 0.016), BLACK)
	for i in 4:
		box(at + Vector3(0, 0.226 - i * 0.022, 0.012), Vector3(0.155, 0.019, 0.010), ZINC if i % 2 else ZINC.darkened(0.14))
	box(at + Vector3(0, 0.110, 0.014), Vector3(0.15, 0.065, 0.004), lens(WHITE_LIGHT.darkened(0.35)))
	for s: float in [-1.0, 1.0]:
		box(at + Vector3(s * 0.096, 0.155, 0.018), Vector3(0.024, 0.19, 0.040), SOOT, 0.004)
		box(at + Vector3(s * 0.064, 0.040, 0.022), Vector3(0.030, 0.036, 0.028), SOOT)
		stripe(at + Vector3(s * 0.135, 0, 0.05), at + Vector3(s * 0.135, 0, 0.57), 0.012, SAFETY)
		box(at + Vector3(s * 0.128, 0.258, 0.016), Vector3(0.016, 0.022, 0.014), lens(GREEN if s > 0 else BEACON))
	box(at + Vector3(0, 0.258, 0.026), Vector3(0.216, 0.022, 0.054), accent, 0.004)
	box(at + Vector3(0, 0.060, 0.026), Vector3(0.13, 0.010, 0.05), DECK)
	hazard(at + Vector3(0, 0.002, 0.065), 0.25, 0.022, 7)
	numeral(at + Vector3(0, 0.002, 0.46), index + 1, 0.10)


# Board --------------------------------------------------------------------------

const BOARD := Vector2(0.52, 0.34)
const LEAN := 0.62


## Two dark faces leaning together over the ridge, each readable from its side.
func _board() -> void:
	var at := _board_at(rank)
	var roof: float = EAVES[rank - 1] + 0.05
	for side in 2:
		var face := _face_of(side)
		var middle := at + _before(side)
		box(middle + face.z * -0.012, Vector3(BOARD.x, BOARD.y, 0.022), SOOT, 0.006, face)
		box(middle + face.z * 0.001, Vector3(BOARD.x - 0.035, BOARD.y - 0.035, 0.005), Color("0f1417", 0.93), 0, face)
		for s: float in [-1.0, 1.0]:
			box(middle + face * Vector3(0, s * (BOARD.y * 0.5 - 0.006), 0.002), Vector3(BOARD.x + 0.01, 0.016, 0.014), accent, 0, face)
			box(middle + face * Vector3(s * (BOARD.x * 0.5 - 0.004), 0, 0.002), Vector3(0.016, BOARD.y, 0.014), accent, 0, face)
	for s: float in [-1.0, 1.0]:
		var foot := at + Vector3(s * BOARD.x * 0.36, 0, 0)
		for z: float in [-0.150, 0.150]:
			bar(Vector3(foot.x, roof - 0.03, at.z + z), foot + Vector3(0, 0.02, z * 0.45), 0.016, ZINC)
	box(at + Y * (BOARD.y * 0.5 * cos(LEAN) + 0.004), Vector3(BOARD.x + 0.02, 0.018, 0.034), accent, 0.004)


static func _face_of(side: int) -> Basis:
	return Basis(Y, side * PI) * Basis(X, -LEAN)


## The middle of one face. Both lean back until they meet at the top.
static func _before(side: int) -> Vector3:
	return Z * ((1.0 - side * 2.0) * (BOARD.y * 0.5 * sin(LEAN) + 0.012))


func _symbol(trade: String) -> void:
	for side in 2:
		var face := _face_of(side)
		var at := _before(side) + face.z * 0.006
		match trade:
			"Sell": _arrow(at, face, 1.0, GREEN)
			"Buy": _arrow(at, face, -1.0, BLUE_LIGHT)
			"Hold":
				_offer(at, face)


## Open for trade: a crate, with one small arrow up and one down beside it.
func _offer(at: Vector3, face: Basis) -> void:
	var wood := lens(AMBER.darkened(0.52))
	var gap := Color("0f1417", 0.93)
	box(at, Vector3(0.150, 0.150, 0.007), wood, 0, face)
	for s: float in [-1.0, 1.0]:
		box(at + face * Vector3(0, s * 0.028, 0.0015), Vector3(0.122, 0.007, 0.006), gap, 0, face)
		box(at + face * Vector3(s * 0.043, 0, 0.0015), Vector3(0.007, 0.150, 0.006), gap, 0, face)
		# The Union turns green and blue lamps into open flame, so its own start as embers.
		var ours := accent.b > accent.r
		var colour := lens((GREEN if s < 0 else BLUE_LIGHT).darkened(0.58) if ours else Color("7d3a14"))
		var way := -s
		box(at + face * Vector3(s * 0.165, -0.036 * way, 0), Vector3(0.044, 0.076, 0.007), colour, 0, face)
		_face([at + face * Vector3(s * 0.165 - 0.060 * way, 0.0, 0.0035), at + face * Vector3(s * 0.165, 0.080 * way, 0.0035), at + face * Vector3(s * 0.165 + 0.060 * way, 0.0, 0.0035)], colour)


## A broad arrow, up for goods going out and down for goods coming in. Small marks
## beside it stand for alloy on the left and money on the right.
func _arrow(at: Vector3, face: Basis, way: float, colour: Color) -> void:
	box(at + face * Vector3(0, -0.068 * way, 0), Vector3(0.090, 0.130, 0.008), lens(colour), 0, face)
	var head := PackedVector3Array([at + face * Vector3(-0.125 * way, -0.006 * way, 0.004), at + face * Vector3(0, 0.138 * way, 0.004),
		at + face * Vector3(0.125 * way, -0.006 * way, 0.004)])
	_face(head, lens(colour))
	var goods := lens(colour.darkened(0.25))
	for i in 3:
		box(at + face * Vector3(-0.190 + (0.5 if i == 2 else float(i)) * 0.050 - 0.006, -0.085 + (0.038 if i == 2 else 0.0), 0), Vector3(0.042, 0.030, 0.007), goods, 0, face)
	tube(at + face * Vector3(0.182, -0.075, -0.004), at + face * Vector3(0.182, -0.075, 0.004), 0.036, goods, 14)
	tube(at + face * Vector3(0.182, -0.075, 0.003), at + face * Vector3(0.182, -0.075, 0.006), 0.019, Color("0f1417", 0.93), 12)


# Front of the yard ------------------------------------------------------------------

func _forecourt() -> void:
	var rows := [Vector3(-0.555, GROUND, 0.315), Vector3(-0.170, GROUND, 0.315), Vector3(-0.555, GROUND, 0.475), Vector3(-0.170, GROUND, 0.475)]
	for at: Vector3 in rows:
		_frame_on_ground(at)
	match rank:
		1:
			_timber(Vector3(-0.60, GROUND, 0.33), 2)
			_timber(Vector3(-0.44, GROUND, 0.33), 1)
			_drums(Vector3(-0.17, GROUND, 0.34))
		2:
			_container(rows[0], TERRACOTTA)
			_container(rows[2], accent)
			_container(rows[0] + Y * BOX.y, CREAM)
			_timber(Vector3(-0.25, GROUND, 0.33), 2)
			_drums(Vector3(-0.09, GROUND, 0.36))
		3:
			_container(rows[0], SEA)
			_container(rows[0] + Y * BOX.y, accent)
			_container(rows[1], TERRACOTTA)
			_container(rows[2], CREAM)
			_container(rows[2] + Y * BOX.y, TERRACOTTA)
			_container(rows[3], accent)
			_timber(Vector3(-0.02, GROUND + BOX.y * 0.0, 0.65), 1)
	# A weighbridge and the gatehouse at the corner by the road.
	box(Vector3(-0.44, GROUND + 0.004, 0.655), Vector3(0.28, 0.010, 0.085), DECK, 0.004)
	hazard(Vector3(-0.44, GROUND + 0.010, 0.607), 0.28, 0.012, 9)
	var hut := Vector3(-0.705, GROUND, 0.64)
	box(hut + Y * 0.075, Vector3(0.11, 0.15, 0.10), MARK, 0.006)
	box(hut + Y * 0.158, Vector3(0.14, 0.018, 0.13), accent, 0.006)
	box(hut + Vector3(0.056, 0.095, 0), Vector3(0.004, 0.055, 0.075), lens(WHITE_LIGHT.darkened(0.15)))
	box(hut + Vector3(0, 0.095, 0.051), Vector3(0.082, 0.055, 0.004), lens(WHITE_LIGHT.darkened(0.15)))


func _timber(at: Vector3, high: int) -> void:
	for i in high:
		_crate(at + Y * i * 0.088, i % 2 == 0)


func _crate(at: Vector3, banded := true) -> void:
	for s in [-1, 0, 1]:
		box(at + Vector3(0, 0.008, s * 0.040), Vector3(0.10, 0.014, 0.014), TIMBER.darkened(0.25))
	box(at + Y * 0.050, Vector3(0.094, 0.070, 0.094), TIMBER if banded else CREAM, 0.004)
	for s: float in [-1.0, 1.0]:
		box(at + Vector3(s * 0.026, 0.050, 0), Vector3(0.010, 0.073, 0.097), SOOT if banded else accent)


func _drums(at: Vector3) -> void:
	for i in 6:
		var spot := at + Vector3((i % 3 - 1) * 0.052, 0.036, (i / 3) * 0.052)
		drum(spot, 0.024, 0.072, SEA if i % 2 else TERRACOTTA, 9)
		drum(spot + Y * 0.034, 0.020, 0.008, ZINC, 9)


func _light(at: Vector3) -> void:
	drum(at + Y * 0.02, 0.030, 0.04, PRECAST, 8)
	tube(at, at + Y * 0.52, 0.010, ZINC, 7, 0.007)
	box(at + Vector3(signf(-at.x) * 0.020, 0.53, 0), Vector3(0.060, 0.020, 0.075), SOOT, 0, Basis(Z, signf(at.x) * 0.5))
	box(at + Vector3(signf(-at.x) * 0.024, 0.519, 0), Vector3(0.046, 0.008, 0.060), lens(WHITE_LIGHT), 0, Basis(Z, signf(at.x) * 0.5))


# Forklifts ---------------------------------------------------------------------------

## Forks along +X, drawn a size larger than life like everyone who works here.
func _forklift() -> void:
	box(Vector3(-0.020, 0.040, 0), Vector3(0.100, 0.046, 0.070), SAFETY, 0.008)
	box(Vector3(-0.064, 0.058, 0), Vector3(0.032, 0.050, 0.066), SOOT, 0.008)
	for x: float in [-0.052, 0.020]:
		for s: float in [-1.0, 1.0]:
			tube(Vector3(x, 0.018, s * 0.028), Vector3(x, 0.018, s * 0.042), 0.018, RUBBER, 9)
	# Overhead guard in the owner's colour, and the driver under it.
	for x: float in [-0.056, 0.022]:
		for s: float in [-1.0, 1.0]:
			bar(Vector3(x, 0.060, s * 0.030), Vector3(x * 0.85, 0.146, s * 0.028), 0.006, SOOT)
	box(Vector3(-0.016, 0.149, 0), Vector3(0.082, 0.009, 0.070), accent, 0.003)
	box(Vector3(-0.022, 0.086, 0), Vector3(0.024, 0.044, 0.032), TERRACOTTA)
	box(Vector3(-0.020, 0.117, 0), Vector3(0.020, 0.020, 0.020), MARK)
	for s: float in [-1.0, 1.0]:
		bar(Vector3(0.036, 0.012, s * 0.022), Vector3(0.036, 0.150, s * 0.022), 0.008, ZINC)
		box(Vector3(0.082, 0.018, s * 0.020), Vector3(0.088, 0.005, 0.011), ZINC)
	bar(Vector3(0.036, 0.148, -0.022), Vector3(0.036, 0.148, 0.022), 0.008, ZINC)
	box(Vector3(-0.016, 0.158, 0), Vector3(0.012, 0.012, 0.012), lens(AMBER))


func _pallet(index: int) -> void:
	_crate(Vector3(0.096, 0.021, 0), index == 0)
