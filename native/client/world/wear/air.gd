extends Node3D
## Everything that flies: smoke, flames, sparks, dust, flashes and thrown debris.
## The whole match shares three draw calls. A source is a handful of rows in a
## pool, written once. puff.gdshader and scrap.gdshader move them by the mission
## clock, so there are no emitters, no particle state and nothing to fast-forward
## after loading.
##
##   var fire := air.plume("flame", at, since)     burns until you stop it
##   air.adjust(fire, 0.5)                          half as strong, same puffs
##   air.move(fire, at)
##   air.stop(fire, clock)                          puffs already aloft finish
##   air.lasts(fire, clock + 12.0)                  known end, still yours to drop
##   air.drop(fire)                                 gone at once
##   air.burst("dust", at, birth, 1.4)              plays once, frees itself
##   air.cast("wave", at, birth, seed, {"size": 3.9})   a burst with other numbers
##   air.throw(at, birth, 20, 1.0, tint, seed)      solid chunks that land and lie
##   air.advance(clock)                             once a frame
##
## Pass -INF as `since` for a source that was already burning when it came into
## view. It then shows a full column instead of starting one.
const Coat = preload("res://client/models/coat.gd")
const Pool = preload("pool.gd")
const PUFF = preload("puff.gdshader")
const SCRAP = preload("scrap.gdshader")
const AGES := 1e6
enum Kind { SMOKE, FLAME, DUST, BALL, GLOW, SPARK, WELD, FLASH,
	WAVE, WALL, STEM, ARC, SHAFT, TRAIL, CINDERS, FROTH }

## fire: drawn over smoke. Life in seconds, lengths in metres, speed in metres a
## second. Growth is the size at the end of life. Spill is how long a burst takes
## to throw everything out.
const RECIPES := {
	"smoke": {"kind": Kind.SMOKE, "count": 24, "life": 2.3, "size": 0.27, "speed": 0.50, "spread": 0.05, "growth": 1.35, "tint": "5b57549c"},
	"soot": {"kind": Kind.SMOKE, "count": 30, "life": 2.7, "size": 0.32, "speed": 0.56, "spread": 0.07, "growth": 1.45, "tint": "242120c8"},
	"ember": {"kind": Kind.SMOKE, "count": 8, "life": 3.2, "size": 0.20, "speed": 0.34, "spread": 0.12, "growth": 1.5, "tint": "55504c77"},
	"steam": {"kind": Kind.SMOKE, "count": 12, "life": 1.9, "size": 0.20, "speed": 0.55, "spread": 0.03, "growth": 1.5, "tint": "e6ebea66"},
	"flame": {"kind": Kind.FLAME, "count": 16, "life": 0.72, "size": 0.17, "speed": 0.50, "spread": 0.10, "growth": 1.0, "tint": "ffffffff", "fire": true},
	"glow": {"kind": Kind.GLOW, "count": 1, "life": 1.0, "size": 0.55, "speed": 0.0, "spread": 0.0, "growth": 1.0, "tint": "ff7a2266", "fire": true},
	"weld": {"kind": Kind.WELD, "count": 1, "life": 1.0, "size": 0.20, "speed": 0.0, "spread": 0.0, "growth": 1.0, "tint": "9fd4ffff", "fire": true},
	"spray": {"kind": Kind.SPARK, "count": 10, "life": 0.36, "size": 0.009, "speed": 0.75, "spread": 0.0, "growth": 1.0, "tint": "ffb45cff", "fire": true},
	"lamp": {"kind": Kind.GLOW, "count": 1, "life": 1.0, "size": 0.42, "speed": 0.0, "spread": 0.0, "growth": 1.0, "tint": "fff0c8cc", "fire": true},
	"dust": {"kind": Kind.DUST, "count": 34, "life": 3.4, "size": 0.44, "speed": 1.50, "spread": 0.55, "growth": 1.5, "tint": "8f8069b0", "spill": 0.8},
	"puff": {"kind": Kind.DUST, "count": 8, "life": 1.3, "size": 0.15, "speed": 0.55, "spread": 0.10, "growth": 1.4, "tint": "a39372a0", "spill": 0.1},
	"flak": {"kind": Kind.SMOKE, "count": 5, "life": 1.8, "size": 0.27, "speed": 0.05, "spread": 0.07, "growth": 1.35, "tint": "29272ae0", "spill": 0.03},
	"splash": {"kind": Kind.SMOKE, "count": 7, "life": 0.55, "size": 0.15, "speed": 2.1, "spread": 0.06, "growth": 0.95, "tint": "dfebf0a8", "spill": 0.08},
	"drops": {"kind": Kind.SPARK, "count": 18, "life": 0.85, "size": 0.007, "speed": 1.3, "spread": 0.0, "growth": 1.0, "tint": "e8f3f7d8", "spill": 0.05},
	"ball": {"kind": Kind.BALL, "count": 16, "life": 1.5, "size": 0.34, "speed": 1.9, "spread": 0.10, "growth": 1.5, "tint": "231f1ed0", "spill": 0.10, "fire": true},
	"sparks": {"kind": Kind.SPARK, "count": 18, "life": 0.95, "size": 0.014, "speed": 2.3, "spread": 0.0, "growth": 1.0, "tint": "ffb24dff", "spill": 0.06, "fire": true},
	"flash": {"kind": Kind.FLASH, "count": 1, "life": 0.28, "size": 1.3, "speed": 0.0, "spread": 0.0, "growth": 1.0, "tint": "ffd28cff", "spill": 0.0, "fire": true},
	# The rest belongs to blast.gd. A missile and a reactor are made of the same few things.
	"wave": {"kind": Kind.WAVE, "count": 1, "life": 0.46, "size": 1.0, "speed": 0.0, "spread": 0.0, "growth": 1.0, "tint": "ffd9a0ff", "spill": 0.0, "fire": true},
	"wall": {"kind": Kind.WALL, "count": 150, "life": 1.9, "size": 0.74, "speed": 6.0, "spread": 1.0, "growth": 1.5, "tint": "a08c6fb4", "spill": 0.0},
	"stem": {"kind": Kind.STEM, "count": 72, "life": 2.5, "size": 0.80, "speed": 4.4, "spread": 0.42, "growth": 1.5, "tint": "352f2cd8", "spill": 0.35},
	"trail": {"kind": Kind.TRAIL, "count": 12, "life": 2.3, "size": 0.26, "speed": 1.9, "spread": 1.1, "growth": 1.6, "tint": "3a3431c0", "spill": 0.0},
	"arc": {"kind": Kind.ARC, "count": 14, "life": 0.7, "size": 0.34, "speed": 1.7, "spread": 0.7, "growth": 1.0, "tint": "63d6ffff", "spill": 0.0, "fire": true},
	"shaft": {"kind": Kind.SHAFT, "count": 1, "life": 0.85, "size": 0.9, "speed": 7.0, "spread": 0.0, "growth": 1.0, "tint": "58d8ffff", "spill": 0.0, "fire": true},
	"cinders": {"kind": Kind.CINDERS, "count": 1, "life": 24.0, "size": 1.0, "speed": 0.0, "spread": 0.0, "growth": 1.0, "tint": "ff5a14ff", "spill": 0.0, "fire": true},
	"froth": {"kind": Kind.FROTH, "count": 1, "life": 40.0, "size": 1.0, "speed": 0.0, "spread": 0.0, "growth": 1.0, "tint": "b9c6c6e0", "spill": 0.0},
}
static var _quad: QuadMesh
static var _chunk: ArrayMesh
static var _paints: Array[ShaderMaterial] = []

