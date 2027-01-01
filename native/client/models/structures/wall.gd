extends "res://client/models/defense.gd"
## One section of a fortification: a post, and half a wall toward each neighbour.
## The half-wall is one shared mesh turned and stretched to the midpoint, where it
## meets the half coming the other way, so a line joins cleanly at any angle.
## Most sections stand in a straight run. Those use one mesh, a flush pilaster with
## both halves, which costs a single draw call and keeps the line unbroken. Full
## posts mark corners, joints and ends.
##
## state.links holds each neighbour's offset in metres in this section's frame,
## as Vector2(x, z). Without the key the model shows a stretch for a portrait.

const HEIGHT := [0.32, 0.40, 0.56]
## A line of walls needs no flag on every section and no round patch of soil.
const MAST := []
const CONTACT := 0.0
const PITCH := 0.52
const HALF := PITCH * 0.5
## Neighbours link within 0.62 m. Nothing further away stretches a wall.
const LIMIT := 0.31
const ARMS := 4
const PRECAST := Color("97938a", 0.96)
const PLINTH := Color("6a6862", 0.96)
const PLATE := Color("626b71", 0.99)
const HAZARD := Color("d9a02c")
## Top of the half-wall by level. Posts stand a little higher.
const CREST := [0.262, 0.325, 0.455]


static func parts(level: int, team: Color) -> Array:
	var list := []
	var run := new(team, level)
	run.pilaster()
	run.arm()
	run.arm(-1.0)
	list.append({"name": "Run", "mesh": run.finish(), "pos": Vector3.ZERO, "yaw": 0.0})
	var pier := new(team, level)
	pier.post()
	list.append({"name": "Post", "mesh": pier.finish(), "pos": Vector3.ZERO, "yaw": 0.0})
	list.append_array(arms(level, team))
	return list


## The half-walls of one model. A gate uses them to meet the wall beside it.
static func arms(level: int, team: Color) -> Array:
	var half := new(team, level)
	half.arm()
	var mesh := half.finish()
	var list := []
	for i in ARMS:
		list.append({"name": "Arm%d" % i, "mesh": mesh, "pos": Vector3.ZERO, "yaw": 0.0})
	return list


static func animate(model: Node3D, _time: float, state: Dictionary) -> void:
	var links: Array = state.get("links", [Vector2(PITCH, 0), Vector2(-PITCH, 0)])
	var run := model.get_node("Run") as Node3D
	var straight: bool = links.size() == 2 and (links[0] + links[1]).length() < 0.02
	run.visible = straight
	model.get_node("Post").visible = not straight
	if straight:
		reach(run, Vector2.ZERO, links[0] * 0.5)
	for i in ARMS:
		var half := model.get_node("Arm%d" % i) as Node3D
		half.visible = not straight and i < links.size()
		if half.visible:
			reach(half, Vector2.ZERO, links[i] * 0.5)


## Turn and stretch a half-wall so that it runs from one point to another.
static func reach(half: Node3D, from: Vector2, to: Vector2) -> void:
	var way := to - from
	var long := clampf(way.length(), 0.02, LIMIT)
	half.transform = Transform3D(Basis(Vector3.UP, -way.angle()).scaled_local(Vector3(long / HALF, 1, 1)),
		Vector3(from.x, 0, from.y))


static func vents(_level: int) -> Array:
	return []


static func fires(level: int) -> Array[Vector3]:
	return [Vector3(0.02, CREST[level - 1], 0.0)]


# Modelling --------------------------------------------------------------------

## Extrude an outline of (depth, height) pairs along the wall.
func _extrude(outline: Array, from: float, to: float, color: Color) -> void:
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	# Accept the outline in either direction. Mirrored braces reverse theirs.
	var area := 0.0
	for i in outline.size():
		area += outline[i].cross(outline[(i + 1) % outline.size()])
	if area < 0.0:
		outline = outline.duplicate()
		outline.reverse()
	for point: Vector2 in outline:
		a.append(Vector3(minf(from, to), point.y, point.x))
		b.append(Vector3(maxf(from, to), point.y, point.x))
	_band(a, b, color)
	_face(b, color)
	a.reverse()
	_face(a, color)


## A symmetric slab with sloping sides, from foot to top.
func _slab(from: float, to: float, low: float, high: float, foot: float, top: float, color: Color) -> void:
	_extrude([Vector2(-foot, low), Vector2(foot, low), Vector2(top, high), Vector2(-top, high)], from, to, color)


func arm(way := 1.0) -> void:
	match rank:
		1: _precast(way)
		2: _armoured(way)
		_: _rampart(way)


