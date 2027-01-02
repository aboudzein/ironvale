extends Node3D
## Every ship the player may know of, of both sides: at the quay, on its way, firing,
## under water and going down. ranks.gd keeps what drives and wing.gd what flies. Like
## both, ships have no nodes of their own. They are rows in shared draw calls.
##
## The simulation gives a place and a course. ships.gd knows how each kind rolls, leans
## and sinks. Here are the steps between two ticks and a hull that turns slower than
## its route does.
##
## **A submarine that nobody has found must not show.** It is in game.units, and its
## place may well be in sight. So game.shows() is asked about every ship on every tick,
## and about one that doesn't show nothing else is read, drawn or kept. What the player
## saw dive goes down where it was last seen, and not where it is.
##
## The game forgets a ship on the tick it is lost. How it goes down belongs to the
## picture alone.
const Bores = preload("bores.gd")
const Camera = preload("res://client/input/camera.gd")
const Eyes = preload("eyes.gd")
const Forge = preload("res://client/models/forge.gd")
const Herd = preload("herd.gd")
const Ships = preload("res://client/models/ships.gd")
const Terrain = preload("res://game/terrain.gd")
## The surface of every water, in metres.
const WATER := -0.085
## The quickest a hull is drawn turning, in radians a second. A long one takes longer.
const SWING := {"boat": 2.6, "lander": 1.5, "submarine": 1.3, "frigate": 1.1}
## Seconds from the surface to the bottom, and for a submarine to go under.
const FOUNDERS := {"boat": 4.0, "lander": 5.0, "submarine": 4.5, "frigate": 7.0}
const DIVES := 1.4
const HURT := Ships.HURT
const SINKING := Ships.SINKING
## Seconds to let a ramp down, and how long it stays down after somebody used it.
const RAMPS := 0.8
const IDLES := 2.5
## Seconds to raise the tubes, and how long they stay up after a shot.
const RAISES := 1.1
const READY := 9.0
## Swell begins this far from the shore and is full here, in map units.
const HARBOR := 130.0
const OPEN := 420.0
const ACROSS := 1.0 / Camera.UNITS
const DOWN := 1.0 / (Camera.UNITS * Terrain.ASPECT)
## No ship gets this far in a tick, in map units and squared.
const LEAP := 80.0 * 80.0
## One that just sails is looked at closely on one frame in so many.
const SELDOM := 4
## The swell and the guns are worked out on one frame in so many, and on every one for a
## moment after a shot. In between a ship only moves on, and keeps its trim.
const TRIMS := 3
## Foam: seconds between two links of it, and how far each is laid ahead. Slower than
## this, in metres a second, a hull leaves nothing on the water.
const LINKS := 0.3
const REACH := 0.5
const CREEPS := 0.18
## Half the width of each hull at the stern, in metres.
const HIPS := {"boat": 0.07, "lander": 0.15, "submarine": 0.04, "frigate": 0.09}


class Vessel:
	var id := 0
	var unit: Dictionary
	var kind := ""
	var swing := 1.5
	var own := true
	var style := ""
	var stall: Herd.Stall
	# Its last two ticks, and where it is drawn on the map and in metres.
	var before := Vector2.ZERO
	var after := Vector2.ZERO
	var spot := Vector2.ZERO
	var at := Vector3.ZERO
	var yaw := 0.0
	# Where it is turning to, how it lies in the water, and since when nobody looked.
	var angle := 0.0
	var heading := 0.0
	var trim := Transform3D.IDENTITY
	var waited := 0.0
	# Metres and radians a second, both smoothed.
	var speed := 0.0
	var turn := 0.0
	var aim := 0.0
	# Ramp or tubes, and how far a submarine is up.
	var tool := 0.0
	var risen := 1.0
	var swell := 0.0
	var health := 1.0
	var cargo := 0
	var phase := 0.0
	# The crest from the bow and the boil behind the stern, and when they go on.
	var crest = null
	var boil = null
	var due := 0.0
	var foams := 0.0
	var fumes: Array[Dictionary] = []
	var burns := 0
	var smoked := Vector3.INF
	var shot := -INF
	var used := -INF
	# Who went ashore, in their places, until the last one is off the ramp.
	var landing: Array = []
	var boarding := false
	var volley := 0
	var veiled := true
	# Only for one that the game or the player has lost.
	var since := -INF
	var long := 1.0
	var founders := false


