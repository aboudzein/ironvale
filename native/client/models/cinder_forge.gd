extends "res://client/models/forge.gd"
## Cinder Union architecture. Battered black iron, scarlet plate and open fire
## set the rival apart from the player's pale concrete at any zoom. Positive Z
## faces the front. cinder.gd assembles these pieces into complete buildings.

const IRON := Color("423835")
const SOOT := Color("2b2726", 0.98)
const ASH := Color("5d5551", 0.96)
const CLINKER := Color("3b3533", 0.96)
const SHEET := Color("4b423e", 0.92)
const GIRDER := Color("55504e", 0.99)
const SCARLET := Color("ab1f19")
const OXBLOOD := Color("6d1814")
const RUST := Color("7a3a24")
const PLACARD := Color("a81c17", 0.93)
const BONE := Color("ded4c1", 0.93)
const COKE := Color("6a4a30", 0.93)
const ORE := Color("8d6a35", 0.93)
const FLAME := Color("ff6d1f")
const HEAT := Color("ffc36a")
const GLOWER := Color("a3300f")

## A three-tongued flame over its grate, in a unit square with Y up. Each blade
## is convex and runs clockwise. Models, flags and the overlay share it.
const EMBLEM: Array[Array] = [
	[Vector2(0.15, 0.10), Vector2(0.0, -0.24), Vector2(-0.15, 0.10), Vector2(0.0, 0.62)],
	[Vector2(0.40, -0.06), Vector2(0.13, -0.32), Vector2(0.20, 0.04), Vector2(0.45, 0.36)],
	[Vector2(-0.20, 0.04), Vector2(-0.13, -0.32), Vector2(-0.40, -0.06), Vector2(-0.45, 0.36)],
	[Vector2(0.36, -0.40), Vector2(0.24, -0.54), Vector2(-0.24, -0.54), Vector2(-0.36, -0.40)],
]

const KEEP := Vector3(0, 0, -0.07)
const ROOF := 1.31
const TERRACE := 0.592
const FURNACE := Vector3(0.10, 0, -0.15)
const SKIP_FOOT := Vector3(-0.50, 0.17, 0.40)
const SKIP_HEAD := Vector3(-0.02, 1.27, -0.12)

static var _palette := {}


func _init(level := 1) -> void:
	super(CRIMSON, level)
	paint = SCARLET
	trim = OXBLOOD


func finish() -> ArrayMesh:
	# Corners of one face wear the same paint, so most are a repeat of the last.
	var before := Color(-1, -1, -1)
	var dress := -1.0
	for i in _colors.size():
		if _colors[i] == before and _finish[i].x == dress:
			_colors[i] = _colors[i - 1]
			continue
		before = _colors[i]
		dress = _finish[i].x
		_colors[i] = _union(before, int(dress))
	return super()


## The enamel shared by every model, available once any mesh is finished.
static func enamel() -> ShaderMaterial:
	return _material


## Mouths of the working chimneys, in the building's own frame.
static func chimneys(sprite: String, level: int) -> Array[Vector3]:
	match sprite:
		"hq":
			var top := 1.06 + level * 0.07
			return [Vector3(0.555, top + 0.08, -0.44), Vector3(-0.555, top - 0.08, -0.44)]
		"refinery":
			return [FURNACE + Vector3(0, 1.2525, 0)]
		"factory":
			# The stock hall's stacks, measured to the lip.
			var lip := Vector3(0.593, 0.7125 + level * 0.211, -0.464)
			var mouths: Array[Vector3] = [lip]
			if level > 1:
				mouths.append(lip + Vector3(0, -0.084, 0.241))
			return mouths
	return []


# Livery -----------------------------------------------------------------------

## Translate the player's concrete, brass, blue glass and white light into the
## Union's palette. Its own colors pass through unchanged. The finish decides
## how a color is read, so this also works on a mesh that is already built.
static func _union(color: Color, coat: int) -> Color:
	var key := [color, coat]
	if not _palette.has(key):
		_palette[key] = _translate(color, coat)
	return _palette[key]


static func _translate(color: Color, coat: int) -> Color:
	if coat == FINISH_MATTE or _is_team(color):
		return color
	var h := color.h
	if coat == FINISH_LAMP:
		if h > 0.25 and h < 0.9:
			return Color(FLAME.darkened(0.12), color.a)
		return Color(HEAT, color.a) if color.s < 0.45 else color
	if h > 0.07 and h < 0.18 and color.s > 0.42 and color.v > 0.4:
		return RUST
	if h > 0.45 and h < 0.75 and color.s > 0.2:
		return Color.from_hsv(0.03, 0.3, color.v * 0.7)
	if color.s < 0.22 and color.v > 0.38:
		return Color.from_hsv(0.045, 0.13, color.v * 0.5)
	return color


static func _is_team(color: Color) -> bool:
	return color.s > 0.24 and (color.h > 0.93 or color.h < 0.045)


