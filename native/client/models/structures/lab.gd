extends "res://client/models/machinery.gd"
## Research Lab. Three domed glass bays stand before a white hall. Each level
## lights and staffs one more, and that is where its two projects are tested.
## The rig in the bay shows which project is running: a cutter wheel on a rock, a
## press over a hot plate, a gun with its loader, a figure that is hardly there, a
## stack of batteries, or a barrel too long for the room.
##
## What is finished stays in its bay with the machine off. A bay with nothing to
## show yet has a large microscope and flasks laid out, and one that this level
## has not opened is shuttered. So a Lab always says what it is and what it knows.
##
## Nothing moves without a project, so an idle Lab costs nothing.
## Positive Z faces the bays.

const Lumen = preload("res://client/models/lumen.gd")
const HEIGHT := [0.80, 0.90, 1.02]
## The Union's flag stands behind the far corner of the hall.
const MAST := [Vector3(0.790, 0.10, -0.725), 1.08, Vector2(0.42, 0.25)]
## Gone from a building site and a ruin.
const LOOSE := ["Crew", "Rig*", "Move*", "Idle*", "Done*"]
## The level that opens each project, which is also the bay it runs in.
const PROJECTS := {"mining": 1, "armor": 1, "loaders": 2, "ghost": 2, "grid": 3, "barrels": 3}
const NOTHING := []

const GROUND := 0.124
const FLOOR := 0.168
const CERAMIC := Color("cbcbc4", 0.97)
const RIB := Color("dfe2df", 0.97)
const TILE := Color("a9aca8", 0.97)
const PAVING := Color("7d7f7b", 0.96)
const SLATE := Color("343b42", 0.97)
const COAT := Color("e9e8e0", 0.97)
const SKIN := Color("c8977a", 0.93)
const ROCK := Color("8a6844", 0.93)
const ORE := Color("c9963f", 0.93)
const ORANGE := Color("c4662c")
const HOT := Color("ff7a2a")
const SHUTTER := Color("747d82", 0.92)

const BAYS: Array[float] = [-0.525, 0.0, 0.525]
const MIDDLE := 0.13
const R := 0.248
const BACK := -0.20
const EAVES := 0.47
const CROWN := 0.625
const ROOF := [0.60, 0.70, 0.82]


static func parts(level: int, team: Color) -> Array:
	var list := []
	var body = new(team, level)
	body._lab()
	add(list, "Body", body)
	var glass := Lumen.new()
	for x in BAYS:
		_dome(glass, x)
	list.append({"name": "Glass", "mesh": glass.finish(Lumen.gleam()), "pos": Vector3.ZERO, "yaw": 0.0})
	var crew = new(team, level)
	for i in level:
		# One at the instruments, one outside with the notes.
		crew._scientist(_bay(i) + Vector3(0.185, 0, -0.235), -0.7, i)
		crew._scientist(Vector3(BAYS[i] + 0.165, GROUND + 0.004, 0.462), PI - 0.35, i + 1)
	add(list, "Crew", crew)
	var gauge := Lumen.new()
	var up := TILT * Y * 0.021
	gauge.quad(up, X + up, X - up, -up, Color(Lumen.beam(team), Lumen.LIGHT))
	list.append({"name": "Gauge", "mesh": gauge.finish(Lumen.gleam()), "pos": _board(0, level) + TILT.z * 0.014, "yaw": 0.0})
	var halo := Lumen.new()
	halo.ring(Vector3.ZERO, 0.222, 0.011, Color(Lumen.beam(team), Lumen.LIGHT), 20)
	list.append({"name": "Halo", "mesh": halo.finish(Lumen.gleam()), "pos": Vector3.ZERO, "yaw": 0.0})
	var bench = new(team, level)
	bench._bench()
	var ready: ArrayMesh = bench.finish()
	for i in level:
		list.append({"name": "Idle%d" % i, "mesh": ready, "pos": _bay(i), "yaw": 0.0})
	for project: String in PROJECTS:
		if PROJECTS[project] > level:
			continue
		var at := _bay(PROJECTS[project] - 1)
		var stand = new(team, level)
		stand.call("_" + project)
		if project != "barrels":
			stand._grow()
		add(list, "Rig_" + project, stand, at)
		match project:
			"mining": _move(list, team, level, project, "_cutter", at + CUTTER)
			"armor": _move(list, team, level, project, "_ram", at + RAM)
			"loaders":
				_move(list, team, level, project, "_gun", at + GUN)
				_move(list, team, level, project + "_2", "_carousel", at + CAROUSEL)
			"ghost":
				var figure := Lumen.new()
				_spectre(figure, Color(Lumen.beam(team).lightened(0.25), Lumen.SPECTRE))
				figure.ring(Y * 0.045, 0.102, 0.010, Color(Lumen.beam(team), Lumen.LIGHT), 16)
				list.append({"name": "Move_ghost", "mesh": figure.finish(Lumen.gleam()), "pos": at, "yaw": 0.0})
				var suit = new(team, level)
				suit._suit()
				add(list, "Done_ghost", suit, at)
			"grid":
				var charge := Lumen.new()
				for i in 3:
					var x := (i - 1) * 0.092 * GROWN
					charge.quad(Vector3(x - 0.021, 1, 0.0), Vector3(x + 0.021, 1, 0.0), Vector3(x + 0.021, 0, 0.0), Vector3(x - 0.021, 0, 0.0),
						Color(Color("0fd060") if not Lumen.union(team) else Lumen.FLAME, Lumen.LIGHT))
				list.append({"name": "Move_grid", "mesh": charge.finish(Lumen.gleam()), "pos": at + CELLS, "yaw": 0.0})
			"barrels": _move(list, team, level, project, "_collar", at + BORE_FROM.lerp(BORE_TO, 0.36))
	var spray = new(team, level)
	spray.sparks(1)
	add(list, "Sparks", spray, Vector3.ZERO, 0.0, true)
	if level == 3:
		var flash = new(team, level)
		flash.arc()
		add(list, "Arc", flash, Vector3.ZERO, 0.0, true)
	return list


