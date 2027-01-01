extends "res://client/models/machinery.gd"
## Repair Depot. Marked bays with lit inspection pits, two to a lane. An orange
## bridge crane fetches a spare turret and seats it on the hull in bay one, and
## torch arms weld its ring. The workshop behind opens into more bays at level
## two and gains a third lane, and a third sawtooth, at level three.
##
## The crane is a semi-gantry: one end rides a rail on the workshop, the other
## walks on a leg, so nothing stands between the bays and the gate.
##
## Positive Z faces the apron.

const HEIGHT := [0.70, 0.86, 1.00]
## The Union's flag stands behind the fuel store, clear of the crane runway.
const MAST := [Vector3(0.745, 0.10, -0.655), 1.06, Vector2(0.42, 0.25)]
## Gone from a building site and a ruin.
const LOOSE := ["Turret", "Hook", "Cable", "Trolley"]
const GROUND := 0.124
const APRON := Color("6d6b66", 0.96)
const ORANGE := Color("c4662c")
const SHOP := Color("8f938f", 0.92)
const PRIMED := Color("98a27e", 0.98)
const STEELWORK := Color("7d858a", 0.99)

const LANE := 0.42
const FIRST := -0.52
const FRONT := 0.33
const REAR := -0.36
const EAVES := [0.50, 0.64, 0.76]
const TOOTH := [0.16, 0.18, 0.20]
## Height of the crane rails, and where they run.
const RAIL := [0.60, 0.68, 0.74]
const RAIL_BACK := -0.035
const RAIL_FRONT := 0.625
## Turret seats: on the hull in bay one, and on the bench. The origin is its ring.
const SEAT := Vector3(FIRST, 0.322, 0.29)
const BENCH := Vector3(FIRST + LANE * 2.0, 0.235, 0.29)
const EYE := 0.185
const CYCLE := 17.0
const UPPER := 0.165
const FORE := 0.19


static func parts(level: int, team: Color) -> Array:
	var list := []
	var body = new(team, level)
	body._depot()
	add(list, "Body", body)
	for label in ["Bridge", "Trolley", "Cable", "Hook", "Turret"]:
		var piece = new(team, level)
		match label:
			"Bridge": piece._bridge()
			"Trolley": piece.trolley(0.10)
			"Cable": piece.cable()
			"Hook": piece._hook()
			"Turret": piece._turret()
		add(list, label, piece)
	for i in level + 1:
		var upper = new(team, level)
		upper._upper()
		add(list, "Upper%d" % i, upper)
		var fore = new(team, level)
		fore._fore()
		add(list, "Fore%d" % i, fore)
		var flash = new(team, level)
		flash.arc()
		add(list, "Arc%d" % i, flash, Vector3.ZERO, 0.0, true)
		var spray = new(team, level)
		spray.sparks(i)
		add(list, "Sparks%d" % i, spray, Vector3.ZERO, 0.0, true)
	return list


## Shoulders of the torch arms. Two flank bay one, the others stand in the shop.
static func _shoulders() -> Array[Vector3]:
	return [Vector3(-0.305, 0.37, 0.14), Vector3(-0.735, 0.37, 0.36), Vector3(0.10, 0.37, -0.24), Vector3(0.53, 0.37, -0.24)]


static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	var level := 3 if model.has_node("Upper3") else (2 if model.has_node("Upper2") else 1)
	var busy := not str(state.get("busy", "")).is_empty()
	var q := fposmod(time / CYCLE, 1.0)
	_crane(model, level, q, busy)
	for i in level + 1:
		if i < 2:
			_ring_weld(model, i, q, time, busy)
		else:
			_shop_weld(model, i, time, busy)


## Lift from the bench, seat the turret on the hull, wait for the weld, take it back.
static func _crane(model: Node3D, level: int, q: float, busy: bool) -> void:
	var rail: float = RAIL[level - 1] + 0.055
	var high: float = RAIL[level - 1] - 0.22
	var over := smoothstep(0.14, 0.34, q) - smoothstep(0.80, 0.94, q)
	var at := BENCH.lerp(SEAT, over)
	var up := smoothstep(0.05, 0.14, q) - smoothstep(0.34, 0.45, q) + smoothstep(0.72, 0.80, q) - smoothstep(0.94, 1.0, q)
	at.y = lerpf(at.y, high, up)
	if not busy:
		# Parked with the spare aloft, over the gap between the bays.
		at = Vector3(FIRST + LANE, high, 0.29)
	put(model, "Turret", at)
	put(model, "Bridge", Vector3(at.x, RAIL[level - 1], 0))
	reeve(model, "", Vector3(at.x, rail, at.z), at.y + EYE)