var _murk := Pool.new()
var _fire := Pool.new()
var _scrap := Pool.new()
var _ending: Array[Dictionary] = []


func _init() -> void:
	if not _quad:
		_quad = QuadMesh.new()
		var forge := Coat.Forge.new()
		forge.box(Vector3.ZERO, Vector3(1.0, 0.42, 0.72), Color("6f6a66"), 0.10)
		_chunk = forge.finish()
		for shader: Shader in [PUFF, PUFF, SCRAP]:
			var paint := ShaderMaterial.new()
			paint.shader = shader
			paint.set_shader_parameter("grain", Coat.stock().get_shader_parameter("grain"))
			_paints.append(paint)
		_paints[0].render_priority = 1
		_paints[1].render_priority = 2
	_murk.name = "Smoke"
	_fire.name = "Fire"
	_scrap.name = "Debris"
	_murk.setup(_quad, _paints[0])
	_fire.setup(_quad, _paints[1])
	_scrap.setup(_chunk, _paints[2])
	_scrap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for pool: Pool in [_murk, _fire, _scrap]:
		add_child(pool)


## The place picks the shape of the plume, so a loaded game shows the same one.
func plume(kind: String, at: Vector3, since: float, strength := 1.0, scale_by := 1.0, lean := Vector2.ZERO) -> Dictionary:
	var tune: Dictionary = RECIPES[kind]
	var source := {"tune": tune, "at": at, "since": maxf(since, -AGES), "until": AGES, "strength": strength,
		"scale": scale_by, "lean": lean, "seed": fposmod(at.dot(Vector3(12.9, 3.7, 78.2)), 23.0), "loop": 1.0, "tint": Color(tune.tint)}
	_claim(source, tune.count)
	return source


