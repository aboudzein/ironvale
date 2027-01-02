extends Node3D
## People at work: hands and porters between neighbouring buildings, carts along
## the longer ways, guards around the Barracks and headquarters. There are only a
## few of them, they block nothing, and the game doesn't know they exist.
##
## They come out while their building works, and run inside when its power goes or
## something is hit nearby. Each one is a row in a shared draw call that the clock
## moves. A round of the base takes EVERY seconds and asks a few buildings on each
## frame, so nobody has to think about all of them at once.
const Arsenal = preload("res://client/models/arsenal.gd")
const Camera = preload("res://client/input/camera.gd")
const Detail = preload("res://client/terrain/detail.gd")
const Folk = preload("folk.gd")
const Library = preload("res://client/models/library.gd")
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
var _places := []
# One round: who may have people out, who was hit, and how far it has come.
var _open := {}
var _struck: Array[Vector2] = []
var _turn := 0
# Errands to hand out and ways to check, a few on each frame.
var _errands: Array[Array] = []
var _ways: Array[Array] = []
var _started := false
var _last := -INF


func _init() -> void:
	_paint = ShaderMaterial.new()
	_paint.shader = WALKER


func present(estate, clock: float) -> void:
	_paint.set_shader_parameter(&"clock", clock)
	if estate.changed or not _started:
		_places = estate.actors().filter(func(actor) -> bool: return not actor.fort)
		_places.sort_custom(func(a, b) -> bool: return a.id < b.id)
		# A new building may stand in somebody's way. Start the round again.
		_ways.assign(_walkers.keys())
		_turn = 0
	if not _started:
		# They are about their work already when a game is loaded.
		_listen(clock)
		_ask(_places.size())
		_assign(clock)
		_send_out(_errands.size(), clock)
		_started = true
	elif _last != clock:
		if _turn == 0:
			_listen(clock)
		_ask(ceili(_places.size() / (EVERY * 60.0)))
		if _turn >= _places.size():
			_turn = 0
			_assign(clock)
		_send_out(2, clock)
		for i in mini(6, _ways.size()):
			_check(_ways.pop_back(), clock)
	_last = clock
	for i in range(_leaving.size() - 1, -1, -1):
		if clock >= _leaving[i].gone:
			_leaving[i].pool.give(_leaving[i].row, 1)
			_leaving.remove_at(i)
	for pool: Pool in _pools.values():
		pool.flush()


## Where something was hit not long ago.
func _listen(clock: float) -> void:
	_struck.clear()
	_open.clear()
	for actor in _places:
		if clock - actor.hurt < WARY:
			_struck.append(actor.record.pos)


## Which of the next buildings are calm and at work.
func _ask(count: int) -> void:
	for i in count:
		if _turn >= _places.size():
			return
		var actor = _places[_turn]
		_turn += 1
		var record: Dictionary = actor.record
		if not actor.live or actor.node == null or not record.working or record.raising == 1 or record.hp < record.max_hp * 0.33:
			continue
		if _struck.any(func(pos: Vector2) -> bool: return Terrain.distance(pos, record.pos) < NEAR):
			continue
		_open[actor.id] = true


## The first buildings of each side get people until there are enough about.
func _assign(clock: float) -> void:
	var wanted := {}
	var mine := 0
	var theirs := 0
	var most := FEW if Detail.light else LIMIT
	_errands.clear()
	for actor in _places:
		if not _open.has(actor.id):
			continue
		var jobs: Dictionary = actor.record.jobs
		var crew: Array = CREWS.get(actor.kind, [] if jobs.has("weapon") or jobs.has("garrison") else [Folk.HAND])
		for i in crew.size():
			if (mine if actor.own else theirs) >= most:
				break
			if actor.own:
				mine += 1
			else:
				theirs += 1
			var key := [actor.id, i]
			wanted[key] = true
			if not _walkers.has(key):
				_errands.append([key, actor, crew[i]])
	for key: Array in _walkers.keys():
		if not wanted.has(key):
			_recall(key, clock)


func _send_out(count: int, clock: float) -> void:
	for i in mini(count, _errands.size()):
		var errand: Array = _errands.pop_front()
		if errand[1].node and not _walkers.has(errand[0]):
			_send(errand[0], errand[1], errand[2], clock)


func _check(key: Array, clock: float) -> void:
	if _walkers.has(key):
		var walker: Dictionary = _walkers[key]
		if not _clear(walker.from, walker.to, _around(walker.from)):
			_recall(key, clock)


## Buildings that could stand between a place and anywhere people walk from there.
func _around(pos: Vector2) -> Array:
	return _places.filter(func(other) -> bool: return Terrain.distance(other.record.pos, pos) < FAR * 1.5 + other.record.radius)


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
	var angle: float = turn + Arsenal.YAW - Library.turned(record.kind, record.angle)
	return record.pos + Vector2(sin(angle), cos(angle)) * reach / Terrain.GROUND


func _send(key: Array, actor, role: int, clock: float) -> void:
	var places := _around(actor.record.pos)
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
			if _clear(from, goal, places) and Terrain.distance(from, goal) > 70.0:
				to = goal
				break
	if not to.is_finite():
		if role == Folk.CART:
			return
		for i in 6:
			var side := (0.9 + _pick(seed, 3 + i) * 1.5) * (1.0 if _pick(seed, 20 + i) > 0.5 else -1.0)
			var goal := _apron(actor.record, side, 1.14)
			if _clear(from, goal, places):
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
static func _clear(from: Vector2, to: Vector2, places: Array) -> bool:
	if Terrain.blocked(to, 14.0) or Terrain.blocked(from, 6.0) or Terrain.blocked((from + to) * 0.5, 12.0):
		return false
	var a := from * Terrain.GROUND
	var b := to * Terrain.GROUND
	for other in places:
		var middle: Vector2 = other.record.pos * Terrain.GROUND
		if Geometry2D.get_closest_point_to_segment(middle, a, b).distance_to(middle) < other.record.radius * 1.02:
			return false
	return true


## One of them, for rehearsal.gd.
func sample() -> void:
	var pool := _pool(Folk.HAND, false)
	pool.write(pool.take(1), Vector3(0.0, NEVER, 0.5), Vector3(5.0, 1.0, 0.0), Vector3(1.0, 0, 0), Vector3.ZERO, Color.WHITE, Color(1, 0, 0, Folk.HAND))
	pool.flush()


## People about, for tests and timings.
func count() -> int:
	return _walkers.size()
