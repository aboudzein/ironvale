extends Node3D
## Everything that is shot and where it lands, for both sides. Each weapon has a
## look of its own: thin stitches from rifles, a hose of light from the Rotary
## Gun, one heavy bolt and a dust ring from tank guns, smoke ribbons behind
## rockets, a high lob from mortars, branching arcs from Tesla Coils, black puffs
## that hang in the sky from Flak, and missiles that bend after what they hunt.
##
## A round is one row in a shared draw call, written once and moved by the mission
## clock, so a pause freezes it in flight. Smoke, sparks and fireballs come from
## wear's air. Nothing here decides a hit. Marks land where the game says.
##
## The player sees what happens in sight: a muzzle only if the gun is visible, an
## impact only if its target is.
const Aloft = preload("sky.gd")
const Armada = preload("armada.gd")
const Camera = preload("res://client/input/camera.gd")
const Cinder = preload("res://client/models/cinder.gd")
const Detail = preload("res://client/terrain/detail.gd")
const Eyes = preload("eyes.gd")
const Flight = preload("res://game/skirmish/jobs/flight.gd")
const Forge = preload("res://client/models/forge.gd")
const Library = preload("res://client/models/library.gd")
const Missiles = preload("res://game/skirmish/jobs/anti_air.gd")
const Rocketry = preload("res://client/models/rocketry.gd")
const Pool = preload("res://client/world/wear/pool.gd")
const Terrain = preload("res://game/terrain.gd")
const TRACER = preload("tracer.gdshader")
const ROUND = preload("round.gdshader")
const SCAR = preload("scar.gdshader")
const RIPPLE = preload("ripple.gdshader")
enum { STREAK, TRAIL, BOLT, FLARE, GLOW, BEAM, WAKE, FOAM }
## Seconds of a wake that one row covers.
const LINK := 0.1
## A link that is laid ahead reaches this many seconds. Lay the next before it ends.
const REACH := 0.2
const SEGMENTS := 22
## More than this many puffs in the air, and small hits make do with a flash.
const CROWDED := 2600
const CROWDED_LIGHT := 900
const SCARS := 96
const BURN := 16.0
const SLICK := 30.0
## Seconds from release to impact, by the weapon's look, for rounds already in
## flight when a game is loaded. The game says how much is left.
const FLIGHTS := {"missile": 0.32, "barrage": 0.54, "mortar": 0.83, "launcher": 0.30, "bomb": 0.2, "cruise": 1.2}
## Flak goes off this close around its target, or this far behind it, in metres.
const NEAR := 0.30
const LATE := 1.05
## Bombs are seen falling for this long, and land this long after the game has
## counted them.
const DROP := 0.5
const BOMBS := 6
const APART := 32.0
const LANDS := 0.2
## A dart flies this fast, in metres a second, and takes this long at least.
const DARTS := 15.0
const QUICK := 0.16
## The big one is met this long before it would hit.
const LATEST := 0.36
## What a battery calls the rounds it can meet.
const MET := {"bomb": ["bomb"], "rocket": ["missile", "barrage", "cruise"], "shell": ["mortar"]}

## Set by the field.
var wear
var estate
var ranks
var wing
var armada
var domes
var launches
var _game
var _lines := Pool.new()
var _bodies := Pool.new()
var _shells := Pool.new()
var _marks := Pool.new()
var _darts := Pool.new()
var _rounds: Array[Round] = []
var _paints: Array[ShaderMaterial] = []
var _ending: Array = []
var _scar := -1
var _next_scar := 0
var _hunters: Array[Hunter] = []
var _runners: Array[Runner] = []
var _dice := RandomNumberGenerator.new()
var _started := false
var _crowded := CROWDED_LIGHT if Detail.light else CROWDED
# Who last fired at a place, so a shield can brighten on that side.
var _incoming := {}


func setup(game) -> void:
	_game = game
	_dice.seed = 4091
	var grain := Cinder.grain()
	var ground := PlaneMesh.new()
	ground.size = Vector2(2, 2)
	var dome := SphereMesh.new()
	dome.radius = 1.0
	dome.height = 1.0
	dome.is_hemisphere = true
	dome.radial_segments = 40
	dome.rings = 12
	for row: Array in [[_marks, ground, SCAR, 0], [_lines, _ribbon(), TRACER, 3], [_bodies, _rocket(), ROUND, 0], [_shells, dome, RIPPLE, 2], [_darts, _dart(), ROUND, 0]]:
		var paint := ShaderMaterial.new()
		paint.shader = row[2]
		paint.render_priority = row[3]
		paint.set_shader_parameter("grain", grain)
		_paints.append(paint)
		add_child(row[0])
		row[0].setup(row[1], paint)


static func _ribbon() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in SEGMENTS + 1:
		for side in 2:
			tool.set_uv(Vector2(side, float(i) / SEGMENTS))
			tool.add_vertex(Vector3(side, 0, float(i) / SEGMENTS))
	return tool.commit()


## One metre long and one across, so a row can make it a rocket or a shell.
static func _rocket() -> ArrayMesh:
	var forge := Forge.new()
	var nose := Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD)
	forge.lathe(Vector3(-0.5, 0, 0), [Vector2(0.34, 0), Vector2(0.42, 0.10), Vector2(0.42, 0.68), Vector2(0.06, 1.0)],
		[Forge.DARK, Forge.PALE, Color("b5452f")], 8, nose)
	for i in 4:
		var out := Basis(Vector3.RIGHT, i * PI * 0.5).y
		forge.box(Vector3(-0.38, 0, 0) + out * 0.5, Vector3(0.24, 0.62 if absf(out.y) > 0.5 else 0.06, 0.06 if absf(out.y) > 0.5 else 0.62), Forge.DARK)
	return forge.finish()


## The slim missile of an Interceptor Battery, turned to fly along +X like the rocket.
static func _dart() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.append_from(Rocketry.dart(Forge.BLUE), 0, Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT), Vector3.ZERO))
	return tool.commit()


# Rows -------------------------------------------------------------------------

func _line(kind: int, from: Vector3, to: Vector3, birth: float, flight: float, life: float, wide: float, tint: Color,
		lift := 0.0, long := 0.0, strength := 1.0) -> Array:
	var row := _lines.take(1)
	var way := to - from
	_lines.write(row, Vector3(birth, maxf(flight, 0.001), life), Vector3(wide, lift, long), Vector3(kind, _dice.randf(), strength),
		from, tint, Color(way.x, way.y, way.z, 0.0))
	_ending.append([birth + life, _lines, row])
	return _ending[-1]