func pilaster() -> void:
	match rank:
		1:
			box(Vector3(0, 0.02, 0), Vector3(0.15, 0.10, 0.184), PLINTH, 0.03)
			box(Vector3(0, 0.15, 0), Vector3(0.094, 0.20, 0.124), PRECAST, 0.014, Basis.IDENTITY, 0.008)
			box(Vector3(0, 0.262, 0), Vector3(0.108, 0.032, 0.126), PLATE, 0.018)
			box(Vector3(0, 0.281, 0), Vector3(0.07, 0.012, 0.084), paint, 0.01)
		2:
			box(Vector3(0, 0.025, 0), Vector3(0.17, 0.11, 0.25), PLINTH, 0.035)
			box(Vector3(0, 0.19, 0), Vector3(0.11, 0.26, 0.168), PRECAST, 0.016, Basis.IDENTITY, 0.014)
			box(Vector3(0, 0.328, 0), Vector3(0.126, 0.036, 0.158), PLATE, 0.02)
			box(Vector3(0, 0.349, 0), Vector3(0.084, 0.012, 0.112), paint, 0.012)
		_:
			box(Vector3(0, 0.03, 0), Vector3(0.18, 0.12, 0.318), PLINTH, 0.03)
			box(Vector3(0, 0.235, 0), Vector3(0.10, 0.34, 0.244), PRECAST, 0.014, Basis.IDENTITY, 0.01)
			box(Vector3(0, 0.411, 0), Vector3(0.05, 0.006, 0.142), HAZARD.darkened(0.3))
			for side: float in [-1.0, 1.0]:
				# The parapet thickens here to carry a lamp over the ground outside.
				box(Vector3(0, 0.45, side * 0.10), Vector3(0.095, 0.10, 0.056), PRECAST, 0.01)
				box(Vector3(0, 0.507, side * 0.104), Vector3(0.078, 0.026, 0.056), DARK, 0.008)
				box(Vector3(0, 0.507, side * 0.133), Vector3(0.056, 0.016, 0.004), lens(WHITE_LIGHT))
				box(Vector3(0, 0.521, side * 0.104), Vector3(0.05, 0.004, 0.03), lens(WHITE_LIGHT))


func post() -> void:
	match rank:
		1: _pier()
		2: _buttressed_pier()
		_: _turret()


# Level 1: precast panels slotted between concrete piers, under a steel cap.

func _precast(s: float) -> void:
	_slab(0, s * HALF, -0.03, 0.045, 0.078, 0.066, PLINTH)
	_slab(0, s * HALF, 0.045, 0.243, 0.045, 0.034, PRECAST)
	_slab(0, s * HALF, 0.243, 0.262, 0.049, 0.046, PLATE)
	_slab(0, s * HALF, 0.262, 0.268, 0.030, 0.026, ALLOY)
	for side: float in [-1.0, 1.0]:
		# A raised panel with a strapped joint where two halves meet.
		box(Vector3(s * 0.158, 0.143, side * 0.0415), Vector3(0.15, 0.135, 0.012), PRECAST.lightened(0.07), 0.01, Basis(X, side * -0.055))
		box(Vector3(s * 0.246, 0.145, side * 0.0405), Vector3(0.016, 0.19, 0.014), PLATE, 0, Basis(X, side * -0.055))
		for y: float in [0.085, 0.205]:
			box(Vector3(s * 0.246, y, side * 0.047), Vector3(0.013, 0.013, 0.01), STEEL)


func _pier() -> void:
	box(Vector3(0, 0.02, 0), Vector3(0.196, 0.10, 0.196), PLINTH, 0.04)
	box(Vector3(0, 0.17, 0), Vector3(0.142, 0.24, 0.142), PRECAST, 0.03, Basis.IDENTITY, 0.008)
	box(Vector3(0, 0.298, 0), Vector3(0.158, 0.026, 0.158), PLATE, 0.034)
	box(Vector3(0, 0.315, 0), Vector3(0.112, 0.014, 0.112), paint, 0.024)
	for i in 4:
		var facing := Basis(Y, i * PI / 2 + PI / 4)
		box(facing.z * 0.071 + Y * 0.235, Vector3(0.04, 0.03, 0.012), paint, 0, facing)


# Level 2: the same line sheathed in bolted plate and braced by buttresses.

func _armoured(s: float) -> void:
	_slab(0, s * HALF, -0.03, 0.05, 0.105, 0.092, PLINTH)
	_slab(0, s * HALF, 0.05, 0.300, 0.060, 0.046, PRECAST)
	_slab(0, s * HALF, 0.300, 0.325, 0.068, 0.062, PLATE)
	_slab(0, s * HALF, 0.325, 0.332, 0.034, 0.030, paint)
	for side: float in [-1.0, 1.0]:
		var lean := Basis(X, side * -0.056)
		box(Vector3(s * 0.138, 0.20, side * 0.058), Vector3(0.176, 0.142, 0.016), PLATE, 0.012, lean)
		box(Vector3(s * 0.138, 0.205, side * 0.067), Vector3(0.12, 0.075, 0.008), paint, 0.01, lean)
		for i in 2:
			for y: float in [0.148, 0.254]:
				box(Vector3(s * (0.064 + i * 0.148), y, side * (0.0705 - y * 0.03)), Vector3(0.013, 0.013, 0.01), STEEL)
		# Half of a buttress. Its twin belongs to the neighbour.
		_fin(s * 0.228, s * HALF, side, 0.126, 0.055, 0.285)