## Recolor a finished stock mesh built in crimson. Geometry, finishes and pivots
## still match the animation code. Player insignia sink into the panel behind.
static func repaint(mesh: ArrayMesh) -> ArrayMesh:
	if mesh.surface_get_material(0) != _material:
		return mesh
	# Let the source own its finish so temporary meshes can both disappear.
	if not mesh.has_meta(&"_union_finish"):
		var arrays := mesh.surface_get_arrays(0)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var coats: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		# Corners of one face wear the same paint, so most are a repeat of the last.
		var before := Color(-1, -1, -1)
		var dress := -1.0
		for i in colors.size():
			var color := colors[i]
			if color == before and coats[i].x == dress:
				colors[i] = colors[i - 1]
				continue
			before = color
			dress = coats[i].x
			var coat := roundi(dress)
			if coat == FINISH_MATTE and color.s < 0.12 and color.v > 0.7:
				colors[i] = SCARLET
			elif coat != FINISH_LAMP and _is_team(color):
				# Stock team paint is weathered toward grey, and its trim darker.
				colors[i] = SCARLET if color.v > 0.42 else IRON.darkened(0.12)
			else:
				colors[i] = _union(color, coat)
		arrays[Mesh.ARRAY_COLOR] = colors
		var copy := ArrayMesh.new()
		copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		copy.surface_set_material(0, _material)
		mesh.set_meta(&"_union_finish", copy)
	return mesh.get_meta(&"_union_finish")


## Union insignia on any flat surface. Up is local -Z.
func livery(at: Vector3, scale_by: float, axis := Basis.IDENTITY) -> void:
	for blade: Array in EMBLEM:
		var face := PackedVector3Array()
		for point: Vector2 in blade:
			face.append(at + axis * (Vector3(point.x, 0.0, -point.y) * scale_by * 0.36))
		_face(face, BONE)


# Fittings ---------------------------------------------------------------------

## Skin a stack of chamfered sections, each [center, half width, half depth].
## Shifting the centers rakes the piece, so one call makes a leaning pylon.
func loft(rings: Array, colors: Array, cut := 0.0, axis := Basis.IDENTITY) -> void:
	var previous := PackedVector3Array()
	for i in rings.size():
		var ring: Array = rings[i]
		var section := _corners(ring[0], ring[1], ring[2], minf(cut, minf(ring[1], ring[2]) * 0.6), axis)
		if i == 0:
			var base := section.duplicate()
			base.reverse()
			_face(base, colors[0])
		else:
			_band(previous, section, colors[mini(i - 1, colors.size() - 1)])
		previous = section
	_face(previous, colors.back())


## An emblem on its own framed plate, facing along the axis's Y.
func _placard(at: Vector3, width: float, depth: float, axis := Basis.IDENTITY) -> void:
	box(at, Vector3(width + 0.03, 0.02, depth + 0.03), SOOT, 0.02, axis)
	box(at + axis.y * 0.012, Vector3(width, 0.014, depth), PLACARD, 0.016, axis)
	livery(at + axis.y * 0.022, minf(width, depth) * 2.3, axis)


## Furnace light behind a framed, barred opening. Local +Z looks out.
func _fireport(at: Vector3, width: float, height: float, axis: Basis, bars := 0) -> void:
	box(at, Vector3(width + 0.028, height + 0.028, 0.02), SOOT, 0, axis)
	box(at + axis.z * 0.008, Vector3(width, height, 0.008), lens(FLAME), 0, axis)
	for i in bars:
		var x := width * ((i + 1.0) / (bars + 1.0) - 0.5)
		box(at + axis * Vector3(x, 0, 0.012), Vector3(0.009, height, 0.01), SOOT, 0, axis)


func _louver(at: Vector3, width: float, height: float, axis: Basis) -> void:
	box(at, Vector3(width, height, 0.02), SOOT, 0, axis)
	var blades := maxi(3, roundi(height / 0.028))
	for i in blades:
		var y := height * ((i + 0.5) / blades - 0.5)
		box(at + axis * Vector3(0, y, 0.012), Vector3(width * 0.92, 0.012, 0.016), GIRDER, 0, axis * Basis(X, 0.5))


## Tapered chimney with a scarlet band, riveted stays and a ladder.
func _stack(mouth: Vector3, base: float, r: float) -> void:
	var foot := Vector3(mouth.x, base, mouth.z)
	var height := mouth.y - base
	drum(foot + Y * 0.03, r * 1.5, 0.09, CLINKER, 14, r * 1.32)
	drum(foot + Y * height * 0.5, r * 1.14, height, SOOT, 16, r * 0.82)
	drum(foot + Y * height * 0.74, r * 0.92 + 0.004, height * 0.12, paint, 16, r * 0.885 + 0.004)
	for t: float in [0.2, 0.4, 0.6]:
		drum(foot + Y * height * t, lerpf(r * 1.14, r * 0.82, t) + 0.008, 0.014, GIRDER, 16)
	drum(foot + Y * (height - 0.012), r * 0.98, 0.05, SOOT, 16, r * 1.02)
	kit_ladder(foot + Vector3(0, 0.08, r * 1.12), height * 0.8)