func _body(from: Vector3, to: Vector3, birth: float, flight: float, girth: float, long: float, lift: float, pool := _bodies) -> Array:
	var row := pool.take(1)
	var way := to - from
	pool.write(row, Vector3(birth, flight, flight), Vector3(girth, lift, long), Vector3.ZERO, from, Color.WHITE, Color(way.x, way.y, way.z, 0.0))
	_ending.append([birth + flight, pool, row])
	return _ending[-1]


# Rounds that can be stopped ---------------------------------------------------

## Something that takes a while to land. A battery can meet it on its way, or a shield can
## hold it, so what it does where it lands waits until it is there.
class Round:
	var what := ""
	var id := 0
	var to := Vector2.ZERO
	var from := Vector3.ZERO
	var way := Vector3.ZERO
	var birth := 0.0
	var flight := 0.1
	var lift := 0.0
	# The rows that draw it, as `_ending` has them, and how its smoke looks.
	var body: Array
	var trail: Array
	var wide := 0.0
	var tint := Color.WHITE
	var hangs := 0.0
	var impact: Callable


	func at(when: float) -> Vector3:
		var u := clampf((when - birth) / flight, 0.0, 1.0)
		return from + way * u + Vector3(0, lift * 4.0 * u * (1.0 - u), 0)


## A round on its arc, with smoke behind it if it has any, and what happens where it lands.
func _send(what: String, id: int, from: Vector3, to: Vector3, goal: Vector2, birth: float, flight: float, lift: float, girth: float, long: float,
		impact: Callable) -> Round:
	var round_ := Round.new()
	round_.what = what
	round_.id = id
	round_.to = goal
	round_.from = from
	round_.way = to - from
	round_.birth = birth
	round_.flight = flight
	round_.lift = lift
	round_.body = _body(from, to, birth, flight, girth, long, lift)
	round_.impact = impact
	_rounds.append(round_)
	return round_


func _smoke(round_: Round, wide: float, hangs: float, tint: Color) -> void:
	round_.wide = wide
	round_.hangs = hangs
	round_.tint = tint
	round_.trail = _line(TRAIL, round_.from, round_.from + round_.way, round_.birth, round_.flight, round_.flight + hangs, wide, tint, round_.lift)


## It ends at this moment, wherever it is then. The first part of an arc is an arc too.
func _stop(round_: Round, when: float) -> Vector3:
	var u := clampf((when - round_.birth) / round_.flight, 0.01, 1.0)
	round_.body[0] = minf(round_.body[0], when)
	if not round_.trail.is_empty():
		var way := round_.way * u + Vector3(0, round_.lift * 4.0 * u * (1.0 - u), 0)
		var flight := round_.flight * u
		_lines.write(round_.trail[2], Vector3(round_.birth, flight, flight + round_.hangs), Vector3(round_.wide, round_.lift * u * u, 0.0),
			Vector3(TRAIL, _dice.randf(), 1.0), round_.from, round_.tint, Color(way.x, way.y, way.z, 0.0))
		round_.trail[0] = when + round_.hangs
	return round_.at(when)


## The rounds of whoever fires at somebody under a shield end at its plates.
func _held(round_: Round, side: String) -> void:
	for dome in domes.over(side):
		for i in 25:
			var when := round_.birth + round_.flight * i / 24.0
			if i > 0 and domes.crossing(dome, round_.at(when - round_.flight / 24.0), round_.at(when)).is_finite():
				var at := _stop(round_, when)
				_rounds.erase(round_)
				_later(when, func() -> void: _spark(at, when))
				return


## What a shield gives back: light, and no smoke or dirt.
func _spark(at: Vector3, when: float) -> void:
	wear.air.burst("flash", at, when, 0.45, _dice.randf() * 60.0, Color("bfeaffff"))
	if wear.air.count() < _crowded:
		wear.air.burst("sparks", at, when, 0.5, _dice.randf() * 60.0, Color("c8f0ffff"), 0.5)


func _later(when: float, what: Callable) -> void:
	var round_ := Round.new()
	round_.birth = when
	round_.flight = 0.0
	round_.impact = what
	_rounds.append(round_)


func _arrive(clock: float) -> void:
	for i in range(_rounds.size() - 1, -1, -1):
		var round_ := _rounds[i]
		if clock >= round_.birth + round_.flight:
			_rounds.remove_at(i)
			if round_.impact.is_valid():
				round_.impact.call()


# Interception -----------------------------------------------------------------

## Slim missiles leave their battery and meet something in the air. The rules have taken
## it out of the game already, so it flies on just until they are there.
func _meet(event: Dictionary, clock: float, darts: int) -> void:
	var from := Camera.ground(event.from, 0.55)
	var battery = estate.find(event.get("by", 0))
	if event.what == "missile":
		var missile = launches.stopped(event.pos)
		if missile == null:
			return
		# As late as they can, or nobody would see it: high above the picture there is nobody.
		var when: float = maxf(clock + QUICK, missile.lands - LATEST)
		var at: Vector3 = launches.ahead(missile, missile.lands - when)
		for i in darts:
			_shoot_dart(from, at + _spread(0.10), clock + i * 0.05, when, battery, i)
		launches.doom(missile.id, when)
		return
	var closest: Round = null
	for round_ in _rounds:
		if round_.what in MET.get(event.what, []) and (closest == null or Terrain.distance(round_.to, event.pos) < Terrain.distance(closest.to, event.pos)):
			closest = round_
	if closest == null:
		return
	var jet = wing.find(closest.id) if closest.what == "bomb" else null
	if jet:
		jet.let = BOMBS
	# One dart is enough for everything that this gun or jet has on its way to that place.
	var first := true
	for round_: Round in _rounds.duplicate():
		if round_ != closest and (round_.id != closest.id or round_.what != closest.what or Terrain.distance(round_.to, closest.to) > 220.0):
			continue
		var lands := round_.birth + round_.flight
		var when := clampf(clock + from.distance_to(round_.at(lands)) / DARTS, minf(clock + QUICK, lands - 0.02), lands - 0.02)
		when = maxf(when, clock)
		var at := _stop(round_, when)
		_rounds.erase(round_)
		if first:
			_shoot_dart(from, at, clock, when, battery, 0)
			_later(when, func() -> void: burst_air(at, when, 0.75))
		else:
			_later(when, func() -> void: burst_air(at, when, 0.34))
		first = false