static func _move(list: Array, team: Color, level: int, project: String, method: String, at: Vector3) -> void:
	var piece = new(team, level)
	piece.call(method)
	piece._grow()
	add(list, "Move_" + project, piece, at)


## Rigs are drawn at the scale of a workbench and shown at the scale of the game.
func _grow() -> void:
	for i in _points.size():
		_points[i] *= GROWN
		_surface[i] *= GROWN
	for i in _panels.size():
		_panels[i] *= GROWN


## Middle of a bay, on its floor.
static func _bay(index: int) -> Vector3:
	return Vector3(BAYS[index], FLOOR, MIDDLE)


# Motion ----------------------------------------------------------------------------

const GROWN := 1.34
# Where the moving parts hang, before they are grown.
const WHEEL := Vector3(0.074, 0.126, 0.030)
const HEAD := Vector3(0, 0.205, -0.03)
const CRADLE := Vector3(0.020, 0.140, 0.0)
const DRUM := Vector3(0.115, 0.055, -0.055)
const CUTTER := WHEEL * GROWN
const RAM := HEAD * GROWN
const STROKE := 0.118
const GUN := CRADLE * GROWN
const CAROUSEL := DRUM * GROWN
const CELLS := Vector3(0, 0.022, 0.0645) * GROWN
## The long barrel lies nose up, from the back of the bay out over the apron.
const BORE_FROM := Vector3(0.0, 0.150, -0.270)
const BORE_TO := Vector3(0.0, 0.265, 0.560)


## What stands in the bays of one building, found once.
class Rig:
	var stands := {}
	var movers := {}
	# Where each moving part waits while its machine is off.
	var homes := {}
	var idle: Array[Node3D] = []
	var suit: Node3D
	var loader: Node3D
	var gauge: Node3D
	var halo: GeometryInstance3D
	var sparks: Node3D
	var arc: Node3D
	var running := "?"
	var finished := []

	func _init(model: Node3D) -> void:
		for project: String in PROJECTS:
			if model.has_node("Rig_" + project):
				stands[project] = model.get_node("Rig_" + project)
				movers[project] = model.get_node("Move_" + project)
				homes[project] = movers[project].transform
				if project == "armor":
					# The press rests closed, on a plate that has gone cold.
					homes[project].origin.y -= STROKE
				var bay := "Idle%d" % (PROJECTS[project] - 1)
				if idle.size() < PROJECTS[project]:
					idle.append(model.get_node(bay))
		suit = model.get_node_or_null("Done_ghost")
		loader = model.get_node_or_null("Move_loaders_2")
		gauge = model.get_node("Gauge")
		halo = model.get_node("Halo")
		sparks = model.get_node("Sparks")
		arc = model.get_node_or_null("Arc")

	## Set up every bay: the running project, or else the last one finished there, or
	## else the microscope. The rules let a Lab finish only one of a pair, so two
	## finished rigs never compete for a bay.
	func show(project: String, done: Array) -> void:
		running = project
		finished = done.duplicate()
		var bays := ["", "", ""]
		for id: String in done:
			if stands.has(id):
				bays[PROJECTS[id] - 1] = id
		if project != "":
			bays[PROJECTS[project] - 1] = project
		for i in idle.size():
			idle[i].visible = bays[i] == ""
		for id: String in stands:
			var here: bool = bays[PROJECTS[id] - 1] == id
			stands[id].visible = here
			# The figure and the charge are made of light, and go out with the machine.
			movers[id].visible = here and (id == project or id not in ["ghost", "grid"])
			movers[id].transform = homes[id]
		if loader:
			loader.visible = movers.loaders.visible
			loader.rotation.y = 0.0
			suit.visible = stands.ghost.visible and project != "ghost"
		gauge.visible = project != ""
		halo.visible = project != ""
		sparks.visible = false
		if arc:
			arc.visible = false
		if project != "":
			var bay: int = PROJECTS[project] - 1
			halo.position = Vector3(BAYS[bay], FLOOR + 0.012, MIDDLE)
			gauge.position.x = BAYS[bay] - SPAN * 0.5


static func rests(state: Dictionary) -> bool:
	return str(state.get("project", "")).is_empty()


