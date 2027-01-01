extends "res://client/models/machinery.gd"
## Offshore Rig. A platform on four legs in open water. Two nodding pumps work the wells
## and a flare burns on a leaning stack for as long as it earns, so its light says from
## afar that money is coming in. Without power the pumps stand and only a small blue
## flame is left. Each level puts another deck on top, and the last one a helipad.
##
## The origin lies over the deposit at the height of the land, like that of every other
## building. WATER is below it, and the legs end under the surface, where nobody can see.

const HEIGHT := [1.02, 1.24, 1.46]
## The Union's flag stands on the corner away from the flare.
const MAST := [Vector3(-0.40, 0.43, 0.38), 0.62, Vector2(0.38, 0.23)]
## Water has no ground to shade, and none to dig, pave or leave rubble on.
const CONTACT := 0.0
const PLOT := Rect2()
const LOOSE := ["Flame*", "Beam*", "Rod*", "Pilot"]
const WATER := -0.085
const FLOOR := -0.30
## The working deck, and how far each further one lies above the last.
const DECK_Y := 0.420
const STOREY := 0.220
const HALF := Vector2(0.50, 0.43)
## Where the pumps stand, and the tip of the flare by level.
const PUMPS := [Vector3(0.235, DECK_Y, 0.240), Vector3(-0.215, DECK_Y, 0.240)]
## Larger than life, because their nodding is what one looks for.
const GIANT := 1.45
const BOOM := Vector3(0.46, DECK_Y, -0.36)
const STACK := [Vector3(0.620, 1.00, -0.460), Vector3(0.620, 1.22, -0.460), Vector3(0.620, 1.44, -0.460)]
const PIVOT := 0.155 * GIANT
const RIGGING := Color("d9a02c", 0.93)
const WEED := Color("3f4a3c", 0.96)
const RUST := Color("8b4a35", 0.98)
const PIPE := Color("8f979a", 0.98)
const FIRE := Color("ff8a2a")
const HOT := Color("ffd27a")


static func parts(level: int, team: Color) -> Array:
	var list := []
	var body = new(team, level)
	body._rig()
	add(list, "Body", body)
	for i in 2:
		var beam = new(team, level)
		beam._beam()
		add(list, "Beam%d" % i, beam, PUMPS[i] + Y * PIVOT)
		var rod = new(team, level)
		rod._rod()
		add(list, "Rod%d" % i, rod, PUMPS[i])
	for i in 3:
		var flame = new(team, level)
		flame._flame(i)
		add(list, "Flame%d" % i, flame, STACK[level - 1])
	var pilot = new(team, level)
	pilot.drum(Y * 0.012, 0.014, 0.034, pilot.lens(CYAN), 8, 0.003)
	add(list, "Pilot", pilot, STACK[level - 1])
	return list


static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	var on: bool = state.get("working", false)
	for i in 2:
		# The head rises slowly and falls fast, and one is up while the other is down.
		var turn := time * 1.9 + i * PI
		var nod := 0.30 * sin(turn + 0.35 * sin(turn))
		put(model, "Beam%d" % i, PUMPS[i] + Y * PIVOT, Basis(Z, nod))
		put(model, "Rod%d" % i, PUMPS[i] + Vector3(0.115, 0.115 * sin(nod), 0) * GIANT)
	for i in 3:
		var flame := model.get_node("Flame%d" % i) as Node3D
		flame.visible = on
		if on:
			var beat := time * (7.0 + i * 1.9) + i * 2.1
			var tall := 1.0 + 0.20 * sin(beat) + 0.13 * sin(beat * 2.3 + 1.0)
			var wide := 1.0 - 0.10 * sin(beat * 1.4)
			# The wind takes it the way smoke goes everywhere on this field.
			flame.basis = Basis(Z, -0.30 - 0.14 * sin(time * 1.7 + i)) * Basis(Y, time * (0.9 + i * 0.4)) * Basis.from_scale(Vector3(wide, tall, wide))
	model.get_node("Pilot").visible = not on


static func vents(level: int) -> Array:
	return [[STACK[level - 1] + Vector3(0.06, 0.22, 0), 0.55]]


## It burns long, so flames have the deck, the wells, the upper house and the sea landing.
static func fires(level: int) -> Array[Vector3]:
	return [Vector3(0.05, DECK_Y, 0.26), Vector3(-0.30, DECK_Y + 0.10 + STOREY * (level - 1), -0.16), Vector3(0.34, DECK_Y, 0.02), Vector3(0.36, DECK_Y, -0.30)]


# Below the deck --------------------------------------------------------------------------

