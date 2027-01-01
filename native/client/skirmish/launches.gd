extends Node3D
## Strategic missiles between the doors of their Silo and the place they hit. One climbs
## on a column of smoke until it is out of the picture, is gone for some seconds, and
## comes down steeply out of the sky. Its tip is on the ground in the tick in which the
## rules hit, and the explosion is no longer ours: wear/ draws it from that picture on.
##
## A flight is a function of how much of it is left, so a pause holds it, a loaded game
## shows it where it was, and two people looking at it see the same.
const Camera = preload("res://client/input/camera.gd")
const Cinder = preload("res://client/models/cinder.gd")
const Forge = preload("res://client/models/forge.gd")
const Rocketry = preload("res://client/models/rocketry.gd")
const Terrain = preload("res://game/terrain.gd")
const TICK := 1.0 / 60.0
## Seconds in the air, as the rules have it, and how many of them one sees it go up and
## come down.
const WHOLE := 12.0
const CLIMBS := 4.8
const DIVES := 2.6
## Metres a second squared on the way up, and metres a second on the way down.
const PUSH := 1.55
const FALLS := 6.6
## How far it leans: on the way up towards its target, and on the way down away from
## where it came from, in metres for each metre it is high.
const LEANS := 0.011
const SLANT := 0.40
## It stands this high in its Silo before it leaves.
const DECK := 0.12
## Between these heights it fades into the haze. The camera sees nothing above them.
const HAZE := Vector2(12.0, 15.5)
const PUFFS := 0.42


class Missile:
	var id := 0
	var side := ""
	var goal := Vector2.ZERO
	var to := Vector3.ZERO
	var from := Vector3.INF
	# When it hits, and the way it comes from, on the ground.
	var lands := 0.0
	var come := Vector3.ZERO
	var body: MeshInstance3D
	var flame := -1
	var glow := -1
	var trail
	# The height up to which its column has been puffed.
	var puffed := 0.0
	var left_ground := false
	var missing := false
	var tail := Vector3.ZERO
	var nose := Vector3.UP
	# Somebody has met it. It flies on until the darts are there.
	var doomed := INF


## Part of one that was met in the air.
class Piece:
	var node: MeshInstance3D
	var from := Vector3.ZERO
	var speed := Vector3.ZERO
	var turned := Basis.IDENTITY
	var axis := Vector3.UP
	var spin := 0.0
	var since := 0.0
	var trail


## Set by the field.
var fire
var wear
var estate
var _missiles := {}
var _pieces: Array[Piece] = []
var _dice := RandomNumberGenerator.new()


func _init() -> void:
	_dice.seed = 1977


func find(id: int) -> Missile:
	return _missiles.get(id)


func count() -> int:
	return _missiles.size()


## The one that was just met on its way to this place, or null. Batteries that share one
## each ask for it.
func stopped(goal: Vector2) -> Missile:
	for missile: Missile in _missiles.values():
		if missile.goal == goal and missile.missing:
			return missile
	return null


## Where the middle of its body will be when it has so many seconds left.
func ahead(missile: Missile, left: float) -> Vector3:
	return dive(missile, left) + _down(missile) * Rocketry.TALL * 0.5


## `list` is what the player's side knows to be in the air.
func present(list: Array, events: Array, clock: float) -> void:
	if list.is_empty() and _missiles.is_empty() and _pieces.is_empty():
		return
	var here := {}
	var hits := {}
	for event: Dictionary in events:
		if event.type == "impact":
			hits[event.pos] = true
	for record: Dictionary in list:
		here[record.id] = true
		var missile: Missile = _missiles.get(record.id)
		if missile == null:
			missile = _raise(record, clock)
			_missiles[record.id] = missile
		# The field draws one tick behind the rules, and never ahead of them.
		var lands: float = clock + record.left * TICK
		if absf(lands - missile.lands) > 0.05:
			missile.lands = lands
	for id: int in _missiles.keys():
		var missile: Missile = _missiles[id]
		if not here.has(id) and not is_finite(missile.doomed) and not hits.has(missile.goal) and not missile.missing:
			# Somebody has met it, and fire.gd is about to say when.
			missile.missing = true
		elif not here.has(id) and not is_finite(missile.doomed):
			if missile.missing:
				# By somebody the player doesn't see. It goes off all the same.
				_break(missile, clock)
			else:
				_finish(missile, clock)
			_missiles.erase(id)
			continue
		if clock >= missile.doomed:
			_break(missile, clock)
			_missiles.erase(id)
			continue
		_fly(missile, clock)
	_tumble(clock)


