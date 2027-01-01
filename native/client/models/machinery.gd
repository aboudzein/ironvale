extends "res://client/models/forge.gd"
## Fittings the Engineering Yard, Barracks and Repair Depot have in common:
## rolled steel, cranes, torches and stencils, and the arithmetic that moves them.
##
## Motion is a pure function of the clock. A pose never depends on the last one.

const Assembly = preload("res://client/models/assembly.gd")
const SAFETY := Color("d9a02c")
const ZINC := Color("8a949b")
const SOOT := Color("23282d")
const PRECAST := Color("a8a396", 0.96)
const PLINTH := Color("6f6d68", 0.96)
const TARMAC := Color("4b4c4b", 0.93)
const SHEET := Color("848a88", 0.92)
## Matte white turns scarlet on a Union building, as the stock insignia do.
const MARK := Color("d6d3c7", 0.93)
const PRIMER := Color("8c5036", 0.98)

## The livery color at full strength, reserved for identification.
var accent := BLUE


func _init(team := BLUE, level := 1) -> void:
	super(team, level)
	accent = team.lerp(Color("4d5a68"), 0.10)
	paint = team.lerp(Color("596775"), 0.28)
	trim = paint.darkened(0.34)


# Ground ------------------------------------------------------------------------

## Kerbed slab. Its working surface lies at 0.124 whatever it is made of.
func lot(span: float, depth: float, surface: Color) -> void:
	box(Y * 0.025, Vector3(span, 0.09, depth), kit_coat(STONE.darkened(0.45), FINISH_CONCRETE), 0.07)
	box(Y * 0.076, Vector3(span - 0.03, 0.068, depth - 0.03), PRECAST, 0.06)
	box(Y * 0.107, Vector3(span - 0.10, 0.034, depth - 0.10), surface, 0.04)


## A painted line lying on the ground between two points.
func stripe(a: Vector3, b: Vector3, width: float, color := MARK) -> void:
	bar(a + Y * 0.0015, b + Y * 0.0015, 0.005, color, width)


## Slanted hazard blocks along X.
func hazard(at: Vector3, length: float, width: float, count: int, axis := Basis.IDENTITY) -> void:
	box(at, Vector3(length, 0.005, width), SOOT, 0, axis)
	for i in count:
		box(at + axis * Vector3(length * ((i + 0.5) / count - 0.5), 0.002, 0), Vector3(length * 0.5 / count, 0.005, width * 0.98),
			kit_coat(SAFETY, FINISH_MATTE), 0, axis)


## Stencilled seven-segment figure lying in the axis's XZ plane, top toward -Z.
func numeral(at: Vector3, digit: int, height: float, axis := Basis.IDENTITY, color := MARK) -> void:
	const LIT := [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f]
	var w := height * 0.5
	var t := height * 0.17
	var h := height * 0.5
	# Clockwise from the top, then the middle bar.
	var bars := [Vector3(0, 0, -h), Vector3(w * 0.5, 1, -h * 0.5), Vector3(w * 0.5, 1, h * 0.5), Vector3(0, 0, h),
		Vector3(-w * 0.5, 1, h * 0.5), Vector3(-w * 0.5, 1, -h * 0.5), Vector3.ZERO]
	for i in 7:
		if LIT[digit] >> i & 1:
			var tall: bool = bars[i].y > 0.5
			box(at + axis * Vector3(bars[i].x, 0, bars[i].z), Vector3(t if tall else w + t, 0.005, h + t if tall else t), color, 0, axis)


# Steelwork ---------------------------------------------------------------------

## Rolled I-section. Depth runs up, or along the given direction.
func girder(a: Vector3, b: Vector3, depth: float, width: float, color: Color) -> void:
	var gauge := depth * 0.16
	bar(a, b, depth * 0.9, color, width * 0.22)
	for s in [-1, 1]:
		bar(a + Y * (s * (depth - gauge) * 0.5), b + Y * (s * (depth - gauge) * 0.5), gauge, color, width)


## Triangular lattice mast with a warning lamp. Red and pale bands alternate.
func lattice(foot: Vector3, height: float, spread: float, bays: int) -> void:
	var peak := foot + Y * height
	for i in 3:
		var out := Basis(Y, i * TAU / 3 + 0.5).x
		var next := Basis(Y, (i + 1) * TAU / 3 + 0.5).x
		for j in bays:
			var u := float(j) / bays
			var v := float(j + 1) / bays
			var low := foot.lerp(peak, u) + out * spread * lerpf(1.0, 0.35, u)
			var high := foot.lerp(peak, v) + out * spread * lerpf(1.0, 0.35, v)
			bar(low, high, 0.011, BEACON.darkened(0.12) if j % 2 else WHITE)
			bar(low, foot.lerp(peak, v) + next * spread * lerpf(1.0, 0.35, v), 0.006, ZINC)
	drum(peak + Y * 0.012, 0.014, 0.024, lens(BEACON), 6)