func _rig() -> void:
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			# The legs spread a little toward the sea floor.
			var top := Vector3(x * 0.385, DECK_Y - 0.02, z * 0.315)
			var foot := Vector3(x * 0.440, FLOOR, z * 0.365)
			var wet := top.lerp(foot, (top.y - WATER - 0.03) / (top.y - FLOOR))
			tube(top, wet, 0.052, RIGGING, 12)
			tube(wet, foot, 0.056, WEED, 12)
			for i in 2:
				var at := top.lerp(wet, 0.35 + i * 0.40)
				drum(at, 0.062, 0.030, PLINTH if i else accent, 12)
	var low := 0.06
	for s: float in [-1.0, 1.0]:
		# Braces form an X on every side above the water.
		bar(Vector3(-0.40, low, s * 0.348), Vector3(0.385, DECK_Y - 0.05, s * 0.322), 0.022, RIGGING)
		bar(Vector3(0.40, low, s * 0.348), Vector3(-0.385, DECK_Y - 0.05, s * 0.322), 0.022, RIGGING)
		bar(Vector3(s * 0.420, low, -0.34), Vector3(s * 0.392, DECK_Y - 0.05, 0.32), 0.022, RIGGING)
		bar(Vector3(s * 0.420, low, 0.34), Vector3(s * 0.392, DECK_Y - 0.05, -0.32), 0.022, RIGGING)
	# Risers come up through the middle from the wells.
	for i in 4:
		var at := Vector3(0.11 * (i - 1.5), 0, 0.02 + 0.05 * (i % 2))
		tube(Vector3(at.x, FLOOR, at.z), Vector3(at.x, DECK_Y, at.z), 0.017, RUST if i % 2 == 0 else PIPE, 8)
	_landing()
	_deck()
	_works()
	for i in rank - 1:
		_storey(i + 1)
	_flare()


## Boats tie up here. A stair leads to the deck.
func _landing() -> void:
	box(Vector3(-0.10, 0.018, 0.515), Vector3(0.420, 0.024, 0.150), DECK, 0.006)
	box(Vector3(-0.10, 0.018, 0.592), Vector3(0.420, 0.040, 0.014), RIGGING)
	for i in 4:
		tube(Vector3(-0.265 + i * 0.110, -0.01, 0.606), Vector3(-0.265 + i * 0.110, -0.01, 0.626), 0.032, SOOT, 10)
	for x: float in [-0.28, 0.08]:
		tube(Vector3(x, FLOOR, 0.545), Vector3(x, 0.02, 0.545), 0.020, WEED, 8)
		bar(Vector3(x, 0.02, 0.46), Vector3(x, DECK_Y - 0.03, 0.37), 0.014, RIGGING)
	var from := Vector3(0.085, 0.030, 0.500)
	var to := Vector3(-0.330, DECK_Y - 0.005, 0.455)
	for s: float in [-1.0, 1.0]:
		bar(from + Z * s * 0.032, to + Z * s * 0.032, 0.012, RIGGING)
	for i in 11:
		box(from.lerp(to, (i + 0.5) / 11.0), Vector3(0.030, 0.006, 0.062), ZINC)


func _deck() -> void:
	box(Y * (DECK_Y - 0.030), Vector3(HALF.x * 2.0, 0.060, HALF.y * 2.0), RIGGING, 0.060)
	box(Y * (DECK_Y - 0.030), Vector3(HALF.x * 2.0 + 0.012, 0.022, HALF.y * 2.0 + 0.012), accent, 0.062)
	box(Y * (DECK_Y - 0.001), Vector3(HALF.x * 2.0 - 0.030, 0.008, HALF.y * 2.0 - 0.030), DECK.lightened(0.10), 0.054)
	_rails(HALF - Vector2(0.018, 0.018), DECK_Y + 0.003)


func _rails(half: Vector2, y: float) -> void:
	var c := 0.05
	var ring := [Vector2(half.x - c, half.y), Vector2(half.x, half.y - c), Vector2(half.x, c - half.y), Vector2(half.x - c, -half.y),
		Vector2(c - half.x, -half.y), Vector2(-half.x, c - half.y), Vector2(-half.x, half.y - c), Vector2(c - half.x, half.y)]
	for i in ring.size():
		var a := Vector3(ring[i].x, y, ring[i].y)
		var next: Vector2 = ring[(i + 1) % ring.size()]
		var b := Vector3(next.x, y, next.y)
		bar(a + Y * 0.062, b + Y * 0.062, 0.007, RIGGING)
		var posts := maxi(1, roundi(a.distance_to(b) / 0.16))
		for k in posts:
			bar(a.lerp(b, float(k) / posts), a.lerp(b, float(k) / posts) + Y * 0.062, 0.007, RIGGING)


# On the deck -------------------------------------------------------------------------------