## Raked armored pylon with a lit cap, leaning from foot to head.
func _pylon(foot: Vector3, head: Vector3, width: float, depth: float, axis := Basis.IDENTITY) -> void:
	loft([[foot, width, depth], [foot.lerp(head, 0.42), width * 0.84, depth * 0.84],
		[foot.lerp(head, 0.72), width * 0.66, depth * 0.72], [foot.lerp(head, 0.80), width * 0.62, depth * 0.70],
		[head, width * 0.44, depth * 0.56]], [IRON, IRON, paint, IRON], depth * 0.3, axis)
	loft([[head - Y * 0.004, width * 0.5, depth * 0.64], [head + Y * 0.022, width * 0.5, depth * 0.64]], [SOOT], 0.0, axis)
	drum(head + Y * 0.034, 0.014, 0.026, lens(BEACON), 8, 0.01)


func mast(height: float) -> void:
	drum(Y * 0.02, 0.034, 0.05, SOOT, 10, 0.026)
	tube(Vector3.ZERO, Y * height, 0.0135, GIRDER, 8, 0.009)
	drum(Y * (height + 0.012), 0.017, 0.03, paint, 8, 0.004)


# Headquarters -----------------------------------------------------------------

func citadel() -> void:
	box(Y * 0.025, Vector3(2.06, 0.09, 1.84), CLINKER, 0.20)
	box(Y * 0.078, Vector3(1.988, 0.04, 1.766), ASH, 0.19)
	_bastion()
	_gate()
	_terrace()
	_keep()
	_crown()
	for mouth in chimneys("hq", rank):
		_stack(mouth, 0.54, 0.085)


func _bastion() -> void:
	loft([[Y * 0.09, 0.845, 0.72], [Y * 0.17, 0.835, 0.71], [Y * 0.50, 0.73, 0.615]], [CLINKER, IRON], 0.15)
	# Overhanging scarlet parapet with a black coping.
	loft([[Y * 0.485, 0.738, 0.623], [Y * 0.515, 0.768, 0.653], [Y * 0.575, 0.768, 0.653]], [SOOT, paint], 0.14)
	loft([[Y * 0.574, 0.776, 0.661], [Y * 0.590, 0.776, 0.661]], [SOOT], 0.14)
	box(Y * 0.5895, Vector3(1.44, 0.004, 1.21), CLINKER, 0.13)
	var rear := Basis(X, 0.29) * Basis(Y, PI)
	for s: float in [-1.0, 1.0]:
		var flank := Basis(Z, s * 0.305) * Basis(Y, s * PI * 0.5)
		for i in 3:
			# Rolled steel ribs brace the raking wall between furnace vents.
			var z := (i - 1) * 0.40
			loft([[Vector3(s * 0.875, 0.09, z), 0.045, 0.036], [Vector3(s * 0.775, 0.50, z), 0.03, 0.03]], [GIRDER])
			box(Vector3(s * 0.875, 0.115, z), Vector3(0.12, 0.05, 0.11), CLINKER, 0.012)
			if i < 2:
				_fireport(Vector3(s * 0.795, 0.30, z + 0.13), 0.036, 0.15, flank)
				_louver(Vector3(s * 0.795, 0.30, z + 0.26), 0.12, 0.17, flank)
		_louver(Vector3(s * 0.20, 0.30, -0.675), 0.26, 0.17, rear)
		_fireport(Vector3(s * 0.44, 0.30, -0.675), 0.036, 0.15, rear)
		# Slag mains run along the footing on three sides.
		for i in 2:
			var main := Vector3(s * (0.905 - i * 0.012), 0.145 + i * 0.05, 0)
			tube(main - Z * 0.52, main + Z * 0.50, 0.018, SHEET if i else OXBLOOD, 8)
		tube(Vector3(-0.62, 0.145 + s * 0.02, -0.775), Vector3(0.62, 0.145 + s * 0.02, -0.775), 0.016, SHEET if s > 0 else OXBLOOD, 8)
		for f: float in [-1.0, 1.0]:
			var corner := Basis(Y, atan2(-f * 0.71, s * 0.79))
			box(Vector3(s * 0.805, 0.115, f * 0.685), Vector3(0.36, 0.085, 0.235), CLINKER, 0.03, corner)
			_pylon(Vector3(s * 0.80, 0.09, f * 0.68), Vector3(s * 0.645, 0.86 + rank * 0.05, f * 0.545), 0.135, 0.082, corner)


