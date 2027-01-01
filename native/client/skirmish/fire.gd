extends Node3D
## Everything that is shot and where it lands, for both sides. Each weapon has a
## look of its own: thin stitches from rifles, a hose of light from the Rotary
## Gun, one heavy bolt and a dust ring from tank guns, smoke ribbons behind
## rockets, a high lob from mortars, branching arcs from Tesla Coils.
##
## A round is one row in a shared draw call, written once and moved by the mission
## clock, so a pause freezes it in flight. Smoke, sparks and fireballs come from
## wear's air. Nothing here decides a hit. Marks land where the game says.
##
## The player sees what happens in sight: a muzzle only if the gun is visible, an
## impact only if its target is.
const Camera = preload("res://client/input/camera.gd")
const Cinder = preload("res://client/models/cinder.gd")
const Detail = preload("res://client/terrain/detail.gd")
const Forge = preload("res://client/models/forge.gd")
const Jet = preload("jet.gd")
const Pool = preload("res://client/world/wear/pool.gd")
const Terrain = preload("res://game/terrain.gd")
const TRACER = preload("tracer.gdshader")
const ROUND = preload("round.gdshader")
const SCAR = preload("scar.gdshader")
const RIPPLE = preload("ripple.gdshader")
enum { STREAK, TRAIL, BOLT, FLARE, GLOW, BEAM }
const SEGMENTS := 22
## More than this many puffs in the air, and small hits make do with a flash.
const CROWDED := 2600
const CROWDED_LIGHT := 900
const SCARS := 96
const BURN := 16.0
## Seconds from release to impact, by the weapon's look, for rounds already in
## flight when a game is loaded. The game says how much is left.
const FLIGHTS := {"missile": 0.32, "barrage": 0.54, "mortar": 0.83, "launcher": 0.30}
## Jets cross the field this fast, in metres a second, and this far up.
const PASS := 30.0
const ALTITUDE := 3.1
const BOMBS := 9

## Set by the field.
var wear
var estate
var ranks
var _game
var _lines := Pool.new()
var _bodies := Pool.new()
var _shells := Pool.new()
var _marks := Pool.new()
var _paints: Array[ShaderMaterial] = []
var _ending: Array = []
var _scar := -1
var _next_scar := 0
var _jets: Array[Dictionary] = []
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
	for row: Array in [[_marks, ground, SCAR, 0], [_lines, _ribbon(), TRACER, 3], [_bodies, _rocket(), ROUND, 0], [_shells, dome, RIPPLE, 2]]:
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


# Rows -------------------------------------------------------------------------

func _line(kind: int, from: Vector3, to: Vector3, birth: float, flight: float, life: float, wide: float, tint: Color,
		lift := 0.0, long := 0.0, strength := 1.0) -> void:
	var row := _lines.take(1)
	var way := to - from
	_lines.write(row, Vector3(birth, maxf(flight, 0.001), life), Vector3(wide, lift, long), Vector3(kind, _dice.randf(), strength),
		from, tint, Color(way.x, way.y, way.z, 0.0))
	_ending.append([birth + life, _lines, row])


func _body(from: Vector3, to: Vector3, birth: float, flight: float, girth: float, long: float, lift: float) -> void:
	var row := _bodies.take(1)
	var way := to - from
	_bodies.write(row, Vector3(birth, flight, flight), Vector3(girth, lift, long), Vector3.ZERO, from, Color.WHITE, Color(way.x, way.y, way.z, 0.0))
	_ending.append([birth + flight, _bodies, row])


func _burn(at: Vector3, birth: float, size: float, heat: float) -> void:
	if _scar < 0:
		_scar = _marks.take(SCARS)
	_marks.write(_scar + _next_scar, Vector3(birth, BURN, size), Vector3(_dice.randf(), heat, 0), Vector3.ZERO,
		Vector3(at.x, 0.0068 + _next_scar * 0.00001, at.z), Color.WHITE, Color(0, 0, 0, 0))
	_next_scar = (_next_scar + 1) % SCARS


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
			"strike": _strike(event, clock)
	_incoming.clear()
	for paint in _paints:
		paint.set_shader_parameter("clock", clock)
	for i in range(_ending.size() - 1, -1, -1):
		if clock >= _ending[i][0]:
			_ending[i][1].give(_ending[i][2], 1)
			_ending[i] = _ending[-1]
			_ending.pop_back()
	for pool: Pool in [_lines, _bodies, _shells, _marks]:
		pool.flush()
	_fly(clock)


