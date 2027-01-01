extends "res://client/models/machinery.gd"
## Shipyard. A hall on the quay opens toward the sea, and a slip runs from its mouth down
## into the water between two piers. Gantry cranes walk along the piers and lower hull
## sections to the slip, where the real ship grows from its stern to its bow. When it is
## done it slides down, levels out and floats.
##
## The origin is the point on the coast, and +X looks out to sea. The owner of the field
## turns the whole model, so there is no back that anyone would not see. Walls and piles go
## down below the surface, so it stands on any beach. WATER, DECK_TOP, SLIP and
## AFLOAT are heights and places that terrain, ships and rules share. They are written
## down in the contract.
##
##   state.busy       the kind of ship being built, or nothing
##   state.progress   0 to 1. From LAUNCH on the ship slides, and at 1 it lies at AFLOAT

const Emblem = preload("res://client/models/emblem.gd")
const Ships = preload("res://client/models/ships.gd")
const HEIGHT := [0.86, 1.14, 1.34]
## The Union's flag stands on the landward corner, clear of every crane.
const MAST := [Vector3(-0.90, 0.10, -0.42), 1.00, Vector2(0.42, 0.25)]
## It paves its own ground, and half of that is water.
const CONTACT := 0.0
## The part of its plot that is land, as x and z. Only there can anyone dig, pour a slab or
## leave rubble.
const PLOT := Rect2(-1.01, -0.50, 1.04, 1.00)
const LOOSE := ["Section", "Gantry*", "Trolley*", "Cable*", "Hook*", "Arc", "Sparks", "Tender", "Jib"]
const DECK_TOP := 0.124
## It stands on the coast, and the coast alone turns it. See Library.heading().
const SHORE := true
## The surface of every lake and sea.
const WATER := -0.085
## Nothing shows below the water, which is opaque. This is deep enough for any wave.
const FLOOR := -0.30
## How far the slip reaches into the sea by level.
const REACH := [0.86, 0.96, 1.06]
## The slip starts here, in the mouth of the hall, and falls this much on every metre.
const HEAD := Vector2(-0.46, 0.112)
const FALL := 0.235
const SLOT := 0.285
const PIER := 0.365
## Where the middle of a finished ship floats. It looks out to sea.
const AFLOAT := 1.90
const LAUNCH := 0.88
## Sections the crane lowers for one ship.
const SECTIONS := 7
## From the hook down to what hangs in its chains.
const EYE := 0.085
const BAY := 0.53
const MOUTH := -0.45
const WIDE := [0.27, 0.31, 0.35]
const EAVES := [0.34, 0.43, 0.52]
const RISE := [0.12, 0.14, 0.16]
const RAIL := 0.66
const TOWER := Vector3(-0.17, 0.124, -0.46)
const OXIDE := Color("8b4a35", 0.98)
const PLATE := Color("848c90", 0.98)
const SLIME := Color("4a5140", 0.96)
const TIMBER := Color("8a6d48", 0.93)
const WET := Color("5a594f", 0.96)
const CRANE := Color("d9a02c", 0.93)


static func parts(level: int, team: Color) -> Array:
	var list := []
	var body = new(team, level)
	body._yard()
	add(list, "Body", body)
	for i in 2 if level == 3 else 1:
		var crane = new(team, level)
		crane._gantry()
		add(list, "Gantry%d" % i, crane)
		var carriage = new(team, level)
		carriage.trolley(0.104)
		add(list, "Trolley%d" % i, carriage)
		var rope = new(team, level)
		rope.cable()
		add(list, "Cable%d" % i, rope)
		var block = new(team, level)
		block.spreader(0.10, 0.07, EYE)
		add(list, "Hook%d" % i, block)
	if level > 1:
		var jib = new(team, level)
		jib._jib()
		add(list, "Jib", jib, Vector3(TOWER.x, HEIGHT[level - 1] - 0.10, TOWER.z))
	var ring = new(team, level)
	ring._section()
	add(list, "Section", ring)
	var tender = new(team, level)
	tender._tender()
	add(list, "Tender", tender)
	var flash = new(team, level)
	flash.arc()
	add(list, "Arc0", flash, Vector3.ZERO, 0.0, true)
	var spray = new(team, level)
	spray.sparks(0)
	add(list, "Sparks0", spray, Vector3.ZERO, 0.0, true)
	return list