func _gate() -> void:
	# Portcullis over the furnace floor, under a raked hood.
	loft([[Vector3(0, 0.09, 0.665), 0.37, 0.13], [Vector3(0, 0.50, 0.62), 0.33, 0.12], [Vector3(0, 0.59, 0.60), 0.30, 0.10]],
		[IRON, SOOT], 0.03)
	var rake := Basis(X, -0.108)
	box(Vector3(0, 0.265, 0.773), Vector3(0.46, 0.31, 0.03), SOOT, 0, rake)
	box(Vector3(0, 0.255, 0.785), Vector3(0.40, 0.27, 0.014), lens(GLOWER), 0, rake)
	box(Vector3(0, 0.160, 0.797), Vector3(0.40, 0.075, 0.01), lens(FLAME), 0, rake)
	for i in 8:
		box(Vector3((i - 3.5) * 0.054, 0.255, 0.80), Vector3(0.014, 0.28, 0.016), SOOT, 0, rake)
	for y: float in [0.185, 0.265, 0.345]:
		box(Vector3(0, y, 0.803 - (y - 0.255) * 0.11), Vector3(0.42, 0.014, 0.014), SOOT, 0, rake)
	_placard(Vector3(0, 0.545, 0.735), 0.56, 0.27, Basis(X, 0.66))
	for s: float in [-1.0, 1.0]:
		loft([[Vector3(s * 0.335, 0.09, 0.765), 0.052, 0.075], [Vector3(s * 0.325, 0.62, 0.70), 0.044, 0.062]], [IRON], 0.012)
		loft([[Vector3(s * 0.325, 0.615, 0.70), 0.052, 0.07], [Vector3(s * 0.325, 0.66, 0.695), 0.052, 0.07]], [paint], 0.012)
		drum(Vector3(s * 0.325, 0.672, 0.70), 0.022, 0.026, SOOT, 8)
		drum(Vector3(s * 0.325, 0.70, 0.70), 0.017, 0.034, lens(BEACON), 8, 0.012)
		kit_rail(Vector3(s * 0.285, 0.115, 0.80), Vector3(s * 0.285, 0.075, 0.945), GIRDER, 0.075)
	var slope := Basis(X, 0.17)
	box(Vector3(0, 0.082, 0.865), Vector3(0.52, 0.05, 0.20), CLINKER, 0.01, slope)
	for i in 5:
		box(Vector3(0, 0.1115 - i * 0.0055, 0.80 + i * 0.033), Vector3(0.46, 0.006, 0.009), GIRDER, 0, slope)


func _terrace() -> void:
	# Everything on the bastion roof feeds or cools the furnace in the keep.
	for s: float in [-1.0, 1.0]:
		tube(Vector3(s * 0.555, TERRACE + 0.12, -0.42), Vector3(s * 0.38, TERRACE + 0.12, -0.25), 0.045, SHEET, 12)
		drum(Vector3(s * 0.555, TERRACE + 0.12, -0.42), 0.062, 0.14, SHEET, 12)
		# Grating over an open fire pit. The fire itself is part of the slag.
		var pit := Vector3(s * 0.54, TERRACE + 0.016, 0.40)
		for i in 8:
			box(pit + X * ((i - 3.5) * 0.031), Vector3(0.014, 0.014, 0.20), SOOT)
		for f: float in [-1.0, 1.0]:
			box(pit + Z * (f * 0.105), Vector3(0.27, 0.022, 0.018), GIRDER)
			box(pit + X * (f * 0.126), Vector3(0.018, 0.022, 0.22), GIRDER)
		kit_cooler(Vector3(s * 0.605, TERRACE, 0.05), Vector3(0.15, 0.08, 0.20))
		kit_rail(Vector3(s * 0.735, TERRACE, 0.42), Vector3(s * 0.735, TERRACE, -0.30), GIRDER, 0.07)
		kit_rail(Vector3(s * 0.38, TERRACE, 0.622), Vector3(s * 0.60, TERRACE, 0.622), GIRDER, 0.07)
		if rank >= 2:
			var tank := Vector3(s * 0.62, TERRACE, -0.16)
			lathe(tank, [Vector2(0.05, 0), Vector2(0.05, 0.12), Vector2(0.036, 0.15), Vector2(0.008, 0.16)], [SHEET, paint], 12)
			tube(tank + Y * 0.08, tank + Vector3(-s * 0.22, 0.08, 0), 0.014, OXBLOOD, 8)
	kit_door(Vector3(0.29, TERRACE, 0.362))