func _works() -> void:
	var g := DECK_Y
	for i in 2:
		# Saddle, motor and wellhead of each pump. The beam and the rod move.
		var at: Vector3 = PUMPS[i]
		var big := GIANT
		box(at + Y * 0.010, Vector3(0.290, 0.014, 0.090) * big, SOOT, 0.006)
		for s: float in [-1.0, 1.0]:
			for x: float in [-0.045, 0.045]:
				bar(at + Vector3(x, 0.010, s * 0.034) * big, at + Vector3(0, PIVOT, s * 0.014 * big), 0.014 * big, RIGGING)
		tube(at + Vector3(0, PIVOT, -0.024 * big), at + Vector3(0, PIVOT, 0.024 * big), 0.014 * big, STEEL, 8)
		box(at + Vector3(-0.108, 0.040, 0) * big, Vector3(0.060, 0.050, 0.060) * big, accent, 0.008)
		drum(at + Vector3(0.115, 0.026, 0) * big, 0.020 * big, 0.044 * big, RUST, 8)
	# Separator tanks lie along the back, and pipes run from everything to everything.
	for i in 2:
		var z := -0.300 + i * 0.110
		tube(Vector3(0.06, g + 0.060, z), Vector3(0.325, g + 0.060, z), 0.046, WHITE if i else PIPE, 14)
		tube(Vector3(0.17, g + 0.060, z), Vector3(0.20, g + 0.060, z), 0.0475, accent, 14)
		for x: float in [0.10, 0.29]:
			box(Vector3(x, g + 0.012, z), Vector3(0.018, 0.030, 0.080), SOOT)
	for i in 3:
		var z := 0.040 + i * 0.026
		tube(Vector3(-0.400, g + 0.018, z), Vector3(0.420, g + 0.018, z), 0.010, [RUST, PIPE, accent][i], 7)
	for x: float in [0.13, 0.26]:
		tube(Vector3(x, g + 0.018, 0.060), Vector3(x, g + 0.018, -0.190), 0.010, PIPE, 7)
	# The first house: a control room with lit windows.
	box(Vector3(-0.285, g + 0.085, -0.190), Vector3(0.320, 0.170, 0.340), WHITE, 0.012)
	box(Vector3(-0.285, g + 0.150, -0.190), Vector3(0.326, 0.036, 0.346), accent, 0.012)
	box(Vector3(-0.285, g + 0.095, -0.017), Vector3(0.250, 0.046, 0.006), lens(CYAN))
	box(Vector3(-0.122, g + 0.095, -0.190), Vector3(0.006, 0.046, 0.240), lens(CYAN))
	if rank == 1:
		box(Vector3(-0.285, g + 0.174, -0.190), Vector3(0.300, 0.010, 0.320), DECK)
		box(Vector3(-0.330, g + 0.196, -0.240), Vector3(0.100, 0.040, 0.100), PIPE, 0.006)
		aerial(Vector3(-0.200, g + 0.180, -0.300), 0.20)


## Another deck on posts over the back half, with a house of its own.
func _storey(number: int) -> void:
	var y := DECK_Y + STOREY * number
	var wide := 0.78 if number == 1 else 0.56
	var middle := Vector3(-0.095 if number == 1 else -0.205, y, -0.190)
	for x: float in [middle.x - wide * 0.46, middle.x + wide * 0.46]:
		for z: float in [-0.365, -0.020]:
			bar(Vector3(x, y - STOREY, z), Vector3(x, y - 0.01, z), 0.022, RIGGING)
	box(middle - Y * 0.015, Vector3(wide, 0.030, 0.440), RIGGING, 0.030)
	box(middle - Y * 0.015, Vector3(wide + 0.010, 0.014, 0.450), accent, 0.032)
	box(middle + Y * 0.002, Vector3(wide - 0.020, 0.006, 0.420), DECK.lightened(0.10), 0.026)
	bar(Vector3(middle.x - wide * 0.48, y + 0.058, 0.022), Vector3(middle.x + wide * 0.48, y + 0.058, 0.022), 0.007, RIGGING)
	for i in 6:
		var x := middle.x + wide * 0.48 * (i / 2.5 - 1.0)
		bar(Vector3(x, y, 0.022), Vector3(x, y + 0.058, 0.022), 0.007, RIGGING)
	if number == 1:
		box(Vector3(-0.300, y + 0.080, -0.200), Vector3(0.290, 0.160, 0.300), WHITE, 0.012)
		box(Vector3(-0.300, y + 0.140, -0.200), Vector3(0.296, 0.034, 0.306), accent, 0.012)
		box(Vector3(-0.300, y + 0.090, -0.047), Vector3(0.220, 0.042, 0.006), lens(CYAN))
		box(Vector3(-0.152, y + 0.090, -0.200), Vector3(0.006, 0.042, 0.210), lens(CYAN))
		for i in 2:
			drum(Vector3(0.010 + i * 0.150, y + 0.070, -0.260), 0.056, 0.136, PIPE if i else WHITE, 14)
			drum(Vector3(0.010 + i * 0.150, y + 0.110, -0.260), 0.0575, 0.022, accent, 14)
			drum(Vector3(0.010 + i * 0.150, y + 0.142, -0.260), 0.040, 0.010, SOOT, 12)
		if rank == 2:
			box(Vector3(-0.300, y + 0.164, -0.200), Vector3(0.270, 0.010, 0.280), DECK)
			aerial(Vector3(-0.210, y + 0.170, -0.300), 0.20)
	else:
		_helipad(Vector3(-0.215, y + 0.030, -0.170))
		aerial(Vector3(0.050, y, -0.360), 0.22)