func _shoot_dart(from: Vector3, to: Vector3, clock: float, when: float, battery, which: int) -> void:
	if battery:
		from = estate.muzzle(battery, to)
	var flight := maxf(0.08, when - clock)
	# Straight up out of the tube first, and then over.
	var lift := clampf(Vector2(to.x - from.x, to.z - from.z).length() * 0.30, 0.15, 1.6)
	_body(from, to, clock, flight, 1.0, 1.0, lift, _darts)
	_line(TRAIL, from, to, clock, flight, flight + 1.1, 0.026, Color("f2f4f5d0"), lift)
	_flash(from, from + Vector3.UP, clock, 0.30, 0.09, Color("ffd9a0"), 0.12)
	if which == 0:
		wear.air.burst("puff", from, clock, 0.9, _dice.randf() * 50.0, Color("dfe1e0a0"), 0.6)
		_line(GLOW, Vector3(from.x, 0.02, from.z), from, clock, 0.1, 0.18, 1.0, Color("ffc070"))


## A row that somebody keeps and writes anew on every frame: a flame behind something that
## flies, or its light on the ground.
func own_line() -> int:
	return _lines.take(1)


func return_line(row: int) -> void:
	_lines.give(row, 1)


func flare(row: int, from: Vector3, way: Vector3, wide: float, tint: Color, clock: float) -> void:
	_lines.write(row, Vector3(clock - 0.02, 1.0, 1.0), Vector3(wide, 0.0, 0.0), Vector3(FLARE, fposmod(clock * 3.1, 1.0), 1.0), from, tint,
		Color(way.x, way.y, way.z, 0.0))


func pool(row: int, at: Vector3, wide: float, tint: Color, strength: float, clock: float) -> void:
	_lines.write(row, Vector3(clock - 0.02, 1.0, 1.0), Vector3(wide, 0.0, 0.0), Vector3(GLOW, 0.0, strength), at, tint, Color(0, 1, 0, 0))


func _burn(at: Vector3, birth: float, size: float, heat: float) -> void:
	_stain(at, birth, size, heat, BURN)


func _stain(at: Vector3, birth: float, size: float, heat: float, lasts: float) -> void:
	if _scar < 0:
		_scar = _marks.take(SCARS)
	_marks.write(_scar + _next_scar, Vector3(birth, lasts, size), Vector3(_dice.randf(), heat, 0), Vector3.ZERO,
		Vector3(at.x, 0.0068 + _next_scar * 0.00001, at.z), Color.WHITE, Color(0, 0, 0, 0))
	_next_scar = (_next_scar + 1) % SCARS


## Smoke or vapour that something leaves behind it while it flies, for as long as it
## does: a chain of rows, each bent to follow the turn. Only the last one is written
## again on each frame.
class Wake:
	var row := 0
	var from := Vector3.ZERO
	var since := 0.0
	var yaw := 0.0
	var wide := 0.0
	var tint := Color.WHITE
	var life := 1.0
	var seed := 0.0
	var link := LINK
	# Black smoke from one that is about to go, with fire where it begins.
	var grave := false
	# Foam lies on the water. How fast it opens to each side, and whether it boils.
	var spread := 0.0
	var boils := false


func wake(from: Vector3, yaw: float, clock: float, wide: float, tint: Color, life: float) -> Wake:
	var trail := Wake.new()
	trail.row = _lines.take(1)
	trail.from = from
	trail.since = clock
	trail.yaw = yaw
	trail.wide = wide
	trail.tint = tint
	trail.life = life
	trail.seed = _dice.randf()
	return trail


## The same for the water behind a ship.
func foam(from: Vector3, yaw: float, clock: float, wide: float, spread: float, boils: bool, life: float) -> Wake:
	var trail := wake(from, yaw, clock, wide, Color("eef6f8"), life)
	trail.spread = spread
	trail.boils = boils
	return trail


## What a ship leaves on the water: oil for half a minute, and planks.
func flotsam(at: Vector3, clock: float, size: float, seed: float) -> void:
	_stain(Vector3(at.x, 0.0, at.z), clock, size, 0.0, SLICK)
	wear.air.throw(at, clock, 7, size * 0.5, Color("7a5c3a"), seed, 0.06, SLICK * 0.7)


## It is at `to` now, heading for `yaw`. `straight` for something that only spins.
func stretch(trail: Wake, to: Vector3, yaw: float, clock: float, straight := false) -> void:
	var age := clock - trail.since
	if age <= 0.0:
		return
	var way := to - trail.from
	var bow := 0.0 if straight else clampf(angle_difference(trail.yaw, yaw), -1.0, 1.0) * way.length() * 0.125
	_lines.write(trail.row, Vector3(trail.since, age, age + trail.life), Vector3(trail.wide, trail.spread, bow), _kind(trail),
		trail.from, trail.tint, Color(way.x, way.y, way.z, 0.0))
	if age >= trail.link:
		_ending.append([clock + trail.life, _lines, trail.row])
		trail.row = _lines.take(1)
		trail.from = to
		trail.since = clock
		trail.yaw = yaw


## The next link starts here. Where it ends is a guess, `ahead` along the turn it is in
## after `reach` seconds, and the next one puts that right. So nothing has to be written
## in between.
func link(trail: Wake, at: Vector3, ahead: Vector3, yaw: float, turn: float, clock: float, reach := REACH) -> void:
	if clock > trail.since:
		trail.link = 0.0
		stretch(trail, at, yaw, clock)
	_lines.write(trail.row, Vector3(clock, reach, reach + trail.life), Vector3(trail.wide, trail.spread, turn * reach * ahead.length() * 0.125),
		_kind(trail), at, trail.tint, Color(ahead.x, ahead.y, ahead.z, 0.0))


static func _kind(trail: Wake) -> Vector3:
	if trail.spread > 0.0:
		return Vector3(FOAM, trail.seed, 2.0 if trail.boils else 1.0)
	return Vector3(WAKE, trail.seed, 2.0 if trail.grave else 1.0)


## Nothing more comes after this. What hangs in the air fades by itself.
func cut(trail: Wake, clock: float) -> void:
	if is_finite(clock):
		_ending.append([clock + trail.life, _lines, trail.row])
	else:
		_lines.give(trail.row, 1)


func _spread(amount: float) -> Vector3:
	return Vector3(_dice.randf_range(-1, 1), _dice.randf_range(-0.4, 0.6), _dice.randf_range(-1, 1)) * amount


# Frames -----------------------------------------------------------------------