static func _ring_weld(model: Node3D, index: int, q: float, time: float, busy: bool) -> void:
	var root := _shoulders()[index]
	var side := signf(root.x - SEAT.x)
	var stowed := root + Vector3(side * 0.02, 0.0, -0.17 if index == 0 else 0.20)
	if not busy:
		bend(model, index, root, stowed, UPPER, FORE)
		strike(model, index, stowed, time, false)
		return
	# Along the sponson while the turret is away, then round the ring.
	var sweep := 0.5 + 0.5 * sin(time * 0.9 + index * 1.9)
	var hull := Vector3(SEAT.x + side * 0.158, 0.30, lerpf(0.17, 0.43, sweep))
	var angle := lerpf(-0.9, 0.9, sweep)
	var ring := SEAT + Vector3(side * cos(angle) * 0.118, 0.006, sin(angle) * 0.118)
	var on_ring := smoothstep(0.43, 0.48, q) - smoothstep(0.69, 0.73, q)
	var clear := smoothstep(0.28, 0.34, q) - smoothstep(0.42, 0.47, q) + smoothstep(0.69, 0.72, q) - smoothstep(0.80, 0.85, q)
	var target := hull.lerp(ring, on_ring).lerp(stowed, clear)
	var tip := bend(model, index, root, target, UPPER, FORE)
	var beat := fposmod(time * 0.43 + index * 0.37, 1.0)
	strike(model, index, tip, time, clear < 0.02 and beat < 0.8 and tip.distance_to(target) < 0.02)


static func _shop_weld(model: Node3D, index: int, time: float, busy: bool) -> void:
	var root := _shoulders()[index]
	var stowed := root + Vector3(0.0, 0.08, -0.16)
	if not busy:
		bend(model, index, root, stowed, UPPER, FORE)
		strike(model, index, stowed, time, false)
		return
	var sweep := 0.5 + 0.5 * sin(time * 0.7 + index * 2.3)
	var target := Vector3(root.x - 0.105, 0.285, lerpf(-0.33, -0.15, sweep))
	var tip := bend(model, index, root, target, UPPER, FORE)
	strike(model, index, tip, time, fposmod(time * 0.37 + index * 0.29, 1.0) < 0.75)


static func vents(level: int) -> Array:
	return [[Vector3(-0.69, EAVES[level - 1] + TOOTH[level - 1] + 0.11, -0.56), "smoke"]]


static func fires(level: int) -> Array[Vector3]:
	var roof: float = EAVES[level - 1] + TOOTH[level - 1] * 0.5 + 0.035
	var spots: Array[Vector3] = [Vector3(FIRST, 0.33, 0.20), Vector3(FIRST + LANE, roof, -0.28)]
	if level == 3:
		spots.append(Vector3(FIRST + LANE * 2.0, roof, -0.40))
	# Fuel burns last and hottest.
	spots.append(Vector3(0.44, 0.40, -0.42) if level < 3 else Vector3(0.68, 0.40, -0.36))
	return spots


func _depot() -> void:
	lot(1.60, 1.44, APRON)
	var lanes := 2 if rank < 3 else 3
	for i in lanes:
		_bay(Vector3(FIRST + LANE * i, GROUND, FRONT), _number(i, true))
	_shop(lanes)
	_runway()
	_hull(Vector3(SEAT.x, GROUND, SEAT.z + 0.01))
	_bench(Vector3(BENCH.x, GROUND, BENCH.z))
	for i in rank + 1:
		_post(_shoulders()[i])
	_pumps(Vector3(0.685, GROUND, 0.46))
	_wheel_rack(Vector3(0.685, GROUND, 0.10))
	if rank < 3:
		_fuel_tank(Vector3(0.44, GROUND, -0.42), X, 0.46)
		_track_rack(Vector3(0.36, GROUND, -0.13))
	else:
		_fuel_tank(Vector3(0.685, GROUND, -0.37), Z, 0.40)