## `finished` lists what this Lab has researched, in order.
static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	if not model.has_meta(&"rig"):
		model.set_meta(&"rig", Rig.new(model))
	var rig: Rig = model.get_meta(&"rig")
	var project: String = state.get("project", "")
	var done: Array = state.get("finished", NOTHING)
	# A project of a higher level than this Lab has no bay here.
	if not rig.stands.has(project):
		project = ""
	if project != rig.running or done != rig.finished:
		rig.show(project, done)
	if project == "":
		return
	var on: bool = state.get("working", false)
	rig.gauge.visible = on
	rig.halo.visible = on
	rig.gauge.scale.x = maxf(SPAN * clampf(state.get("progress", 0.0), 0.0, 1.0), 0.004)
	var at := _bay(PROJECTS[project] - 1)
	var mover: Node3D = rig.movers[project]
	var breath := 0.5 + 0.5 * sin(time * 2.6)
	rig.halo.set_instance_shader_parameter(&"pulse", Vector2(time, 0.45 + 0.55 * breath))
	match project:
		"mining":
			# It leans into the rock and backs off to clear the teeth.
			var bite := smoothstep(-0.5, 0.2, sin(time * 0.9))
			mover.position = at + CUTTER - X * bite * 0.030
			mover.rotation.z = fmod(time * 5.2, TAU)
			_spray(rig.sparks, at + CUTTER + Vector3(-0.145, 0.01, 0.05), time, on and bite > 0.9)
		"armor":
			# Down hard, hold, and up at leisure.
			var q := fposmod(time / 2.4, 1.0)
			var down := smoothstep(0.30, 0.38, q) - smoothstep(0.55, 0.90, q)
			mover.position = at + RAM - Y * down * STROKE
			_spray(rig.sparks, at + Vector3(0.0, 0.115, 0.050), (q - 0.38) * 2.4 / 3.1 + 7.0, on and q > 0.38 and q < 0.50)
		"loaders":
			var q := fposmod(time / 1.5, 1.0)
			var kick := smoothstep(0.0, 0.04, q) - smoothstep(0.08, 0.42, q)
			mover.position = at + GUN + X * kick * 0.070
			# The next round swings in while the gun runs out again.
			rig.loader.rotation.y = -(floorf(time / 1.5) + smoothstep(0.35, 0.75, q)) * TAU / 6.0
		"ghost":
			mover.rotation.y = time * 0.5
			var there := noise(floorf(time * 9.0), 3)
			mover.set_instance_shader_parameter(&"pulse", Vector2(fmod(time, 3600.0), (0.35 + 0.65 * breath) * (0.25 if there < 0.13 else 1.0)))
		"grid":
			var full := 0.12 + 0.88 * fposmod(time * 0.22, 1.0)
			mover.scale.y = full * 0.215 * GROWN
			var flicker := noise(floorf(time * 27.0), 5)
			rig.arc.position = at + Vector3(0.0, 0.335, 0.0) * GROWN
			rig.arc.scale = Vector3.ONE * (0.45 + flicker * 0.55)
			rig.arc.visible = on and flicker > 0.3 and noise(floorf(time * 3.0), 2) > 0.35
		"barrels":
			# A gauge ring runs up and down the bore.
			mover.position = at + BORE_FROM.lerp(BORE_TO, 0.60 - 0.24 * cos(time * 0.8))


static func _spray(sparks: Node3D, at: Vector3, time: float, lit: bool) -> void:
	sparks.visible = lit
	var life := fposmod(time * 3.1, 1.0)
	sparks.position = at - Y * life * life * 0.10
	sparks.rotation.y = floorf(time * 3.1) * 1.9
	sparks.scale = Vector3(0.6 + life * 1.1, maxf(0.7 + life * (0.5 - life), 0.1), 0.6 + life * 1.1)


static func vents(level: int) -> Array:
	return [[Vector3(BAYS[0], ROOF[level - 1] + 0.325, -0.48), "steam"]]


static func fires(level: int) -> Array[Vector3]:
	return [Vector3(BAYS[1], FLOOR + 0.02, 0.10), Vector3(0.30, ROOF[level - 1] + 0.01, -0.40), Vector3(-0.28, ROOF[level - 1] + 0.01, -0.45)]


# Glass -------------------------------------------------------------------------------

## Points of a bay's outline, straight along the sides and round at the front.
const SWEEP := [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]


static func _rim(x: float, u: float, radius: float, y: float) -> Vector3:
	var angle := PI * u
	return Vector3(x + cos(angle) * radius, y, MIDDLE + sin(angle) * radius)


static func _dome(glass: RefCounted, x: float) -> void:
	var tint := Color(0.82, 0.95, 1.0, Lumen.PANE)
	for i in 5:
		var a: float = SWEEP[i]
		var b: float = SWEEP[i + 1]
		glass.quad(_rim(x, b, R, EAVES), _rim(x, a, R, EAVES), _rim(x, a, R, FLOOR), _rim(x, b, R, FLOOR), tint, Vector2(i * 0.3, 0), Vector2(i * 0.3 + 0.5, 1))
		glass.quad(_rim(x, b, R * 0.62, CROWN), _rim(x, a, R * 0.62, CROWN), _rim(x, a, R, EAVES), _rim(x, b, R, EAVES), tint, Vector2(i * 0.3, 0), Vector2(i * 0.3 + 0.5, 1))
	for s: float in [-1.0, 1.0]:
		var near := Vector3(x + s * R, 0, MIDDLE)
		var far := Vector3(x + s * R, 0, BACK)
		var a := far if s < 0 else near
		var b := near if s < 0 else far
		glass.quad(a + Y * EAVES, b + Y * EAVES, b + Y * FLOOR, a + Y * FLOOR, tint)
		var high := -X * s * R * 0.38 + Y * CROWN
		glass.quad(a + high, b + high, b + Y * EAVES, a + Y * EAVES, tint)