## The top of the slip at this distance from the coast.
static func slip(x: float) -> float:
	return HEAD.y - (x - HEAD.x) * FALL


## Where the ship lies, its origin on its waterline: on the slip up to LAUNCH, and then on
## its way to AFLOAT.
static func berth(kind: String, level: int, progress: float) -> Transform3D:
	var long: float = Ships.file(kind).LENGTH
	var start := minf(HEAD.x + 0.03 + long * 0.5, REACH[level - 1] - long * 0.5 + 0.06)
	# It starts slowly, runs, and is braked by the water.
	var x := lerpf(start, AFLOAT, smoothstep(LAUNCH, 1.0, progress))
	var deep := keel(kind) + 0.022
	# Once its middle swims the bow comes up, and the stern rides down the rest of the slip.
	var swims := HEAD.x + (HEAD.y + deep - WATER) / FALL
	var tilt := atan(FALL) * (1.0 - smoothstep(swims, maxf(swims + 0.1, AFLOAT - 0.15), x))
	var y := maxf(WATER, slip(x) + deep if tilt >= atan(FALL) else WATER)
	var stern := x - long * 0.5
	if tilt < atan(FALL) and stern < REACH[level - 1]:
		y = maxf(y, slip(stern) + deep - long * 0.5 * sin(tilt))
	return Transform3D(Basis(Vector3.BACK, -tilt), Vector3(x, y, 0))


## How deep the hull of a kind goes below its waterline.
static func keel(kind: String) -> float:
	return -Ships.mesh(kind, BLUE).get_aabb().position.y


class Rig:
	var level := 1
	var cranes: Array = []
	var section: Node3D
	var jib: Node3D
	var tender: Node3D
	# The ship on the slip, its kind and its measures.
	var kind := ""
	var ship: Node3D
	var long := 0.0
	var beam := 0.0
	var tall := 0.0

	func _init(model: Node3D) -> void:
		level = 3 if model.has_node("Gantry1") else (2 if model.has_node("Jib") else 1)
		section = model.get_node("Section")
		tender = model.get_node("Tender")
		jib = model.get_node_or_null("Jib")
		for i in 2 if level == 3 else 1:
			cranes.append([model.get_node("Gantry%d" % i), model.get_node("Trolley%d" % i), model.get_node("Cable%d" % i), model.get_node("Hook%d" % i)])


	func lay(model: Node3D, what: String, deep: float) -> void:
		kind = what
		if is_instance_valid(ship):
			ship.free()
		ship = null
		if what not in Ships.KINDS:
			return
		var rival := model.has_node("Mast")
		ship = Ships.create(what, CRIMSON if rival else BLUE, "cinder" if rival else "vale")
		ship.name = "Workpiece"
		model.add_child(ship)
		long = Ships.file(what).LENGTH
		beam = Ships.file(what).BEAM
		tall = deep + 0.06