## Travelling portal crane, standing on rails at the two given offsets. Its twin
## girders run along X above the origin and may overhang either leg. A wide crown
## lets a load swing out between the legs to the overhang.
func portal(left: float, right: float, height: float, from: float, to: float, splay: float, crown := 0.052) -> void:
	var color := SAFETY.darkened(0.05)
	for x: float in [left, right]:
		var at := X * x
		box(at + Y * 0.045, Vector3(0.05, 0.045, splay * 2 + 0.09), color.darkened(0.25), 0.008)
		for s in [-1, 1]:
			tube(at + Vector3(-0.016, 0.022, s * splay), at + Vector3(0.016, 0.022, s * splay), 0.022, SOOT, 8)
			box(at + Vector3(0, 0.05, s * (splay + 0.05)), Vector3(0.03, 0.03, 0.014), SOOT)
			bar(at + Vector3(0, 0.06, s * splay), at + Vector3(0, height - 0.03, s * crown), 0.036, color, 0.032)
		bar(at + Vector3(0, height * 0.46, -splay * 0.62), at + Vector3(0, height * 0.46, splay * 0.62), 0.022, color)
		box(at + Y * (height - 0.022), Vector3(0.06, 0.03, crown * 2.0 + 0.066), color.darkened(0.25), 0.006)
	for s in [-1, 1]:
		var beam := Vector3((from + to) * 0.5, height + 0.03, s * 0.052)
		box(beam, Vector3(to - from, 0.07, 0.03), color, 0.005)
		box(beam + Y * 0.039, Vector3(to - from, 0.01, 0.014), ALLOY)
		for end: float in [from, to]:
			box(Vector3(end, height + 0.05, s * 0.052), Vector3(0.016, 0.07, 0.04), SOOT)
	for end: float in [from, to]:
		box(Vector3(end, height + 0.03, 0), Vector3(0.03, 0.06, 0.12), color, 0.006)
	# The owner's plate on the outer girder, and a walkway behind the inner one.
	var span := right - left
	for s in [-1, 1]:
		box(Vector3((left + right) * 0.5, height + 0.03, s * 0.07), Vector3(span * 0.44, 0.054, 0.008), accent)
		for i in 2:
			box(Vector3((left + right) * 0.5 + (i * 2 - 1) * span * 0.16, height + 0.03, s * 0.0755), Vector3(0.02, 0.05, 0.005), MARK)
	box(Vector3((from + to) * 0.5, height + 0.004, -0.095), Vector3(to - from, 0.008, 0.05), DECK)
	kit_rail(Vector3(from, height + 0.008, -0.118), Vector3(to, height + 0.008, -0.118), color, 0.06)


## Hoist carriage resting on a pair of girders, with its origin on their rails.
func trolley(gauge: float) -> void:
	box(Y * 0.02, Vector3(0.11, 0.026, gauge + 0.04), SOOT, 0.006)
	tube(Vector3(-0.035, 0.048, -0.01), Vector3(0.035, 0.048, -0.01), 0.027, ZINC, 10)
	box(Vector3(0.0, 0.05, 0.042), Vector3(0.07, 0.045, 0.03), accent, 0.006)
	box(Vector3(0, 0.078, 0.042), Vector3(0.014, 0.014, 0.014), lens(BEACON))


## One unit long. Pay it out by scaling Y.
func cable() -> void:
	for s in [-1, 1]:
		bar(Vector3(s * 0.012, -1, 0), Vector3(s * 0.012, 0, 0), 0.007, SOOT)


## Hook block above a spreader whose four chains end at the origin's height less drop.
func spreader(span: float, depth: float, drop: float) -> void:
	box(Y * -0.012, Vector3(0.05, 0.045, 0.036), SAFETY, 0.006)
	box(Y * -0.047, Vector3(span, 0.016, 0.022), SAFETY.darkened(0.2))
	for s in [-1, 1]:
		bar(Vector3(0, -0.03, 0), Vector3(s * span * 0.42, -0.044, 0), 0.007, SOOT)
		for z in [-1, 1]:
			bar(Vector3(s * span * 0.46, -0.05, 0), Vector3(s * span * 0.46, -drop, z * depth), 0.006, SOOT)