const HOODED := [Vector2(0.056, 0.04), Vector2(0.060, 0.12), Vector2(0.050, 0.20), Vector2(0.074, 0.268), Vector2(0.064, 0.306), Vector2(0.026, 0.324),
	Vector2(0.040, 0.352), Vector2(0.036, 0.388), Vector2(0.014, 0.410)]


## A tall hooded outline, turned like a chess piece, with a hint of arms.
static func _spectre(figure: RefCounted, color: Color) -> void:
	const SIDES := 10
	for i in HOODED.size() - 1:
		for j in SIDES:
			var a := j * TAU / SIDES
			var b := (j + 1) * TAU / SIDES
			var low: Vector2 = HOODED[i]
			var high: Vector2 = HOODED[i + 1]
			figure.quad(Vector3(cos(b) * high.x, high.y, sin(b) * high.x * 0.68), Vector3(cos(a) * high.x, high.y, sin(a) * high.x * 0.68),
				Vector3(cos(a) * low.x, low.y, sin(a) * low.x * 0.68), Vector3(cos(b) * low.x, low.y, sin(b) * low.x * 0.68), color)


# Building ----------------------------------------------------------------------------

## Width of the progress lamps, on boards along the roof's edge that lean at the sky.
const SPAN := 0.36
const TILT := Basis(Vector3(1, 0, 0), Vector3(0, 0.7518, -0.6594), Vector3(0, 0.6594, 0.7518))


static func _board(index: int, level: int) -> Vector3:
	return Vector3(BAYS[index], ROOF[level - 1] + 0.042, BACK - 0.050)


func _lab() -> void:
	lot(1.70, 1.54, PAVING)
	_hall()
	for i in 3:
		_chamber(i)
	_apron()


func _hall() -> void:
	var roof: float = ROOF[rank - 1]
	var back := -0.69
	var deep := BACK - back
	var at := Vector3(0, 0, (BACK + back) * 0.5)
	var wide := 1.58
	box(at + Y * (GROUND + 0.04), Vector3(wide + 0.03, 0.08, deep + 0.03), PLINTH, 0.01)
	box(at + Y * ((GROUND + roof) * 0.5), Vector3(wide, roof - GROUND, deep), CERAMIC, 0.030)
	box(at + Y * (roof - 0.030), Vector3(wide + 0.022, 0.050, deep + 0.022), accent, 0.034)
	box(at + Y * (roof + 0.006), Vector3(wide - 0.07, 0.012, deep - 0.07), TILE, 0.02)
	# A ribbon of windows round the back and sides, half of the rooms at work.
	for i in 9:
		box(Vector3((i - 4) * 0.168, 0.40, back - 0.004), Vector3(0.140, 0.100, 0.010), SLATE)
		box(Vector3((i - 4) * 0.168, 0.40, back - 0.009), Vector3(0.125, 0.085, 0.006), lens(WHITE_LIGHT.darkened(0.2)) if i % 3 == 1 else GLASS)
		box(Vector3((i - 4.5) * 0.168, (GROUND + roof) * 0.5, back - 0.006), Vector3(0.016, roof - GROUND - 0.08, 0.016), TILE)
	for s: float in [-1.0, 1.0]:
		for i in 2:
			kit_window(Vector3(s * (wide * 0.5 + 0.004), 0.42, at.z - 0.115 + i * 0.20), 0.13, 0.085, 2, X * s, WHITE_LIGHT.darkened(0.2) if i else Color.TRANSPARENT)
	kit_door(Vector3(0.795, GROUND + 0.01, -0.30), X)
	box(Vector3(0.825, GROUND + 0.27, -0.30), Vector3(0.075, 0.014, 0.17), accent)
	# One cryogenic column for every bay in use, piped down to its crown.
	for i in rank:
		var foot := Vector3(BAYS[i], roof, -0.48)
		drum(foot + Y * 0.016, 0.110, 0.032, DECK, 16)
		lathe(foot + Y * 0.03, [Vector2(0.088, 0), Vector2(0.088, 0.20), Vector2(0.074, 0.245), Vector2(0.040, 0.268)], [CERAMIC, CERAMIC, CERAMIC], 16)
		drum(foot + Y * 0.13, 0.090, 0.045, accent, 16)
		drum(foot + Y * 0.07, 0.091, 0.010, ZINC, 16)
		drum(foot + Y * 0.305, 0.022, 0.030, ZINC, 8)
		for s: float in [-1.0, 1.0]:
			var side := foot + Vector3(s * 0.222, 0.050, 0.02)
			tube(foot + Vector3(s * 0.07, 0.050, 0.02), side, 0.013, ZINC, 6)
			tube(side, side + Z * 0.20, 0.013, ZINC, 6)
			tube(side + Z * 0.20, Vector3(BAYS[i] + s * 0.150, CROWN, BACK + 0.06), 0.013, ZINC, 6)
	for i in 3:
		# A board for each bay. The lamp on it grows with the project.
		var board := _board(i, rank)
		box(board, Vector3(SPAN + 0.045, 0.074, 0.020), SLATE, 0.004, TILT)
		box(board + TILT.z * 0.0095, Vector3(SPAN + 0.008, 0.046, 0.004), BLACK, 0, TILT)
	for i in range(rank, 3):
		kit_cooler(Vector3(BAYS[i], roof + 0.012, -0.47), Vector3(0.20, 0.065, 0.16))
	for i in 2:
		kit_cooler(Vector3((i - 0.5) * 0.525, roof + 0.012, -0.56), Vector3(0.10, 0.05, 0.10))
		# Fume stacks in a neat row.
		for j in 3:
			drum(Vector3((i - 0.5) * 0.525 - 0.05 + j * 0.05, roof + 0.07, -0.35), 0.013, 0.13 + j * 0.02, ZINC, 8)