static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	if not model.has_meta(&"rig"):
		model.set_meta(&"rig", Rig.new(model))
	var rig: Rig = model.get_meta(&"rig")
	var on: bool = state.get("working", false)
	var busy: String = state.get("busy", "")
	if busy != rig.kind:
		rig.lay(model, busy, keel(busy) if busy in Ships.KINDS else 0.0)
	var progress := clampf(state.get("progress", 0.0), 0.0, 1.0)
	var high := DECK_TOP + RAIL - 0.16
	# With nothing to build, a section hangs ready in the crane.
	var hook := Vector3(-0.02, high - 0.05, 0)
	var size := Vector3(1.0, 0.13, 0.22)
	var tilt := 0.0
	var held := true
	var lit := false
	var seam := Vector3.ZERO
	if is_instance_valid(rig.ship):
		var at := berth(busy, rig.level, progress)
		var built := minf(progress / LAUNCH, 1.0)
		rig.ship.transform = at
		Ships.pose(rig.ship, {"built": built}, time)
		size = Vector3(1.0, rig.tall, rig.beam)
		if built < 1.0:
			# Out of the hall, along the slip, and down in front of the last one.
			var step := built * SECTIONS
			var q := step - floorf(step)
			var front := at * Vector3(rig.long * (minf((floorf(step) + 1.0) / SECTIONS, 0.94) - 0.5), rig.tall - keel(busy), 0)
			var sink := smoothstep(0.40, 0.66, q)
			tilt = -atan(FALL) * sink
			hook = Vector3(lerpf(MOUTH + 0.04, front.x, smoothstep(0.0, 0.40, q)), lerpf(high, front.y + EYE, sink), 0)
			if q > 0.74:
				hook.y = lerpf(front.y + EYE, high, smoothstep(0.74, 1.0, q))
				hook.x = lerpf(front.x, MOUTH + 0.04, smoothstep(0.86, 1.0, q))
			rig.section.transform = Transform3D(Basis(Vector3.BACK, tilt) * Basis.from_scale(size), front if q > 0.74 else hook - Vector3(0, EYE, 0))
			held = false
			lit = on and (q > 0.66 or q < 0.30)
			seam = at * Vector3(rig.long * (built - 0.5), 0.02, rig.beam * 0.5)
		else:
			hook = Vector3(MOUTH + 0.06, high, 0)
	rig.section.visible = not is_instance_valid(rig.ship) or progress < LAUNCH
	if held:
		rig.section.transform = Transform3D(Basis.from_scale(size), hook - Vector3(0, EYE, 0))
	_lift(rig.cranes[0], hook)
	if rig.cranes.size() > 1:
		# The second one stands over the outer end.
		var out := 0.66 + (0.05 * sin(time * 0.5) if on else 0.0)
		_lift(rig.cranes[1], Vector3(maxf(out, hook.x + 0.32), high + 0.05 - (0.04 * sin(time * 0.7) if on else 0.0), 0.12 * sin(time * 0.37) if on else 0.0))
	if rig.jib:
		rig.jib.rotation.y = 0.35 + (0.75 * sin(time * 0.21) if on else 0.0)
	# The water moves whether there is power or not.
	rig.tender.transform = Transform3D(Basis(Vector3.RIGHT, 0.05 * sin(time * 1.3)) * Basis(Vector3.BACK, 0.03 * sin(time * 0.9)),
		Vector3(0.34, WATER + 0.006 * sin(time * 1.1), 0.535))
	# A torch follows the edge of the growing hull.
	strike(model, 0, seam, time, lit)


## Move one gantry so that its hook hangs at `hook`.
static func _lift(crane: Array, hook: Vector3) -> void:
	var turn := Basis(Vector3.UP, PI * 0.5)
	var rail := DECK_TOP + RAIL + 0.074
	crane[0].transform = Transform3D(turn, Vector3(hook.x, DECK_TOP + 0.008, 0))
	crane[1].transform = Transform3D(turn, Vector3(hook.x, rail, hook.z))
	crane[2].transform = Transform3D(Basis.from_scale(Vector3(1, maxf(rail - hook.y, 0.01), 1)), Vector3(hook.x, rail, hook.z))
	crane[3].transform = Transform3D(Basis.IDENTITY, hook)


static func vents(level: int) -> Array:
	if level < 3:
		return []
	return [[Vector3(-0.86, 1.0, -0.22), 0.5]]


