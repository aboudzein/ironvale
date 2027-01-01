extends "res://client/models/forge.gd"
## What builders bring to a site: stakes, steel, scaffolding, a tower crane and
## stacks of material, all in metres. `half` is half the footprint. Meshes are
## shared by every site of about the same size. The Union works in black iron.
const TAPE := Color("d9772c")
const TIMBER := Color("9a7b4f", 0.93)
const HAZARD := Color("d2a12d")
const IRON := Color("55504e", 0.99)
const ROD := Color("7c4a33", 0.99)
const LIFT := 0.27
## Nothing lower than this needs a column.
const STOREY := 0.16
static var _shelf := {}

var steel := ALLOY
var crane_paint := HAZARD


func _init(rust := false) -> void:
	super(CRIMSON if rust else BLUE, 1)
	if rust:
		steel = IRON
		crane_paint = Color("8f2a20")


## One mesh for each piece, size and side. Sizes are rounded, so a city shares a
## few dozen.
static func piece(method: String, rust: bool, args: Array = []) -> ArrayMesh:
	var key := [method, rust, args]
	if not _shelf.has(key):
		var forge = load("res://client/world/wear/kit.gd").new(rust)
		forge.callv(method, args)
		_shelf[key] = forge.finish()
	return _shelf[key]


## Stakes with tape, profile boards and string lines around the plot.
func stakes(half: Vector2) -> void:
	var corners := [Vector3(half.x, 0, half.y), Vector3(-half.x, 0, half.y), Vector3(-half.x, 0, -half.y), Vector3(half.x, 0, -half.y)]
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var along := a.direction_to(b)
		var tall := Y * 0.15
		# The lines run past each other and cross over the corner.
		bar(a - along * 0.10 + Y * 0.115, b + along * 0.10 + Y * 0.115, 0.010, WHITE)
		for end: Vector3 in [a - along * 0.10, b + along * 0.10]:
			bar(end, end + tall, 0.020, TIMBER)
			box(end + tall, Vector3(0.026, 0.030, 0.026), TAPE)
		var spans := maxi(1, roundi(a.distance_to(b) / 0.5))
		for k in range(1, spans):
			var foot := a.lerp(b, float(k) / spans)
			bar(foot, foot + Y * 0.13, 0.016, TIMBER)
			box(foot + Y * 0.118 + along * 0.025, Vector3(0.050, 0.026, 0.008), paint if k % 2 else TAPE, 0.0,
				Basis(along, Y, along.cross(Y)))


## The same for one wall section: a trench between two strings, with pegs where
## the next section carries on.
func trench(half: Vector2) -> void:
	box(Vector3(0, 0.007, 0), Vector3(half.x * 2.0, 0.014, half.y * 2.0), kit_coat(Color("6f5738"), FINISH_MATTE))
	for s in [-1, 1]:
		var y := Y * 0.085
		bar(Vector3(-half.x, 0, s * half.y * 1.25) + y, Vector3(half.x, 0, s * half.y * 1.25) + y, 0.009, WHITE)
		var peg := Vector3(-half.x + 0.02, 0, s * half.y * 1.25)
		bar(peg, peg + Y * 0.12, 0.018, TIMBER)
		box(peg + Y * 0.115, Vector3(0.026, 0.028, 0.026), TAPE if s > 0 else paint)


## Formwork around the slab with its reinforcing mesh.
func formwork(half: Vector2) -> void:
	for s in [-1, 1]:
		box(Vector3(0, 0.045, s * half.y), Vector3(half.x * 2.0 + 0.04, 0.09, 0.022), TIMBER)
		box(Vector3(s * half.x, 0.045, 0), Vector3(0.022, 0.09, half.y * 2.0), TIMBER)
	var nx := maxi(2, roundi(half.x * 2.0 / 0.13))
	var nz := maxi(2, roundi(half.y * 2.0 / 0.13))
	for i in range(1, nx):
		box(Vector3(lerpf(-half.x, half.x, float(i) / nx), 0.046, 0), Vector3(0.010, 0.010, half.y * 2.0), ROD)
	for i in range(1, nz):
		box(Vector3(0, 0.054, lerpf(-half.y, half.y, float(i) / nz)), Vector3(half.x * 2.0, 0.010, 0.010), ROD)