## Front bays take the odd numbers and the workshop the even ones from level two.
func _number(lane: int, front: bool) -> int:
	if rank == 1:
		return lane + 1
	return lane * 2 + (1 if front else 2)


# Bays --------------------------------------------------------------------------

func _bay(at: Vector3, number: int) -> void:
	for s in [-1, 1]:
		stripe(at + Vector3(s * 0.195, 0, -0.26), at + Vector3(s * 0.195, 0, 0.27), 0.014)
	stripe(at + Vector3(-0.195, 0, -0.26), at + Vector3(0.195, 0, -0.26), 0.014)
	_pit(at + Z * -0.02, 0.42)
	numeral(at + Vector3(-0.132, 0.003, 0.205), number, 0.095)
	hazard(at + Vector3(0, 0.002, 0.25), 0.36, 0.020, 8)


## Inspection pit: a dark slot with lit walls, steel kerbs and steps at one end.
func _pit(at: Vector3, length: float) -> void:
	box(at + Y * 0.002, Vector3(0.125, 0.006, length), BLACK)
	for s in [-1, 1]:
		box(at + Vector3(s * 0.069, 0.006, 0), Vector3(0.016, 0.014, length + 0.03), SAFETY)
		box(at + Vector3(s * 0.056, 0.0035, 0), Vector3(0.008, 0.006, length * 0.9), lens(WHITE_LIGHT.darkened(0.25)))
		box(at + Vector3(0, 0.006, s * (length * 0.5 + 0.008)), Vector3(0.154, 0.014, 0.016), SAFETY)
	for i in 4:
		box(at + Vector3(0, 0.0055 - i * 0.0008, length * 0.5 - 0.02 - i * 0.024), Vector3(0.10, 0.003, 0.014), ZINC.darkened(i * 0.15))


# Workshop ------------------------------------------------------------------------

func _shop(lanes: int) -> void:
	var eaves: float = EAVES[rank - 1]
	var rise: float = TOOTH[rank - 1]
	var left := FIRST - LANE * 0.5
	var width := LANE * lanes
	var middle := left + width * 0.5
	var back := -0.64
	var front := -0.07
	var deep := front - back
	box(Vector3(middle, GROUND + 0.003, (front + back) * 0.5), Vector3(width + 0.02, 0.008, deep + 0.02), PRECAST.darkened(0.12))
	box(Vector3(middle, (GROUND + eaves) * 0.5, back), Vector3(width, eaves - GROUND, 0.024), SHOP)
	for i in lanes * 2:
		box(Vector3(left + (i + 0.5) * LANE * 0.5, (GROUND + eaves) * 0.5 + 0.03, back - 0.016), Vector3(0.10, 0.10, 0.01), GLASS)
	for s: float in [-1.0, 1.0]:
		var side := middle + s * width * 0.5
		box(Vector3(side, (GROUND + eaves) * 0.5, (front + back) * 0.5), Vector3(0.024, eaves - GROUND, deep), SHOP)
		box(Vector3(side, GROUND + 0.05, (front + back) * 0.5), Vector3(0.034, 0.10, deep + 0.01), PRECAST)
		for i in 3:
			box(Vector3(side + s * 0.014, GROUND + 0.24, back + 0.11 + i * 0.17), Vector3(0.008, 0.10, 0.11), GLASS)
			box(Vector3(side + s * 0.019, GROUND + 0.24, back + 0.11 + i * 0.17), Vector3(0.006, 0.10, 0.008), WHITE)
	# Portal columns between the lanes carry the crane's inner rail as well.
	for i in lanes + 1:
		box(Vector3(left + i * LANE, (GROUND + eaves) * 0.5, front), Vector3(0.045, eaves - GROUND, 0.05), accent, 0.006)
		for j in 3:
			box(Vector3(left + i * LANE, GROUND + 0.025 + j * 0.03, front), Vector3(0.048, 0.015, 0.053), SAFETY if j % 2 == 0 else SOOT)
	box(Vector3(middle, eaves - 0.012, front), Vector3(width + 0.045, 0.05, 0.045), accent, 0.005)
	for i in lanes:
		_tooth(Vector3(left + (i + 0.5) * LANE, eaves, (front + back) * 0.5), deep + 0.05, rise)
		if rank == 1:
			_closed_front(Vector3(left + (i + 0.5) * LANE, GROUND, front), eaves - GROUND, i)
		else:
			_open_bay(Vector3(left + (i + 0.5) * LANE, GROUND, REAR), i, eaves)
	# Extraction stack from the paint shop.
	var stack := Vector3(-0.69, 0, -0.56)
	var top := eaves + rise + 0.09
	drum(stack + Y * (eaves + top) * 0.5, 0.036, top - eaves, ZINC, 12)
	drum(stack + Y * (top - 0.02), 0.041, 0.02, SOOT, 12)
	drum(stack + Y * (top + 0.002), 0.03, 0.006, BLACK, 12)


