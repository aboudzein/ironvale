extends Node3D
## Every aircraft the player can see, of both sides: on its pad, rolling, in the
## air and on its way down. ranks.gd keeps the rest of the army. Like vehicles,
## aircraft have no nodes of their own. They are rows in shared draw calls.
##
## The simulation gives a place, a heading and a height. aircraft.gd knows how each
## kind leans, turns its rotors and shows its arms. Here are the steps between two
## ticks, the soft shadow straight below, the vapour behind a fast jet and the smoke
## behind a hurt one.
##
## The game forgets an aircraft on the tick it is lost. What falls out of the sky
## after that belongs to the picture alone, so a loaded game starts without it.
const Aircraft = preload("res://client/models/aircraft.gd")
const Aloft = preload("sky.gd")
const Camera = preload("res://client/input/camera.gd")
const Eyes = preload("eyes.gd")
const Forge = preload("res://client/models/forge.gd")
const Herd = preload("herd.gd")
const Library = preload("res://client/models/library.gd")
const Pads = preload("res://game/skirmish/jobs/pads.gd")
const Terrain = preload("res://game/terrain.gd")
const SHADE = preload("shade.gdshader")
const SILHOUETTES := {"jet": 0.0, "gunship": 1.0, "drone": 2.0}
## Half the length of each shadow, in metres.
const SPAN := {"jet": 0.46, "gunship": 0.44, "drone": 0.25}
## Below these shares of its health it trails smoke, and then burns.
const HURT := Aircraft.HURT
const DYING := Aircraft.FALLING
## Metres a second from which the air behind a jet's wingtips shows.
const FAST := 4.4
## The game stops an aircraft dead over its pad and lets it down from there. It is
## drawn this many metres short of the pad by then, and comes in on a slope.
const SHORT := {"jet": 1.7, "gunship": 1.0, "drone": 0.6}
## The quickest it is drawn turning, in radians a second.
const SWING := 5.5
const VAPOUR := Color("eef4f844")
const SMOKE := Color("57534f8c")
const SOOT := Color("1f1c1bd0")
## Seconds to the ground, shot down and out of fuel.
const PLUNGE := 1.15
const GLIDE := 2.9
## What ran dry lies there this long, and sinks for the last of it.
const LIES := 12.0
const SINKS := 2.5
## Aircraft that turn into wrecks on one frame.
const WRECKS := 2
## One that only cruises is looked at closely on one frame in so many. On the others
## it is moved on and turned, which is all that can be seen.
const SELDOM := 4
## Seconds between the links of a trail, and how late one may be.
const LINKS := 0.12
const LATE := 0.06
const ACROSS := 1.0 / Camera.UNITS
const DOWN := 1.0 / (Camera.UNITS * Terrain.ASPECT)

class Craft:
	var id := 0
	var unit: Dictionary
	var kind := ""
	var own := true
	var style := ""
	var stall: Herd.Stall
	# Its last two ticks: where, which way and how high.
	var before := Vector2.ZERO
	var after := Vector2.ZERO
	var heading := 0.0
	# One metre along the way it last flew, in map units.
	var course := Vector2.ZERO
	var low := 0.0
	var high := 0.0
	var speed := 0.0
	# Where it is drawn: on the map, how far up from 0 to 1, and in metres.
	var spot := Vector2.ZERO
	var up := 0.0
	var cruise := 0.0
	var at := Vector3.ZERO
	var yaw := 0.0
	# Both smoothed over a few ticks, so that it eases into a turn.
	var turn := 0.0
	var fast := 0.0
	# How it leaned the last time that was worked out, and for what.
	var leant := Basis.IDENTITY
	var lean_turn := INF
	var lean_fast := INF
	var lean_up := INF
	var steady := false
	# When its trails are due for their next link.
	var due := INF
	var arms := -1.0
	# Its pad, where that is on the map and which way it is turned.
	var home := 0
	var pad := -1
	var berth := Vector2.INF
	var berth_yaw := 0.0
	# Where it left the ground, until it has reached its height.
	var left := Vector2.INF
	# Bombs of this pass that are drawn on their way down already.
	var let := 0
	var run := {}
	var health := 1.0
	var phase := 0.0
	var seen := true
	var still := false
	var veiled := true
	var shot := -INF
	var volley := 0
	var trails := []
	var smoke = null
	# Only for one that is coming down.
	var flame := {}
	var fell := -INF
	var start := Vector3.ZERO
	var tumble := Basis.IDENTITY
	var way := Vector3.ZERO
	var dry := false
	var down := false