## Cleared ground with the spoil pushed to one side.
func earth(half: Vector2) -> void:
	box(Vector3(0, 0.006, 0), Vector3(half.x * 2.0, 0.012, half.y * 2.0), kit_coat(Color("6f5738"), FINISH_MATTE), 0.06)
	for i in 9:
		var at := Vector3(lerpf(-half.x * 0.9, half.x * 0.7, _roll(i, 1.0)), 0.02, -half.y * lerpf(0.86, 1.02, _roll(i, 2.0)))
		var size := lerpf(0.09, 0.17, _roll(i, 3.0))
		lathe(at, [Vector2(size, -0.02), Vector2(size * 0.72, size * 0.30), Vector2(size * 0.25, size * 0.50)],
			[kit_coat(Color("7a6142").darkened(_roll(i, 4.0) * 0.2), FINISH_MATTE)], 7)


func slab(half: Vector2) -> void:
	box(Vector3(0, 0.035, 0), Vector3(half.x * 2.0, 0.07, half.y * 2.0), kit_coat(STONE.lightened(0.08), FINISH_CONCRETE), 0.01)


## Columns and beams under the roof that will cover them. `roofs` holds the
## height of the finished building over a grid of `across` by `deep` posts.
func frame(half: Vector2, across: int, deep: int, roofs: Array) -> void:
	var at := func(i: int, k: int) -> Vector3:
		return Vector3(lerpf(-half.x, half.x, float(i) / (across - 1)), 0, lerpf(-half.y, half.y, float(k) / (deep - 1)))
	for i in across:
		for k in deep:
			var tall: float = roofs[i * deep + k]
			if tall < STOREY:
				continue
			var foot: Vector3 = at.call(i, k)
			box(foot + Y * tall * 0.5, Vector3(0.016, tall, 0.046), steel)
			for s in [-1, 1]:
				box(foot + Vector3(0, tall * 0.5, s * 0.021), Vector3(0.044, tall, 0.010), steel)
			for step: Array in [[1, 0], [0, 1]]:
				var i2: int = i + step[0]
				var k2: int = k + step[1]
				if i2 >= across or k2 >= deep:
					continue
				var far: float = roofs[i2 * deep + k2]
				var low := minf(tall, far)
				if low < STOREY:
					continue
				var other: Vector3 = at.call(i2, k2)
				var floors := maxi(1, roundi(low / LIFT))
				for f in range(1, floors + 1):
					var y := Y * (low * f / floors - 0.018)
					bar(foot + y, other + y, 0.030, steel, 0.022)
				# Every other outside bay is braced.
				var edge: bool = (step[0] == 1 and (k == 0 or k == deep - 1)) or (step[1] == 1 and (i == 0 or i == across - 1))
				if edge and (i + k) % 2 == 0:
					for f in floors:
						bar(foot + Y * low * f / floors, other + Y * low * (f + 1) / floors, 0.012, steel)


## Tube scaffolding behind and beside the building. The front stays open for the
## crane, and a small building also keeps its right side clear, so it is not
## lost behind its own poles.
func scaffold(half: Vector2, height: float) -> void:
	var out := half + Vector2(0.075, 0.075)
	var runs := [[Vector3(out.x, 0, -out.y), Vector3(-out.x, 0, -out.y)], [Vector3(-out.x, 0, -out.y), Vector3(-out.x, 0, out.y * 0.94)]]
	if half.x > 0.62:
		runs.append([Vector3(out.x, 0, out.y * 0.30), Vector3(out.x, 0, -out.y)])
	var lifts := maxi(1, ceili(height / LIFT))
	for run: Array in runs:
		var a: Vector3 = run[0]
		var b: Vector3 = run[1]
		var along := a.direction_to(b)
		var outward := Y.cross(along) * -1.0
		if outward.dot(a + b) < 0.0:
			outward = -outward
		var bays := maxi(1, roundi(a.distance_to(b) / 0.34))
		for i in bays + 1:
			var foot := a.lerp(b, float(i) / bays)
			for lane in 2:
				var post := foot + outward * lane * 0.085
				bar(post, post + Y * lifts * LIFT, 0.011, ALLOY)
			for f in range(1, lifts + 1):
				bar(foot + Y * f * LIFT, foot + outward * 0.085 + Y * f * LIFT, 0.009, ALLOY)
		for f in range(1, lifts + 1):
			var y := Y * f * LIFT
			for lane in 2:
				bar(a + outward * lane * 0.085 + y, b + outward * lane * 0.085 + y, 0.010, ALLOY)
			box((a + b) * 0.5 + outward * 0.042 + y * 1.0 + Y * 0.010, Vector3(a.distance_to(b), 0.010, 0.072), TIMBER, 0.0,
				Basis(along, Y, along.cross(Y)))
			bar(a + outward * 0.085 + y + Y * 0.085, b + outward * 0.085 + y + Y * 0.085, 0.008, HAZARD)
		for i in range(0, bays, 2):
			var p := a.lerp(b, float(i) / bays) + outward * 0.087
			var q := a.lerp(b, float(i + 1) / bays) + outward * 0.087
			for f in lifts:
				bar(p + Y * f * LIFT, q + Y * (f + 1) * LIFT, 0.007, ALLOY)