## One bay of sawtooth roof. Glazing stands on the right, the deck falls to the left.
func _tooth(at: Vector3, deep: float, rise: float) -> void:
	var half := LANE * 0.5
	var low := Vector3(-half, 0.012, 0)
	var high := Vector3(half - 0.02, rise, 0)
	for s: float in [-1.0, 1.0]:
		var end := Z * (s * deep * 0.5)
		var a := at + low + end
		var b := at + Vector3(half - 0.02, 0.012, 0) + end
		var c := at + high + end
		_face([c, b, a] if s > 0 else [c, a, b], accent)
		bar(a + Z * (s * 0.006), c + Z * (s * 0.006), 0.026, WHITE, 0.02)
	var slope := low.direction_to(high)
	var tilt := Basis(slope, Z.cross(slope), Z)
	var deck := at + (low + high) * 0.5 + tilt.y * 0.012
	var run := low.distance_to(high) + 0.03
	box(deck, Vector3(run, 0.02, deep + 0.02), SHOP, 0, tilt)
	box(deck + tilt.y * 0.011, Vector3(run * 0.985, 0.008, deep * 0.30), paint, 0, tilt)
	for s in [-1, 1]:
		box(deck + tilt * Vector3(-0.02, 0.012, s * deep * 0.33), Vector3(run * 0.55, 0.008, deep * 0.13), GLASS.lightened(0.1), 0, tilt)
	# North lights, with lamps on behind a few panes.
	var wall := at + Vector3(half - 0.018, rise * 0.5 + 0.006, 0)
	box(wall, Vector3(0.016, rise - 0.02, deep), GLASS)
	for i in 6:
		var z := (i - 2.5) * deep / 6.0
		if i % 3 == 1:
			box(wall + Vector3(0.007, -0.008, z), Vector3(0.008, rise * 0.55, deep / 6.0 - 0.02), lens(WHITE_LIGHT.darkened(0.2)))
		box(wall + Vector3(0.008, 0, z + deep / 12.0), Vector3(0.012, rise - 0.01, 0.01), WHITE)
	box(at + Vector3(half - 0.016, rise + 0.012, 0), Vector3(0.05, 0.018, deep + 0.03), WHITE)


## At level one the workshop is a store behind a shutter and a glazed office.
func _closed_front(at: Vector3, height: float, lane: int) -> void:
	box(at + Vector3(0, height * 0.5, -0.02), Vector3(LANE, height, 0.02), SHOP)
	if lane == 0:
		for i in 7:
			box(at + Vector3(0, 0.02 + i * 0.037, -0.006), Vector3(0.27, 0.031, 0.012), STEELWORK if i % 2 else STEELWORK.darkened(0.1))
		for s in [-1, 1]:
			box(at + Vector3(s * 0.145, 0.14, -0.002), Vector3(0.02, 0.28, 0.02), SAFETY)
	else:
		kit_door(at + Vector3(0.12, 0.0, -0.004))
		kit_window(at + Vector3(-0.06, 0.155, -0.004), 0.20, 0.11, 3, Z, WHITE_LIGHT.darkened(0.25))