var herd := Herd.new()
## Set by the field.
var ranks
var fire
var wear
## Ships that were posed this frame, for tests and timings.
var visited := 0
var _game
var _camera: Camera
var _pens := {}
var _vessels := {}
var _leaving: Array[Vessel] = []
var _fleet: Array[Dictionary] = []
var _strength := -1
var _newest := 0
var _turned := 0.0
var _ticked := false
var _blend := 1.0
var _frame := 0
var _sight := Transform2D.IDENTITY
var _window := Rect2()


func setup(game, camera: Camera) -> void:
	_game = game
	_camera = camera
	add_child(herd)


static func sails(unit: Dictionary) -> bool:
	return unit.get("layer", "ground") == "sea"


## A ship as it is drawn, or null for anything else and for one that doesn't show.
func find(id: int) -> Vessel:
	return _vessels.get(id)


func present(events: Array, clock: float, dt: float) -> void:
	visited = 0
	_frame += 1
	for event: Dictionary in events:
		match event.type:
			"shot":
				var gun: Vessel = _vessels.get(event.id)
				if gun:
					gun.shot = clock
					gun.volley += 1
			"boarded", "ashore":
				var craft: Vessel = _vessels.get(event.craft)
				if craft:
					craft.used = clock
					craft.boarding = true
					if event.type == "ashore":
						craft.landing = event.ids.duplicate()
			"launched":
				# It has slid down the slip, and the water makes room.
				var unit: Dictionary = _game.find(event.id)
				if unit and _game.sees(event.pos) and _game.shows(unit):
					var at := Camera.ground(event.pos, WATER)
					var out: Vector3 = Basis(Vector3.UP, Bores.yaw(unit.angle)).z
					for side: float in [-1.0, 1.0]:
						fire.splash(at + out * side * 0.22, clock, 0.5)
			"destroy":
				if _vessels.has(event.id) and Eyes.combat(_game, event):
					_lose(event.id, clock)
	if _game.units.size() != _strength or (_strength > 0 and _game.units[-1].id != _newest):
		_muster()
	if not _fleet.is_empty() or not _vessels.is_empty():
		_look()
		_turned = 1.0 - exp(-5.0 * dt)
		_ticked = ranks.ticked
		_blend = ranks.blend
		for unit in _fleet:
			_follow(unit, clock, dt)
	for i in range(_leaving.size() - 1, -1, -1):
		if not _leave(_leaving[i], clock, dt):
			herd.leave(_leaving[i].stall)
			_leaving.remove_at(i)
	herd.finish(clock)


func _look() -> void:
	var origin := _camera.to_screen(Vector2.ZERO)
	_sight = Transform2D(_camera.to_screen(Vector2(1024, 0)) / 1024.0 - origin / 1024.0,
		_camera.to_screen(Vector2(0, 1024)) / 1024.0 - origin / 1024.0, origin)
	_window = _camera.field_rect().grow(110.0 * _camera.zoom + 40.0)


## Who belongs to a navy changes only when somebody joins or leaves the match.
func _muster() -> void:
	_strength = _game.units.size()
	_newest = _game.units[-1].id if _strength else 0
	_fleet.clear()
	var here := {}
	for unit: Dictionary in _game.units:
		if sails(unit):
			_fleet.append(unit)
			here[unit.id] = true
	for id: int in _vessels.keys():
		if not here.has(id):
			_calm(_vessels[id], ranks.clock)
			_clear(_vessels[id], ranks.clock)
			herd.leave(_vessels[id].stall)
			_vessels.erase(id)


func _launch(unit: Dictionary) -> Vessel:
	var ship := Vessel.new()
	ship.id = unit.id
	ship.unit = unit
	ship.kind = unit.kind
	ship.swing = SWING.get(unit.kind, 1.5)
	ship.own = unit.owner == "player"
	ship.style = "vale" if ship.own else "cinder"
	ship.before = unit.pos
	ship.after = unit.pos
	ship.spot = unit.pos
	ship.at = Vector3(unit.pos.x * ACROSS, WATER, unit.pos.y * DOWN)
	ship.yaw = Bores.yaw(unit.angle)
	ship.angle = unit.angle
	ship.heading = ship.yaw
	ship.phase = fposmod(unit.id * 0.618034, 1.0) * 20.0
	ship.risen = _depth(unit)
	ship.swell = _swell(unit.pos)
	ship.stall = Herd.Stall.new(_drawn(ship.kind, ship.style))
	return ship


func _drawn(kind: String, style: String) -> Array[Herd.Pen]:
	var key := [kind, style]
	if not _pens.has(key):
		_pens[key] = [herd.pen_for(Ships.mesh(kind, Forge.BLUE if style == "vale" else Forge.CRIMSON, style), false)] as Array[Herd.Pen]
	return _pens[key]