## Rounds in the air when the game was saved carry on from where they were.
func _resume(clock: float) -> void:
	for shot: Dictionary in _game.shots:
		if not FLIGHTS.has(shot.kind) or not (_game.sees(shot.to) or _game.sees(shot.from)):
			continue
		var whole: float = maxf(FLIGHTS[shot.kind], shot.flight)
		var event := shot.duplicate()
		event.flight = whole
		_shoot(event, clock - (whole - shot.flight), false)


func _shoot(event: Dictionary, clock: float, fresh := true) -> void:
	var near: bool = _game.sees(event.from)
	var far: bool = _game.sees(event.to)
	if not near and not far:
		return
	_incoming[event.to] = event.from
	var goal := Camera.ground(event.to)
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
	var target: Dictionary = _game.find(event.get("target", 0))
	var to := _strike_point(target, from, goal)
	var kind: String = event.kind
	var shooter: String = gun.kind if gun else event.get("structure_kind", "")
	if kind == "tank" and shooter in ["scout", "siege"]:
		kind = shooter
	match kind:
		"rifle": _rifle(gun, goal, from, to, clock, near, far, target)
		"gatling": _hose(from, to, clock, near, far, target, 1.0)
		"scout": _hose(from, to, clock, near, far, target, 1.15)
		"launcher": _rocket_shot(from, to, clock, 0.30, 0.05, 0.10, near, far, target, 0.62, fresh)
		"missile": _rocket_shot(from, to, clock, event.flight, 0.55, 0.15, near, far, target, 0.95, fresh)
		"barrage": _salvo(from, to, event.flight, clock, near, far, target, fresh)
		"mortar": _lob(from, to, event.flight, clock, near, far, fresh)
		"tesla": _arc(event, gun, from, to, clock, near, far)
		"siege": _shell(from, to, clock, near, far, target, 1.7)
		_: _shell(from, to, clock, near, far, target, 1.0)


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
	if target.kind in ranks.SQUADS:
		return goal + _spread(0.20) * Vector3(1, 0, 1) + Vector3.UP * _dice.randf_range(0.03, 0.12)
	return goal + back * 0.20 + _spread(0.07) + Vector3.UP * 0.20


static func _hard(target: Dictionary) -> bool:
	return target.has("ready") or target.get("home", 0) != 0 or target.get("armor", "") in ["light", "heavy"] \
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
		wear.air.burst("puff", at, when, size * 3.4, _dice.randf() * 50.0, Color("a8926a8c"), 0.3)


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
	elif dirt and target.is_empty() or at.y < 0.13 or size > 0.6:
		air.burst("puff", Vector3(at.x, 0.05, at.z), when + 0.02, size * 2.6, seed + 4.0, Color("8d7a58a0"))
		_burn(at, when, size * 1.25, 1.0 if size > 0.5 else 0.5)


# Rockets and mortars ----------------------------------------------------------

func _rocket_shot(from: Vector3, to: Vector3, clock: float, flight: float, lift: float, long: float, near: bool, far: bool,
		target: Dictionary, size: float, fresh: bool) -> void:
	if near and fresh:
		# The backblast goes the other way.
		_flash(from, to, clock, 0.20 * size, 0.09 * size, Color("ffb050"), 0.10)
		_flash(from, from - (to - from), clock, 0.36 * size, 0.10 * size, Color("ff8a3a"), 0.13)
		wear.air.burst("puff", from - (to - from).normalized() * 0.20, clock, 0.75 * size, _dice.randf() * 50.0, Color("d8d3cb90"), 0.6)
		_line(GLOW, Vector3(from.x, 0.02, from.z), from, clock, 0.1, 0.16, 0.8 * size, Color("ffa04a"))
	_line(TRAIL, from, to, clock, flight, flight + 0.95, 0.034 * size + 0.006, Color("dcd6ccb0"), lift)
	_body(from, to, clock, flight, long * 0.36, long * 1.5, lift)
	if far:
		_blast(to, clock + flight, 0.52 * size, target)