## From level two vehicles drive right under the sawtooth.
func _open_bay(at: Vector3, lane: int, eaves: float) -> void:
	_pit(at + Z * 0.08, 0.34)
	numeral(at + Vector3(-0.15, 0.007, 0.245), _number(lane, false), 0.07)
	box(at + Vector3(0, eaves - GROUND - 0.06, 0.05), Vector3(0.05, 0.016, 0.36), lens(WHITE_LIGHT))
	# Tool chests against the back wall.
	for i in 3:
		box(at + Vector3((i - 1) * 0.115, 0.07, -0.225), Vector3(0.10, 0.14, 0.05), [ORANGE, accent, STEELWORK][(i + lane) % 3], 0.005)
		for j in 3:
			box(at + Vector3((i - 1) * 0.115, 0.035 + j * 0.036, -0.199), Vector3(0.08, 0.005, 0.005), SOOT)
	if lane > 0:
		_chassis(at + Vector3(0, 0, 0.11))


## Bare truck frame on its wheels, half way through an overhaul.
func _chassis(at: Vector3) -> void:
	for s in [-1, 1]:
		box(at + Vector3(s * 0.05, 0.085, 0), Vector3(0.022, 0.035, 0.36), PRIMER)
		for z in [-0.12, 0.12]:
			tube(at + Vector3(s * 0.085, 0.045, z), at + Vector3(s * 0.125, 0.045, z), 0.045, RUBBER, 10)
			tube(at + Vector3(s * 0.12, 0.045, z), at + Vector3(s * 0.13, 0.045, z), 0.022, ORANGE, 8)
	for z in [-0.12, 0.0, 0.12]:
		box(at + Vector3(0, 0.07, z), Vector3(0.18, 0.02, 0.022), SOOT)
	box(at + Vector3(0, 0.13, 0.10), Vector3(0.12, 0.08, 0.12), STEELWORK, 0.014)
	box(at + Vector3(0, 0.12, -0.09), Vector3(0.20, 0.022, 0.18), PRIMED)


# Work in hand ----------------------------------------------------------------------

## Tank hull on stands, primed, with its near track off and the turret ring open.
func _hull(at: Vector3) -> void:
	box(at + Y * 0.095, Vector3(0.20, 0.09, 0.46), PRIMED.darkened(0.25))
	box(at + Y * 0.160, Vector3(0.33, 0.05, 0.47), PRIMED, 0.02, Basis.IDENTITY, 0.014)
	box(at + Vector3(0, 0.145, 0.236), Vector3(0.20, 0.06, 0.05), PRIMED.lightened(0.06), 0, Basis(X, 0.7))
	drum(at + Vector3(0, 0.188, -0.01), 0.112, 0.014, ALLOY, 18)
	drum(at + Vector3(0, 0.1925, -0.01), 0.090, 0.008, BLACK, 18)
	grate(at + Vector3(0, 0.188, -0.18), 0.18, 0.075, 4)
	# Left track still on.
	box(at + Vector3(-0.135, 0.085, 0), Vector3(0.062, 0.10, 0.44), SOOT, 0.03)
	for i in 5:
		var z := (i - 2) * 0.088
		tube(at + Vector3(0.105, 0.065, z), at + Vector3(0.155, 0.065, z), 0.040, RUBBER, 12)
		tube(at + Vector3(0.150, 0.065, z), at + Vector3(0.160, 0.065, z), 0.027, STEELWORK, 10)
		tube(at + Vector3(0.158, 0.065, z), at + Vector3(0.166, 0.065, z), 0.011, ORANGE, 6)
	for s in [-1, 1]:
		box(at + Vector3(s * 0.11, 0.155, 0.243), Vector3(0.03, 0.022, 0.012), lens(WHITE_LIGHT.darkened(0.35)))
	# The other track waits flat beside the bay line.
	for i in 11:
		box(at + Vector3(0.187, 0.008, (i - 5) * 0.042), Vector3(0.046, 0.014, 0.034), SOOT if i % 2 else DECK)