# Afloat -----------------------------------------------------------------------

func _follow(unit: Dictionary, clock: float, dt: float) -> void:
	var ship: Vessel = _vessels.get(unit.id)
	if _ticked or ship == null:
		# Nothing of a ship is touched before this has been asked.
		if unit.owner != "player" and not Eyes.see(_game, unit):
			if ship:
				_vanish(ship, clock)
			return
		if ship == null:
			ship = _launch(unit)
			_vessels[unit.id] = ship
		else:
			# A loaded game or a sudden placement must not slide across the map.
			var pos: Vector2 = unit.pos
			ship.before = pos if ship.after.distance_squared_to(pos) > LEAP else ship.after
			ship.after = pos
			if unit.angle != ship.angle:
				ship.angle = unit.angle
				ship.heading = Bores.yaw(ship.angle)
	var spot := ship.before.lerp(ship.after, _blend)
	ship.spot = spot
	ship.at = Vector3(spot.x * ACROSS, WATER, spot.y * DOWN)
	ship.waited += dt
	var turning := 0.0
	if ship.yaw != ship.heading and dt > 0.0:
		var most: float = ship.swing * dt
		turning = clampf(angle_difference(ship.yaw, ship.heading) * _turned, -most, most)
		ship.yaw += turning
		turning /= dt
	if (dt == 0.0 or ((_frame + ship.id) % TRIMS and clock - ship.shot > 0.5)) and ship.stall.inside and not ship.veiled:
		herd.shift(ship.stall, Transform3D(Basis(Vector3.UP, ship.yaw), ship.at) * ship.trim)
		return
	if ship.waited > 0.0:
		var ease := 1.0 - exp(-2.5 * ship.waited)
		ship.turn = lerpf(ship.turn, turning, ease)
		ship.speed = lerpf(ship.speed, unit.speed * ACROSS if unit.moving else 0.0, ease)
	if (_frame + ship.id) % (SELDOM * TRIMS) < TRIMS or ship.veiled or ship.boarding:
		_tend(ship, unit)
	if ship.veiled:
		_calm(ship, clock)
		_clear(ship, clock)
		herd.leave(ship.stall)
		return
	_work(ship, unit, clock, ship.waited)
	ship.waited = 0.0
	_pose(ship, clock, 0.0)
	if clock >= ship.due or ship.crest == null:
		_foam(ship, clock)
	if ship.health < HURT or ship.burns:
		_smoke(ship, clock)


## What changes slowly, or can be a few frames late.
func _tend(ship: Vessel, unit: Dictionary) -> void:
	ship.veiled = not _window.has_point(_sight * ship.spot)
	ship.health = float(unit.hp) / unit.max_hp
	if not ship.veiled and unit.moving:
		ship.swell = _swell(ship.spot)
	if unit.has("aboard"):
		_stow(ship, unit)


## What stands in the hold. Whoever boards is on the ramp for a moment and not there yet,
## and whoever goes ashore is there until their turn comes.
func _stow(ship: Vessel, unit: Dictionary) -> void:
	ship.cargo = 0
	ship.boarding = false
	var there := func(id: int) -> bool: return ranks.clock >= ranks.arrivals.get(id, -INF)
	var guests: Array = unit.aboard
	if not ship.landing.is_empty():
		if ship.landing.any(ranks.waits):
			ship.used = ranks.clock
			guests = ship.landing
			there = ranks.waits
		else:
			ship.landing.clear()
	var kinds := []
	for id: int in guests:
		var before := Ships.hold(kinds)
		kinds.append(_game.find(id).get("kind", "tank"))
		if there.call(id):
			ship.cargo += Ships.hold(kinds) - before
		else:
			ship.boarding = true


static func _swell(pos: Vector2) -> float:
	var shore := Terrain.shore(pos)
	return smoothstep(HARBOR, OPEN, shore.distance) if shore else 1.0


## Under water, with the tower out, or on the surface.
static func _depth(unit: Dictionary) -> float:
	if not unit.has("hidden"):
		return 1.0
	return 0.0 if unit.hidden else 0.5