## `seed` picks the shape of the cloud. Give one that belongs to the building and
## a loaded game throws the same pieces.
func burst(kind: String, at: Vector3, birth: float, scale_by := 1.0, seed := 0.0, tint := Color.TRANSPARENT, share := 1.0) -> void:
	var tune: Dictionary = RECIPES[kind]
	var source := {"tune": tune, "at": at, "since": birth, "until": birth + tune.spill, "strength": 1.0,
		"scale": scale_by, "lean": Vector2.ZERO, "seed": seed, "loop": -1.0, "tint": tint if tint.a > 0.0 else Color(tune.tint)}
	_claim(source, maxi(1, roundi(tune.count * share)))
	_retire(source, source.until + tune.life * sqrt(scale_by))


## A burst whose numbers are not those of its recipe. `more` replaces any of them, and
## `lean` and `tint` can stand there as well. Nothing grows or slows down with size. What
## it returns is only good for quench().
func cast(kind: String, at: Vector3, birth: float, seed: float, more := {}) -> Dictionary:
	var tune: Dictionary = RECIPES[kind].merged(more, true)
	var source := {"tune": tune, "at": at, "since": birth, "until": birth + tune.spill, "strength": 1.0,
		"scale": 1.0, "lean": tune.get("lean", Vector2.ZERO), "seed": seed, "loop": -1.0, "tint": Color(tune.tint)}
	_claim(source, tune.count)
	_retire(source, source.until + tune.life)
	return source


## End a burst before its time. Nothing happens if it is over already.
func quench(source: Dictionary) -> void:
	source.end = -INF


func _claim(source: Dictionary, count: int) -> void:
	source.pool = _fire if source.tune.get("fire", false) else _murk
	source.count = count
	source.first = source.pool.take(count)
	_write(source)


func _write(source: Dictionary) -> void:
	var tune: Dictionary = source.tune
	var size: float = source.scale
	# Big clouds live longer, so they seem to move at the same pace.
	var timing := Vector3(source.since, source.until, tune.life * sqrt(size) * source.loop)
	var shape := Vector3(tune.size * size, tune.speed * sqrt(size), tune.spread * size)
	for i: int in source.count:
		source.pool.write(source.first + i, timing, shape, Vector3(tune.kind, source.strength, source.seed + i * 1.618),
			source.at, source.tint, Color(source.lean.x, source.lean.y, float(i) / source.count, tune.growth))


func adjust(source: Dictionary, strength: float) -> void:
	# A tenth is below what anyone can see, and hits arrive many times a second.
	if absf(source.strength - strength) >= 0.08:
		source.strength = strength
		_write(source)


func move(source: Dictionary, at: Vector3) -> void:
	if not source.at.is_equal_approx(at):
		source.at = at
		_write(source)


## Name the moment a source dries up. Its rows stay yours until you drop it.
func lasts(source: Dictionary, until: float) -> void:
	source.until = until
	_write(source)


func stop(source: Dictionary, clock: float) -> void:
	lasts(source, clock)
	_retire(source, clock + source.tune.life * sqrt(source.scale))


func drop(source: Dictionary) -> void:
	source.pool.give(source.first, source.count)


func _retire(source: Dictionary, clock: float) -> void:
	source.end = clock
	_ending.append(source)


## Throw solid pieces. They land, lie still and sink away after `lie` seconds.
func throw(at: Vector3, birth: float, count: int, reach: float, tint: Color, seed: float, size := 0.10, lie := 9.0) -> void:
	var first := _scrap.take(count)
	for i in count:
		var roll := func(lane: float) -> float: return fposmod(sin((i + seed) * 91.7 + lane * 37.3) * 43758.5, 1.0)
		var way: Vector2 = Vector2.from_angle(roll.call(1.0) * TAU) * reach * lerpf(0.35, 1.15, roll.call(2.0))
		var speed := Vector3(way.x, reach * lerpf(1.1, 2.3, roll.call(3.0)), way.y)
		var foot: Vector3 = at + Vector3(way.x, 0.0, way.y) * 0.22 + Vector3.UP * roll.call(4.0) * at.y * 0.6
		_scrap.write(first + i, Vector3(birth + roll.call(5.0) * 0.16, lie * lerpf(0.7, 1.0, roll.call(6.0)), roll.call(7.0) * 50.0),
			speed, Vector3(size * lerpf(0.45, 1.5, roll.call(8.0) * roll.call(9.0)), 0, 0), foot,
			tint.lerp(Color("2b2726"), roll.call(10.0) * 0.7), Color(0, 0, 0, 0))
	_ending.append({"pool": _scrap, "first": first, "count": count, "end": birth + lie + 0.5})


func advance(clock: float) -> void:
	for paint in _paints:
		paint.set_shader_parameter("clock", clock)
	for i in range(_ending.size() - 1, -1, -1):
		if clock >= _ending[i].end:
			drop(_ending[i])
			_ending.remove_at(i)
	for pool: Pool in [_murk, _fire, _scrap]:
		pool.flush()


## Puffs and chunks in use, for tests and timings.
func count() -> int:
	return _murk.busy() + _fire.busy() + _scrap.busy()