func _raise(record: Dictionary, clock: float) -> Missile:
	var missile := Missile.new()
	missile.id = record.id
	missile.side = record.side
	missile.goal = record.to
	missile.to = Camera.ground(record.to)
	missile.lands = clock + record.left * TICK
	var home: Vector2 = record.get("from", Vector2.INF)
	if home.is_finite():
		missile.from = Camera.ground(home, DECK)
		var silo = estate.at(home) if estate else null
		if silo:
			missile.from = silo.node.position + Vector3(0, estate.deck(silo), 0)
	# One that came out of nowhere comes from the far edge of the map, or nobody would
	# need to look for its Silo.
	var origin := missile.from if missile.from.is_finite() else Camera.ground(Vector2(Terrain.WORLD.x * 0.5, -Terrain.WORLD.y))
	missile.come = Vector3(origin.x - missile.to.x, 0, origin.z - missile.to.z).normalized()
	if missile.come == Vector3.ZERO:
		missile.come = Vector3.FORWARD
	var own: bool = record.side == "player"
	missile.body = MeshInstance3D.new()
	missile.body.mesh = Rocketry.strategic(Forge.BLUE if own else Forge.CRIMSON, "vale" if own else "cinder")
	missile.body.visible = false
	add_child(missile.body)
	return missile


## Where its tail is, `gone` seconds after it left.
static func climb(missile: Missile, gone: float) -> Vector3:
	# It hangs for a moment before it gets going.
	var high := 0.5 * PUSH * gone * gone * smoothstep(-0.9, 1.4, gone)
	return missile.from + Vector3.UP * high - missile.come * LEANS * high * high


## Where its tail is, `left` seconds before its tip touches the ground.
static func dive(missile: Missile, left: float) -> Vector3:
	return missile.to - _down(missile) * (Rocketry.TALL + FALLS * left)


static func _down(missile: Missile) -> Vector3:
	return (Vector3.DOWN - missile.come * SLANT).normalized()


func _fly(missile: Missile, clock: float) -> void:
	var left := maxf(0.0, missile.lands - clock)
	var gone := WHOLE - left
	if gone < CLIMBS and missile.from.is_finite():
		_climb(missile, gone, clock)
	elif left < DIVES:
		_dive(missile, left, clock)
	else:
		_rest(missile, clock)


func _place(missile: Missile, tail: Vector3, nose: Vector3) -> void:
	missile.tail = tail
	missile.nose = nose
	var size := 1.0 - smoothstep(HAZE.x, HAZE.y, tail.y)
	missile.body.visible = size > 0.02
	# It turns slowly around itself, and shrinks into the haze above.
	var side := nose.cross(Vector3.FORWARD if absf(nose.z) < 0.9 else Vector3.RIGHT).normalized()
	missile.body.transform = Transform3D(Basis(side, nose, side.cross(nose)).scaled_local(Vector3.ONE * maxf(size, 0.02)), tail)


func _climb(missile: Missile, gone: float, clock: float) -> void:
	var tail := climb(missile, gone)
	var ahead := climb(missile, gone + 0.06) - climb(missile, maxf(0.0, gone - 0.02))
	_place(missile, tail, (ahead + Vector3.UP * 0.02).normalized())
	var size := 1.0 - smoothstep(HAZE.x, HAZE.y, tail.y)
	var ground := Vector3(missile.from.x, 0.02, missile.from.z)
	if not missile.left_ground:
		missile.left_ground = true
		if gone < 0.5:
			# The blast comes back out of the shaft to all sides.
			wear.air.burst("dust", ground, clock, 2.0, _dice.randf() * 60.0, Color("b9b2a4c0"))
			wear.air.burst("ball", ground + Vector3(0, 0.15, 0), clock, 1.1, _dice.randf() * 60.0)
			for i in 6:
				var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + _dice.randf() * 0.5) / 6.0)
				wear.air.burst("flak", ground + out * 0.55 + Vector3(0, 0.12, 0), clock + 0.05 + i * 0.03, 2.2, _dice.randf() * 60.0, Color("d9d4cad8"))
		missile.puffed = tail.y
		missile.trail = fire.wake(tail, 0.0, clock, 0.105, Color("e9e5deee"), 5.5)
	# Thick where it is slow, thinner the faster it gets.
	while missile.puffed < tail.y and missile.puffed < HAZE.x:
		var u: float = missile.puffed / HAZE.x
		var at := tail.lerp(missile.from, clampf((tail.y - missile.puffed) / maxf(tail.y - missile.from.y, 0.01), 0.0, 1.0))
		at += Vector3(_dice.randf_range(-1, 1), 0, _dice.randf_range(-1, 1)) * 0.10
		wear.air.burst("flak", at, clock, lerpf(1.9, 0.9, u) * _dice.randf_range(0.75, 1.2), _dice.randf() * 60.0, Color("e4dfd6d0"), 0.8)
		missile.puffed += PUFFS * (1.0 + u) * _dice.randf_range(0.6, 1.3)
	fire.stretch(missile.trail, tail - missile.nose * 0.10, 0.0, clock, true)
	_burn(missile, size, 1.15, ground, clampf(1.0 - tail.y / 7.0, 0.0, 1.0), 2.6, clock)