var herd := Herd.new()
## Set by the field.
var ranks
var estate
var fire
var wear
## Aircraft that were posed this frame, for tests and timings.
var visited := 0
var _game
var _camera: Camera
var _pens := {}
static var _shades := {}
var _crafts := {}
var _roster: Array[Craft] = []
var _falling: Array[Craft] = []
var _strength := 0
var _newest := 0
var _frame := 0
# The same for every aircraft on a frame: how far it turns toward its heading.
var _share := 0.0
var _most := 0.0
var _sight := Transform2D.IDENTITY
var _window := Rect2()


func setup(game, camera: Camera) -> void:
	_game = game
	_camera = camera
	add_child(herd)


## Where this aircraft is drawn, or null for anything else and for one out of sight.
func find(id: int) -> Craft:
	return _crafts.get(id)


func present(events: Array, clock: float, dt: float) -> void:
	visited = 0
	for event: Dictionary in events:
		match event.type:
			"shot":
				var gun: Craft = _crafts.get(event.id)
				if gun:
					gun.shot = clock
					gun.volley += 1
			"destroy":
				if _crafts.has(event.id):
					_lose(event, clock)
			"airborne":
				var riser: Craft = _crafts.get(event.id)
				if riser and _game.sees(event.pos):
					wear.air.burst("puff", riser.at, clock, 1.1, event.id, Color("b9b1a070"))
			"landed":
				var guest: Craft = _crafts.get(event.id)
				if guest and _game.sees(event.pos):
					wear.air.burst("puff", guest.at, clock, 0.9, event.id, Color("b9b1a088"))
	if _game.units.size() != _strength or (_strength > 0 and _game.units[-1].id != _newest):
		_muster()
	var panned := _look()
	_frame += 1
	_share = 1.0 - exp(-14.0 * dt)
	_most = SWING * dt
	for craft in _roster:
		if craft.steady and (_frame + craft.id) % SELDOM and not panned and clock < craft.due + LATE \
				and (craft.own or not ranks.ticked or craft.seen == Eyes.see(_game, craft.unit)):
			_cruise(craft)
			continue
		if craft.still and not panned and not ranks.ticked:
			continue
		_fly(craft, panned, clock, dt)
	if not _falling.is_empty():
		_drop(clock, dt)
	herd.finish(clock)


func _look() -> bool:
	var origin := _camera.to_screen(Vector2.ZERO)
	var sight := Transform2D(_camera.to_screen(Vector2(1024, 0)) / 1024.0 - origin / 1024.0,
		_camera.to_screen(Vector2(0, 1024)) / 1024.0 - origin / 1024.0, origin)
	# It is drawn well above its place on the map, and its shadow lies on it.
	var window := _camera.field_rect().grow(70.0 * _camera.zoom + 40.0).grow_side(SIDE_BOTTOM, 200.0 * _camera.zoom)
	if sight == _sight and window == _window:
		return false
	_sight = sight
	_window = window
	return true


func _muster() -> void:
	_strength = _game.units.size()
	_newest = _game.units[-1].id if _strength else 0
	_roster.clear()
	var here := {}
	for unit: Dictionary in _game.units:
		if Aloft.flies(unit):
			if not _crafts.has(unit.id):
				_crafts[unit.id] = _enlist(unit)
			here[unit.id] = true
			_roster.append(_crafts[unit.id])
	for id: int in _crafts.keys():
		if not here.has(id):
			_dismiss(_crafts[id])
			_crafts.erase(id)


func _enlist(unit: Dictionary) -> Craft:
	var craft := Craft.new()
	craft.id = unit.id
	craft.unit = unit
	craft.kind = unit.kind
	craft.own = unit.owner == "player"
	craft.style = "vale" if craft.own else "cinder"
	craft.before = unit.pos
	craft.after = unit.pos
	craft.spot = unit.pos
	craft.low = unit.height
	craft.high = unit.height
	craft.up = unit.height
	craft.cruise = Aloft.lift(unit, 1.0)
	craft.heading = -unit.angle
	craft.yaw = craft.heading
	craft.at = Aloft.place(unit)
	craft.phase = fposmod(unit.id * 0.618034, 1.0)
	craft.seen = Eyes.see(_game, unit)
	craft.stall = Herd.Stall.new(_drawn(craft.kind, craft.style))
	return craft