## The turret's origin is its ring. The gun points at the apron.
func _turret() -> void:
	drum(Y * 0.006, 0.098, 0.014, STEELWORK, 16)
	box(Vector3(0, 0.05, -0.015), Vector3(0.235, 0.08, 0.25), accent, 0.05, Basis.IDENTITY, 0.03)
	box(Vector3(0, 0.05, -0.155), Vector3(0.17, 0.055, 0.075), trim, 0.01)
	box(Vector3(0, 0.05, 0.118), Vector3(0.10, 0.06, 0.05), STEELWORK, 0.012)
	tube(Vector3(0, 0.052, 0.13), Vector3(0, 0.060, 0.36), 0.016, PRIMED, 10, 0.013)
	tube(Vector3(0, 0.0565, 0.235), Vector3(0, 0.0585, 0.285), 0.021, PRIMED.darkened(0.15), 10)
	tube(Vector3(0, 0.060, 0.355), Vector3(0, 0.061, 0.385), 0.021, SOOT, 10)
	drum(Vector3(0.055, 0.098, -0.04), 0.038, 0.022, PRIMED, 12)
	drum(Vector3(0.055, 0.111, -0.04), 0.028, 0.008, SOOT, 12)
	box(Vector3(-0.055, 0.097, 0.02), Vector3(0.04, 0.018, 0.045), STEELWORK, 0.004)
	box(Vector3(-0.045, 0.093, -0.05), Vector3(0.03, 0.005, 0.07), MARK)
	for s in [-1, 1]:
		for z in [-0.09, 0.05]:
			bar(Vector3(s * 0.075, 0.09, z), Vector3(s * 0.01, EYE - 0.02, 0), 0.006, SOOT)


func _bench(at: Vector3) -> void:
	for s in [-1, 1]:
		for z in [-1, 1]:
			bar(at + Vector3(s * 0.10, 0, z * 0.10), at + Vector3(s * 0.07, 0.10, z * 0.07), 0.018, SAFETY)
		bar(at + Vector3(s * 0.085, 0.05, -0.085), at + Vector3(s * 0.085, 0.05, 0.085), 0.012, SAFETY.darkened(0.15))
	drum(at + Y * 0.103, 0.108, 0.016, STEELWORK, 16)
	drum(at + Y * 0.1085, 0.085, 0.008, BLACK, 16)


# Crane and torches -------------------------------------------------------------------

func _runway() -> void:
	var y: float = RAIL[rank - 1]
	var left := FIRST - LANE * 0.5
	var right := left + LANE * 3.0
	girder(Vector3(left - 0.02, y - 0.022, RAIL_BACK), Vector3(right + 0.02, y - 0.022, RAIL_BACK), 0.05, 0.04, ORANGE)
	box(Vector3((left + right) * 0.5, y + 0.008, RAIL_BACK), Vector3(right - left + 0.03, 0.012, 0.014), ALLOY)
	for x: float in [left - 0.02, right + 0.02]:
		box(Vector3(x, y + 0.02, RAIL_BACK), Vector3(0.016, 0.04, 0.045), SOOT)
		box(Vector3(x, GROUND + 0.02, RAIL_FRONT), Vector3(0.022, 0.045, 0.045), SAFETY)
	# The walking leg's rail is let into the apron.
	box(Vector3((left + right) * 0.5, GROUND + 0.002, RAIL_FRONT), Vector3(right - left + 0.04, 0.008, 0.05), SOOT)
	box(Vector3((left + right) * 0.5, GROUND + 0.006, RAIL_FRONT), Vector3(right - left + 0.04, 0.008, 0.014), ALLOY)
	if rank < 3:
		var leg := Vector3(right, 0, RAIL_BACK)
		box(leg + Y * 0.14, Vector3(0.075, 0.04, 0.075), PRECAST, 0.01)
		box(leg + Y * ((y + GROUND) * 0.5 - 0.02), Vector3(0.034, y - GROUND - 0.04, 0.034), ORANGE)
		bar(leg + Y * (y - 0.15), leg + Vector3(-0.10, y - 0.045, 0), 0.018, ORANGE)
		for i in 3:
			box(leg + Y * (0.19 + i * 0.026), Vector3(0.037, 0.013, 0.037), SAFETY if i % 2 == 0 else SOOT)