func present(events: Array, clock: float) -> void:
	if not _started:
		_started = true
		_resume(clock)
	for event: Dictionary in events:
		match event.type:
			"shot": _shoot(event, clock)
			"shield": _shield(event, clock)
			"intercepted" when event.side == "player":
				# Three darts for the big one, from one battery or from as many as share it.
				var share := events.filter(func(other: Dictionary) -> bool: return other.type == "intercepted" and other.pos == event.pos and other.side == event.side).size()
				_meet(event, clock, ceili(3.0 / share))
			"held" when Eyes.combat(_game, event):
				var dome = domes.find(event.get("dome", 0))
				if dome:
					domes.strike(dome, Camera.ground(_incoming[event.pos], 0.4) if _incoming.has(event.pos) else Camera.ground(event.pos, 6.0), Camera.ground(event.pos, 0.1), clock)
	_incoming.clear()
	_arrive(clock)
	_hunt(clock)
	if Terrain.coastal:
		_run(clock)
	for paint in _paints:
		paint.set_shader_parameter("clock", clock)
	for i in range(_ending.size() - 1, -1, -1):
		if clock >= _ending[i][0]:
			_ending[i][1].give(_ending[i][2], 1)
			_ending[i] = _ending[-1]
			_ending.pop_back()
	for pool: Pool in [_lines, _bodies, _shells, _marks, _darts]:
		pool.flush()


## Rounds in the air when the game was saved carry on from where they were.
func _resume(clock: float) -> void:
	for shot: Dictionary in _game.shots:
		# A Frigate's missile has the same look as a siege gun, which is there at once.
		var kind: String = "cruise" if shot.kind == "siege" else shot.kind
		if not FLIGHTS.has(kind) or not (_game.sees(shot.to) or _game.sees(shot.from)):
			continue
		var whole: float = maxf(FLIGHTS[kind], shot.flight)
		var event := shot.duplicate()
		event.flight = whole
		_shoot(event, clock - (whole - shot.flight), false)


func _shoot(event: Dictionary, clock: float, fresh := true) -> void:
	var near: bool = _game.sees(event.from)
	var far: bool = _game.sees(event.to)
	if not near and not far:
		return
	_incoming[event.to] = event.from
	var target: Dictionary = _game.find(event.get("target", 0))
	var goal := _aimed(target, event.to)
	var from := Camera.ground(event.from, 0.3)
	var gun = estate.shooter(event.id)
	if gun == null:
		gun = ranks.find(event.id)
		if gun and gun.node == null and gun.pose == null:
			gun = null
		if gun and near:
			from = ranks.muzzle(gun, goal)
	elif near:
		from = estate.muzzle(gun, goal)
	if gun == null:
		gun = wing.find(event.id)
		if gun:
			from = wing.muzzle(gun, goal)
		else:
			gun = armada.find(event.id)
			if gun:
				from = armada.muzzle(gun, goal)
	var to := _strike_point(target, from, goal)
	var kind: String = event.kind
	var shooter: String = gun.kind if gun else event.get("structure_kind", "")
	if (kind == "tank" and shooter in ["scout", "siege"]) or shooter == "gunship":
		kind = shooter
	elif shooter == "frigate" and event.get("flight", 0.0) > 0.5:
		kind = "cruise"
	var victim: String = target.get("owner", "rival" if event.get("side", "player") == "player" else "player")
	if FLIGHTS.has(kind) and kind != "launcher":
		_heavy(kind, event, gun, from, to, clock, near, far, target, fresh, victim)
		return
	var shield = domes.between(victim, from, to) if domes else null
	if shield:
		# It ends at the plates. What it does there, `held` tells.
		to = domes.crossing(shield, from, to)
		goal = to
		if far:
			_spark(to, clock + from.distance_to(to) / 22.0)
		far = false
	match kind:
		"rifle": _rifle(gun, goal, from, to, clock, near, far, target)
		"gatling": _hose(from, to, clock, near, far, target, 1.0)
		"scout": _hose(from, to, clock, near, far, target, 1.15)
		"launcher": _rocket_shot(from, to, clock, 0.30, 0.05, 0.10, near, far, target, 0.62, fresh)
		"gunship": _rocket_shot(from, to, clock, clampf(from.distance_to(to) / 11.0, 0.16, 0.34), 0.0, 0.10, near, far, target, 0.66, fresh)
		"flak": _flak(event, from, clock, near, far, target)
		"skyguard": _rail(from, goal, clock, near)
		"torpedo":
			if near:
				splash(from, clock, 0.35)
		"tesla": _arc(event, gun, from, to, clock, near, far)
		"siege": _shell(from, to, clock, near, far, target, 1.7)
		_: _shell(from, to, clock, near, far, target, 1.0)


## Everything that is in the air long enough to be met there.
func _heavy(kind: String, event: Dictionary, gun, from: Vector3, to: Vector3, clock: float, near: bool, far: bool, target: Dictionary, fresh: bool, victim: String) -> void:
	var old := _rounds.size()
	match kind:
		"bomb": _bomb(event, gun, from, clock, far)
		"missile": _rocket_shot(from, to, clock, event.flight, 0.55, 0.15, near, far, target, 0.95, fresh)
		"barrage": _salvo(from, to, event.flight, clock, near, far, target, fresh)
		"mortar": _lob(from, to, event.flight, clock, near, far, fresh)
		"cruise": _rocket_shot(from, to, clock, event.flight, clampf(from.distance_to(to) * 0.24, 0.8, 2.2), 0.20, near, far, target, 1.25, fresh)
	# A bomb under a jet may have been there before.
	for round_: Round in _rounds.slice(old):
		if round_.flight <= 0.0:
			continue
		round_.what = kind
		round_.id = event.id
		round_.to = event.to
		if domes:
			_held(round_, victim)


## Where a target is drawn, which is far above its place on the map for an aircraft.
func _aimed(target: Dictionary, to: Vector2) -> Vector3:
	if target.has("height"):
		var craft = wing.find(target.id)
		return craft.at if craft else Aloft.place(target)
	return Camera.ground(to)


## Rounds land on the side of a target that faces the gun, and low or high by
## what it is, so a hall is not always hit in its middle.
func _strike_point(target: Dictionary, from: Vector3, goal: Vector3) -> Vector3:
	var back := Vector3(from.x - goal.x, 0, from.z - goal.z).normalized()
	if target.is_empty():
		return goal + _spread(0.10) * Vector3(1, 0, 1) + Vector3.UP * 0.05
	if target.has("ready"):
		var reach: float = target.radius / Camera.UNITS
		var aside := back.cross(Vector3.UP) * _dice.randf_range(-0.5, 0.5) * reach
		if target.kind in ["wall", "gate"]:
			return goal + back * 0.10 + aside + Vector3.UP * _dice.randf_range(0.10, 0.26)
		return goal + back * reach * 0.72 + aside + Vector3.UP * _dice.randf_range(0.16, 0.42)
	if target.has("height"):
		return goal + back * 0.08 + _spread(0.08)
	if target.kind in ranks.SQUADS:
		return goal + _spread(0.20) * Vector3(1, 0, 1) + Vector3.UP * _dice.randf_range(0.03, 0.12)
	return goal + back * 0.20 + _spread(0.07) + Vector3.UP * 0.20