func _dive(missile: Missile, left: float, clock: float) -> void:
	var down := _down(missile)
	var tail := dive(missile, left)
	if missile.trail == null:
		missile.trail = fire.wake(tail, 0.0, clock, 0.060, Color("fbe3c4e8"), 2.4)
	_place(missile, tail, down)
	fire.stretch(missile.trail, tail, 0.0, clock, true)
	var ground := Vector3(missile.to.x, 0.02, missile.to.z)
	_burn(missile, 1.0 - smoothstep(HAZE.x, HAZE.y, tail.y), 1.5, ground, 0.85 * (1.0 - smoothstep(0.0, 1.1, left)), 3.0, clock)


## The flame behind it and its light on the ground, each one row that is written anew.
func _burn(missile: Missile, size: float, long: float, ground: Vector3, light: float, wide: float, clock: float) -> void:
	if missile.flame < 0:
		missile.flame = fire.own_line()
		missile.glow = fire.own_line()
	var flicker := 0.9 + 0.1 * sin(clock * 47.0) + 0.06 * sin(clock * 83.0 + 1.0)
	fire.flare(missile.flame, missile.tail + missile.nose * 0.05, -missile.nose * long * size * flicker, 0.17 * size, Color("ffb25a"), clock)
	fire.pool(missile.glow, ground, wide * (0.95 + 0.05 * flicker), Color("ff9a48"), light * flicker, clock)


## Out of sight above the map.
func _rest(missile: Missile, clock: float) -> void:
	missile.body.visible = false
	_quench(missile, clock)


func _quench(missile: Missile, clock: float) -> void:
	if missile.flame >= 0:
		fire.return_line(missile.flame)
		fire.return_line(missile.glow)
		missile.flame = -1
		missile.glow = -1
	if missile.trail:
		fire.cut(missile.trail, clock)
		missile.trail = null


func _finish(missile: Missile, clock: float) -> void:
	_quench(missile, clock)
	missile.body.queue_free()


## Darts reach it at this moment. Until then it goes on as if nothing had happened.
func doom(id: int, when: float) -> void:
	if _missiles.has(id):
		_missiles[id].doomed = when


## It goes off high above the ground, and three burning pieces come down.
func _break(missile: Missile, clock: float) -> void:
	_finish(missile, clock)
	var at := missile.tail + missile.nose * Rocketry.TALL * 0.5
	fire.burst_air(at, clock, 1.5)
	wear.air.burst("flash", at, clock, 3.2, 4.0)
	for i in 5:
		wear.air.burst("flak", at + Vector3(_dice.randf_range(-1, 1), _dice.randf_range(-0.6, 0.6), _dice.randf_range(-1, 1)) * 0.45, clock + 0.05, 2.0,
			_dice.randf() * 60.0, Color("3a3634d0"))
	fire.flash_ground(Vector3(at.x, 0.02, at.z), clock, 5.0)
	var own := missile.side == "player"
	var turned := missile.body.transform.basis.orthonormalized()
	for row: Dictionary in Rocketry.pieces(Forge.BLUE if own else Forge.CRIMSON, "vale" if own else "cinder"):
		var piece := Piece.new()
		piece.node = MeshInstance3D.new()
		piece.node.mesh = row.mesh
		piece.from = missile.tail + turned * row.at.origin
		piece.turned = turned
		piece.since = clock
		piece.speed = missile.nose * FALLS * 0.35 + Vector3(_dice.randf_range(-1, 1), _dice.randf_range(0.2, 1.0), _dice.randf_range(-1, 1)) * 1.5
		piece.axis = Vector3(_dice.randf_range(-1, 1), _dice.randf_range(-1, 1), _dice.randf_range(-1, 1)).normalized()
		piece.spin = _dice.randf_range(3.0, 7.0)
		piece.trail = fire.wake(piece.from, 0.0, clock, 0.055, Color("2c2826e0"), 1.6)
		piece.trail.grave = true
		add_child(piece.node)
		_pieces.append(piece)


## A piece falls in an arc. Where it comes down it breaks for good and does no harm.
func _tumble(clock: float) -> void:
	for i in range(_pieces.size() - 1, -1, -1):
		var piece := _pieces[i]
		var age := clock - piece.since
		var at := piece.from + piece.speed * age + Vector3.DOWN * 4.9 * 0.6 * age * age
		if at.y <= 0.05:
			at.y = 0.05
			fire.stretch(piece.trail, at, 0.0, clock, true)
			fire.cut(piece.trail, clock)
			fire.scatter(at, clock)
			piece.node.queue_free()
			_pieces.remove_at(i)
			continue
		piece.node.transform = Transform3D(Basis(piece.axis, piece.spin * age) * piece.turned, at)
		fire.stretch(piece.trail, at, 0.0, clock, true)