## Guns, ramp, tubes and tanks.
func _work(ship: Vessel, unit: Dictionary, clock: float, dt: float) -> void:
	var age := clock - ship.shot
	match ship.kind:
		"lander":
			var busy: bool = clock - ship.used < IDLES or (unit.order.type == "unload" and not unit.moving)
			ship.tool = move_toward(ship.tool, float(busy), dt / RAMPS)
		"frigate":
			ship.tool = move_toward(ship.tool, float(age < READY or unit.order.type == "attack"), dt / RAISES)
		"submarine":
			ship.risen = move_toward(ship.risen, _depth(unit), dt / DIVES)
	var bearing := Bores.yaw(unit.aim) - ship.yaw if age < READY else 0.0
	ship.aim = lerp_angle(ship.aim, bearing, 1.0 - exp(-(14.0 if age < 0.4 else 3.0) * dt))


## The bow throws up a crest that opens to both sides, and the screws leave a boil. Each
## piece is laid ahead along the turn the ship is in. Under water there is neither.
func _foam(ship: Vessel, clock: float) -> void:
	ship.due = clock + LINKS
	if ship.speed < CREEPS or ship.risen < 0.4:
		_calm(ship, clock)
		return
	var fast: float = clampf(ship.speed * 0.8, 0.15, 1.6)
	var turned := Basis(Vector3.UP, ship.yaw)
	var bow := ship.at + turned * Vector3(Ships.points(ship.kind, "bow")[0].x, 0.0, 0.0)
	var stern := ship.at + turned * (Ships.points(ship.kind, "stern")[0] as Vector3)
	var ahead: Vector3 = Basis(Vector3.UP, ship.yaw + ship.turn * REACH * 0.5).x * ship.speed * REACH
	if ship.crest == null:
		ship.crest = fire.foam(bow, ship.yaw, clock, 0.02, 0.30 * fast, false, 1.5)
		ship.foams = clock
		ship.boil = fire.foam(stern, ship.yaw, clock, HIPS.get(ship.kind, 0.08), 0.05, true, 3.6)
	# It begins thin, or a wake would start with a straight edge.
	var full := clampf((clock - ship.foams) / 1.2, 0.12, 1.0)
	ship.crest.tint.a = clampf(0.45 + fast * 0.45, 0.0, 1.0) * full
	ship.boil.tint.a = clampf(0.35 + fast * 0.45, 0.0, 0.9) * full
	fire.link(ship.crest, bow, ahead, ship.yaw, ship.turn, clock, REACH)
	fire.link(ship.boil, stern, ahead, ship.yaw, ship.turn, clock, REACH)


## The water closes behind it. What is there already comes to rest by itself.
func _calm(ship: Vessel, clock: float) -> void:
	if ship.crest == null:
		return
	var here := ship.at
	var turned := Basis(Vector3.UP, ship.yaw)
	fire.stretch(ship.crest, here + turned * Vector3(Ships.points(ship.kind, "bow")[0].x, 0.0, 0.0), ship.yaw, clock)
	fire.stretch(ship.boil, here + turned * (Ships.points(ship.kind, "stern")[0] as Vector3), ship.yaw, clock)
	fire.cut(ship.crest, clock)
	fire.cut(ship.boil, clock)
	ship.crest = null
	ship.boil = null


## Smoke where its model says that it burns, more of it the worse it is.
func _smoke(ship: Vessel, clock: float) -> void:
	var burns := 0 if ship.health >= HURT or ship.risen < 0.4 else (2 if ship.health < SINKING else 1)
	var places := Ships.points(ship.kind, "smoke")
	var lies := ship.stall.poses[0]
	if burns != ship.burns:
		_clear(ship, clock)
		ship.burns = burns
		if burns:
			ship.smoked = lies * (places[0] as Vector3)
			ship.fumes.append(wear.air.plume("smoke" if burns == 1 else "soot", ship.smoked, clock, 0.8, 0.75))
			if burns == 2:
				ship.fumes.append(wear.air.plume("flame", ship.smoked, clock, 1.0, 0.7))
	elif burns:
		var at: Vector3 = lies * (places[0] as Vector3)
		# A plume moves as a whole, which shows less in small steps than it costs.
		if at.distance_to(ship.smoked) > 0.03:
			ship.smoked = at
			for plume in ship.fumes:
				wear.air.move(plume, at)


func _clear(ship: Vessel, clock: float) -> void:
	for plume in ship.fumes:
		wear.air.stop(plume, clock)
	ship.fumes.clear()
	ship.burns = 0