func _chamber(index: int) -> void:
	var x := BAYS[index]
	var lit := index < rank
	if not lit:
		_shutters(x)
	# Raised floor, round at the front.
	var deep := MIDDLE - BACK
	box(Vector3(x, (GROUND + FLOOR) * 0.5, (MIDDLE + BACK) * 0.5), Vector3(R * 2 + 0.05, FLOOR - GROUND, deep), CERAMIC)
	drum(Vector3(x, (GROUND + FLOOR) * 0.5, MIDDLE), R + 0.025, FLOOR - GROUND, CERAMIC, 20)
	var surface := Color("d6d4ca", 0.64) if lit else SLATE
	box(Vector3(x, FLOOR + 0.001, (MIDDLE + BACK) * 0.5), Vector3(R * 2 - 0.03, 0.008, deep), surface)
	drum(Vector3(x, FLOOR + 0.001, MIDDLE), R - 0.015, 0.0082, surface, 20)
	if lit:
		# The pad where rigs are bolted down.
		drum(Vector3(x, FLOOR + 0.004, MIDDLE), 0.215, 0.008, TILE.darkened(0.45), 20)
	# Steel: sills, eaves, crown and the ribs between them.
	for y: float in [FLOOR + 0.006, EAVES, CROWN]:
		var r := R if y < 0.5 else R * 0.62
		var thick := 0.008 if y < 0.6 else 0.015
		for i in 5:
			bar(_rim(x, SWEEP[i], r, y), _rim(x, SWEEP[i + 1], r, y), thick, RIB)
		for s: float in [-1.0, 1.0]:
			bar(Vector3(x + s * r, y, MIDDLE), Vector3(x + s * r, y, BACK), thick, RIB)
	for u: float in SWEEP:
		bar(_rim(x, u, R, FLOOR), _rim(x, u, R, EAVES), 0.007, RIB)
		if absf(u - 0.5) > 0.2:
			# The front of the dome is one clear pane.
			bar(_rim(x, u, R, EAVES), _rim(x, u, R * 0.62, CROWN), 0.009, RIB)
	if lit:
		# A strip of lamps under the crown, and instruments on the inner wall.
		box(Vector3(x, 0.606, BACK + 0.045), Vector3(R * 1.1, 0.014, 0.030), lens(Color("f2efe2")))
		box(Vector3(x, 0.34, BACK + 0.008), Vector3(R * 2 - 0.02, 0.32, 0.016), TILE)
		for i in 3:
			box(Vector3(x + (i - 1) * 0.13, 0.36, BACK + 0.019), Vector3(0.10, 0.075, 0.008), lens([Color("3fa7b8"), Color("d9d2b8"), Color("3fa7b8")][i].darkened(0.1)))
			box(Vector3(x + (i - 1) * 0.13, 0.27, BACK + 0.026), Vector3(0.11, 0.05, 0.022), DECK)


## A bay that waits for a later level: steel slats behind the glass, all the way
## round and over the top, with a hazard band at the foot.
func _shutters(x: float) -> void:
	var r := R - 0.012
	for i in 5:
		var a: float = SWEEP[i]
		var b: float = SWEEP[i + 1]
		_face([_rim(x, b, r, EAVES), _rim(x, a, r, EAVES), _rim(x, a, r, FLOOR), _rim(x, b, r, FLOOR)], SHUTTER)
		_face([_rim(x, b, r * 0.62, CROWN - 0.01), _rim(x, a, r * 0.62, CROWN - 0.01), _rim(x, a, r, EAVES), _rim(x, b, r, EAVES)], SHUTTER.lightened(0.06))
		for y: float in [0.25, 0.33, 0.41]:
			bar(_rim(x, a, r + 0.003, y), _rim(x, b, r + 0.003, y), 0.008, SLATE)
		bar(_rim(x, a, r + 0.004, FLOOR + 0.030), _rim(x, b, r + 0.004, FLOOR + 0.030), 0.034, SAFETY if i % 2 == 0 else SOOT, 0.006)
	var top := PackedVector3Array()
	for u: float in SWEEP:
		top.append(_rim(x, u, r * 0.62, CROWN - 0.01))
	top.append(Vector3(x - r * 0.62, CROWN - 0.01, BACK))
	top.append(Vector3(x + r * 0.62, CROWN - 0.01, BACK))
	_face(top, SHUTTER.lightened(0.06))
	for s: float in [-1.0, 1.0]:
		# Straight sides, back to the hall.
		var wall: PackedVector3Array = [Vector3(x + s * r, EAVES, MIDDLE), Vector3(x + s * r, EAVES, BACK), Vector3(x + s * r, FLOOR, BACK), Vector3(x + s * r, FLOOR, MIDDLE)]
		var slope: PackedVector3Array = [Vector3(x + s * r * 0.62, CROWN - 0.01, MIDDLE), Vector3(x + s * r * 0.62, CROWN - 0.01, BACK), Vector3(x + s * r, EAVES, BACK), Vector3(x + s * r, EAVES, MIDDLE)]
		if s < 0:
			wall.reverse()
			slope.reverse()
		_face(wall, SHUTTER)
		_face(slope, SHUTTER.lightened(0.06))