## The aircraft in one call for its kind and side, and its shadow in another.
func _drawn(kind: String, style: String) -> Array[Herd.Pen]:
	var key := [kind, style]
	if not _pens.has(key):
		_pens[key] = [herd.pen_for(Aircraft.mesh(kind, _team(style), style), false), herd.pen_for(shade(kind), false)] as Array[Herd.Pen]
	return _pens[key]


static func _team(style: String) -> Color:
	return Forge.BLUE if style == "vale" else Forge.CRIMSON


## The patch on the ground below one kind of aircraft.
static func shade(kind: String) -> Mesh:
	if not _shades.has(kind):
		var patch := PlaneMesh.new()
		patch.size = Vector2.ONE * SPAN.get(kind, 0.36) * 4.0
		var paint := ShaderMaterial.new()
		paint.shader = SHADE
		paint.render_priority = -1
		paint.set_shader_parameter("outline", SILHOUETTES.get(kind, 0.0))
		patch.material = paint
		_shades[kind] = patch
	return _shades[kind]


func _dismiss(craft: Craft) -> void:
	herd.leave(craft.stall)
	_clean(craft, -INF)


# In the air -------------------------------------------------------------------

func _cruise(craft: Craft) -> void:
	var unit := craft.unit
	if ranks.ticked:
		craft.before = craft.after
		craft.after = unit.pos
	var spot := craft.before.lerp(craft.after, ranks.blend)
	craft.spot = spot
	craft.yaw += clampf(angle_difference(craft.yaw, -unit.angle) * _share, -_most, _most)
	craft.at = Vector3(spot.x * ACROSS, craft.at.y, spot.y * DOWN)
	if craft.veiled:
		return
	visited += 1
	var turn := Basis(Vector3.UP, craft.yaw)
	herd.slide(craft.stall, Transform3D(turn * craft.leant, craft.at), Transform3D(turn, Vector3(craft.at.x, 0.012, craft.at.z)))


func _fly(craft: Craft, panned: bool, clock: float, dt: float) -> void:
	var unit := craft.unit
	if ranks.ticked:
		var span: float = maxf(ranks.span, 0.0001)
		# A loaded game or a sudden placement must not slide across the map.
		var step: float = Terrain.distance(craft.after, unit.pos)
		craft.before = unit.pos if step > 120.0 else craft.after
		craft.after = unit.pos
		if craft.before != craft.after:
			craft.course = ((craft.after - craft.before) * Terrain.GROUND).normalized() * Camera.UNITS / Terrain.GROUND
		craft.low = craft.high
		craft.high = unit.height
		craft.heading = -unit.angle
		craft.speed = minf(step / Camera.UNITS / span, 9.0)
		craft.seen = Eyes.see(_game, unit)
		if craft.still and not panned and craft.seen != craft.veiled and craft.after == unit.pos and craft.before == unit.pos \
				and craft.high <= 0.0 and is_equal_approx(craft.arms, loaded(unit)) and unit.flight == "parked":
			return
	var blend: float = ranks.blend
	var ease := 1.0 - exp(-8.0 * dt * (SELDOM if craft.steady else 1))
	craft.spot = craft.before.lerp(craft.after, blend)
	craft.up = lerpf(craft.low, craft.high, blend)
	if craft.up < 1.0 or unit.retreating or unit.destination == craft.berth or craft.home != unit.home:
		_approach(craft, unit)
	var turned := craft.yaw
	craft.yaw += clampf(angle_difference(craft.yaw, craft.heading) * _share, -_most, _most)
	if dt > 0.0:
		craft.turn = lerpf(craft.turn, (craft.yaw - turned) / dt, ease)
	craft.fast = lerpf(craft.fast, craft.speed, ease)
	craft.at = Vector3(craft.spot.x * ACROSS, craft.cruise if craft.up >= 1.0 else Aloft.lift(unit, craft.up), craft.spot.y * DOWN)
	if craft.kind != "jet":
		# Rotors never hold it quite still.
		craft.at.y += sin(clock * 1.7 + craft.phase * TAU) * 0.022 * craft.up
	craft.health = float(unit.hp) / unit.max_hp
	craft.arms = loaded(unit)
	if not unit.run.is_empty():
		if not is_same(craft.run, unit.run):
			craft.run = unit.run
			craft.let = unit.run.dropped
		fire.release(craft, unit.run, clock)
		craft.arms = minf(craft.arms, 1.0 - craft.let / 6.0)
	craft.steady = craft.low >= 1.0 and craft.high >= 1.0 and unit.run.is_empty() and unit.destination != craft.berth
	craft.still = unit.flight == "parked" and craft.before == craft.after and craft.high <= 0.0 and craft.low <= 0.0 \
		and absf(angle_difference(craft.yaw, craft.heading)) < 0.002
	var shown: bool = craft.seen and _window.has_point(_sight * craft.spot)
	craft.veiled = not shown
	if not craft.trails.is_empty() or craft.smoke or craft.health < HURT or (craft.speed > FAST and craft.kind == "jet"):
		_trail(craft, shown, clock)
	if not shown:
		herd.leave(craft.stall)
		return
	visited += 1
	_pose(craft, Basis(Vector3.UP, craft.yaw) * _lean(craft), craft.arms, clock,
		Aloft.DECK * (1.0 - smoothstep(0.0, 0.35, craft.up)))