func _keep() -> void:
	loft([[KEEP + Y * 0.585, 0.455, 0.410], [KEEP + Y * 1.06, 0.365, 0.325]], [IRON], 0.09)
	# The gallery is the command floor. Its lit slot runs all the way round.
	loft([[KEEP + Y * 1.03, 0.372, 0.332], [KEEP + Y * 1.14, 0.475, 0.435], [KEEP + Y * 1.18, 0.475, 0.435]], [SOOT, paint], 0.09)
	loft([[KEEP + Y * 1.175, 0.445, 0.405], [KEEP + Y * 1.255, 0.445, 0.405]], [SOOT], 0.082)
	loft([[KEEP + Y * 1.25, 0.485, 0.445], [KEEP + Y * ROOF, 0.470, 0.430]], [paint], 0.09)
	for s: float in [-1.0, 1.0]:
		_fireport(KEEP + Vector3(0, 1.215, s * 0.402), 0.66, 0.036, Basis(Y, 0.0 if s > 0 else PI), 10)
		_fireport(KEEP + Vector3(s * 0.442, 1.215, 0), 0.58, 0.036, Basis(Y, s * PI * 0.5), 9)
		for f: float in [-1.0, 1.0]:
			bar(KEEP + Vector3(s * 0.415, 0.585, f * 0.370), KEEP + Vector3(s * 0.335, 1.05, f * 0.295), 0.05, GIRDER)
			for x: float in [0.12, 0.26]:
				loft([[KEEP + Vector3(s * x, 0.97, f * 0.338), 0.012, 0.01], [KEEP + Vector3(s * x, 1.13, f * 0.40), 0.012, 0.04]], [GIRDER])
		tube(KEEP + Vector3(s * 0.215, 0.60, -0.435), KEEP + Vector3(s * 0.185, 1.08, -0.350), 0.034, SHEET, 10)
	kit_ladder(KEEP + Vector3(0, 0.60, -0.40), 0.52, -Z, GIRDER)
	for i in 4:
		# A yard under each lip carries a banner.
		var face := Basis(Y, i * PI * 0.5)
		var yard := KEEP + face.z * (0.470 if i % 2 else 0.460) + Y * 1.152
		tube(yard - face.x * 0.18, yard + face.x * 0.18, 0.009, GIRDER, 6)


func _crown() -> void:
	var c := KEEP + Y * ROOF
	box(c + Y * 0.002, Vector3(0.88, 0.012, 0.80), CLINKER, 0.08)
	for s: float in [-1.0, 1.0]:
		for f: float in [-1.0, 1.0]:
			_pylon(c + Vector3(s * 0.40, -0.10, f * 0.36), c + Vector3(s * 0.335, 0.20 + rank * 0.03, f * 0.30), 0.075, 0.05,
				Basis(Y, atan2(-f * 0.66, s * 0.75)))
	# Blast shroud. The fan is a separate part and turns against the firelight.
	lathe(c, [Vector2(0.30, 0.0), Vector2(0.285, 0.03), Vector2(0.265, 0.13), Vector2(0.285, 0.165), Vector2(0.262, 0.165),
		Vector2(0.240, 0.13), Vector2(0.236, 0.04)], [IRON, IRON, paint, SOOT, lens(GLOWER.darkened(0.55)), lens(GLOWER.darkened(0.25))], 24)
	for i in 12:
		var spin := Basis(Y, (i + 0.5) * TAU / 12)
		box(c + spin.x * 0.282 + Y * 0.07, Vector3(0.022, 0.13, 0.016), GIRDER, 0, spin * Basis(Z, 0.18))


func fan() -> void:
	# Seven broad vanes on a riveted hub.
	for i in 7:
		var spin := Basis(Y, i * TAU / 7)
		box(spin.x * 0.128, Vector3(0.155, 0.010, 0.066), SOOT, 0.012, spin * Basis(X, 0.40))
		box(spin.x * 0.060, Vector3(0.05, 0.014, 0.026), GIRDER, 0, spin)
	drum(Y * 0.004, 0.044, 0.05, SOOT, 14, 0.036)
	drum(Y * 0.034, 0.022, 0.018, paint, 10)


func guard() -> void:
	for turn: float in [0.4, 0.4 + PI * 0.5]:
		box(Vector3.ZERO, Vector3(0.53, 0.014, 0.018), GIRDER, 0, Basis(Y, turn))


## Every open fire of the HQ: its trench, floor pits, flues and crucible.
func moat() -> void:
	box(Y * 0.0995, Vector3(1.80, 0.006, 1.56), FLAME, 0.17)
	drum(KEEP + Y * (ROOF + 0.045), 0.238, 0.006, FLAME, 24)
	for s: float in [-1.0, 1.0]:
		box(Vector3(s * 0.54, TERRACE + 0.005, 0.40), Vector3(0.24, 0.012, 0.20), FLAME)
	for mouth in chimneys("hq", rank):
		drum(mouth + Y * 0.0145, 0.070, 0.004, FLAME, 16)


# Refinery ---------------------------------------------------------------------