static func fires(level: int) -> Array[Vector3]:
	var roof: float = DECK_TOP + EAVES[level - 1] + RISE[level - 1]
	return [Vector3(-0.24, DECK_TOP, 0.44), Vector3(-0.70, roof - 0.02, 0.03), Vector3(0.45, DECK_TOP, PIER)]


# Ground and water ------------------------------------------------------------------------

func _yard() -> void:
	# The quay leaves a slot for the slip. Its walls go down to where no beach can show.
	_quay(-1.01, -0.44, -0.50, 0.50, 0.26)
	for s: float in [-1.0, 1.0]:
		_quay(-0.50, 0.03, minf(s * SLOT, s * 0.56), maxf(s * SLOT, s * 0.56), 0.02)
		box(Vector3(0.022, 0.118, s * 0.42), Vector3(0.030, 0.018, 0.26), CRANE, 0.004)
	_ramp()
	_piers()
	_hall()
	_stores()
	if rank > 1:
		_tower()


func _quay(x0: float, x1: float, z0: float, z1: float, cut: float) -> void:
	var middle := Vector3((x0 + x1) * 0.5, 0, (z0 + z1) * 0.5)
	var size := Vector3(x1 - x0, 0, z1 - z0)
	box(middle + Y * ((FLOOR + 0.07) * 0.5), size + Y * (0.07 - FLOOR), PLINTH, cut)
	box(middle + Y * 0.088, size + Vector3(-0.012, 0.050, -0.012), PRECAST, cut)
	box(middle + Y * 0.110, size + Vector3(-0.060, 0.028, -0.060), TARMAC, cut * 0.9)


## Two rails on timber, falling into the sea. What the tide reaches is dark and green.
func _ramp() -> void:
	var far: float = REACH[rank - 1]
	var lean := Basis(Z, -atan(FALL))
	var steps := 8
	for i in steps:
		var a := lerpf(HEAD.x, far, float(i) / steps)
		var b := lerpf(HEAD.x, far, float(i + 1) / steps)
		var top := Vector3((a + b) * 0.5, slip((a + b) * 0.5), 0)
		var tone := PRECAST if top.y > 0.0 else (WET if top.y > -0.07 else SLIME)
		box(top - lean.y * 0.030, Vector3((b - a) / cos(atan(FALL)) + 0.004, 0.060, SLOT * 2.0), tone, 0, lean)
	var from := Vector3(HEAD.x, HEAD.y, 0)
	var to := Vector3(far, slip(far), 0)
	var ties := int((far - HEAD.x) / 0.105)
	for i in ties:
		box(from.lerp(to, (i + 0.5) / ties) + lean.y * 0.006, Vector3(0.034, 0.014, 0.400), TIMBER if slip(lerpf(HEAD.x, far, (i + 0.5) / ties)) > -0.03 else TIMBER.darkened(0.45), 0, lean)
	for s: float in [-1.0, 1.0]:
		bar(from + Vector3(0, 0.020, s * 0.095), to + Vector3(0, 0.020, s * 0.095), 0.018, STEEL, 0.022)
		bar(from + Vector3(0, 0.012, s * (SLOT - 0.020)), to + Vector3(0, 0.012, s * (SLOT - 0.020)), 0.040, CRANE, 0.030)
		# Piles carry it where there is no beach below.
		var x := 0.20
		while x < far:
			tube(Vector3(x, FLOOR, s * 0.20), Vector3(x, slip(x) - 0.03, s * 0.20), 0.026, SLIME, 8)
			x += 0.28