## The game moves it at one speed or not at all. Between the pad and the sky it is
## drawn where a pilot would have it: rolling off slowly, and slowing before it lands.
func _approach(craft: Craft, unit: Dictionary) -> void:
	if craft.home != unit.home or craft.pad != unit.pad:
		craft.home = unit.home
		craft.pad = unit.pad
		var field: Dictionary = _game.find(unit.home)
		craft.berth = Vector2.INF if field.is_empty() else Pads.spot(field, unit.pad)
		craft.berth_yaw = 0.0 if field.is_empty() else -Pads.heading(field)
	if unit.flight in ["parked", "rolling"]:
		craft.left = unit.pos
		return
	if unit.flight == "landing":
		var down := 1.0 - craft.up
		craft.heading = lerp_angle(-unit.angle, craft.berth_yaw, smoothstep(0.15, 0.85, down))
		if craft.berth.is_finite():
			craft.spot -= craft.course * SHORT.get(craft.kind, 1.0) * (1.0 - down) * (1.0 - down)
		craft.left = craft.berth
		return
	if craft.up < 1.0 and craft.left.is_finite():
		craft.spot = craft.left.lerp(craft.spot, smoothstep(0.0, 1.0, craft.up))
	elif craft.berth.is_finite() and unit.destination == craft.berth:
		# Slow down early enough that the last metres are flown at the speed of the slope.
		var back: float = SHORT.get(craft.kind, 1.0)
		var slope: float = 2.0 * back / (1.0 if craft.kind == "drone" else 1.5)
		var early := 2.0 * back / (1.0 - slope / maxf(unit.speed / Camera.UNITS, slope * 1.2))
		var near := Terrain.distance(craft.spot, craft.berth) / Camera.UNITS
		if near < early:
			craft.spot -= craft.course * back * pow(1.0 - near / early, 2.0)


## What hangs under it, from 0 to 1. Bombs go one at a time, and come back that way.
static func loaded(unit: Dictionary) -> float:
	if unit.kind != "jet":
		return unit.arms
	if not unit.run.is_empty():
		return 1.0 - unit.run.dropped / 6.0
	return 1.0 if unit.arms >= 1.0 else clampf(1.0 - unit.cooldown / maxf(unit.arm, 0.01), 0.0, 0.99)


## `floor_at` is the height of what its shadow falls on.
func _pose(craft: Craft, facing: Basis, share: float, clock: float, floor_at := 0.0) -> void:
	var stall := craft.stall
	stall.poses[0] = Transform3D(facing, craft.at)
	stall.poses[1] = Transform3D(Basis(Vector3.UP, craft.yaw), Vector3(craft.at.x, floor_at + 0.012, craft.at.z))
	var motion := Aircraft.motion(craft.kind, craft.fast, craft.up, share, craft.health, clock + craft.phase * 7.0)
	# Its model has no use for the fourth number. The shadow reads the height there.
	motion.a = craft.at.y
	stall.motion = motion
	herd.enter(stall)


## Worked out again only when it would look different.
func _lean(craft: Craft) -> Basis:
	if absf(craft.turn - craft.lean_turn) > 0.02 or absf(craft.fast - craft.lean_fast) > 0.04 or craft.up != craft.lean_up:
		craft.lean_turn = craft.turn
		craft.lean_fast = craft.fast
		craft.lean_up = craft.up
		craft.leant = Aircraft.lean(craft.kind, craft.fast, craft.turn, craft.up)
	return craft.leant