## Blast furnace, stoves, skip hoist and an open casting floor.
func smelter() -> void:
	box(Y * 0.025, Vector3(1.44, 0.09, 1.30), CLINKER, 0.15)
	box(Y * 0.078, Vector3(1.39, 0.04, 1.25), ASH, 0.14)
	_furnace()
	for i in rank:
		_stove(Vector3(0.555, 0.09, -0.42 + i * 0.245))
	tube(Vector3(0.555, 0.49, -0.45), Vector3(0.555, 0.49, -0.42 + (rank - 1) * 0.245), 0.03, SHEET, 10)
	tube(Vector3(0.47, 0.47, -0.18), FURNACE + Vector3(0.36, 0.47, -0.02), 0.042, OXBLOOD, 10)
	_dust_catcher(Vector3(-0.43, 0.09, -0.39))
	_hoist()
	_casting_floor()
	_shift_office(Vector3(0.545, 0.09, 0.44))


func _furnace() -> void:
	var c := FURNACE
	drum(c + Y * 0.12, 0.37, 0.08, CLINKER, 20, 0.35)
	lathe(c, [Vector2(0.325, 0.14), Vector2(0.315, 0.33), Vector2(0.262, 0.40), Vector2(0.300, 0.56), Vector2(0.312, 0.64),
		Vector2(0.306, 0.70), Vector2(0.225, 1.02), Vector2(0.178, 1.14), Vector2(0.178, 1.20), Vector2(0.205, 1.215), Vector2(0.205, 1.25)],
		[IRON, SOOT, IRON, IRON, paint, IRON, IRON, SOOT, SOOT, paint], 20)
	for i in 10:
		# Tuyeres feed hot blast into the bosh from the bustle pipe.
		var spin := Basis(Y, i * TAU / 10)
		box(c + spin.x * 0.293 + Y * 0.372, Vector3(0.05, 0.034, 0.044), lens(FLAME), 0, spin)
		tube(c + spin.x * 0.375 + Y * 0.47, c + spin.x * 0.295 + Y * 0.39, 0.017, GIRDER, 6)
	for i in 16:
		tube(c + _ring(i, 16, 0.378) + Y * 0.47, c + _ring(i + 1, 16, 0.378) + Y * 0.47, 0.034, OXBLOOD, 8)
	for i in 8:
		bar(c + _ring(i + 0.5, 8, 0.312) + Y * 0.70, c + _ring(i + 0.5, 8, 0.228) + Y * 1.03, 0.022, GIRDER)
	for deck: Vector2 in [Vector2(0.405, 0.68), Vector2(0.31, 1.04)]:
		drum(c + Y * deck.y, deck.x, 0.014, SOOT, 20)
		for i in 14:
			var post := c + _ring(i, 14, deck.x - 0.012) + Y * deck.y
			bar(post, post + Y * 0.07, 0.007, GIRDER)
			bar(post + Y * 0.07, c + _ring(i + 1, 14, deck.x - 0.012) + Y * (deck.y + 0.07), 0.008, GIRDER)
	# Uptakes join over the throat and fall into the dust catcher.
	for s: float in [-1.0, 1.0]:
		tube(c + Vector3(s * 0.12, 1.24, -0.06), c + Vector3(s * 0.045, 1.44, -0.06), 0.034, SHEET, 10)
		bar(c + Vector3(s * 0.12, 0.68, 0.385), c + Vector3(s * 0.12, 0.80, 0.37), 0.014, GIRDER)
	drum(c + Vector3(0, 1.45, -0.06), 0.075, 0.07, paint, 14, 0.05)
	_placard(c + Vector3(0, 0.845, 0.365), 0.30, 0.235, Basis(X, 0.92))


static func _ring(step: float, steps: int, radius: float) -> Vector3:
	return Basis(Y, step * TAU / steps).x * radius


func _stove(foot: Vector3) -> void:
	lathe(foot, [Vector2(0.112, 0), Vector2(0.112, 0.045), Vector2(0.100, 0.055), Vector2(0.100, 0.63), Vector2(0.108, 0.64),
		Vector2(0.108, 0.665), Vector2(0.092, 0.72), Vector2(0.056, 0.765), Vector2(0.012, 0.785)],
		[CLINKER, CLINKER, IRON, SOOT, SOOT, paint, paint, paint], 16)
	for y: float in [0.2, 0.34, 0.48]:
		drum(foot + Y * y, 0.104, 0.012, GIRDER, 16)
	_fireport(foot + Vector3(0.099, 0.12, 0), 0.05, 0.05, Basis(Y, PI * 0.5), 2)


func _dust_catcher(foot: Vector3) -> void:
	for i in 4:
		var leg := _ring(i + 0.5, 4, 0.105)
		bar(foot + leg, foot + leg * 0.9 + Y * 0.24, 0.018, GIRDER)
	lathe(foot, [Vector2(0.022, 0.05), Vector2(0.118, 0.24), Vector2(0.125, 0.27), Vector2(0.125, 0.50), Vector2(0.09, 0.58), Vector2(0.05, 0.62)],
		[SOOT, paint, IRON, IRON, SOOT], 14)
	tube(foot + Y * 0.60, foot + Y * 0.74, 0.045, SHEET, 10)
	tube(foot + Y * 0.73, FURNACE + Vector3(0, 1.43, -0.06), 0.045, SHEET, 10)
	drum(foot + Y * 0.74, 0.054, 0.05, OXBLOOD, 10)