static func _hard(target: Dictionary) -> bool:
	return target.has("ready") or target.has("rig") or target.get("armor", "") in ["light", "heavy", "air", "ship"] \
		or target.get("kind", "") in ["tank", "scout", "siege", "vanguard"]


# Small arms -------------------------------------------------------------------

func _rifle(gun, goal: Vector3, from: Vector3, to: Vector3, clock: float, near: bool, far: bool, target: Dictionary) -> void:
	# Three of the squad fire in each burst, never quite together.
	for i in 3:
		var when := clock + i * 0.085 + _dice.randf() * 0.05
		var start := from
		if gun and i > 0 and near:
			gun.volley += 1
			start = (estate if estate.find(gun.id) == gun else ranks).muzzle(gun, goal)
		var end := to + _spread(0.09)
		end.y = maxf(end.y, 0.02)
		var flight := start.distance_to(end) / 17.0
		if near:
			_flash(start, end, when, 0.13, 0.055, Color("ffcf73"), 0.07)
		_line(STREAK, start, end, when, flight, flight + 0.03, 0.0075, Color("ffe3a0"), 0.0, 0.42)
		if far:
			_nick(end, when + flight, target, 0.07)


func _hose(from: Vector3, to: Vector3, clock: float, near: bool, far: bool, target: Dictionary, size: float) -> void:
	for i in 2:
		var when := clock + i * 0.06
		var end := to + _spread(0.07 * size)
		end.y = maxf(end.y, 0.02)
		var flight := from.distance_to(end) / 24.0
		if near:
			_flash(from, end, when, 0.25 * size, 0.085 * size, Color("ffb347"), 0.065)
		_line(STREAK, from, end, when, flight, flight + 0.02, 0.012 * size, Color("ffb84d"), 0.0, 0.55)
		if far:
			_nick(end, when + flight, target, 0.11 * size)
	if near:
		_line(GLOW, Vector3(from.x, 0.02, from.z), from, clock, 0.1, 0.10, 0.55 * size, Color("ff9a3c"))


## A small hit: a spark on armour and concrete, a kick of dirt on the ground.
func _nick(at: Vector3, when: float, target: Dictionary, size: float) -> void:
	var hard := _hard(target)
	var out := Vector3(_dice.randf_range(-0.5, 0.5), 1.0, _dice.randf_range(-0.5, 0.5)) * size * (1.5 if hard else 1.0)
	_line(FLARE, at, at + out, when, 0.05, 0.10 if hard else 0.16, size * (0.45 if hard else 0.6),
		Color("ffd58a") if hard else Color("b79a6a"), 0.0, 0.0, 1.0 if hard else 0.5)
	if not hard and _dice.randf() < 0.5 and wear.air.count() < _crowded:
		wear.air.burst("puff", at, when, size * 3.4, _dice.randf() * 50.0, Color("dfe9eea0") if wet(at) else Color("a8926a8c"), 0.3)


# Guns -------------------------------------------------------------------------

func _flash(from: Vector3, to: Vector3, when: float, long: float, wide: float, tint: Color, life: float) -> void:
	_line(FLARE, from, from + (to - from).normalized() * long, when, life, life, wide, tint)


func _shell(from: Vector3, to: Vector3, clock: float, near: bool, far: bool, target: Dictionary, size: float) -> void:
	var flight := maxf(0.05, from.distance_to(to) / (26.0 / size))
	if near:
		_flash(from, to, clock, 0.44 * size, 0.13 * size, Color("ff9a35"), 0.11)
		_line(GLOW, Vector3(from.x, 0.02, from.z), from, clock, 0.1, 0.16, 0.95 * size, Color("ffa04a"))
		# Smoke leaves the muzzle brake to both sides.
		wear.air.burst("puff", from + (to - from).normalized() * 0.10, clock, 0.62 * size, _dice.randf() * 50.0, Color("b9b3a888"), 0.6)
	_line(STREAK, from, to, clock, flight, flight + 0.03, 0.021 * size, Color("ffc266"), 0.10 * (size - 1.0), 0.75)
	if size > 1.2:
		_line(TRAIL, from, to, clock, flight, flight + 0.34, 0.020 * size, Color("cfc8ba55"), 0.10 * (size - 1.0))
	if far:
		_blast(to, clock + flight, 0.30 + 0.24 * (size - 0.4), target)


## An explosion in proportion to the round. `size` is roughly its radius in metres.
func _blast(at: Vector3, when: float, size: float, target: Dictionary, dirt := true) -> void:
	if target.is_empty() and wet(at):
		splash(at, when, size)
		return
	if target.get("height", 0.0) > 0.0:
		burst_air(at, when, size * 0.8)
		return
	var air = wear.air
	var seed := _dice.randf() * 60.0
	_line(GLOW, Vector3(at.x, 0.02, at.z), at, when, 0.1, 0.24, size * 2.3, Color("ff9a45"), 0.0, 0.0, 0.75)
	air.burst("flash", at, when, size * 1.15, seed)
	if air.count() < _crowded:
		air.burst("sparks", at, when, clampf(size * 1.1, 0.35, 1.2), seed + 1.0, Color.TRANSPARENT, clampf(size, 0.35, 1.0))
		# Shells only flash and spark. A fireball on every hit would hide the fight.
		if size > 0.5:
			air.burst("ball", at, when, size * 0.85, seed + 2.0, Color.TRANSPARENT, clampf(size, 0.45, 1.0))
	if _hard(target) and target.has("ready"):
		air.burst("puff", at, when + 0.02, size * 2.0, seed + 3.0, Color("9a938688"), 0.7)
	elif wet(at):
		# A shell on a hull is a hit. Only a heavy one also throws up the sea.
		if size > 0.6:
			splash(at, when + 0.02, size * 0.6)
	elif dirt and target.is_empty() or at.y < 0.13 or size > 0.6:
		air.burst("puff", Vector3(at.x, 0.05, at.z), when + 0.02, size * 2.6, seed + 4.0, Color("8d7a58a0"))
		_burn(at, when, size * 1.25, 1.0 if size > 0.5 else 0.5)


## Is there open sea at this place?
static func wet(at: Vector3) -> bool:
	return Terrain.coastal and Terrain.water(Vector2(at.x, at.z * Terrain.ASPECT) * Camera.UNITS)


