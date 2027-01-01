extends Node3D
## People at work: hands and porters between neighbouring buildings, carts along
## the longer ways, guards around the Barracks and headquarters. There are only a
## few of them, they block nothing, and the game doesn't know they exist.
##
## They come out while their building works, and run inside when its power goes or
## something is hit nearby. Each one is a row in a shared draw call that the clock
## moves, so the scene only thinks about them when a building changes.
const Arsenal = preload("res://client/models/arsenal.gd")
const Camera = preload("res://client/input/camera.gd")
const Detail = preload("res://client/terrain/detail.gd")
const Folk = preload("folk.gd")
const Pool = preload("res://client/world/wear/pool.gd")
const Terrain = preload("res://game/terrain.gd")
const WALKER = preload("walker.gdshader")
## Most people and carts to a side, and how far they go, in map units.
const LIMIT := 46
const FEW := 14
const FAR := 430.0
const EVERY := 0.4
## They hide for this long after a hit within this many map units.
const WARY := 9.0
const NEAR := 430.0
const NEVER := 1.0e6
## Roles for each place of work. Anything else gets a pair of hands.
const CREWS := {
	"hq": [Folk.GUARD, Folk.HAND, Folk.PORTER], "barracks": [Folk.GUARD, Folk.GUARD, Folk.PORTER],
	"refinery": [Folk.HAND, Folk.CART], "factory": [Folk.CART, Folk.PORTER, Folk.HAND],
	"depot": [Folk.CART, Folk.HAND], "yard": [Folk.PORTER, Folk.CART, Folk.HAND],
	"power": [Folk.HAND], "district": [Folk.HAND, Folk.HAND], "radar": [Folk.HAND],
}

var _pools := {}
var _paint: ShaderMaterial
var _walkers := {}
var _leaving: Array[Dictionary] = []
var _due := -INF
var _started := false


func _init() -> void:
	_paint = ShaderMaterial.new()
	_paint.shader = WALKER


func present(estate, clock: float) -> void:
	_paint.set_shader_parameter("clock", clock)
	if estate.changed or clock >= _due or clock < _due - EVERY * 2.0:
		_due = clock + EVERY
		_muster(estate, clock)
	for i in range(_leaving.size() - 1, -1, -1):
		if clock >= _leaving[i].gone:
			_leaving[i].pool.give(_leaving[i].row, 1)
			_leaving.remove_at(i)
	for pool: Pool in _pools.values():
		pool.flush()
	_started = true


func _muster(estate, clock: float) -> void:
	var places: Array = estate.actors().filter(func(actor) -> bool: return not actor.fort)
	places.sort_custom(func(a, b) -> bool: return a.id < b.id)
	var struck: Array[Vector2] = []
	for actor in estate.actors():
		if clock - actor.hurt < WARY:
			struck.append(actor.record.pos)
	var wanted := {}
	var count := {true: 0, false: 0}
	for actor in places:
		var record: Dictionary = actor.record
		if not actor.live or not record.working or record.raising == 1 or record.hp < record.max_hp * 0.33:
			continue
		if struck.any(func(pos: Vector2) -> bool: return Terrain.distance(pos, record.pos) < NEAR):
			continue
		var crew: Array = CREWS.get(actor.kind, [] if record.jobs.has("weapon") or record.jobs.has("garrison") else [Folk.HAND])
		for i in crew.size():
			if count[actor.own] >= (FEW if Detail.light else LIMIT):
				break
			count[actor.own] += 1
			wanted[[actor.id, i]] = [actor, crew[i]]
	for key: Array in _walkers.keys():
		if not wanted.has(key):
			_recall(key, clock)
	if estate.changed:
		# A new building may stand in somebody's way.
		for key: Array in _walkers.keys():
			var walker: Dictionary = _walkers[key]
			if not _clear(walker.from, walker.to, places, wanted[key][0]):
				_recall(key, clock)
	for key: Array in wanted:
		if not _walkers.has(key):
			_send(key, wanted[key][0], wanted[key][1], places, clock)


func _recall(key: Array, clock: float) -> void:
	var walker: Dictionary = _walkers[key]
	_walkers.erase(key)
	walker.until = clock
	walker.gone = clock + 6.0
	_write(walker)
	_leaving.append(walker)