## One of its places in the world: "arms", "gun", "jets", "tips" or "smoke".
func point(craft: Craft, name: String, which := 0) -> Vector3:
	var places := Aircraft.points(craft.kind, name)
	if places.is_empty():
		return craft.at
	return craft.at + Basis(Vector3.UP, craft.yaw) * (_lean(craft) * (places[which % places.size()] as Vector3))


## Where a round leaves it. Its racks take turns.
func muzzle(craft: Craft, _to: Vector3) -> Vector3:
	return point(craft, "arms", craft.volley)


# Behind it --------------------------------------------------------------------

func _trail(craft: Craft, shown: bool, clock: float) -> void:
	var bad := craft.health < DYING
	var fast: bool = shown and craft.kind == "jet" and craft.speed > FAST and craft.up > 0.9
	var hurt: bool = shown and craft.health < HURT and craft.up > 0.15
	if (not fast and not craft.trails.is_empty()) or (craft.smoke and (not hurt or craft.smoke.grave != bad)):
		_cut(craft, clock)
	# Each link is laid ahead of the aircraft, along the way it is going.
	if not (fast or hurt) or (clock < craft.due and is_finite(craft.due)):
		return
	craft.due = clock + LINKS
	var ahead: Vector3 = Basis(Vector3.UP, craft.yaw + craft.turn * fire.REACH * 0.5).x * craft.speed * fire.REACH
	if fast:
		for i in 2:
			var tip := point(craft, "tips", i)
			if craft.trails.size() <= i:
				craft.trails.append(fire.wake(tip, craft.yaw, clock, 0.016, VAPOUR, 0.75))
			fire.link(craft.trails[i], tip, ahead, craft.yaw, craft.turn, clock)
	if hurt:
		var tail := point(craft, "smoke")
		if craft.smoke == null:
			craft.smoke = fire.wake(tail, craft.yaw, clock, 0.075 if bad else 0.045, SOOT if bad else SMOKE, 1.7 if bad else 1.2)
			craft.smoke.grave = bad
		fire.link(craft.smoke, tail, ahead, craft.yaw, craft.turn, clock)


func _burn(craft: Craft, on: bool, clock: float, size: float) -> void:
	if on:
		var hot := point(craft, "smoke")
		if craft.flame.is_empty():
			craft.flame = wear.air.plume("flame", hot, clock, 1.0, size)
		else:
			wear.air.move(craft.flame, hot)
	elif not craft.flame.is_empty():
		wear.air.stop(craft.flame, clock)
		craft.flame = {}


func _cut(craft: Craft, clock: float) -> void:
	for trail in craft.trails:
		fire.cut(trail, clock)
	craft.trails.clear()
	if craft.smoke:
		fire.cut(craft.smoke, clock)
		craft.smoke = null
	craft.due = INF


func _clean(craft: Craft, clock: float) -> void:
	_cut(craft, clock)
	if not craft.flame.is_empty():
		if is_finite(clock):
			wear.air.stop(craft.flame, clock)
		else:
			wear.air.drop(craft.flame)
		craft.flame = {}


# Down -------------------------------------------------------------------------

func _lose(event: Dictionary, clock: float) -> void:
	var craft: Craft = _crafts[event.id]
	_crafts.erase(event.id)
	_roster.erase(craft)
	if craft.veiled or not craft.own and not _game.sees(event.pos):
		_dismiss(craft)
		return
	craft.fell = clock
	craft.start = craft.at
	craft.dry = event.get("why", "") == "fuel"
	craft.way = Basis(Vector3.UP, craft.yaw) * Vector3(craft.speed * (0.45 if craft.dry else 0.55), 0, 0)
	_clean(craft, clock)
	if not craft.dry:
		fire.burst_air(craft.at, clock, 0.62)
	_falling.append(craft)