## Two long piers on piles, with the crane rails, tyres for fenders and lamps at the ends.
func _piers() -> void:
	var far: float = REACH[rank - 1] - 0.06
	for s: float in [-1.0, 1.0]:
		var z := s * PIER
		box(Vector3(far * 0.5, DECK_TOP - 0.022, z), Vector3(far, 0.044, 0.140), PRECAST, 0.008)
		box(Vector3(far * 0.5, DECK_TOP - 0.056, z), Vector3(far - 0.02, 0.030, 0.090), PLINTH)
		bar(Vector3(-0.44, DECK_TOP + 0.005, z), Vector3(far - 0.03, DECK_TOP + 0.005, z), 0.012, STEEL, 0.016)
		for end: float in [-0.43, far - 0.025]:
			box(Vector3(end, DECK_TOP + 0.022, z), Vector3(0.022, 0.044, 0.050), CRANE, 0.004)
		var x := 0.10
		while x < far:
			for side: float in [-1.0, 1.0]:
				tube(Vector3(x, FLOOR, z + side * 0.050), Vector3(x, DECK_TOP - 0.06, z + side * 0.050), 0.021, SLIME, 8)
				tube(Vector3(x, WATER + 0.02, z + side * 0.050), Vector3(x, DECK_TOP - 0.05, z + side * 0.050), 0.023, PLINTH, 8)
			tube(Vector3(x + 0.09, 0.055, z + s * 0.070), Vector3(x + 0.09, 0.055, z + s * 0.092), 0.036, SOOT, 10)
			x += 0.235
		tube(Vector3(far - 0.03, DECK_TOP, z + s * 0.045), Vector3(far - 0.03, DECK_TOP + 0.13, z + s * 0.045), 0.009, SOOT, 6)
		drum(Vector3(far - 0.03, DECK_TOP + 0.140, z + s * 0.045), 0.018, 0.026, lens(BEACON if s < 0.0 else CYAN), 8)
		for i in 3:
			# Bollards for whoever ties up outside.
			drum(Vector3(0.14 + i * 0.28, DECK_TOP + 0.014, z + s * 0.048), 0.012, 0.028, SOOT, 8, 0.016)


# Hall and cranes ---------------------------------------------------------------------------

## Steel cladding around one great room, open from wall to wall toward the sea.
func _hall() -> void:
	var half: float = WIDE[rank - 1]
	var high: float = EAVES[rank - 1]
	var rise: float = RISE[rank - 1]
	var back := MOUTH - BAY
	var middle := (MOUTH + back) * 0.5
	var g := DECK_TOP
	box(Vector3(middle, g + 0.004, 0), Vector3(BAY - 0.02, 0.008, half * 2.0 - 0.02), SOOT)
	box(Vector3(back + 0.010, g + high * 0.5, 0), Vector3(0.020, high, half * 2.0), SHEET)
	for s: float in [-1.0, 1.0]:
		box(Vector3(middle, g + high * 0.5, s * (half - 0.010)), Vector3(BAY, high, 0.020), SHEET)
		box(Vector3(middle, g + high - 0.050, s * (half + 0.003)), Vector3(BAY - 0.01, 0.080, 0.012), accent)
		box(Vector3(middle, g + 0.030, s * (half + 0.003)), Vector3(BAY - 0.01, 0.060, 0.010), trim)
		for i in 4:
			var x := back + 0.085 + i * 0.120
			box(Vector3(x, g + high * 0.52, s * (half + 0.002)), Vector3(0.080, high * 0.24, 0.008), lens(CYAN.darkened(0.35)) if i % 2 == 0 else GLASS)
			bar(Vector3(x + 0.060, g, s * (half + 0.004)), Vector3(x + 0.060, g + high, s * (half + 0.004)), 0.014, trim)
		# Posts of the open mouth, in hazard colours.
		for i in 6:
			box(Vector3(MOUTH + 0.004, g + high * (i + 0.5) / 6.0, s * (half - 0.014)), Vector3(0.030, high / 6.0, 0.040), CRANE if i % 2 == 0 else SOOT)
		_slope(s, back, MOUTH + 0.03, half, g + high, rise)
	# Gables. The one in front only closes the triangle above the beam.
	for x: float in [back + 0.008, MOUTH - 0.004]:
		var left := Vector3(x, g + high, -half)
		var right := Vector3(x, g + high, half)
		var tip := Vector3(x, g + high + rise, 0)
		_sheet([left, right, tip], -X if x < middle else X, accent if x > middle else SHEET)
		_sheet([left, right, tip], X if x < middle else -X, SOOT)
	box(Vector3(MOUTH, g + high - 0.012, 0), Vector3(0.036, 0.036, half * 2.0), trim)
	# Lamps in the roof shine on what is being cut inside.
	for i in 3:
		box(Vector3(back + 0.12 + i * 0.15, g + high - 0.030, 0), Vector3(0.050, 0.010, half * 1.1), lens(WHITE_LIGHT))
	for i in 3:
		box(Vector3(back + 0.13, g + 0.016 + i * 0.016, half * (0.45 - i * 0.02)), Vector3(0.20, 0.012, 0.12), PLATE.darkened(0.08 * i))
	tube(Vector3(back + 0.10, g + 0.060, -half * 0.45), Vector3(back + 0.34, g + 0.060, -half * 0.45), 0.050, OXIDE, 10)
	# A lantern of glass along the ridge.
	box(Vector3(middle, g + high + rise + 0.012, 0), Vector3(BAY * 0.80, 0.044, 0.070), lens(CYAN.darkened(0.45)))
	box(Vector3(middle, g + high + rise + 0.038, 0), Vector3(BAY * 0.84, 0.012, 0.092), trim, 0.004)
	if rank == 3:
		for i in 2:
			var foot := Vector3(-0.86 + i * 0.13, g + high * 0.9, -0.22)
			tube(foot, Vector3(foot.x, 1.00 - i * 0.07, foot.z), 0.030, PLATE, 12, 0.025)
			tube(Vector3(foot.x, 0.91 - i * 0.07, foot.z), Vector3(foot.x, 0.95 - i * 0.07, foot.z), 0.029, accent, 12)
			tube(Vector3(foot.x, 1.00 - i * 0.07, foot.z), Vector3(foot.x, 1.004 - i * 0.07, foot.z), 0.020, BLACK, 10)