## Nobody uses it, but the company paid for it.
func _helipad(at: Vector3) -> void:
	drum(at, 0.262, 0.026, RIGGING, 8)
	drum(at + Y * 0.008, 0.250, 0.020, kit_coat(Color("3f4b47"), FINISH_CONCRETE), 8)
	var chalk := Color("f0e4b8", 0.93)
	for i in 20:
		var a := Basis(Y, i * TAU / 20).x * 0.190
		var b := Basis(Y, (i + 1) * TAU / 20).x * 0.190
		stripe(at + a + Y * 0.019, at + b + Y * 0.019, 0.022, chalk)
	for s: float in [-1.0, 1.0]:
		box(at + Vector3(s * 0.062, 0.021, 0), Vector3(0.034, 0.005, 0.190), chalk)
	box(at + Y * 0.021, Vector3(0.100, 0.005, 0.034), chalk)
	for i in 8:
		drum(at + Basis(Y, (i + 0.5) * TAU / 8).x * 0.236 + Y * 0.022, 0.011, 0.012, lens(HOT), 6)


## A lattice boom that leans out over the sea and carries the flame away from everyone.
func _flare() -> void:
	var tip: Vector3 = STACK[rank - 1]
	var feet := [BOOM + Vector3(0.0, 0, 0.05), BOOM + Vector3(-0.09, 0, -0.045), BOOM + Vector3(0.03, 0, -0.045)]
	var bays := 5 + rank
	for i in 3:
		var a: Vector3 = feet[i]
		var b: Vector3 = feet[(i + 1) % 3]
		for k in bays:
			var u := float(k) / bays
			var v := float(k + 1) / bays
			bar(a.lerp(tip, u * 0.97), a.lerp(tip, v * 0.97), 0.013, RIGGING if k % 2 == 0 else accent)
			bar(a.lerp(tip, u * 0.97), b.lerp(tip, v * 0.97), 0.007, RIGGING.darkened(0.15))
	tube(BOOM + Vector3(-0.02, 0, -0.01), tip, 0.016, PIPE, 8)
	drum(tip + Y * 0.004, 0.030, 0.040, SOOT, 10, 0.040)


# What moves ----------------------------------------------------------------------------------

## The walking beam with its horse head toward +X and its weights behind.
func _beam() -> void:
	var big := GIANT
	bar(Vector3(-0.115, 0, 0) * big, Vector3(0.095, 0, 0) * big, 0.028 * big, accent, 0.022 * big)
	for i in 4:
		var a := lerpf(-0.9, 0.9, i / 4.0)
		var b := lerpf(-0.9, 0.9, (i + 1) / 4.0)
		bar(Vector3(0.050 + 0.068 * cos(a), 0.068 * sin(a), 0) * big, Vector3(0.050 + 0.068 * cos(b), 0.068 * sin(b), 0) * big, 0.024 * big, RIGGING, 0.032 * big)
	box(Vector3(0.082, 0, 0) * big, Vector3(0.050, 0.080, 0.018) * big, RIGGING)
	box(Vector3(-0.118, -0.010, 0) * big, Vector3(0.056, 0.070, 0.054) * big, SOOT, 0.008)


func _rod() -> void:
	bar(Y * 0.060, Y * (PIVOT - 0.015), 0.009, STEEL)


## Three tongues, one inside the other, all of light.
func _flame(number: int) -> void:
	var tall: float = [0.300, 0.220, 0.130][number]
	var wide: float = [0.058, 0.044, 0.028][number]
	var tone: Color = [FIRE, FIRE.lerp(HOT, 0.45), HOT][number]
	lathe(Y * 0.020, [Vector2(wide * 0.45, 0), Vector2(wide, tall * 0.22), Vector2(wide * 0.72, tall * 0.52), Vector2(0.003, tall)], [lens(tone)], 7)