## Twin girders from the workshop rail to an A-shaped walking leg. The origin is
## at the height of the rear rail.
func _bridge() -> void:
	var span := RAIL_FRONT - RAIL_BACK
	var middle := (RAIL_FRONT + RAIL_BACK) * 0.5
	var ground: float = GROUND + 0.01 - RAIL[rank - 1]
	for s in [-1, 1]:
		box(Vector3(s * 0.045, 0.035, middle + 0.02), Vector3(0.026, 0.05, span + 0.09), ORANGE, 0.004)
		box(Vector3(s * 0.0585, 0.035, middle), Vector3(0.004, 0.036, span * 0.42), accent)
		for i in 2:
			box(Vector3(s * 0.061, 0.035, middle + (i - 0.5) * span * 0.3), Vector3(0.004, 0.034, 0.02), MARK)
		tube(Vector3(s * 0.085, 0.018, RAIL_BACK - 0.014), Vector3(s * 0.085, 0.018, RAIL_BACK + 0.014), 0.02, ZINC, 8)
		tube(Vector3(s * 0.13, ground + 0.022, RAIL_FRONT - 0.014), Vector3(s * 0.13, ground + 0.022, RAIL_FRONT + 0.014), 0.022, ZINC, 8)
		bar(Vector3(s * 0.045, 0.02, RAIL_FRONT), Vector3(s * 0.125, ground + 0.05, RAIL_FRONT), 0.03, ORANGE)
		for i in 3:
			var u := 0.72 + i * 0.05
			box(Vector3(s * lerpf(0.045, 0.125, u), lerpf(0.02, ground + 0.05, u), RAIL_FRONT), Vector3(0.034, 0.014, 0.034), SAFETY if i % 2 == 0 else SOOT)
	box(Vector3(0, 0.026, RAIL_BACK), Vector3(0.22, 0.034, 0.045), SOOT, 0.006)
	box(Vector3(0, ground + 0.045, RAIL_FRONT), Vector3(0.32, 0.034, 0.045), ORANGE.darkened(0.2), 0.006)
	box(Vector3(0, 0.032, RAIL_FRONT + 0.02), Vector3(0.12, 0.05, 0.03), ORANGE)
	box(Vector3(0.0, 0.066, RAIL_FRONT), Vector3(0.02, 0.022, 0.02), lens(BEACON))


func _hook() -> void:
	# Hangs from the cable's end down to the turret's sling ring.
	box(Y * -0.004, Vector3(0.05, 0.04, 0.034), SAFETY, 0.006)
	bar(Y * -0.02, Y * -0.034, 0.014, STEEL)


func _post(at: Vector3) -> void:
	var foot := Vector3(at.x, GROUND, at.z)
	box(foot + Y * 0.012, Vector3(0.075, 0.024, 0.075), SOOT, 0.01)
	drum(foot + Y * (at.y - GROUND) * 0.5, 0.026, at.y - GROUND - 0.03, ORANGE, 10, 0.02)
	drum(at - Y * 0.01, 0.027, 0.036, SOOT, 10)


func _upper() -> void:
	box(X * (UPPER * 0.5), Vector3(UPPER, 0.032, 0.028), ORANGE, 0.007)
	tube(Vector3(UPPER, 0, -0.022), Vector3(UPPER, 0, 0.022), 0.022, SOOT, 8)


func _fore() -> void:
	box(X * (FORE * 0.37), Vector3(FORE * 0.72, 0.024, 0.022), PALE, 0.005)
	tube(X * (FORE * 0.72), X * FORE, 0.012, PRIMER, 6, 0.005)
	tube(Vector3(0.02, 0.02, 0), Vector3(FORE * 0.7, 0.02, 0), 0.006, RUBBER, 5)


# Stores ------------------------------------------------------------------------------

## Two pumps on a kerbed island, with hoses and painted tops.
func _pumps(at: Vector3) -> void:
	box(at + Y * 0.012, Vector3(0.13, 0.026, 0.28), PRECAST, 0.03)
	for s in [-1, 1]:
		var pump := at + Vector3(0, 0.024, s * 0.07)
		box(pump + Y * 0.07, Vector3(0.062, 0.14, 0.05), WHITE, 0.006)
		box(pump + Y * 0.148, Vector3(0.07, 0.024, 0.058), accent, 0.006)
		box(pump + Vector3(0.0325, 0.098, 0), Vector3(0.004, 0.034, 0.036), lens(CYAN.darkened(0.2)))
		box(pump + Vector3(0.0325, 0.045, 0), Vector3(0.004, 0.05, 0.036), SOOT)
		tube(pump + Vector3(0.01, 0.10, s * 0.027), pump + Vector3(0.02, 0.03, s * 0.055), 0.006, RUBBER, 5)
		tube(pump + Vector3(0.02, 0.03, s * 0.055), pump + Vector3(0.02, 0.085, s * 0.040), 0.006, RUBBER, 5)
		drum(at + Vector3(0, 0.045, s * 0.155), 0.014, 0.09, SAFETY, 8)