func _pose(ship: Vessel, clock: float, sunk: float) -> void:
	visited += 1
	var time := clock + ship.phase
	var kick := 1.0 - smoothstep(0.0, 0.2, clock - ship.shot)
	ship.trim = Ships.lie(ship.kind, ship.speed, ship.turn, ship.health, sunk, ship.swell * ship.risen, time)
	ship.stall.poses[0] = Transform3D(Basis(Vector3.UP, ship.yaw), ship.at) * ship.trim
	ship.stall.motion = Ships.motion(ship.kind, ship.aim, ship.tool, kick, ship.risen, ship.cargo, ship.health)
	# The lamps and the radar go by the clock the field gives all rows.
	herd.enter(ship.stall)


## How it lies in the water, for everything that sits on it.
func place(ship: Vessel, clock: float, sunk := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, ship.yaw), ship.at) * Ships.lie(ship.kind, ship.speed, ship.turn, ship.health, sunk, ship.swell * ship.risen, clock + ship.phase)


## Where a round leaves it.
func muzzle(ship: Vessel, _to: Vector3) -> Vector3:
	return place(ship, ranks.clock) * Ships.muzzle(ship.kind, ship.aim, ship.tool, ship.volley)


## Where this unit on board stands, or the foot of the ramp, in metres.
func deck(id: int, clock: float, guest := 0) -> Vector3:
	var ship: Vessel = _vessels.get(id)
	if ship == null:
		return Vector3.INF
	var places := Ships.points(ship.kind, "hold" if guest else "ramp")
	if places.is_empty():
		return ship.at
	return place(ship, clock) * (places[clampi(ship.unit.get("aboard", []).find(guest), 0, places.size() - 1)] as Vector3)


# Gone -------------------------------------------------------------------------

## Out of sight it is gone at once. One that dives in plain sight goes down right there.
func _vanish(ship: Vessel, clock: float) -> void:
	_vessels.erase(ship.id)
	_calm(ship, clock)
	_clear(ship, clock)
	if ship.veiled or not ship.unit.get("hidden", false) or not _game.sees(ship.spot):
		herd.leave(ship.stall)
		return
	ship.unit = {}
	ship.since = clock
	ship.long = DIVES
	_leaving.append(ship)


func _lose(id: int, clock: float) -> void:
	var ship: Vessel = _vessels[id]
	_vessels.erase(id)
	if ship.veiled:
		herd.leave(ship.stall)
		return
	ship.unit = {}
	_calm(ship, clock)
	_clear(ship, clock)
	ship.founders = true
	ship.since = clock
	ship.long = FOUNDERS.get(ship.kind, 5.0)
	_leaving.append(ship)
	wear.air.burst("flash", ship.at + Vector3(0, 0.15, 0), clock, 1.0, ship.phase)
	wear.air.burst("ball", ship.at + Vector3(0, 0.15, 0), clock, 0.7, ship.phase + 1.0, Color.TRANSPARENT, 0.7)
	wear.air.burst("sparks", ship.at + Vector3(0, 0.15, 0), clock, 0.9, ship.phase + 2.0)
	# The stern goes under first, and the last air comes up where it was.
	var stern: Vector3 = ship.at - Basis(Vector3.UP, ship.yaw).x * Ships.file(ship.kind).LENGTH * 0.4
	var source: Dictionary = wear.air.plume("soot", ship.at + Vector3(0, 0.12, 0), clock, 1.0, 0.9)
	wear.air.stop(source, clock + ship.long * 0.55)
	for i in 3:
		fire.splash(stern, clock + ship.long * (0.25 + i * 0.22), 0.45)
	fire.flotsam(ship.at, clock + ship.long * 0.5, Ships.file(ship.kind).LENGTH * 0.75, ship.phase)


func _leave(ship: Vessel, clock: float, dt: float) -> bool:
	var u := (clock - ship.since) / ship.long
	if u >= 1.0:
		return false
	ship.speed = maxf(0.0, ship.speed - dt * 0.5)
	ship.at += Basis(Vector3.UP, ship.yaw).x * ship.speed * dt
	ship.spot = Vector2(ship.at.x / ACROSS, ship.at.z / DOWN)
	if ship.founders:
		# A submarine that is lost comes up first.
		ship.risen = move_toward(ship.risen, 1.0, dt * 10.0 / ship.long)
		ship.health = minf(ship.health, 0.1)
	else:
		ship.risen = move_toward(ship.risen, 0.0, dt / DIVES)
		if ship.risen <= 0.0:
			return false
	if _window.has_point(_sight * ship.spot):
		_pose(ship, clock, u if ship.founders else 0.0)
	else:
		herd.leave(ship.stall)
	return true


## Ships on their way down, for tests.
func leaving() -> int:
	return _leaving.size()