## A lattice from a to b, square in section.
func lattice(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var up := a.direction_to(b)
	var side := (X if absf(up.x) < 0.9 else Z).cross(up).normalized()
	var deep := up.cross(side)
	var length := a.distance_to(b)
	var steps := maxi(1, roundi(length / (width * 1.25)))
	var posts := [side + deep, side - deep, -side - deep, -side + deep]
	for k in 4:
		var post: Vector3 = posts[k] * width * 0.5
		var next: Vector3 = posts[(k + 1) % 4] * width * 0.5
		bar(a + post, b + post, width * 0.15, color)
		for i in steps:
			var low := up * (length * i / steps)
			var high := up * (length * (i + 1) / steps)
			if i % 2:
				bar(a + post + low, a + next + high, width * 0.09, color)
			else:
				bar(a + next + low, a + post + high, width * 0.09, color)


func crane_mast(height: float) -> void:
	box(Y * 0.035, Vector3(0.28, 0.07, 0.28), kit_coat(STONE, FINISH_CONCRETE), 0.02)
	lattice(Y * 0.07, Y * height, 0.080, crane_paint)
	drum(Y * (height + 0.012), 0.062, 0.035, DARK, 10)


## The jib points along X and turns about the top of the mast.
func crane_jib(reach: float) -> void:
	lattice(Vector3(0.06, 0.055, 0), Vector3(reach, 0.055, 0), 0.055, crane_paint)
	lattice(Vector3(-0.06, 0.055, 0), Vector3(-reach * 0.36, 0.055, 0), 0.055, crane_paint)
	box(Vector3(0.010, 0.055, 0.072), Vector3(0.10, 0.10, 0.075), WHITE, 0.012)
	box(Vector3(0.030, 0.064, 0.112), Vector3(0.060, 0.060, 0.006), GLASS)
	lattice(Vector3(0, 0.08, 0), Vector3(0, 0.27, 0), 0.040, crane_paint)
	bar(Vector3(0, 0.27, 0), Vector3(reach * 0.66, 0.085, 0), 0.007, DARK)
	bar(Vector3(0, 0.27, 0), Vector3(-reach * 0.32, 0.085, 0), 0.007, DARK)
	for i in 3:
		box(Vector3(-reach * 0.36 + i * 0.052, -0.005, 0), Vector3(0.044, 0.13, 0.095), kit_coat(STONE.darkened(0.15), FINISH_CONCRETE), 0.006)
	drum(Vector3(0, 0.285, 0), 0.013, 0.026, lens(BEACON), 6)


## One metre of cable from the trolley down.
func cable() -> void:
	bar(Y * -1.0, Vector3.ZERO, 0.009, DARK)


## What hangs on the hook: a wall panel in its slings.
func load_panel() -> void:
	for s in [-1, 1]:
		bar(Vector3(0, 0, 0), Vector3(s * 0.11, -0.10, 0), 0.006, DARK)
	box(Y * 0.0, Vector3(0.026, 0.035, 0.026), HAZARD)
	box(Y * -0.17, Vector3(0.27, 0.15, 0.022), paint, 0.006)
	box(Y * -0.17, Vector3(0.285, 0.014, 0.028), DECK)


## Bundled girders on sleepers, `rows` high.
func girders(rows: int) -> void:
	for s in [-1, 1]:
		box(Vector3(s * 0.15, 0.012, 0), Vector3(0.03, 0.024, 0.19), TIMBER)
	for row in rows:
		for i in 4 - row % 2:
			var at := Vector3((row % 3 - 1) * 0.012, 0.042 + row * 0.036, (i - 1.5 + (row % 2) * 0.5) * 0.045)
			box(at, Vector3(0.48, 0.008, 0.036), steel)
			box(at + Y * 0.011, Vector3(0.48, 0.022, 0.008), steel)
			box(at + Y * 0.022, Vector3(0.48, 0.008, 0.036), steel)


## Wall panels in the building's own colour on a pallet.
func panels(rows: int) -> void:
	for s in [-1, 0, 1]:
		box(Vector3(s * 0.11, 0.014, 0), Vector3(0.03, 0.028, 0.22), TIMBER)
	for row in rows:
		box(Vector3((row % 2) * 0.010, 0.040 + row * 0.024, (row % 3 - 1) * 0.007), Vector3(0.29, 0.018, 0.21),
			paint if row % 3 != 1 else PALE, 0.004)
	for s in [-1, 1]:
		box(Vector3(s * 0.09, 0.034 + rows * 0.012, 0), Vector3(0.010, rows * 0.024 + 0.012, 0.222), HAZARD)


## Drums, sacks and a mixer, the last things to leave.
func stores() -> void:
	box(Vector3(-0.12, 0.016, 0), Vector3(0.18, 0.030, 0.16), TIMBER)
	for i in 3:
		box(Vector3(-0.12 + (i % 2) * 0.01, 0.045 + i * 0.030, 0), Vector3(0.15 - i * 0.02, 0.028, 0.13), kit_coat(WHITE, FINISH_MATTE), 0.012)
	lathe(Vector3(0.10, 0.075, 0), [Vector2(0.030, 0.0), Vector2(0.058, 0.035), Vector2(0.058, 0.065), Vector2(0.026, 0.115)], [HAZARD], 10,
		Basis(Z, 0.55))
	for s in [-1, 1]:
		bar(Vector3(0.10, 0.10, s * 0.05), Vector3(0.10 + s * 0.02, 0, s * 0.075), 0.012, DARK)


## Battery work lamp on a tripod for night repairs. Its head is at 0.34.
func work_lamp() -> void:
	for i in 3:
		var way := Vector3(cos(i * TAU / 3.0), 0, sin(i * TAU / 3.0))
		bar(way * 0.075, Y * 0.16, 0.010, DARK)
	bar(Y * 0.15, Y * 0.32, 0.012, HAZARD)
	box(Y * 0.34, Vector3(0.13, 0.055, 0.035), DARK, 0.008)
	box(Vector3(0, 0.34, 0.019), Vector3(0.11, 0.040, 0.006), lens(WHITE_LIGHT))


## Broken slabs, bent girders and plate heaped inside a fallen footprint. The
## Union's own heap comes from its forge. This one is the player's pale concrete.
func heap(half: Vector2, variant := 0) -> void:
	var tones := [STONE, PALE.darkened(0.25), STONE.darkened(0.35), Color("6b6a65"), STONE.lightened(0.05)]
	if steel == IRON:
		tones = [Color("5d5551"), Color("423835"), Color("6e6661"), Color("3b3533"), Color("5d5551")]
	for i in 64:
		var reach := sqrt(_roll(i + variant * 71, 1.0))
		var way := _roll(i + variant * 71, 2.0) * TAU
		var size := lerpf(0.05, 0.20, pow(_roll(i + variant * 71, 3.0), 1.6)) * clampf(half.length() * 1.1, 0.55, 1.1)
		var at := Vector3(cos(way) * half.x * reach, 0.075 + (1.0 - reach) * 0.24 * _roll(i + variant * 71, 4.0), sin(way) * half.y * reach)
		var tumble := Basis(Y, way * 3.0) * Basis(X, _roll(i + variant * 71, 5.0) * 1.1 - 0.55) * Basis(Z, _roll(i + variant * 71, 6.0) * 0.9 - 0.45)
		box(at, Vector3(size * 1.5, size * 0.5, size), kit_coat(tones[i % 5], FINISH_CONCRETE), size * 0.10, tumble)
	# Small heaps come in rows, so they need less steel.
	for i in 14 if half.length() > 0.45 else 6:
		var way := _roll(i + variant * 71, 7.0) * TAU
		var foot := Vector3(cos(way) * half.x * 0.72, 0.08, sin(way) * half.y * 0.72)
		var far := minf(0.36, half.length() * 0.4)
		var tip := foot + Vector3(cos(way + 2.4), 0.3 + _roll(i + variant * 71, 8.0), sin(way + 2.4)) * far
		var knee := foot.lerp(tip, 0.55) + Vector3(0.05, 0.07, -0.04) * (_roll(i + variant * 71, 9.0) - 0.3)
		bar(foot, knee, 0.024, steel if i % 3 else paint)
		bar(knee, tip, 0.021, steel if i % 3 else paint)
	for i in 7:
		var way := _roll(i + variant * 71, 10.0) * TAU
		box(Vector3(cos(way) * half.x * 0.55, 0.16, sin(way) * half.y * 0.55), Vector3(0.28, 0.016, 0.20) * clampf(half.length(), 0.4, 1.0),
			paint if i % 2 else PALE, 0.02, Basis(Y, way) * Basis(X, 0.45 - 0.9 * _roll(i + variant * 71, 11.0)))


static func _roll(index: int, lane: float) -> float:
	return fposmod(sin(index * 127.1 + lane * 311.7) * 43758.5453, 1.0)