## One side of the roof, ribbed, with the anchor large in the middle.
func _slope(s: float, x0: float, x1: float, half: float, high: float, rise: float) -> void:
	var run := half + 0.022
	var angle := atan2(rise, half)
	var long := run / cos(angle)
	var turn := Basis(Y, 0.0 if s > 0.0 else PI) * Basis(X, angle)
	var middle := Vector3((x0 + x1) * 0.5, high + rise - (long * 0.5) * sin(angle), s * (long * 0.5) * cos(angle))
	box(middle, Vector3(x1 - x0, 0.018, long), accent, 0.003, turn)
	for i in 5:
		var x := (float(i) / 4.0 - 0.5) * (x1 - x0 - 0.03)
		box(middle + turn * Vector3(x, 0.012, 0), Vector3(0.016, 0.010, long - 0.01), trim, 0, turn)
	var plate := minf(long - 0.05, 0.30)
	box(middle + turn * Vector3(0, 0.014, 0), Vector3(plate, 0.012, plate), Emblem.INK, 0.006, turn)
	Emblem.anchor(self, Transform3D(turn, middle + turn.y * 0.020), plate * 0.46)


func _sheet(corners: Array, outward: Vector3, color: Color) -> void:
	if (corners[2] - corners[0]).cross(corners[1] - corners[0]).dot(outward) < 0.0:
		corners = [corners[0], corners[2], corners[1]] if corners.size() == 3 else [corners[3], corners[2], corners[1], corners[0]]
	_face(PackedVector3Array(corners), color)


## Two legs on either pier and a bridge across the slip.
func _gantry() -> void:
	portal(-PIER, PIER, RAIL, -PIER - 0.07, PIER + 0.07, 0.110)


