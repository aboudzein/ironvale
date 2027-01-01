extends RefCounted
## How hurt a building looks, from its health alone. The look steps through states
## a player can name from across the map, and each grows worse inside itself:
##
##   above 0.90   sound
##   below 0.90   soot spreads over the walls
##   below 0.66   grey smoke, later from a second place
##   below 0.33   flames with black smoke. Every loss adds another fire
##
## The fires sit where the model's fires(level) puts them, or on the roofs that
## survey.gd found. A half-built site burns no higher than it has been built.
## While it is being mended, welders flash at the same places beside a work lamp.
##
##   present(health, mending, ceiling, clock, since)   since is -INF on first sight
##   release(clock)      the last smoke drifts off
##   drop()              everything goes at once, for fog and teardown
const Air = preload("air.gd")
const Kit = preload("kit.gd")
const SMOKE := 0.66
const FIRE := 0.33
## Health below which each place in turn smokes, and then burns.
const SMOKES := [0.66, 0.46, 0.26]
const FLAMES := [0.33, 0.24, 0.13]
var soot := 0.0
var embers := 0.0
var _air: Air
var _at: Transform3D
var _places: Array[Vector3] = []
var _size := 1.0
var _smokes := [{}, {}, {}]
var _fires := [{}, {}, {}]
var _welds: Array[Dictionary] = []
var _lamp: Node3D
var _half: Vector2
# A wall section burns in one place and a gate in two. Their neighbours add the rest.
var _most := 3


## `at` places the building's own frame in the world.
func _init(air: Air, seen: Dictionary, at: Transform3D, radius: float, light := false) -> void:
	_air = air
	_at = at
	_half = seen.half
	# A fire fills about the same share of a gun post and a headquarters.
	_size = clampf(0.45 + radius * 0.80, 0.5, 1.4)
	for place: Vector3 in seen.fires:
		_places.append(place)
	if _places.is_empty():
		_places.append(Vector3(seen.half.x * 0.25, seen.top * 0.80, 0.0))
	if light:
		_most = mini(_places.size(), 2)
	if _places.size() > 3:
		# Keep the first and the worst.
		_places = [_places[0], _places[_places.size() / 2], _places[-1]]
	while _places.size() < 3:
		_places.append(_places[-1] * Vector3(-0.6, 0.9, 0.6))


func present(health: float, mending: bool, ceiling: float, clock: float, since: float) -> void:
	soot = 0.0 if health >= 0.94 else 0.14 + 0.86 * smoothstep(0.94, 0.12, health)
	embers = smoothstep(0.42, 0.10, health)
	for i in _most:
		var low: float = SMOKES[i]
		var depth := clampf((low - health) / low, 0.0, 1.0)
		var black: bool = health < FLAMES[i]
		_keep(_smokes, i, "soot" if black else "smoke", health < low, i, 0.50 + 0.5 * minf(1.0, depth * 2.0), ceiling, clock, since)
		var fierce := clampf((FLAMES[i] - health) / FLAMES[i], 0.0, 1.0)
		_keep(_fires, i, "flame", black, i, 0.55 + 0.45 * fierce, ceiling, clock, since)
	_mend(mending, ceiling, clock, since)


func _keep(slots: Array, i: int, kind: String, on: bool, place: int, strength: float, ceiling: float, clock: float, since: float) -> void:
	var slot: Dictionary = slots[i]
	if not slot.is_empty() and (not on or slot.kind != kind):
		for source: Dictionary in slot.sources:
			_air.stop(source, clock)
		slot = {}
		slots[i] = slot
	if not on:
		return
	var at := _spot(place, ceiling)
	if slot.is_empty():
		slot = {"kind": kind, "sources": [_air.plume(kind, at, since, strength, _size)]}
		if kind == "flame":
			slot.sources.append(_air.plume("glow", at + Vector3(0, 0.10, 0), since, 1.0, _size * 1.5))
		slots[i] = slot
	_air.adjust(slot.sources[0], strength)
	for source: Dictionary in slot.sources:
		_air.move(source, at if source == slot.sources[0] else at + Vector3(0, 0.10, 0))


func _spot(i: int, ceiling: float) -> Vector3:
	var at := _places[i]
	return _at * Vector3(at.x, clampf(at.y, 0.06, maxf(0.06, ceiling)), at.z)


func _mend(on: bool, ceiling: float, clock: float, since: float) -> void:
	if on == (_lamp != null):
		return
	if not on:
		_pack_up(clock)
		return
	_lamp = Node3D.new()
	_lamp.name = "WorkLamp"
	var stand := MeshInstance3D.new()
	stand.mesh = Kit.piece("work_lamp", false)
	_lamp.add_child(stand)
	_air.add_child(_lamp)
	var foot := Vector3(_half.x * 0.78, 0.0, _half.y + 0.14)
	_lamp.transform = _at * Transform3D(Basis(Vector3.UP, PI * 0.86), foot)
	_welds.append(_air.plume("lamp", _at * (foot + Vector3(0, 0.34, -0.03)), since))
	# One welder low on the front, one at the worst fire, one on a side wall.
	for spot: Vector3 in [Vector3(-_half.x * 0.35, 0.22, _half.y * 0.98), _places[0], Vector3(_half.x * 0.96, 0.34, _half.y * 0.25)]:
		spot.y = minf(spot.y, maxf(0.10, ceiling))
		_welds.append(_air.plume("weld", _at * spot, since, 1.0, 1.9))
		_welds.append(_air.plume("spray", _at * spot, since, 1.0, 1.7))


func _pack_up(clock: float) -> void:
	for source in _welds:
		_air.stop(source, clock)
	_welds.clear()
	if _lamp:
		_lamp.free()
		_lamp = null


func release(clock: float) -> void:
	_pack_up(clock)
	for slots: Array in [_smokes, _fires]:
		for i in 3:
			for source: Dictionary in slots[i].get("sources", []):
				_air.stop(source, clock)
			slots[i] = {}


func drop() -> void:
	for source in _welds:
		_air.drop(source)
	_welds.clear()
	for slots: Array in [_smokes, _fires]:
		for i in 3:
			for source: Dictionary in slots[i].get("sources", []):
				_air.drop(source)
			slots[i] = {}
	if _lamp:
		_lamp.free()
		_lamp = null