## A sloping brace against one side of the wall.
func _fin(from: float, to: float, side: float, foot: float, top: float, high: float) -> void:
	_extrude([Vector2(side * 0.03, 0.0), Vector2(side * foot, 0.0), Vector2(side * foot, 0.045), Vector2(side * top, high),
		Vector2(side * 0.03, high)], from, to, PRECAST)


func _buttressed_pier() -> void:
	box(Vector3(0, 0.025, 0), Vector3(0.252, 0.11, 0.252), PLINTH, 0.055)
	box(Vector3(0, 0.205, 0), Vector3(0.18, 0.29, 0.18), PRECAST, 0.038, Basis.IDENTITY, 0.012)
	for i in 4:
		var facing := Basis(Y, i * PI / 2 + PI / 4)
		# Corner plates fall between the walls of a right-angled corner.
		box(facing.z * 0.105 + Y * 0.16, Vector3(0.06, 0.24, 0.04), PLATE, 0.01, facing * Basis(X, -0.13))
		box(facing.z * 0.1215 + Y * 0.205, Vector3(0.036, 0.085, 0.01), paint, 0.005, facing * Basis(X, -0.13))
	box(Vector3(0, 0.362, 0), Vector3(0.20, 0.034, 0.20), PLATE, 0.045)
	box(Vector3(0, 0.385, 0), Vector3(0.142, 0.016, 0.142), paint, 0.032)
	drum(Vector3(0, 0.398, 0), 0.022, 0.014, STEEL, 8)


# Level 3: a tall plated rampart. The walkway runs behind a parapet on each side.

func _rampart(s: float) -> void:
	_slab(0, s * HALF, -0.03, 0.06, 0.138, 0.124, PLINTH)
	_slab(0, s * HALF, 0.06, 0.375, 0.104, 0.088, PLATE)
	_slab(0, s * HALF, 0.375, 0.400, 0.110, 0.112, FOOTING)
	box(Vector3(s * 0.13, 0.404, 0), Vector3(HALF, 0.01, 0.142), DARK)
	for i in 4:
		box(Vector3(s * (0.045 + i * 0.058), 0.4105, 0), Vector3(0.03, 0.005, 0.128), DECK.lightened(0.14))
	for side: float in [-1.0, 1.0]:
		var lean := Basis(X, side * -0.051)
		_extrude([Vector2(side * 0.112, 0.40), Vector2(side * 0.08, 0.40), Vector2(side * 0.08, 0.455), Vector2(side * 0.104, 0.455)],
			0, s * HALF, PRECAST)
		# Merlons repeat twice per half, in step across every joint.
		for i in 2:
			box(Vector3(s * (0.082 + i * 0.116), 0.473, side * 0.092), Vector3(0.072, 0.036, 0.03), paint, 0.006)
		box(Vector3(s * 0.138, 0.225, side * 0.1), Vector3(0.17, 0.23, 0.016), PLATE.lightened(0.08), 0.014, lean)
		box(Vector3(s * 0.138, 0.275, side * 0.1085), Vector3(0.136, 0.085, 0.008), paint, 0.01, lean)
		for i in 2:
			box(Vector3(s * (0.105 + i * 0.066), 0.165, side * 0.111), Vector3(0.05, 0.02, 0.008), BLACK, 0, lean)
		_fin(s * 0.226, s * HALF, side, 0.166, 0.108, 0.37)


func _turret() -> void:
	lathe(Vector3.ZERO, [Vector2(0.178, -0.03), Vector2(0.17, 0.06), Vector2(0.15, 0.075)], [PLINTH], 8)
	lathe(Vector3.ZERO, [Vector2(0.148, 0.07), Vector2(0.136, 0.43)], [PRECAST], 8)
	lathe(Vector3.ZERO, [Vector2(0.15, 0.42), Vector2(0.166, 0.45), Vector2(0.166, 0.50), Vector2(0.15, 0.512), Vector2(0.128, 0.512)], [FOOTING, PLATE, PLATE, PLATE], 8)
	lathe(Vector3.ZERO, [Vector2(0.126, 0.50), Vector2(0.118, 0.524), Vector2(0.06, 0.540)], [paint], 8)
	for i in 4:
		var facing := Basis(Y, i * PI / 2 + PI / 4)
		box(facing.z * 0.136 + Y * 0.265, Vector3(0.072, 0.20, 0.018), paint, 0.01, facing * Basis(X, -0.03))
		box(facing.z * 0.150 + Y * 0.265, Vector3(0.02, 0.15, 0.008), PLATE, 0, facing * Basis(X, -0.03))
		# Floodlights look out from under the rim on all four corners.
		box(facing.z * 0.165 + Y * 0.474, Vector3(0.062, 0.032, 0.02), DARK, 0.004, facing * Basis(X, 0.2))
		box(facing.z * 0.176 + Y * 0.473, Vector3(0.05, 0.021, 0.005), lens(WHITE_LIGHT), 0, facing * Basis(X, 0.2))
	drum(Vector3(0, 0.547, 0), 0.03, 0.02, DARK, 10)
	drum(Vector3(0, 0.561, 0), 0.021, 0.014, lens(WHITE_LIGHT), 10, 0.014)