func _apron() -> void:
	for i in 3:
		numeral(Vector3(BAYS[i], GROUND + 0.003, 0.500), i + 1, 0.100, Basis.IDENTITY, MARK if i < rank else Color("595b59", 0.93))
		for s: float in [-1.0, 1.0]:
			drum(Vector3(BAYS[i] + s * 0.155, GROUND + 0.035, 0.475), 0.012, 0.07, CERAMIC, 8)
			drum(Vector3(BAYS[i] + s * 0.155, GROUND + 0.073, 0.475), 0.0125, 0.008, lens(WHITE_LIGHT) if i < rank else DECK, 8)
	stripe(Vector3(-0.78, GROUND + 0.002, 0.63), Vector3(0.78, GROUND + 0.002, 0.63), 0.014)
	# Samples on their way in.
	for i in 3:
		box(Vector3(-0.265 + (i % 2) * 0.012, GROUND + 0.030, 0.33 + i * 0.075), Vector3(0.070, 0.056, 0.062), [accent, TILE, ORANGE][i], 0.004)
	for i in 2:
		lathe(Vector3(0.262, GROUND, 0.36 + i * 0.085), [Vector2(0.030, 0), Vector2(0.030, 0.085), Vector2(0.016, 0.105)], [CERAMIC, ZINC], 10)


## A white coat, dark trousers and a tablet with a lit page.
func _scientist(at: Vector3, heading: float, index: int) -> void:
	var turn := Basis(Y, heading)
	box(at + Y * 0.028, Vector3(0.034, 0.056, 0.026), SLATE, 0, turn)
	box(at + Y * 0.082, Vector3(0.052, 0.082, 0.036), COAT, 0, turn, 0.005)
	var head := at + Y * 0.147
	box(head, Vector3(0.034, 0.038, 0.036), SKIN, 0, turn)
	box(head + turn * Vector3(0, 0.011, -0.005), Vector3(0.037, 0.025, 0.034), [Color("2b211b", 0.93), Color("7b4a26", 0.93), Color("b9b3a8", 0.93), Color("1d1b1d", 0.93)][index % 4], 0, turn)
	for s: float in [-1.0, 1.0]:
		bar(at + turn * Vector3(s * 0.030, 0.108, 0), at + turn * Vector3(s * 0.022, 0.082, 0.038), 0.014, COAT)
	box(at + turn * Vector3(0, 0.086, 0.044), Vector3(0.042, 0.005, 0.030), lens(Color("8fd3dc")), 0, turn * Basis(X, 0.5))


# Rigs ----------------------------------------------------------------------------------
# Each is built around the middle of its bay, standing on the floor.

## A bay ready for work: a microscope taller than whoever uses it, a specimen under
## its cover on the stage, and a trolley with flasks.
func _bench() -> void:
	box(Vector3(0.015, 0.020, -0.02), Vector3(0.235, 0.040, 0.170), SLATE)
	var arm := [Vector3(0.105, 0.030, -0.02), Vector3(0.130, 0.160, -0.02), Vector3(0.118, 0.285, -0.02), Vector3(0.048, 0.365, -0.02)]
	for i in 3:
		bar(arm[i], arm[i + 1] + (arm[i + 1] - arm[i]).normalized() * 0.014, 0.060, accent, 0.064)
	tube(Vector3(0.124, 0.165, -0.072), Vector3(0.124, 0.165, 0.032), 0.032, ZINC, 8)
	box(Vector3(0.000, 0.145, -0.02), Vector3(0.215, 0.020, 0.160), SOOT)
	lathe(Vector3(-0.030, 0.155, -0.02), [Vector2(0.046, 0), Vector2(0.042, 0.022), Vector2(0.020, 0.040)], [lens(Color("59d8c0"))], 9)
	# Barrel, a turret of lenses below it and an eyepiece on top.
	var low := Vector3(-0.030, 0.245, -0.02)
	var high := Vector3(0.022, 0.440, -0.02)
	tube(low, high, 0.044, WHITE, 10)
	tube(low.lerp(high, 0.42), low.lerp(high, 0.54), 0.048, ORANGE, 10)
	tube(Vector3(-0.039, 0.208, -0.02), low, 0.020, SOOT, 8, 0.046)
	tube(high, high + (high - low) * 0.20, 0.030, SOOT, 8)
	# The trolley.
	var cart := Vector3(-0.110, 0, 0.135)
	box(cart + Y * 0.080, Vector3(0.150, 0.012, 0.085), ZINC)
	for s: float in [-1.0, 1.0]:
		box(cart + Vector3(s * 0.066, 0.042, 0), Vector3(0.010, 0.080, 0.070), ZINC)
		var flask: Color = Color("62d96b") if s < 0 else Color("f0a23a")
		lathe(cart + Vector3(s * 0.036, 0.086, 0), [Vector2(0.031, 0), Vector2(0.029, 0.014), Vector2(0.010, 0.050), Vector2(0.011, 0.072)], [lens(flask), lens(flask), WHITE], 6)