func _hoist() -> void:
	# Twin rails climb a latticed bridge from the ore pit to the bell.
	var way := SKIP_FOOT.direction_to(SKIP_HEAD)
	var side := way.cross(Y).normalized()
	var under := side.cross(way).normalized() * 0.085
	var top := SKIP_HEAD + way * 0.05
	for s: float in [-1.0, 1.0]:
		var rail := side * s * 0.052
		bar(SKIP_FOOT + rail - way * 0.06, top + rail, 0.016, paint)
		bar(SKIP_FOOT + rail + under, top + rail + under, 0.014, OXBLOOD)
		for i in 9:
			var a := SKIP_FOOT.lerp(top, i / 9.0) + rail
			var b := SKIP_FOOT.lerp(top, (i + 1) / 9.0) + rail
			bar(a + under * (i % 2), b + under * (1 - i % 2), 0.009, GIRDER)
		bar(SKIP_HEAD + side * s * 0.06 + Y * 0.02, SKIP_HEAD + side * s * 0.035 + Vector3(0.05, 0.19, -0.02), 0.018, GIRDER)
	for i in 10:
		var tie := SKIP_FOOT.lerp(top, i / 9.0)
		bar(tie - side * 0.052, tie + side * 0.052, 0.010, GIRDER)
	var sheave := SKIP_HEAD + Vector3(0.05, 0.18, -0.02)
	tube(sheave - side * 0.05, sheave + side * 0.05, 0.042, OXBLOOD, 14)
	var pit := Vector3(SKIP_FOOT.x - 0.03, 0.09, SKIP_FOOT.z + 0.03)
	for s: float in [-1.0, 1.0]:
		box(pit + Vector3(s * 0.125, 0.045, 0), Vector3(0.022, 0.09, 0.24), CLINKER)
		box(pit + Vector3(0, 0.045, s * 0.115), Vector3(0.25, 0.09, 0.022), CLINKER)
	for i in 11:
		var lump := pit + Vector3(sin(i * 2.4) * 0.082, 0.026 + 0.012 * (i % 3), cos(i * 3.7) * 0.075)
		box(lump, Vector3(0.07, 0.05, 0.06), COKE if i % 3 else ORE, 0.014, Basis(Y, i * 1.1) * Basis(X, 0.5))


## Open ore car. Its floor lies on the rails at the origin, facing uphill.
func skip() -> void:
	box(Vector3(0, 0.040, 0), Vector3(0.13, 0.066, 0.095), RUST, 0.010)
	box(Vector3(0, 0.074, 0), Vector3(0.105, 0.01, 0.07), ORE, 0.008)
	for s: float in [-1.0, 1.0]:
		for x: float in [-0.042, 0.042]:
			tube(Vector3(x, 0.012, s * 0.040), Vector3(x, 0.012, s * 0.058), 0.016, SOOT, 8)


func _casting_floor() -> void:
	# Curbs around the runner and pig bed. The iron itself belongs to the slag.
	box(Vector3(0.03, 0.105, 0.39), Vector3(0.72, 0.034, 0.42), CLINKER, 0.02)
	loft([[Vector3(0.10, 0.10, 0.175), 0.10, 0.05], [Vector3(0.10, 0.30, 0.155), 0.075, 0.035]], [SOOT], 0.012)
	for s: float in [-1.0, 1.0]:
		box(Vector3(0.10 + s * 0.045, 0.135, 0.26), Vector3(0.026, 0.034, 0.19), SOOT)
	box(Vector3(0.03, 0.135, 0.316), Vector3(0.62, 0.030, 0.022), SOOT)
	for i in 6:
		box(Vector3(-0.255 + i * 0.114, 0.133, 0.465), Vector3(0.022, 0.026, 0.23), SOOT)


## The open throat, then fresh iron from the tap hole into five molds.
func pour() -> void:
	drum(chimneys("refinery", rank)[0], 0.172, 0.006, FLAME, 20)
	box(Vector3(0.10, 0.126, 0.25), Vector3(0.064, 0.012, 0.18), FLAME)
	box(Vector3(0.03, 0.126, 0.345), Vector3(0.58, 0.012, 0.036), FLAME)
	for i in 5:
		box(Vector3(-0.198 + i * 0.114, 0.126, 0.465), Vector3(0.082, 0.012, 0.21), FLAME)