## The post of the slewing crane. It tells the second level from afar.
func _tower() -> void:
	var top: float = HEIGHT[rank - 1] - 0.10
	box(TOWER + Y * 0.030, Vector3(0.160, 0.060, 0.160), PRECAST, 0.020)
	for i in 4:
		var out := Basis(Y, (i + 0.5) * PI * 0.5).x
		var next := Basis(Y, (i + 1.5) * PI * 0.5).x
		var bays := 5
		for k in bays:
			var low := lerpf(TOWER.y + 0.05, top, float(k) / bays)
			var tall := lerpf(TOWER.y + 0.05, top, float(k + 1) / bays)
			var a := Vector3(TOWER.x, low, TOWER.z)
			var b := Vector3(TOWER.x, tall, TOWER.z)
			bar(a + out * 0.058, b + out * 0.058, 0.016, CRANE)
			bar(a + out * 0.058, b + next * 0.058, 0.009, CRANE.darkened(0.2))
	drum(Vector3(TOWER.x, top, TOWER.z), 0.062, 0.024, SOOT, 14)


## Its arm: long toward the sea, short and heavy behind.
func _jib() -> void:
	var long := 0.62 if rank == 2 else 0.74
	drum(Y * 0.014, 0.056, 0.020, STEEL, 14)
	box(Vector3(0.020, 0.060, 0.062), Vector3(0.080, 0.080, 0.050), accent, 0.010)
	box(Vector3(0.062, 0.066, 0.062), Vector3(0.006, 0.040, 0.040), lens(CYAN))
	for s: float in [-1.0, 1.0]:
		bar(Vector3(-0.28, 0.040, s * 0.030), Vector3(long, 0.040, s * 0.030), 0.016, CRANE)
		bar(Vector3(0.0, 0.170, 0), Vector3(long * 0.72, 0.046, s * 0.028), 0.007, SOOT)
		bar(Vector3(0.0, 0.170, 0), Vector3(-0.25, 0.046, s * 0.028), 0.007, SOOT)
		bar(Vector3(0.0, 0.030, s * 0.030), Vector3(0.0, 0.172, 0), 0.016, CRANE)
	for i in 9:
		var x := lerpf(0.06, long - 0.02, i / 8.0)
		bar(Vector3(x - 0.03, 0.040, -0.030), Vector3(x + 0.03, 0.040, 0.030), 0.008, CRANE.darkened(0.2))
	box(Vector3(-0.245, 0.030, 0), Vector3(0.090, 0.090, 0.084), PLINTH, 0.008)
	box(Vector3(-0.245, 0.030, 0), Vector3(0.050, 0.094, 0.088), accent)
	drum(Vector3(0, 0.180, 0), 0.010, 0.020, lens(BEACON), 6)
	# It always carries something: a stack of plates in a sling.
	var hang := long * 0.80
	box(Vector3(hang, 0.030, 0), Vector3(0.070, 0.026, 0.080), SOOT, 0.004)
	bar(Vector3(hang, 0.03, 0), Vector3(hang, -0.27, 0), 0.008, SOOT)
	for s: float in [-1.0, 1.0]:
		bar(Vector3(hang, -0.27, 0), Vector3(hang + s * 0.065, -0.335, 0), 0.006, SOOT)
	box(Vector3(hang, -0.345, 0), Vector3(0.170, 0.022, 0.090), OXIDE)
	box(Vector3(hang, -0.325, 0), Vector3(0.150, 0.016, 0.080), PLATE)