## The cloak as a thing of cloth, on show once it works.
func _suit() -> void:
	lathe(Vector3.ZERO, HOODED, [Color("8b97a0", 0.93), Color("8b97a0", 0.93), Color("8b97a0", 0.93), accent, Color("8b97a0", 0.93)], 10)
	box(Vector3(0, 0.368, 0.034), Vector3(0.036, 0.034, 0.014), BLACK)


func _mining() -> void:
	# A boulder in a steel cradle, its open face toward the wheel.
	box(Vector3(-0.088, 0.014, 0), Vector3(0.12, 0.028, 0.19), DECK)
	for i in 7:
		var lump := Vector3(-0.092 + sin(i * 2.4) * 0.022, 0.055 + (i / 3) * 0.045, cos(i * 2.9) * 0.055 - 0.01)
		box(lump, Vector3(0.082 - i * 0.004, 0.072, 0.090), ROCK.darkened(0.12 * (i % 3)), 0.022 if i > 1 else 0.0, Basis(Y, i * 1.1) * Basis(X, 0.35 * (i % 2)))
	for i in 4:
		box(Vector3(-0.056 + 0.008 * sin(i * 3.0), 0.06 + i * 0.030, 0.045 - 0.03 * i), Vector3(0.035, 0.028, 0.035), ORE, 0, Basis(Y, i * 0.8))
	# Carriage and motor behind the wheel.
	box(Vector3(0.085, 0.020, -0.045), Vector3(0.12, 0.040, 0.15), SAFETY.darkened(0.08), 0.008)
	bar(Vector3(0.115, 0.04, -0.055), Vector3(0.062, 0.118, -0.050), 0.040, SAFETY)
	box(Vector3(0.080, 0.100, -0.080), Vector3(0.085, 0.080, 0.060), SAFETY, 0.010)


## A wheel of picks, turning in the plane the camera sees.
func _cutter() -> void:
	tube(Z * -0.034, Z * 0.022, 0.080, STEEL, 16)
	tube(Z * 0.022, Z * 0.034, 0.056, ORANGE, 12)
	tube(Z * 0.034, Z * 0.042, 0.022, SOOT, 8)
	for i in 9:
		# Few, long teeth. From afar they have to read as a wheel that bites.
		var spin := Basis(Z, i * TAU / 9)
		box(spin * Vector3(0.094, 0.006, 0), Vector3(0.044, 0.026, 0.050), WHITE, 0, spin * Basis(Z, 0.55))


func _armor() -> void:
	box(Vector3(0, 0.022, -0.03), Vector3(0.26, 0.044, 0.19), SLATE, 0.010)
	box(Vector3(0, 0.056, -0.03), Vector3(0.17, 0.026, 0.15), STEEL, 0.006)
	# The plate, still glowing where the ram has worked.
	box(Vector3(0, 0.0735, -0.03), Vector3(0.155, 0.012, 0.135), ALLOY.darkened(0.3), 0.010)
	box(Vector3(0, 0.0800, -0.03), Vector3(0.115, 0.004, 0.100), lens(HOT))
	for s: float in [-1.0, 1.0]:
		box(Vector3(s * 0.112, 0.175, -0.03), Vector3(0.030, 0.27, 0.060), SAFETY.darkened(0.04), 0.006)
		box(Vector3(s * 0.112, 0.060, 0.002), Vector3(0.033, 0.050, 0.008), SOOT)
	box(Vector3(0, 0.315, -0.03), Vector3(0.265, 0.034, 0.070), SAFETY.darkened(0.04), 0.008)
	# Finished plates wait on edge.
	for i in 3:
		box(Vector3(-0.055 + i * 0.022, 0.046, 0.105), Vector3(0.010, 0.085, 0.070), accent if i == 1 else ALLOY, 0, Basis(Z, 0.18))


func _ram() -> void:
	box(Y * -0.005, Vector3(0.185, 0.038, 0.090), ORANGE, 0.008)
	box(Y * -0.030, Vector3(0.135, 0.018, 0.115), SLATE, 0.004)
	tube(Y * 0.012, Y * 0.095, 0.030, ALLOY, 12)


func _loaders() -> void:
	# A short rail on two feet, and a butt of sand for the gun to stare at.
	for s: float in [-1.0, 1.0]:
		box(Vector3(0.0, 0.088, s * 0.030), Vector3(0.25, 0.018, 0.014), ALLOY)
	for x: float in [-0.095, 0.085]:
		box(Vector3(x, 0.045, 0), Vector3(0.032, 0.085, 0.100), SAFETY.darkened(0.05), 0.006)
		box(Vector3(x, 0.010, 0), Vector3(0.070, 0.016, 0.130), SLATE)
	drum(Vector3(DRUM.x, 0.020, DRUM.z), 0.050, 0.040, SLATE, 14)
	box(Vector3(0.075, 0.120, -0.045), Vector3(0.060, 0.016, 0.030), ORANGE)


## Breech, cradle and barrel. The muzzle points along -X.
func _gun() -> void:
	box(Vector3(0.022, 0.004, 0), Vector3(0.112, 0.088, 0.094), accent, 0.014)
	box(Vector3(0.022, 0.050, 0), Vector3(0.060, 0.012, 0.050), MARK)
	box(Vector3(0.088, 0.004, 0), Vector3(0.030, 0.064, 0.066), SOOT, 0.006)
	box(Vector3(0.0, -0.036, 0), Vector3(0.100, 0.018, 0.100), SLATE)
	tube(Vector3(-0.030, 0.008, 0), Vector3(-0.100, 0.008, 0), 0.034, ORANGE, 12, 0.028)
	tube(Vector3(-0.100, 0.008, 0), Vector3(-0.165, 0.008, 0), 0.023, STEEL, 12)
	# A heavy brake ends the barrel.
	tube(Vector3(-0.160, 0.008, 0), Vector3(-0.204, 0.008, 0), 0.040, SOOT, 10)
	tube(Vector3(-0.204, 0.008, 0), Vector3(-0.206, 0.008, 0), 0.020, BLACK, 8)