## Spare road wheels lean on a stepped rack, open toward the side of the lot.
func _wheel_rack(at: Vector3) -> void:
	var tilt := Basis(Z, 0.62)
	for z in [-0.175, 0.175]:
		bar(at + Vector3(0.065, 0, z), at + Vector3(-0.055, 0.20, z), 0.014, SAFETY)
		bar(at + Vector3(-0.055, 0, z), at + Vector3(-0.055, 0.20, z), 0.014, SAFETY)
	for story in 2:
		var shelf := at + Vector3(0.045 - story * 0.072, 0.02 + story * 0.105, 0)
		box(shelf, Vector3(0.05, 0.010, 0.36), SAFETY, 0, tilt)
		for i in 4:
			var wheel := shelf + tilt * Vector3(0.0, 0.05, 0) + Z * ((i - 1.5) * 0.085)
			tube(wheel - tilt.x * 0.018, wheel + tilt.x * 0.018, 0.041, RUBBER, 10)
			tube(wheel + tilt.x * 0.014, wheel + tilt.x * 0.022, 0.028, ORANGE if (i + story) % 3 == 0 else PRIMED, 8)
			tube(wheel + tilt.x * 0.02, wheel + tilt.x * 0.028, 0.011, SOOT, 6)


## Track belts draped over a rail.
func _track_rack(at: Vector3) -> void:
	for s in [-1, 1]:
		for z in [-1, 1]:
			bar(at + Vector3(s * 0.15, 0, z * 0.07), at + Vector3(s * 0.15, 0.22, 0), 0.014, SAFETY)
	bar(at + Vector3(-0.16, 0.22, 0), at + Vector3(0.16, 0.22, 0), 0.018, SAFETY)
	for i in 3:
		for s in [-1, 1]:
			var tilt := Basis(X, s * 0.30)
			for j in 6:
				box(at + Vector3((i - 1) * 0.088, 0.205 - j * 0.033, s * (0.018 + j * 0.0102)), Vector3(0.066, 0.028, 0.014), SOOT if j % 2 else DECK, 0, tilt)
		box(at + Vector3((i - 1) * 0.088, 0.233, 0), Vector3(0.066, 0.014, 0.034), SOOT)


func _fuel_tank(at: Vector3, along: Vector3, length: float) -> void:
	var middle := at + Y * 0.155
	box(at + Y * 0.01, along.abs() * (length + 0.06) + along.cross(Y).abs() * 0.24 + Y * 0.03, PRECAST, 0.01)
	for s in [-1, 1]:
		box(at + along * (s * length * 0.32) + Y * 0.06, along.abs() * 0.03 + along.cross(Y).abs() * 0.17 + Y * 0.08, DECK)
		tube(middle + along * (s * length * 0.44), middle + along * (s * length * 0.5), 0.098, WHITE, 16, 0.06)
	tube(middle - along * length * 0.44, middle + along * length * 0.44, 0.098, WHITE, 16)
	tube(middle - along * length * 0.09, middle + along * length * 0.09, 0.1005, accent, 16)
	for s in [-1, 1]:
		tube(middle + along * (s * length * 0.3), middle + along * (s * length * 0.3 + 0.01), 0.1015, ZINC, 16)
	drum(middle + Y * 0.11, 0.022, 0.03, ZINC, 8)
	box(middle + Y * 0.10, along.abs() * length * 0.5 + along.cross(Y).abs() * 0.05 + Y * 0.006, DECK)
	tube(middle + along * (length * 0.5), at + along * (length * 0.5 + 0.03) + Y * 0.02, 0.012, ORANGE, 6)