## What lies about on a quay that works for a living.
func _stores() -> void:
	var g := DECK_TOP
	# Ribs and plates for the next hull, on the side toward the player at rest.
	for i in 3:
		box(Vector3(-0.24, g + 0.012 + i * 0.018, 0.455), Vector3(0.220 - i * 0.020, 0.014, 0.110), OXIDE if i % 2 == 0 else PLATE, 0, Basis(Y, 0.05 * i))
	for i in 3:
		var at := Vector3(-0.065, g, 0.400 + i * 0.045)
		bar(at, at + Y * 0.090, 0.012, OXIDE)
		bar(at + Y * 0.085, at + Vector3(-0.055, 0.120, 0), 0.012, OXIDE)
	for i in 1 + rank:
		var at := Vector3(-0.480 - i * 0.080, g + 0.042, 0.450 - maxf(0.0, i - 2) * 0.02)
		drum(at, 0.032, 0.084, accent if i % 2 == 0 else PLATE, 12)
		drum(at + Y * 0.044, 0.026, 0.006, SOOT, 12)
	# A great spare anchor leans on the quay.
	var turn := Basis(Y, 0.5)
	var foot := Vector3(-0.385, g + 0.010, -0.455)
	bar(foot + turn * Vector3(-0.07, 0, 0), foot + turn * Vector3(0.07, 0, 0), 0.020, SOOT)
	bar(foot, foot + turn * Vector3(0, 0.02, -0.11), 0.018, SOOT)
	# Coiled hawsers.
	for i in 2:
		drum(Vector3(-0.56 - i * 0.10, g + 0.014, -0.440), 0.038, 0.028, TIMBER, 12)
		drum(Vector3(-0.56 - i * 0.10, g + 0.030, -0.440), 0.018, 0.006, SOOT, 10)


# Afloat ---------------------------------------------------------------------------------------

## A ring of a hull, open at both ends, a tenth of a metre long. Its rim is the origin,
## and its height and width are one, to be stretched to the ship that is being built.
func _section() -> void:
	var rim: Array[Vector2] = [Vector2(0.50, 0.0), Vector2(0.50, -0.55), Vector2(0.28, -1.0), Vector2(-0.28, -1.0), Vector2(-0.50, -0.55), Vector2(-0.50, 0.0)]
	for i in 5:
		var a := rim[i]
		var b := rim[i + 1]
		var out := Vector3(0, a.y + b.y + 0.9, a.x + b.x)
		var inner := [a * 0.88, b * 0.88]
		var l := -0.05
		var r := 0.05
		_sheet([Vector3(l, a.y, a.x), Vector3(r, a.y, a.x), Vector3(r, b.y, b.x), Vector3(l, b.y, b.x)], out, PLATE if i in [0, 4] else OXIDE)
		_sheet([Vector3(l, inner[0].y, inner[0].x), Vector3(r, inner[0].y, inner[0].x), Vector3(r, inner[1].y, inner[1].x), Vector3(l, inner[1].y, inner[1].x)], -out, OXIDE.darkened(0.35))
		for x: float in [l, r]:
			_sheet([Vector3(x, a.y, a.x), Vector3(x, b.y, b.x), Vector3(x, inner[1].y, inner[1].x), Vector3(x, inner[0].y, inner[0].x)], X * x, PLATE)
	box(Vector3(0, -0.03, 0), Vector3(0.030, 0.06, 0.90), OXIDE)


## A small work boat that lies outside the pier, whatever else goes on.
func _tender() -> void:
	box(Vector3(-0.010, 0.006, 0), Vector3(0.220, 0.070, 0.110), OXIDE, 0.030)
	box(Vector3(-0.010, 0.040, 0), Vector3(0.236, 0.026, 0.118), accent, 0.034)
	box(Vector3(-0.010, 0.055, 0), Vector3(0.200, 0.006, 0.092), TIMBER, 0.026)
	box(Vector3(0.020, 0.090, 0), Vector3(0.074, 0.070, 0.066), PRECAST, 0.008)
	box(Vector3(0.020, 0.130, 0), Vector3(0.090, 0.012, 0.080), accent, 0.006)
	box(Vector3(0.058, 0.098, 0), Vector3(0.004, 0.026, 0.050), GLASS)
	tube(Vector3(-0.045, 0.055, 0), Vector3(-0.045, 0.135, 0), 0.014, SOOT, 8)
	for s: float in [-1.0, 1.0]:
		tube(Vector3(-0.060, 0.020, s * 0.060), Vector3(-0.060, 0.020, s * 0.074), 0.020, SOOT, 8)