func _drop(clock: float, dt: float) -> void:
	var wrecks := 0
	for i in range(_falling.size() - 1, -1, -1):
		var craft := _falling[i]
		var age := clock - craft.fell
		if craft.down:
			if not _lie(craft, clock):
				_dismiss(craft)
				_falling.remove_at(i)
			continue
		# One that was low, or still on its pad, has less far to go.
		var high := maxf(craft.start.y, 0.05)
		var long := maxf(0.02, (GLIDE if craft.dry else PLUNGE) * sqrt(high / Aloft.USUAL))
		var u := minf(age / long, 1.0)
		var t := u * long
		craft.at = craft.start + craft.way * t * (1.0 - 0.3 * u)
		craft.at.y = high * ((1.0 - smoothstep(0.0, 1.0, u)) if craft.dry else 1.0 - u * u) + 0.03
		craft.spot = Vector2(craft.at.x, craft.at.z * Terrain.ASPECT) * Camera.UNITS
		craft.up = clampf(craft.at.y / high, 0.0, 1.0)
		if u >= 1.0:
			if craft.dry:
				_settle(craft, clock)
			elif wrecks < WRECKS:
				wrecks += 1
				_crash(craft, clock)
				_falling.remove_at(i)
			continue
		if craft.dry:
			# The rotors run down and it sways, like a bad landing.
			craft.tumble = Basis(Vector3.RIGHT, sin(age * 2.6 + craft.phase * 6.0) * 0.16 * smoothstep(0.0, 0.3, u))
		else:
			var side := 1.0 if craft.id % 2 else -1.0
			craft.yaw += side * (2.0 + 7.0 * u) * dt
			craft.tumble = Basis(Vector3.BACK, -0.55 * u) * Basis(Vector3.RIGHT, side * (3.0 + 2.5 * age) * age)
			_burn(craft, true, clock, 1.15)
			if craft.smoke == null:
				craft.smoke = fire.wake(craft.at, craft.yaw, clock, 0.10, SOOT, 2.3)
				# It hardly moves on any more, and short links would show as ribs.
				craft.smoke.link = 0.3
			fire.stretch(craft.smoke, craft.at, craft.yaw, clock, true)
		if _window.has_point(_sight * craft.spot):
			_pose(craft, Basis(Vector3.UP, craft.yaw) * craft.tumble * Aircraft.lean(craft.kind, craft.fast, 0.0, craft.up), craft.arms, clock)
		else:
			herd.leave(craft.stall)


## On a roof it goes up in one blast. On open ground its hull stays and burns.
func _crash(craft: Craft, clock: float) -> void:
	var roof := 0.0
	for building in estate.actors():
		if not building.fort and Terrain.distance(building.record.pos, craft.spot) < building.record.radius * 0.8:
			roof = Library.height(building.kind, maxi(building.level, 1)) * 0.7
	_dismiss(craft)
	craft.at.y = roof
	var inside := Terrain.inside(craft.spot)
	if fire.wet(craft.at):
		fire.splash(craft.at, clock, 1.2)
		return
	if roof > 0.0 or not inside:
		fire.burst_air(craft.at + Vector3(0, 0.1, 0), clock, 1.05)
		wear.air.throw(craft.at + Vector3(0, 0.1, 0), clock, 9, 0.7, Color("3f3b39"), craft.id % 97, 0.07)
		return
	var hull := Aircraft.wreck(craft.kind, _team(craft.style), craft.style)
	hull.transform = Transform3D(Basis(Vector3.UP, craft.yaw) * Basis(Vector3.RIGHT, 0.22 if craft.id % 2 else -0.22), craft.at)
	wear.wreck(craft.id, hull, craft.unit.get("radius", 30.0), clock, craft.style)


func _settle(craft: Craft, clock: float) -> void:
	craft.down = true
	craft.fell = clock
	craft.start = craft.at
	craft.start.y = 0.045
	craft.fast = 0.0
	craft.tumble = Basis(Vector3.RIGHT, 0.20 if craft.id % 2 else -0.20) * Basis(Vector3.BACK, -0.07)
	wear.air.burst("puff", craft.at, clock, 2.0, craft.id)
	wear.air.throw(craft.at, clock, 3, 0.35, Color("57493a"), craft.id % 97, 0.035)
	craft.flame = wear.air.plume("ember", craft.start, clock, 0.8, 0.8)


func _lie(craft: Craft, clock: float) -> bool:
	var age := clock - craft.fell
	if age >= LIES:
		return false
	craft.at = craft.start - Vector3(0, smoothstep(LIES - SINKS, LIES, age) * 0.35, 0)
	craft.up = 0.0
	if _window.has_point(_sight * craft.spot):
		_pose(craft, Basis(Vector3.UP, craft.yaw) * craft.tumble * Aircraft.lean(craft.kind, craft.fast, 0.0, craft.up), craft.arms, clock)
	else:
		herd.leave(craft.stall)
	return true


## Aircraft on their way down or lying there, for tests.
func falling() -> int:
	return _falling.size()