func _salvo(from: Vector3, to: Vector3, flight: float, clock: float, near: bool, far: bool, target: Dictionary, fresh: bool) -> void:
	# The game sends one event for each rocket, later ones with a longer flight.
	# Hold those back so the rack ripples.
	var hold := clampf(flight - 0.32, 0.0, maxf(0.0, flight - 0.15))
	_rocket_shot(from + _spread(0.10), to + _spread(0.16) * Vector3(1, 0.3, 1), clock + hold, flight - hold, 0.75, 0.13, near, far, target, 0.72, fresh)


func _lob(from: Vector3, to: Vector3, flight: float, clock: float, near: bool, far: bool, fresh: bool) -> void:
	var goal := Vector3(to.x, 0.05, to.z)
	var lift := clampf(from.distance_to(goal) * 0.42, 1.1, 3.0)
	if near and fresh:
		_flash(from, from + Vector3(0, 1, 0) + (goal - from).normalized() * 0.6, clock, 0.52, 0.17, Color("ff9a35"), 0.13)
		_line(GLOW, Vector3(from.x, 0.02, from.z), from, clock, 0.1, 0.2, 1.5, Color("ffa04a"))
		wear.air.burst("puff", from, clock, 1.25, _dice.randf() * 50.0, Color("b9b3a8a0"))
	_body(from, goal, clock, flight, 0.085, 0.19, lift)
	_line(TRAIL, from, goal, clock, flight, flight + 0.45, 0.018, Color("c9c2b65c"), lift)
	if far:
		_blast(goal, clock + flight, 0.95, {})
		wear.air.throw(goal, clock + flight, 7, 0.55, Color("5d4f3a"), _dice.randf() * 90.0, 0.055, 2.5)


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


# Airstrike --------------------------------------------------------------------

## Two jets cross along the line from the caller's headquarters and the bombs
## walk through the circle behind them.
func _strike(event: Dictionary, clock: float) -> void:
	if not _game.sees(event.pos):
		return
	var at := Camera.ground(event.pos)
	var side = _game.player if event.get("side", "player") == "player" else _game.rival
	var home: Dictionary = _game.find(side.hq)
	var way := Vector3(1, 0, -0.45)
	if not home.is_empty() and home.pos != event.pos:
		way = at - Camera.ground(home.pos)
	way = Vector3(way.x, 0, way.z).normalized()
	var across := way.cross(Vector3.UP)
	for i in 2:
		var jet := Jet.create()
		add_child(jet)
		jet.scale = Vector3.ONE * 1.25
		jet.visible = false
		_jets.append({"node": jet, "over": clock + 0.22 + i * 0.16, "at": at + across * (i * 2 - 1) * 0.72, "way": way})
	var reach := 1.45
	for i in BOMBS:
		var along := (float(i) / (BOMBS - 1) * 2.0 - 1.0) * reach
		var spot := at + way * along + across * (0.62 * (1 if i % 2 else -1) + _dice.randf_range(-0.2, 0.2))
		var when := clock + 0.24 + i * 0.055
		_body(spot + Vector3(0, ALTITUDE, 0) - way * 1.2, spot, when - 0.22, 0.22, 0.07, 0.17, 0.0)
		_blast(spot + Vector3(0, 0.05, 0), when, 0.92 if i % 3 else 1.15, {})
	wear.air.throw(at, clock + 0.35, 16, 1.3, Color("57493a"), 5.0, 0.07, 3.0)


func _fly(clock: float) -> void:
	for i in range(_jets.size() - 1, -1, -1):
		var jet := _jets[i]
		var t: float = clock - jet.over
		if t > 1.1:
			jet.node.free()
			_jets.remove_at(i)
			continue
		jet.node.visible = t > -0.6
		# They pull up and bank away once the bombs are gone.
		var climb := maxf(0.0, t - 0.1)
		jet.node.position = jet.at + jet.way * PASS * t + Vector3.UP * (ALTITUDE + climb * climb * 3.2)
		var ahead: Vector3 = (jet.way * PASS + Vector3.UP * climb * 6.4).normalized()
		var side: Vector3 = ahead.cross(Vector3.UP).normalized()
		jet.node.basis = (Basis(ahead, side.cross(ahead), side) * Basis(Vector3.RIGHT, smoothstep(0.0, 0.9, t) * 0.7)).scaled_local(Vector3.ONE * 1.25)


## Rows in use, for tests and timings.
func count() -> int:
	return _lines.busy() + _bodies.busy() + _shells.busy()
