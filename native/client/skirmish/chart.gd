extends RefCounted
## What marks.gd draws along a coast: where a building at the water belongs, which
## deposits are free, and where a craft can put its units ashore.
##
## The coast is walked once per map, in steps of STEP. What the ground allows is kept with
## each step. What stands there now is only asked for the one place under the pointer.
const Camera = preload("res://client/input/camera.gd")
const Harbor = preload("res://game/skirmish/jobs/harbor.gd")
const Structures = preload("res://game/catalogs/structures.gd")
const Terrain = preload("res://game/terrain.gd")
const STEP := 40.0
const GOLD := Color("ffca54")
const DARK := Color("101b24")
## How far inland a building that needs the coast may stand.
const INLAND := 220.0
## A deposit draws the building to itself from here.
const DEPOSIT := 84.0
## Room a walker needs on the beach, and a hull in front of it. The widest of each.
const FOOT := 40.0
const HULL := 44.0


class Step:
	var pos: Vector2
	var normal: Vector2
	# The first one after a gap in the coast.
	var starts := false
	# The answers so far, by question: 1 is yes, 0 is no.
	var fits := {}


var _marks
var _coast: RefCounted
var _steps: Array[Step] = []
var _asked := Vector2.INF
var _layout := -1
var _scouted := []
var _beach: Step


func _init(marks) -> void:
	_marks = marks


func _walk() -> void:
	if _coast == Terrain._coast:
		return
	_coast = Terrain._coast
	_steps.clear()
	_asked = Vector2.INF
	if _coast == null:
		return
	var last := Vector2.INF
	for edge in _coast._edges:
		var count := maxi(1, ceili(edge.a.distance_to(edge.b) / STEP))
		for i in count + 1:
			if i == 0 and last.distance_to(edge.a) < 1.0:
				continue
			var step := Step.new()
			step.pos = edge.a.lerp(edge.b, float(i) / count) / Terrain.GROUND
			step.normal = edge.normal
			step.starts = i == 0
			_steps.append(step)
		last = edge.b


## Does the ground here allow this at all? Nothing in this answer ever changes.
func _allows(step: Step, what: String) -> bool:
	if not step.fits.has(what):
		var yes := false
		match what:
			"shore":
				# At a corner the coast looks between its two sides, and so does the yard.
				yes = Harbor.fits(Structures.spec("shipyard"), step.pos, Terrain.shore(step.pos).normal.angle())
			"coast":
				# Inside a bend, the line would cross itself.
				var at := _inland(step)
				yes = Terrain.inside(at) and Terrain.shore(at).distance > INLAND - 2.0 and not Terrain.water(at)
			"beach":
				yes = Terrain.afloat(step.pos + step.normal * (HULL + 10.0) / Terrain.GROUND, HULL) \
						and not Terrain.blocked(step.pos - step.normal * (FOOT + 12.0) / Terrain.GROUND, FOOT)
		step.fits[what] = yes
	return step.fits[what]


static func _inland(step: Step) -> Vector2:
	return step.pos - step.normal * INLAND / Terrain.GROUND


## The stretches in view where `what` is possible and that the player has seen.
func _line(what: String, tint: Color, wide: float) -> void:
	_walk()
	var run := PackedVector2Array()
	var before := Vector2.INF
	for step in _steps:
		if step.starts:
			_stroke(run, tint, wide)
			run.clear()
		var at := _inland(step) if what == "coast" else step.pos
		if _marks._window.has_point(_marks._sight * step.pos) and _marks._game.intel.known(step.pos) and _allows(step, what):
			if what == "coast" and not run.is_empty() and Terrain.distance(before, at) > STEP * 3.0:
				_stroke(run, tint, wide)
				run.clear()
			run.append(_marks._camera.to_screen(at))
			before = at
		else:
			_stroke(run, tint, wide)
			run.clear()
	_stroke(run, tint, wide)


func _stroke(run: PackedVector2Array, tint: Color, wide: float) -> void:
	if run.size() < 2:
		return
	_marks._brush.draw_polyline(run, Color(DARK, 0.55 * tint.a), wide + 3.0, true)
	_marks._brush.draw_polyline(run, tint, wide, true)


## Where the building in hand belongs.
func site(kind: String) -> void:
	if not Terrain.coastal:
		return
	match Structures.spec(kind).get("site", ""):
		"shore":
			_line("shore", GOLD, 3.0)
		"coast":
			_line("coast", Color(GOLD, 0.8), 2.0)
		"deposit":
			for i: int in _marks._game.player.offshore_deposits():
				var pos: Vector2 = Terrain.DEPOSITS[i]
				if _marks._on_field(_marks._camera.to_screen(pos), 120.0):
					_marks._ring(pos, DEPOSIT, GOLD, 0.10)


## Beaches for a Landing Craft. `goal` is where the player points, if that is the order.
func beaches(goal: Vector2) -> void:
	if not Terrain.coastal:
		return
	_line("beach", Color(GOLD, 0.9 if goal.is_finite() else 0.45), 2.5)
	if not goal.is_finite():
		return
	var step := beach(goal)
	if step and _marks._game.intel.known(step.pos):
		var foot: Vector2 = step.pos - step.normal * 70.0 / Terrain.GROUND
		var hull: Vector2 = step.pos + step.normal * 70.0 / Terrain.GROUND
		_marks._path(_marks._camera.to_screen(hull), _marks._camera.to_screen(foot), GOLD, 1.0)
		_marks._ring(foot, 46.0, GOLD, 0.14)


## A preview knows only our buildings and those last seen. The route
## planners also know about obstacles the player has never discovered.
func _clear(step: Step, buildings: Array) -> bool:
	var foot := step.pos - step.normal * (FOOT + 12.0) / Terrain.GROUND
	var hull := step.pos + step.normal * (HULL + 10.0) / Terrain.GROUND
	for b: Dictionary in buildings:
		if b.jobs.has("gate") and b.working and (b.owner == "player" or b.spell.has("open")):
			continue
		for p: Vector2 in b.slots:
			if Terrain.distance(p, foot) < b.radius + FOOT or (not b.fort and Terrain.distance(p, hull) < b.radius + HULL):
				return false
	return true


## The closest beach with no known obstacle in the way.
func beach(goal: Vector2) -> Step:
	_walk()
	var player = _marks._game.player
	var scouted: Array = player.scouted.keys()
	if goal == _asked and _layout == _marks._game.layout_revision and _scouted == scouted:
		return _beach
	_asked = goal
	_scouted = scouted
	_layout = _marks._game.layout_revision
	_beach = null
	var buildings: Array = player.buildings + player.scouted.values()
	var best := INF
	for step in _steps:
		var far := Terrain.distance(step.pos, goal)
		if far < best and _allows(step, "beach") and _clear(step, buildings):
			best = far
			_beach = step
	return _beach