## What falls into the sea throws up a column of water and leaves nothing behind.
func splash(at: Vector3, when: float, size: float) -> void:
	var foot := Vector3(at.x, Armada.WATER + 0.02, at.z)
	wear.air.burst("splash", foot, when, clampf(size * 1.3, 0.4, 1.6), _dice.randf() * 60.0)
	wear.air.burst("drops", foot, when, clampf(size * 1.2, 0.4, 1.5), _dice.randf() * 60.0)
	wear.air.burst("puff", foot, when + 0.05, size * 1.4, _dice.randf() * 60.0, Color("d5e2e860"), 0.5)


## Light on the ground from something that goes off above it.
func flash_ground(at: Vector3, when: float, size: float) -> void:
	_line(GLOW, at, at + Vector3.UP, when, 0.1, 0.45, size, Color("ffb060"))


## Burning scrap that comes down.
func scatter(at: Vector3, when: float) -> void:
	if wet(at):
		splash(at, when, 0.5)
		return
	wear.air.burst("puff", at, when, 1.3, _dice.randf() * 60.0, Color("7c7060a0"))
	wear.air.burst("sparks", at, when, 0.6, _dice.randf() * 60.0)
	wear.air.throw(at, when, 4, 0.4, Color("57534f"), _dice.randf() * 90.0, 0.06, 6.0)
	_burn(at, when, 0.5, 0.6)


## An explosion with no ground under it.
func burst_air(at: Vector3, when: float, size: float) -> void:
	var seed := _dice.randf() * 60.0
	wear.air.burst("flash", at, when, size * 1.5, seed)
	wear.air.burst("sparks", at, when, size * 1.1, seed + 1.0)
	wear.air.burst("ball", at, when, size * 0.85, seed + 2.0, Color.TRANSPARENT, 0.7)


# Rockets and mortars ----------------------------------------------------------

func _rocket_shot(from: Vector3, to: Vector3, clock: float, flight: float, lift: float, long: float, near: bool, far: bool,
		target: Dictionary, size: float, fresh: bool) -> void:
	if near and fresh:
		# The backblast goes the other way.
		_flash(from, to, clock, 0.20 * size, 0.09 * size, Color("ffb050"), 0.10)
		_flash(from, from - (to - from), clock, 0.36 * size, 0.10 * size, Color("ff8a3a"), 0.13)
		wear.air.burst("puff", from - (to - from).normalized() * 0.20, clock, 0.75 * size, _dice.randf() * 50.0, Color("d8d3cb90"), 0.6)
		_line(GLOW, Vector3(from.x, 0.02, from.z), from, clock, 0.1, 0.16, 0.8 * size, Color("ffa04a"))
	var round_ := _send("", 0, from, to, Vector2.ZERO, clock, flight, lift, long * 0.36, long * 1.5,
		_blast.bind(to, clock + flight, 0.52 * size, target) if far else Callable())
	_smoke(round_, 0.034 * size + 0.006, 0.95, Color("dcd6ccb0"))


func _salvo(from: Vector3, to: Vector3, flight: float, clock: float, near: bool, far: bool, target: Dictionary, fresh: bool) -> void:
	# The game sends one event for each rocket, later ones with a longer flight.
	# Hold those back so the rack ripples.
	var hold := clampf(flight - 0.32, 0.0, maxf(0.0, flight - 0.15))
	_rocket_shot(from + _spread(0.10), to + _spread(0.16) * Vector3(1, 0.3, 1), clock + hold, flight - hold, 0.75, 0.13, near, far, target, 0.72, fresh)


## The bombs of a pass, as they leave the jet. The game counts a bomb when the jet is
## above its target and lets it land a moment later. A pass is flown as it began, so
## where each of them goes is known before that, and they can fall for long enough to
## be seen, along the way the jet was going.
func release(craft, run: Dictionary, clock: float) -> void:
	var axis: Vector2 = ((run.to - run.from) * Terrain.GROUND).normalized()
	var along: float = ((craft.spot - run.to) * Terrain.GROUND).dot(axis)
	while craft.let < BOMBS:
		var goes: float = craft.let * APART - Flight.RELEASE
		if along < goes + craft.speed * Camera.UNITS * (LANDS - DROP):
			return
		if craft.let >= run.dropped:
			var goal := (run.to + axis * goes / Terrain.GROUND).clamp(Vector2.ZERO, Terrain.WORLD) as Vector2
			if craft.seen or _game.sees(goal):
				var bomb := _drop(wing.point(craft, "arms", craft.let), goal, clock, DROP)
				bomb.id = craft.id
				if domes:
					_held(bomb, "rival" if craft.own else "player")
		craft.let += 1


func _drop(from: Vector3, goal: Vector2, clock: float, flight: float) -> Round:
	return _send("bomb", 0, from, Camera.ground(goal), goal, clock, flight, maxf(from.y, 1.0) * 0.25, 0.060, 0.15, Callable())


## What it hits stands on the ground or is a roof.
func _bomb(event: Dictionary, craft, from: Vector3, clock: float, far: bool) -> void:
	var bomb: Round = null
	for round_ in _rounds:
		if round_.what == "bomb" and round_.id == event.id and not round_.impact.is_valid() and Terrain.distance(round_.to, event.to) < APART * 0.6:
			bomb = round_
	if bomb == null:
		if domes and domes.covers("rival" if event.get("side", "player") == "player" else "player", event.to):
			return
		# Nobody saw it leave the jet.
		bomb = _drop(from, event.to, clock, event.flight)
		if craft and craft.let > 0:
			bomb.body[0] = clock
	if far:
		bomb.impact = _bombed.bind(event.to, bomb.birth + bomb.flight)


func _bombed(goal: Vector2, when: float) -> void:
	var to := Camera.ground(goal)
	var roof := {}
	for building in estate.actors():
		if Terrain.distance(building.record.pos, goal) < building.record.radius * 0.85:
			roof = building.record
			if not building.fort:
				to.y = Library.height(building.kind, maxi(building.level, 1)) * 0.55
	_blast(to + Vector3(0, 0.05, 0), when, 0.88, roof)
	if roof.is_empty() and not wet(to):
		wear.air.throw(to, when, 6, 0.75, Color("57493a"), _dice.randf() * 90.0, 0.055, 4.0)


# Against aircraft -------------------------------------------------------------

## A missile on its way, and the smoke behind it.
class Hunter:
	var shot: Dictionary
	var from := Vector3.ZERO
	var over := Vector3.ZERO
	var at := Vector3.ZERO
	var goal := Vector3.ZERO
	var since := 0.0
	var body := 0
	var trail: Wake