# Torches -----------------------------------------------------------------------

func arc() -> void:
	# The glow shader fades this ball toward its rim.
	var ring := []
	for i in 6:
		var angle := lerpf(-1.4, 1.4, i / 5.0)
		ring.append(Vector2(cos(angle), sin(angle)) * 0.075)
	lathe(Vector3.ZERO, ring, [Color(0.55, 0.78, 1.0, 1.0)], 12)


func sparks(seed_: int) -> void:
	for i in 10:
		var turn := i * 2.399 + seed_ * 0.7
		var way := Vector3(cos(turn), 0.15 + fposmod(i * 0.37 + seed_ * 0.21, 0.95), sin(turn)).normalized()
		var near := 0.035 + fposmod(i * 0.031, 0.05)
		# Zero alpha tells the glow shader to keep these solid.
		bar(way * near, way * (near + 0.038), 0.006, Color(1.0, 0.68, 0.26, 0.0))


# Assembly and motion -------------------------------------------------------------

static func add(list: Array, label: String, piece: RefCounted, at := Vector3.ZERO, turn := 0.0, glows := false) -> void:
	var mesh: ArrayMesh = piece.finish()
	if glows:
		mesh.surface_set_material(0, Assembly.glow())
	list.append({"name": label, "mesh": mesh, "pos": at, "yaw": turn})


static func put(model: Node3D, label: String, at: Vector3, axis := Basis.IDENTITY) -> void:
	var node := model.get_node_or_null(label) as Node3D
	if node:
		node.transform = Transform3D(axis, at)


static func show(model: Node3D, label: String, shown: bool) -> void:
	var node := model.get_node_or_null(label) as Node3D
	if node:
		node.visible = shown


## Whether the building has work in hand.
static func active(state: Dictionary) -> bool:
	return state.get("working", false) or not str(state.get("busy", "")).is_empty()


static func noise(step: float, lane: int) -> float:
	return fposmod(sin(step * 12.9898 + lane * 78.233) * 43758.5453, 1.0)


## Place a trolley, its cable and its hook for a hook height, all in metres.
static func reeve(model: Node3D, suffix: String, rail: Vector3, hook: float) -> void:
	put(model, "Trolley" + suffix, rail)
	put(model, "Cable" + suffix, rail, Basis.from_scale(Vector3(1, maxf(rail.y - hook, 0.01), 1)))
	put(model, "Hook" + suffix, Vector3(rail.x, hook, rail.z))


## Point a limb modelled along +X from one joint to another.
static func limb(model: Node3D, label: String, from: Vector3, to: Vector3) -> void:
	var x := from.direction_to(to)
	var z := x.cross(Y if absf(x.y) < 0.98 else Z).normalized()
	put(model, label, from, Basis(x, z.cross(x), z))


## Bend a two-part torch arm so that its tip meets the target, elbow up.
## Returns where the tip really is when the target is out of reach.
static func bend(model: Node3D, index: int, root: Vector3, target: Vector3, upper: float, fore: float) -> Vector3:
	var offset := target - root
	var reach := clampf(offset.length(), absf(upper - fore) + 0.01, upper + fore - 0.002)
	var way := offset.normalized()
	var tip := root + way * reach
	var lift := (Y - way * way.y).normalized()
	var along := (upper * upper - fore * fore + reach * reach) / (2.0 * reach)
	var elbow := root + way * along + lift * sqrt(maxf(upper * upper - along * along, 0.0))
	limb(model, "Upper%d" % index, root, elbow)
	limb(model, "Fore%d" % index, elbow, tip)
	return tip


## Flicker an arc and throw its sparks. They keep their place while the torch is out.
static func strike(model: Node3D, index: int, at: Vector3, time: float, lit: bool) -> void:
	var flicker := noise(floorf(time * 27.0), index)
	lit = lit and noise(floorf(time * 5.0), index + 9) > 0.12
	put(model, "Arc%d" % index, at, Basis.from_scale(Vector3.ONE * (0.6 + flicker * 0.7)))
	show(model, "Arc%d" % index, lit and flicker > 0.16)
	var life := fposmod(time * 3.1 + index * 0.43, 1.0)
	var burst := Vector3(0.5 + life * 1.2, maxf(0.7 + life * (0.5 - life), 0.1), 0.5 + life * 1.2)
	var spin := Basis(Y, floorf(time * 3.1 + index * 0.43) * 1.9)
	put(model, "Sparks%d" % index, at - Y * life * life * 0.12, spin * Basis.from_scale(burst))
	show(model, "Sparks%d" % index, lit)