static func _pick(id: int, salt: int) -> float:
	var h := (id * 73856093) ^ (salt * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xffff) / 65536.0


## A spot on the apron of a building. Zero is in front of its doors.
static func _apron(record: Dictionary, turn: float, out := 1.06) -> Vector2:
	var reach: float = record.radius * out
	var angle := turn + Arsenal.YAW
	return record.pos + Vector2(sin(angle), cos(angle)) * reach / Terrain.GROUND


func _send(key: Array, actor, role: int, places: Array, clock: float) -> void:
	var seed: int = key[0] * 7 + key[1]
	var from := _apron(actor.record, (_pick(seed, 1) - 0.5) * 1.1)
	var to := Vector2.INF
	if role != Folk.GUARD:
		# The nearest neighbour they can reach without crossing anyone's floor.
		var near := places.filter(func(other) -> bool:
			return other != actor and other.own == actor.own and Terrain.distance(other.record.pos, actor.record.pos) < FAR)
		var first := int(_pick(seed, 2) * maxf(1.0, near.size()))
		for i in near.size():
			var other: Dictionary = near[(first + i) % near.size()].record
			var facing: Vector2 = (from - other.pos) * Terrain.GROUND
			var goal: Vector2 = other.pos + facing.normalized() * other.radius * 1.10 / Terrain.GROUND
			if _clear(from, goal, places, actor) and Terrain.distance(from, goal) > 70.0:
				to = goal
				break
	if not to.is_finite():
		if role == Folk.CART:
			return
		for i in 6:
			var side := (0.9 + _pick(seed, 3 + i) * 1.5) * (1.0 if _pick(seed, 20 + i) > 0.5 else -1.0)
			var goal := _apron(actor.record, side, 1.14)
			if _clear(from, goal, places, actor):
				to = goal
				break
	if not to.is_finite():
		return
	var speed := 0.95 if role == Folk.CART else 0.34 + 0.10 * _pick(seed, 30)
	var long := Terrain.distance(from, to) / Camera.UNITS
	var walker := {"from": from, "to": to, "role": role, "union": not actor.own, "seed": _pick(seed, 40), "until": NEVER,
		"cross": long / speed, "wait": 2.5 + 5.0 * _pick(seed, 41), "bend": (_pick(seed, 42) - 0.5) * 0.14, "rush": 2.2 if role == Folk.CART else 1.15}
	# Those already at work when a game is loaded are somewhere along the way.
	walker.since = clock + _pick(seed, 43) * 3.0 if _started and not actor.first == 0 else clock - 50.0 - _pick(seed, 43) * 60.0
	walker.pool = _pool(role, walker.union)
	walker.row = walker.pool.take(1)
	_write(walker)
	_walkers[key] = walker


func _pool(role: int, union: bool) -> Pool:
	var key := [role, union]
	if not _pools.has(key):
		var pool := Pool.new()
		pool.name = "Folk%d%s" % [role, "Union" if union else ""]
		add_child(pool)
		pool.setup(Folk.mesh(role, union), _paint)
		if not Detail.light:
			pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_pools[key] = pool
	return _pools[key]


func _write(walker: Dictionary) -> void:
	var at := Camera.ground(walker.from, 0.012)
	var way := Camera.ground(walker.to, 0.012) - at
	walker.pool.write(walker.row, Vector3(walker.since, walker.until, walker.seed), Vector3(walker.cross, walker.wait, walker.bend),
		Vector3(walker.rush, 0, 0), at, Color.WHITE, Color(way.x, 0.0, way.z, walker.role))


## True when nothing stands between two places. Their own building may reach out
## a little at the start.
static func _clear(from: Vector2, to: Vector2, places: Array, _home) -> bool:
	if Terrain.blocked(to, 14.0) or Terrain.blocked(from, 6.0) or Terrain.blocked((from + to) * 0.5, 12.0):
		return false
	var a := from * Terrain.GROUND
	var b := to * Terrain.GROUND
	for other in places:
		var middle: Vector2 = other.record.pos * Terrain.GROUND
		if Geometry2D.get_closest_point_to_segment(middle, a, b).distance_to(middle) < other.record.radius * 1.02:
			return false
	return true


## People about, for tests and timings.
func count() -> int:
	return _walkers.size()