## Two thin tracers up, and a dark puff that stays where it went off. Jets are often
## gone by then: those go off behind them.
func _flak(event: Dictionary, from: Vector3, clock: float, near: bool, far: bool, target: Dictionary) -> void:
	var craft = wing.find(event.get("target", 0))
	var to := Camera.ground(event.to, Aloft.lift({"kind": target.get("kind", ""), "height": event.get("height", 1.0)}))
	var flight := clampf(from.distance_to(to) / 30.0, 0.05, 0.22)
	if craft:
		var ahead := Basis(Vector3.UP, craft.yaw).x
		to = craft.at + ahead * (-LATE if event.get("wide", false) else craft.speed * flight)
	for i in 2:
		var spot := to + _spread(NEAR) + Vector3(0, _dice.randf_range(-0.12, 0.12), 0)
		var when := clock + i * 0.05
		if near:
			_flash(from, spot, when, 0.24, 0.075, Color("ffb347"), 0.07)
			_line(STREAK, from, spot, when, flight, flight + 0.02, 0.010, Color("ffd08a"), 0.0, 0.5)
		if far:
			wear.air.burst("flash", spot, when + flight, 0.34, _dice.randf() * 60.0)
			wear.air.burst("flak", spot, when + flight, _dice.randf_range(0.8, 1.15), _dice.randf() * 60.0)
	if near:
		_line(GLOW, Vector3(from.x, 0.02, from.z), from, clock, 0.1, 0.12, 0.6, Color("ffa04a"))


## A torpedo under water. All that shows is the line of bubbles behind it.
class Runner:
	var shot: Dictionary
	var at := Vector3.ZERO
	var yaw := 0.0
	var trail: Wake
	var due := 0.0


## Every torpedo that runs through water the player can see, in the game's order, like
## the missiles above.
func _run(clock: float) -> void:
	var next := 0
	for shot: Dictionary in _game.shots:
		if shot.kind != "torpedo":
			continue
		while next < _runners.size() and not is_same(_runners[next].shot, shot):
			# An earlier torpedo can enter sight without ending this one.
			if _game.shots.has(_runners[next].shot):
				break
			_reach(_runners[next], clock)
			_runners.remove_at(next)
		var tracked := next < _runners.size() and is_same(_runners[next].shot, shot)
		if not _game.sees(shot.pos):
			if tracked:
				cut(_runners[next].trail, clock)
				_runners.remove_at(next)
			continue
		var at := Camera.ground(shot.pos, Armada.WATER + 0.01)
		if not tracked:
			var fresh := Runner.new()
			fresh.shot = shot
			fresh.at = at
			fresh.yaw = -((shot.to - shot.pos) * Terrain.GROUND as Vector2).angle()
			fresh.trail = foam(at, fresh.yaw, clock, 0.035, 0.035, true, 1.9)
			fresh.trail.tint = Color("f4fbfd88")
			_runners.insert(next, fresh)
		var runner := _runners[next]
		if at.distance_to(runner.at) > 0.001:
			runner.yaw = -Vector2(at.x - runner.at.x, at.z - runner.at.z).angle()
			runner.at = at
		stretch(runner.trail, at, runner.yaw, clock)
		next += 1
	while next < _runners.size():
		_reach(_runners.pop_back(), clock)


## It has hit, or it has run out and nothing is there.
func _reach(runner: Runner, clock: float) -> void:
	cut(runner.trail, clock)
	var target: Dictionary = _game.find(runner.shot.target)
	if runner.shot.get("tracking", false) and runner.shot.flight < 0.05:
		var at := runner.at
		var ship = armada.find(runner.shot.target)
		if ship:
			at = ship.at
		splash(at, clock, 1.3)
		wear.air.burst("flash", at + Vector3(0, 0.12, 0), clock, 0.8, _dice.randf() * 60.0)
		_line(GLOW, Vector3(at.x, 0.02, at.z), at, clock, 0.1, 0.22, 1.6, Color("ffb46a"))
	elif target.is_empty() or not runner.shot.get("tracking", false):
		wear.air.burst("puff", runner.at, clock, 0.6, _dice.randf() * 60.0, Color("e6f0f390"), 0.5)


func _rail(from: Vector3, goal: Vector3, clock: float, near: bool) -> void:
	if not near:
		return
	var up := Vector3(goal.x - from.x, 0, goal.z - from.z).normalized() * 0.5 + Vector3.UP
	_flash(from, from + up, clock, 0.24, 0.09, Color("ffb050"), 0.10)
	wear.air.burst("puff", from - up * 0.3, clock, 1.0, _dice.randf() * 50.0, Color("d8d3cb90"), 0.7)
	_line(GLOW, Vector3(from.x, 0.02, from.z), from, clock, 0.1, 0.18, 0.9, Color("ffa04a"))


func _visible_missile(shot: Dictionary) -> bool:
	return _game.sees(shot.from) or _game.sees(shot.to)


## Every missile the game has on its way, in the game's order. New ones are at the end
## of its list, and one that is missing has hit or lost its prey.
func _hunt(clock: float) -> void:
	var next := 0
	for shot: Dictionary in _game.shots:
		if not shot.has("homing") or not _visible_missile(shot):
			continue
		while next < _hunters.size() and not is_same(_hunters[next].shot, shot):
			# An earlier missile may just have come into sight.
			if _visible_missile(_hunters[next].shot) and _game.shots.has(_hunters[next].shot):
				break
			_expire(_hunters[next], clock)
			_hunters.remove_at(next)
		if next == _hunters.size() or not is_same(_hunters[next].shot, shot):
			_hunters.insert(next, _hunter(shot, clock))
		_steer(_hunters[next], clock)
		next += 1
	while next < _hunters.size():
		_expire(_hunters.pop_back(), clock)


func _hunter(shot: Dictionary, clock: float) -> Hunter:
	var hunter := Hunter.new()
	var gun = estate.find(shot.id)
	hunter.shot = shot
	hunter.goal = _aimed(_game.find(shot.homing), shot.to)
	hunter.from = estate.muzzle(gun, hunter.goal) if gun else Camera.ground(shot.from, 0.5)
	hunter.at = hunter.from
	hunter.over = hunter.from + Vector3(0, 1.3, 0) + (hunter.goal - hunter.from) * Vector3(0.22, 0.0, 0.22)
	# One that was saved on its way has come some of it already.
	hunter.since = clock - Terrain.distance(shot.from, shot.pos) / Missiles.SPEED
	hunter.body = _bodies.take(1)
	hunter.trail = wake(hunter.from, 0.0, clock, 0.030, Color("dfe0deb8"), 1.15)
	# It bends upwards too, which takes shorter links.
	hunter.trail.link = LINK * 0.4
	return hunter