func _carousel() -> void:
	drum(Y * -0.008, 0.066, 0.012, ZINC, 16)
	for i in 6:
		var at := Basis(Y, i * TAU / 6).x * 0.046
		drum(at + Y * 0.030, 0.0165, 0.062, BRASS, 6)
		drum(at + Y * 0.074, 0.0165, 0.030, ORANGE if i % 2 else SOOT, 6, 0.004)


func _ghost() -> void:
	drum(Y * 0.012, 0.115, 0.024, SLATE, 20)
	drum(Y * 0.026, 0.085, 0.006, TILE, 20)
	drum(Y * 0.028, 0.066, 0.006, SLATE, 20)
	# Black cloth hangs behind, or nobody would see what is nearly invisible.
	for i in 3:
		var turn := Basis(Y, -(i - 1) * 0.50)
		box(Vector3((i - 1) * 0.096, 0.165, -0.128 + absf(i - 1.0) * 0.024), Vector3(0.102, 0.29, 0.008), BLACK, 0, turn)
	bar(Vector3(-0.145, 0.312, -0.104), Vector3(0.0, 0.316, -0.130), 0.012, CERAMIC)
	bar(Vector3(0.145, 0.312, -0.104), Vector3(0.0, 0.316, -0.130), 0.012, CERAMIC)
	# Two projectors stare up from the edge of the pad.
	for i in 2:
		var out := Basis(Y, (i - 0.5) * 2.2).z
		box(out * 0.135 + Y * 0.030, Vector3(0.040, 0.050, 0.040), SAFETY.darkened(0.05), 0.006, Basis(Y, (i - 0.5) * 2.2))
		box(out * 0.120 + Y * 0.058, Vector3(0.026, 0.010, 0.022), lens(Color("6fd6e6")), 0, Basis(Y, (i - 0.5) * 2.2) * Basis(X, -0.7))


func _grid() -> void:
	box(Vector3(0, 0.010, 0), Vector3(0.30, 0.020, 0.15), SLATE, 0.008)
	for i in 3:
		var x := (i - 1) * 0.092
		for j in 4:
			box(Vector3(x, 0.046 + j * 0.055, 0), Vector3(0.082, 0.048, 0.118), SOOT if j % 2 else accent)
		box(Vector3(x, 0.130, 0.0595), Vector3(0.038, 0.222, 0.006), Color("24352b", 0.97))
		box(Vector3(x, 0.246, 0), Vector3(0.050, 0.014, 0.080), BRASS)
	# Two horns on top, where the current jumps.
	for s: float in [-1.0, 1.0]:
		tube(Vector3(s * 0.092, 0.26, 0), Vector3(s * 0.072, 0.315, 0), 0.008, BRASS, 6)
		tube(Vector3(s * 0.072, 0.315, 0), Vector3(s * 0.034, 0.335, 0), 0.008, BRASS, 6, 0.004)


func _barrels() -> void:
	var way := BORE_FROM.direction_to(BORE_TO)
	tube(BORE_FROM, BORE_FROM + way * 0.16, 0.060, accent, 14)
	tube(BORE_FROM + way * 0.16, BORE_FROM + way * 0.24, 0.060, STEEL, 14, 0.040)
	tube(BORE_FROM + way * 0.24, BORE_TO, 0.036, STEEL, 14, 0.029)
	tube(BORE_TO - way * 0.070, BORE_TO, 0.048, SOOT, 12)
	tube(BORE_TO, BORE_TO + way * 0.002, 0.026, BLACK, 10)
	for i in 4:
		tube(BORE_FROM + way * (0.34 + i * 0.10), BORE_FROM + way * (0.358 + i * 0.10), 0.0375, MARK, 12)
	# Three stands, the last one out on the apron.
	for u: float in [0.14, 0.52, 0.90]:
		var top := BORE_FROM.lerp(BORE_TO, u) - Y * 0.030
		var foot := -0.004 if u < 0.8 else GROUND - FLOOR
		for s: float in [-1.0, 1.0]:
			bar(Vector3(s * 0.060, foot, top.z), Vector3(s * 0.022, top.y, top.z), 0.016, SAFETY)
		bar(Vector3(-0.030, top.y, top.z), Vector3(0.030, top.y, top.z), 0.018, SAFETY)
		box(Vector3(0, foot + 0.006, top.z), Vector3(0.150, 0.012, 0.045), SLATE)


## Slides along the barrel. Its frame leans with the bore.
func _collar() -> void:
	var way := BORE_FROM.direction_to(BORE_TO)
	tube(way * -0.018, way * 0.018, 0.050, ORANGE, 14)
	tube(way * -0.020, way * 0.020, 0.042, SOOT, 14)
	box(Y * 0.052, Vector3(0.030, 0.026, 0.030), SLATE, 0.004)
	box(Y * 0.067, Vector3(0.014, 0.008, 0.014), lens(BEACON))