func _shift_office(at: Vector3) -> void:
	box(at + Y * 0.115, Vector3(0.25, 0.23, 0.26), IRON, 0.012)
	box(at + Y * 0.24, Vector3(0.285, 0.026, 0.295), paint, 0.012)
	box(at + Y * 0.256, Vector3(0.23, 0.008, 0.24), CLINKER)
	kit_door(at + Vector3(-0.05, 0, 0.133))
	_fireport(at + Vector3(0.065, 0.13, 0.131), 0.07, 0.045, Basis.IDENTITY, 2)
	_fireport(at + Vector3(0.126, 0.13, -0.02), 0.15, 0.045, Basis(Y, PI * 0.5), 4)
	aerial(at + Vector3(0.09, 0.25, -0.09), 0.26)


# Factory ----------------------------------------------------------------------

## Armor bolted over the stock assembly hall. Everything stays outboard, so the
## line, the crane and the telescoping roof remain in view and keep their motion.
func plating() -> void:
	for s: float in [-1.0, 1.0]:
		var post := Vector3(-0.149 + s * 0.60, 0.10, 0.665)
		_pylon(post, Vector3(-0.149 + s * 0.565, 1.00 + rank * 0.05, 0.615), 0.075, 0.075)
		box(post + Y * 0.03, Vector3(0.20, 0.07, 0.20), CLINKER, 0.02)
		var yard := Vector3(-0.149 + s * 0.59, 0.925, 0.748)
		tube(yard - X * 0.105, yard + X * 0.105, 0.008, GIRDER, 6)
		bar(yard - Z * 0.098, yard, 0.012, GIRDER)
	if rank == 3:
		_placard(Vector3(0.622, 1.214, 0.31), 0.23, 0.23)
	for i in 4:
		var z := -0.57 + i * 0.30
		loft([[Vector3(-0.800, 0.10, z), 0.036, 0.055], [Vector3(-0.775, 0.60, z), 0.03, 0.045], [Vector3(-0.735, 0.80, z), 0.016, 0.034]],
			[IRON, paint])
	for i in 2:
		tube(Vector3(-0.805, 0.17 + i * 0.055, -0.64), Vector3(-0.805, 0.17 + i * 0.055, 0.44), 0.017, OXBLOOD if i else SHEET, 8)
	for mouth in chimneys("factory", rank):
		drum(mouth - Y * 0.17, 0.0835, 0.075, paint, 14)


func flues() -> void:
	for mouth in chimneys("factory", rank):
		drum(mouth, 0.060, 0.004, FLAME, 14)


## Emblem riveted to the leading roof leaf, which carries it as it opens.
func roof_mark() -> void:
	box(Vector3(-0.149, 0.815, 0.375), Vector3(0.42, 0.014, 0.255), PLACARD, 0.016)
	livery(Vector3(-0.149, 0.8235, 0.375), 0.60)


# Wreckage ---------------------------------------------------------------------

static func _roll(index: int, lane: float) -> float:
	return fposmod(sin(index * 12.9898 + lane * 78.233) * 43758.5453, 1.0)


## Clinker, bent girders and plate heaped inside a fallen building's footprint.
func rubble(half: Vector2) -> void:
	for i in 64:
		var reach := sqrt(_roll(i, 1.0))
		var way := _roll(i, 2.0) * TAU
		var size := lerpf(0.05, 0.20, pow(_roll(i, 3.0), 1.6))
		var at := Vector3(cos(way) * half.x * reach, 0.115 + (1.0 - reach) * 0.24 * _roll(i, 4.0), sin(way) * half.y * reach)
		var tumble := Basis(Y, way * 3.0) * Basis(X, _roll(i, 5.0) * 1.1 - 0.55) * Basis(Z, _roll(i, 6.0) * 0.9 - 0.45)
		box(at, Vector3(size * 1.5, size * 0.5, size), [ASH, IRON, ASH.lightened(0.12), CLINKER, ASH][i % 5], size * 0.12, tumble)
	for i in 14:
		var way := _roll(i, 7.0) * TAU
		var foot := Vector3(cos(way) * half.x * 0.72, 0.10, sin(way) * half.y * 0.72)
		var tip := foot + Vector3(cos(way + 2.4) * 0.36, 0.14 + 0.40 * _roll(i, 8.0), sin(way + 2.4) * 0.36)
		var knee := foot.lerp(tip, 0.55) + Vector3(0.05, 0.07, -0.04) * (_roll(i, 9.0) - 0.3)
		bar(foot, knee, 0.028, GIRDER if i % 3 else paint)
		bar(knee, tip, 0.025, GIRDER if i % 3 else paint)
	for i in 6:
		var way := _roll(i, 10.0) * TAU
		box(Vector3(cos(way) * half.x * 0.55, 0.19, sin(way) * half.y * 0.55), Vector3(0.30, 0.016, 0.21), paint, 0.02,
			Basis(Y, way) * Basis(X, 0.45 - 0.9 * _roll(i, 11.0)))