## It climbs off its rail and bends after its prey, wherever that goes meanwhile.
func _steer(hunter: Hunter, clock: float) -> void:
	var prey = wing.find(hunter.shot.homing)
	if prey:
		hunter.goal = prey.at
	var gone: float = clock - hunter.since
	var u: float = clampf(gone / maxf(gone + hunter.shot.flight, 0.001), 0.0, 1.0)
	hunter.at = hunter.from.lerp(hunter.over, u).lerp(hunter.over.lerp(hunter.goal, u), u)
	var way := (hunter.over.lerp(hunter.goal, u) - hunter.from.lerp(hunter.over, u)).normalized() * 0.2
	# A row of its own, held halfway along a short path that is laid anew each frame.
	_bodies.write(hunter.body, Vector3(clock - 0.5, 1.0, 1.0), Vector3(0.045, 0.0, 0.17), Vector3.ZERO, hunter.at - way * 0.5, Color.WHITE,
		Color(way.x, way.y, way.z, 0.0))
	stretch(hunter.trail, hunter.at - way * 0.4, 0.0, clock, true)


## It has hit, or what it was after has landed or fallen and it goes off by itself.
func _expire(hunter: Hunter, clock: float) -> void:
	var hit: bool = hunter.at.distance_to(hunter.goal) < 1.0
	var at := hunter.goal if hit else hunter.at
	if _game.sees(Vector2(at.x, at.z * Terrain.ASPECT) * Camera.UNITS):
		burst_air(at, clock, 0.55 if hit else 0.3)
	stretch(hunter.trail, at, 0.0, clock, true)
	cut(hunter.trail, clock)
	_bodies.give(hunter.body, 1)


func _lob(from: Vector3, to: Vector3, flight: float, clock: float, near: bool, far: bool, fresh: bool) -> void:
	var goal := Vector3(to.x, 0.05, to.z)
	var lift := clampf(from.distance_to(goal) * 0.42, 1.1, 3.0)
	if near and fresh:
		_flash(from, from + Vector3(0, 1, 0) + (goal - from).normalized() * 0.6, clock, 0.52, 0.17, Color("ff9a35"), 0.13)
		_line(GLOW, Vector3(from.x, 0.02, from.z), from, clock, 0.1, 0.2, 1.5, Color("ffa04a"))
		wear.air.burst("puff", from, clock, 1.25, _dice.randf() * 50.0, Color("b9b3a8a0"))
	var round_ := _send("", 0, from, goal, Vector2.ZERO, clock, flight, lift, 0.085, 0.19, _crater.bind(goal, clock + flight) if far else Callable())
	_smoke(round_, 0.018, 0.45, Color("c9c2b65c"))


func _crater(goal: Vector3, when: float) -> void:
	_blast(goal, when, 0.95, {})
	if not wet(goal):
		wear.air.throw(goal, when, 7, 0.55, Color("5d4f3a"), _dice.randf() * 90.0, 0.055, 2.5)


# Electricity ------------------------------------------------------------------

func _arc(event: Dictionary, gun, from: Vector3, to: Vector3, clock: float, near: bool, far: bool) -> void:
	# A chain jumps from the last target, not from the tower.
	var chained: bool = gun != null and Terrain.distance(event.from, gun.record.pos) > 5.0
	var blue := Color("5ad0ff")
	if chained:
		from = Camera.ground(event.from, 0.22)
	to.y = maxf(to.y, 0.14)
	for i in 1 if chained else 2:
		_line(BOLT, from, to + _spread(0.06), clock + i * 0.05, 0.1, 0.24, 0.050 if i == 0 else 0.030, blue)
	if near and not chained:
		wear.air.burst("flash", from, clock, 0.62, 3.0, Color("9fe6ffff"))
		_line(GLOW, Vector3(from.x, 0.02, from.z), from, clock, 0.1, 0.24, 1.6, blue)
	if far:
		wear.air.burst("flash", to, clock, 0.50, 5.0, Color("9fe6ffff"))
		wear.air.burst("sparks", to, clock, 0.5, _dice.randf() * 50.0, Color("b8f0ffff"), 0.6)
		_line(GLOW, Vector3(to.x, 0.02, to.z), to, clock, 0.1, 0.28, 1.0, blue)


# Shields ----------------------------------------------------------------------

func _shield(event: Dictionary, clock: float) -> void:
	if not _game.sees(event.pos):
		return
	var at := Camera.ground(event.pos)
	var size := 0.95
	for actor in estate.actors():
		if actor.record.pos == event.pos:
			size = actor.record.radius / Camera.UNITS * 1.18
			break
	# Show the side the round came from, if this frame says so.
	var way := Vector3(0.5, 0.6, 0.6).normalized()
	if _incoming.has(event.pos):
		way = (Camera.ground(_incoming[event.pos], 0.5) - at).normalized()
	var row := _shells.take(1)
	_shells.write(row, Vector3(clock, 0.75, size), way, Vector3.ZERO, at, Color.WHITE, Color(0, 0, 0, 0))
	_ending.append([clock + 0.75, _shells, row])
	var source: Vector2 = event.get("from", event.pos)
	if source != event.pos:
		var emitter := Camera.ground(source, 0.9)
		_line(BEAM, emitter, at + (emitter - at).normalized() * size * 0.9, clock, 0.1, 0.42, 0.030, Color("57c8ff"), 0.25)


## One row of one kind, for rehearsal.gd.
func sample(what: String) -> void:
	match what:
		"tracers": _line(TRAIL, Vector3.ZERO, Vector3.ONE, 0.0, 1.0, 2.0, 0.1, Color.WHITE)
		"rounds": _body(Vector3.ZERO, Vector3.ONE, 0.0, 1.0, 0.1, 0.2, 0.0)
		"scars": _burn(Vector3.ZERO, 0.0, 0.5, 1.0)
		"shield": _shells.write(_shells.take(1), Vector3(0.0, 0.75, 1.0), Vector3.UP, Vector3.ZERO, Vector3.ZERO, Color.WHITE, Color(0, 0, 0, 0))
	for paint in _paints:
		paint.set_shader_parameter("clock", 0.3)
	for pool: Pool in [_lines, _bodies, _shells, _marks, _darts]:
		pool.flush()


## Rows in use, for tests and timings.
func count() -> int:
	return _lines.busy() + _bodies.busy() + _shells.busy() + _darts.busy()
