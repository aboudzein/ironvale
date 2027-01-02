extends Node3D
## Every vehicle, squad and ore truck the player can see, of both sides. Aircraft
## are in wing.gd. The simulation moves in fixed ticks. This draws each unit between
## its last two ticks, so motion is smooth at any frame rate and any game speed.
##
## Vehicles have no nodes of their own. One model per kind, mark and side is copied
## into shared draw calls, which is what keeps three hundred of them cheap. A
## vehicle gets its own model only while it is being refitted, and hands it over
## when it is destroyed. Squads and trucks bring their own moving meshes.
##
## Most of an army is standing about. A unit that has come to rest falls asleep: it
## keeps its rows and its pose, and each frame only asks whether anything about it
## is different. Moving, firing, being hit, mended, refitted or uncovered by the
## fog wakes it on that same frame.
const Aloft = preload("sky.gd")
const Armada = preload("armada.gd")
const Arsenal = preload("res://client/models/arsenal.gd")
const Bores = preload("bores.gd")
const Camera = preload("res://client/input/camera.gd")
const Coat = preload("res://client/models/coat.gd")
const Detail = preload("res://client/terrain/detail.gd")
const Details = preload("res://client/world/details.gd")
const Eyes = preload("eyes.gd")
const Freighter = preload("res://client/models/freighter.gd")
const Gangway = preload("gangway.gd")
const Harvester = preload("res://client/models/harvester.gd")
const Forge = preload("res://client/models/forge.gd")
const Herd = preload("herd.gd")
const Infantry = preload("res://client/models/infantry.gd")
const Installation = preload("res://client/world/installation.gd")
const Library = preload("res://client/models/library.gd")
const Livery = preload("livery.gd")
const RunningGear = preload("res://client/models/running_gear.gd")
const Terminal = preload("res://client/models/structures/freight.gd")
const Terrain = preload("res://game/terrain.gd")
const Tracks = preload("tracks.gd")
const Workshop = preload("res://client/world/workshop.gd")
const SQUADS := ["rifle", "rocket", "engineer", "operator"]
const FIGURES := 5
## Footprints for the contact shadow, and the plot of a refit rig, in metres.
const SHADE := {"scout": 0.40, "tank": 0.40, "vanguard": 0.40, "siege": 0.48}
## Squads walk out of a door in this many seconds, and fall for this long.
const MARCH_OUT := 1.15
const FALL := 3.4
const DUCK := 0.55
## Seconds over the ramp into a Landing Craft.
const WADES := 1.1
## As small as the vehicles that a craft shows in its hold.
const STOWED := 0.23
## Below this zoom a soldier is a few pixels tall, and poses on every other frame.
const SMALL := 0.55
## Seconds for soldiers to lower their rifles and turn about, and for the fallen
## among them to lie down and fade.
const SETTLE := 1.6
const MOURN := 3.2
## Vehicles that can turn into wrecks on one frame.
const WRECKS := 2
const TRADES := ["mend", "repair", "capture"]
## How far past the edge freight drives, in metres, and the share of its stay each
## way takes.
const BEYOND := 1.1
const GONE := 0.34
## Seconds to back up to a door, and how far behind its middle a truck ends.
const DOCKS_IN := 1.2
const TAIL := 0.62

class Actor:
	var id := 0
	var unit: Dictionary
	var kind := ""
	var level := 1
	var style := ""
	var own := true
	var squad := false
	var node: Node3D
	var pose: Posed
	# The last two ticks on the map, and where it is drawn now.
	var before := Vector2.ZERO
	var after := Vector2.ZERO
	var at := Vector3.ZERO
	var spot := Vector2.ZERO
	var yaw := 0.0
	var aim := 0.0
	var walked := 0.0
	# Trucks back into their dock, so their wheels also turn the other way.
	var rolled := 0.0
	var pace := 0.0
	var shot := -INF
	var volley := 0
	var gate := Vector3.INF
	# The way the hall it was made in looks.
	var hall := Arsenal.YAW
	var released := -INF
	# Its way down the ramp of a Landing Craft.
	var way: Gangway
	var door := Vector3.INF
	var rig: Installation
	var next: Node3D
	var weld := {}
	var alive := FIGURES
	var health := 0
	var phase := 0.0
	var radius := 40.0
	# Rows in the shared draw calls. A squad has none.
	var stall: Herd.Stall
	# What animate_unit is told, filled in again for each pose.
	var state := {}
	var posed := 0.0
	# At rest until something happens, and out of the camera's sight.
	var asleep := false
	var veiled := true
	var dozed := false
	# When it last did anything that takes a while to settle.
	var stirred := -INF
	# Engineers take orders standing, and Vanguard is improved by its headquarters.
	var handy := false
	var plain := true
	var trade := ""
	# The last frame that saw this truck, and what it was doing.
	var named := 0
	var errand := ""
	# How far freight has backed up to its door.
	var berth := 0.0


## The parts every vehicle of one kind shares.
class Posed:
	var model: Node3D
	var body: MeshInstance3D
	var turret: MeshInstance3D
	var pens: Array[Herd.Pen] = []
	# Which pens hold the hull and the turret. The rest stand level.
	var hull := 0
	var gun := 1
	var pad := 2
	var mount := Vector3.ZERO
	var shade: Transform3D


var herd := Herd.new()
var tracks := Tracks.new()
## Set by the field: wear owns smoke, sparks and wrecks.
var wear
var armada
## When each of those who board now will stand in the hold, by id.
var arrivals := {}
# When the ramp of each craft is free for the next one.
var _ramps := {}
## Field Operators at work, with the map point their dish looks at. Set by the field.
var dishes := {}
## Given a building id, the place its new units come from, or INF.
var doorway: Callable
## Units that needed more than a glance this frame, for tests and timings.
var visited := 0
## Units under repair, as the last frame found them.
var mending: Array[Dictionary] = []
## Whether the game has moved on since the last frame, by how much, and how far
## along that step this frame is drawn. wing.gd draws by the same step.
var ticked := false
var clock := 0.0
var span := 0.0
var blend := 1.0
var _game
var _camera: Camera
var _poses := {}
var _actors := {}
var _trucks := {}
var _fallen: Array[Dictionary] = []
var _doomed: Array[Actor] = []
var _frame := 0
var _stamp := -1.0
var _from := 0.0
# The camera as one matrix, its last setting, and the field with room for models.
var _sight := Transform2D.IDENTITY
var _window := Rect2()
var _revision := -1
# The units on the field and those who are not, in the game's order.
var _roster: Array[Actor] = []
var _absent: Array[Dictionary] = []
var _strength := 0
var _newest := 0
var _fresh := false
var _kneeling := {}
var _moved_on := false


func setup(game, camera: Camera) -> void:
	_game = game
	_camera = camera
	add_child(herd)
	add_child(tracks)
	# The first wreck of the match should not have to wait for its burnt paint.
	for kind in ["scout", "tank", "siege"]:
		for style in ["vale", "cinder"]:
			var hull := Library.unit(kind, 1, style)
			Coat.new(hull, 1.3, style == "cinder", 7.5, true)
			hull.free()


func _exit_tree() -> void:
	for pose: Posed in _poses.values():
		pose.model.free()
	_poses.clear()


func find(id: int) -> Actor:
	return _actors.get(id, _trucks.get(id))


## Picking tests the meshes of whatever is drawn. A vehicle borrows the shared
## model, so use the answer before asking again.
func model_for_pick(id: int) -> Node3D:
	var actor := find(id)
	if actor == null:
		return null
	if actor.node:
		return actor.node
	var pose := actor.pose
	pose.model.transform = Transform3D(Basis(Vector3.UP, actor.yaw), actor.at)
	pose.turret.rotation = Vector3(0, actor.aim, 0)
	RunningGear.rock(pose.body, pose.turret, actor.walked, clampf(actor.pace / 2.0, 0.0, 1.0), 0.0, actor.posed + actor.phase)
	return pose.model


## Where a round leaves this unit on its way to `to`, in metres.
func muzzle(actor: Actor, to: Vector3) -> Vector3:
	if actor.squad:
		# One of the standing figures, a different one each time.
		var turn := actor.volley * 2.4 + actor.phase * 6.0
		var way := (to - actor.at).normalized()
		return actor.at + Vector3(cos(turn), 0, sin(turn)) * 0.15 + way * 0.12 + Vector3.UP * (0.17 if actor.kind == "rocket" else 0.125)
	var bores := Bores.of(actor.pose.turret.mesh)
	var facing := Basis(Vector3.UP, -Vector2(to.x - actor.at.x, to.z - actor.at.z).angle())
	return actor.at + actor.pose.mount + facing * bores[actor.volley % bores.size()]


# `show_at` is the moment to draw, one tick behind the simulation.
func present(events: Array, now: float, show_at: float, dt: float) -> void:
	clock = now
	_frame += 1
	ticked = _game.time != _stamp
	var from: float = _stamp if _stamp >= 0.0 else _game.time
	_stamp = _game.time
	if ticked:
		_from = from
	span = _game.time - _from
	blend = clampf((show_at - _from) / maxf(span, 0.0001), 0.0, 1.0)
	var released := {}
	var ashore := {}
	for event: Dictionary in events:
		match event.type:
			"trained": released[event.id] = event.get("site", 0)
			"left": released[event.id] = event.bunker
			"ashore":
				var turn := 0
				for unit: Dictionary in Gangway.order(event.ids.map(_game.find).filter(func(unit: Dictionary) -> bool: return not unit.is_empty()), event.pos):
					ashore[unit.id] = [event.craft, clock + turn * Gangway.TICKET]
					turn += 1
			"shot":
				var shooter: Actor = _actors.get(event.id)
				if shooter:
					if shooter.way:
						shooter.way.rush(clock)
					shooter.shot = clock
					shooter.volley += 1
					shooter.asleep = false
			"destroy", "truck_lost": _lose(event, clock)
			"hit", "entered", "refit", "boarded":
				# Nothing else would tell a sleeper that it was sent for, or a squad
				# that it lost somebody. A vehicle only burns once it is gone.
				var sleeper: Actor = _actors.get(event.id)
				if sleeper and sleeper.way:
					sleeper.way.rush(clock)
				if sleeper and (sleeper.squad or event.type != "hit"):
					sleeper.asleep = false
	# The first goes up on the frame it dies. Any others follow while less happens.
	for i in mini(_doomed.size(), WRECKS if _game.units.size() == _strength else 1):
		_wreck(_doomed.pop_front(), clock)
	if not dishes.is_empty() or not _kneeling.is_empty():
		_signal()
	if dt > 0.0:
		tracks.begin(dt)
	Infantry.beat(clock)
	visited = 0
	mending.clear()
	var panned := _look()
	# A sleeping enemy can only vanish when the player's sight changes.
	var uncovered: bool = _game.intel.revision != _revision
	_revision = _game.intel.revision
	if _game.units.size() != _strength or (_strength > 0 and _game.units[-1].id != _newest):
		_enroll()
	for actor in _roster:
		var unit := actor.unit
		if actor.asleep and not unit.moving and not unit.mending and (actor.own or not uncovered or Eyes.see(_game, unit)) \
				and (actor.plain or _quiet(actor, unit)):
			if not panned or _window.has_point(_sight * actor.spot) != actor.veiled:
				continue
		_visit(actor, unit, clock, dt)
	for unit in _absent:
		if unit.inside:
			continue
		if unit.owner == "player" or ((unit.moving or uncovered or _fresh) and Eyes.see(_game, unit)):
			var actor := _enlist(unit)
			_actors[unit.id] = actor
			_moved_on = true
			if released.has(unit.id):
				_release(actor, released[unit.id], clock)
			elif ashore.has(unit.id):
				_disembark(actor, ashore[unit.id][0], ashore[unit.id][1])
			_visit(actor, unit, clock, dt)
	_fresh = false
	if _moved_on:
		_moved_on = false
		_sort()
	for truck: Dictionary in _game.trucks:
		if Terrain.inside(truck.pos) and Eyes.see(_game, truck):
			_haul(truck, clock, dt)
	for id: int in _trucks.keys():
		if _trucks[id].named != _frame:
			_dismiss(_trucks[id])
			_trucks.erase(id)
	_bury(clock, dt)
	herd.finish(clock)
	if dt > 0.0:
		tracks.finish()


## Read the camera once. True when it moved since the last frame.
func _look() -> bool:
	var origin := _camera.to_screen(Vector2.ZERO)
	var sight := Transform2D(_camera.to_screen(Vector2(1024, 0)) / 1024.0 - origin / 1024.0,
		_camera.to_screen(Vector2(0, 1024)) / 1024.0 - origin / 1024.0, origin)
	var window := _camera.field_rect().grow(70.0 * _camera.zoom + 40.0)
	if sight == _sight and window == _window:
		return false
	_sight = sight
	_window = window
	return true


## Units joined or left the match. Let go of those who are no longer in it.
func _enroll() -> void:
	_strength = _game.units.size()
	_newest = _game.units[-1].id if _strength else 0
	_sort()
	if _roster.size() < _actors.size():
		var here := {}
		for actor in _roster:
			here[actor.id] = true
		for id: int in _actors.keys():
			if not here.has(id):
				_dismiss(_actors[id])
				_actors.erase(id)
	# A new enemy may already stand in plain sight.
	_fresh = true


## Who is drawn, and who is out of sight or in a Bunker, both in the game's order.
func _sort() -> void:
	_roster.clear()
	_absent.clear()
	for unit: Dictionary in _game.units:
		# Ships have no turret to turn and no ground to stand on. They get a file of their
		# own, as aircraft have.
		if Aloft.flies(unit) or Armada.sails(unit):
			continue
		var actor: Actor = _actors.get(unit.id)
		if actor:
			_roster.append(actor)
		else:
			_absent.append(unit)


## The rest of what can change about someone standing still, for the few units it
## can happen to without an event that says so.
func _quiet(actor: Actor, unit: Dictionary) -> bool:
	return unit.level == actor.level and (not actor.handy or unit.order.type == actor.trade)


func _visit(actor: Actor, unit: Dictionary, clock: float, dt: float) -> void:
	if unit.inside:
		_duck(actor, unit, clock)
		return
	if not actor.own and not Eyes.see(_game, unit):
		_dismiss(actor)
		_actors.erase(unit.id)
		_moved_on = true
		return
	if actor.level != unit.level:
		_regear(actor, unit)
	visited += 1
	if unit.mending:
		mending.append(unit)
	_follow(actor, unit, dt)
	_march(actor, unit, clock, dt)


# Bookkeeping ------------------------------------------------------------------

func _posed(kind: String, level: int, style: String) -> Posed:
	var key := [kind, level, style]
	if not _poses.has(key):
		var pose := Posed.new()
		pose.model = Library.unit(kind, level, style)
		pose.body = pose.model.get_node("Body")
		pose.turret = pose.model.get_node("Turret")
		pose.mount = pose.turret.position
		for part in pose.model.get_children():
			if part == pose.body:
				pose.hull = pose.pens.size()
			elif part == pose.turret:
				pose.gun = pose.pens.size()
			pose.pens.append(herd.pen_for(part.mesh))
		Details.ground(pose.model, SHADE.get(kind, 0.40), "vehicle")
		var contact: MeshInstance3D = pose.model.get_node("Contact")
		pose.shade = contact.transform
		pose.pad = pose.pens.size()
		pose.pens.append(herd.pen_for(contact.mesh, false))
		_poses[key] = pose
	return _poses[key]


func _enlist(unit: Dictionary) -> Actor:
	var actor := Actor.new()
	actor.id = unit.id
	arrivals.erase(unit.id)
	actor.kind = unit.kind
	actor.level = unit.level
	actor.own = unit.owner == "player"
	actor.style = "vale" if actor.own else "cinder"
	actor.squad = unit.kind in SQUADS
	actor.before = unit.pos
	actor.after = unit.pos
	actor.spot = unit.pos
	actor.at = Camera.ground(unit.pos)
	actor.yaw = Bores.yaw(unit.angle)
	actor.phase = fposmod(unit.id * 0.618034, 1.0)
	actor.radius = unit.get("radius", 40.0)
	actor.alive = _standing(unit)
	actor.health = unit.hp
	actor.unit = unit
	actor.handy = "mend" in unit.get("can", []) or "capture" in unit.get("can", [])
	actor.trade = unit.order.type
	actor.plain = not actor.handy and unit.kind != "vanguard"
	if actor.squad:
		actor.node = Library.unit(unit.kind, unit.level, actor.style)
		if Detail.light:
			# The soft shade under their feet is enough on a small graphics chip.
			for part in actor.node.get_children():
				if part is GeometryInstance3D:
					part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(actor.node)
	else:
		_arm(actor)
	return actor


func _arm(actor: Actor) -> void:
	if actor.stall:
		herd.leave(actor.stall)
	actor.pose = _posed(actor.kind, actor.level, actor.style)
	actor.stall = Herd.Stall.new(actor.pose.pens)


static func _standing(unit: Dictionary) -> int:
	return ceili(float(unit.hp) / unit.max_hp * unit.get("members", FIGURES))


func _regear(actor: Actor, unit: Dictionary) -> void:
	actor.level = unit.level
	if not actor.squad:
		_unrig(actor)
		_arm(actor)


func _release(actor: Actor, site: int, clock: float) -> void:
	var door: Vector3 = doorway.call(site) if doorway.is_valid() else Vector3.INF
	if not door.is_finite() or door.distance_to(actor.at) > 2.6:
		return
	actor.released = clock
	if actor.squad:
		actor.door = door
	else:
		actor.gate = door
		var works: Dictionary = _game.find(site)
		if works:
			actor.hall = Library.heading(works.kind, works.angle)


func _dismiss(actor: Actor) -> void:
	_unrig(actor)
	if actor.stall:
		herd.leave(actor.stall)
	if not actor.weld.is_empty():
		wear.air.drop(actor.weld.arc)
		wear.air.drop(actor.weld.spray)
	if actor.node:
		actor.node.free()
		actor.node = null


# Motion -----------------------------------------------------------------------

func _follow(actor: Actor, unit: Dictionary, dt: float) -> void:
	if ticked:
		# A loaded game or a sudden placement must not slide across the map.
		var leap := Terrain.distance(actor.after, unit.pos) > 90.0
		actor.before = unit.pos if leap else actor.after
		actor.after = unit.pos
	actor.spot = actor.before.lerp(actor.after, blend)
	var at := Camera.ground(actor.spot)
	if actor.way:
		# It comes off the ramp while the game already has it on the beach.
		var way := actor.way
		if unit.moving or _game.find(way.craft).get("moving", true):
			way.rush(clock)
		way.advance(at, clock)
		at = way.at
		actor.spot = Vector2(at.x, at.z * Terrain.ASPECT) * Camera.UNITS
		if not way.rushed:
			actor.yaw = way.yaw
		if way.over:
			actor.way = null
	var step := Vector2(at.x - actor.at.x, at.z - actor.at.z).length()
	actor.at = at
	if dt > 0.0:
		step = minf(step, dt * 6.0)
		actor.walked += step
		actor.pace = lerpf(actor.pace, step / dt, 1.0 - exp(-14.0 * dt))


func _march(actor: Actor, unit: Dictionary, clock: float, dt: float) -> void:
	var shown := _window.has_point(_sight * actor.spot) and not (actor.way and actor.way.waits(clock))
	# Nobody watched it turn while it was out of view. Show where that has led.
	var span := maxf(0.0, clock - actor.posed) if actor.veiled else dt
	if unit.moving:
		actor.yaw = lerp_angle(actor.yaw, Bores.yaw(unit.angle), 1.0 - exp(-18.0 * dt))
	var age := clock - actor.shot
	# A gun keeps its bearing in a fight and returns to the front on the road.
	var bearing := Bores.yaw(unit.aim) - actor.yaw
	if age > 1.6 and (unit.moving or not is_finite(actor.shot)):
		bearing = 0.0
	if _kneeling.has(actor.id):
		bearing = Bores.bearing(unit.pos, _kneeling[actor.id]) - actor.yaw
	actor.aim = lerp_angle(actor.aim, bearing, 1.0 - exp(-(22.0 if age < 0.4 else 7.0) * span))
	if unit.mending or not actor.weld.is_empty():
		_mended(actor, unit, clock)
	# It stands where the game has it, with nothing left to finish.
	var placed: bool = actor.way == null and not unit.moving and not unit.mending and actor.before == actor.after and actor.pace < 0.01
	if actor.squad:
		_squad(actor, unit, clock, dt, age, shown, placed)
		return
	var place := Transform3D(Basis(Vector3.UP, actor.yaw), actor.at)
	if actor.way:
		place.basis = place.basis.scaled(Vector3.ONE * actor.way.size)
	if actor.gate.is_finite():
		placed = false
		var u := (clock - actor.released) / Workshop.ROLLOUT_SECONDS
		if u >= 1.0:
			actor.gate = Vector3.INF
		else:
			place = Workshop.leaving(actor.gate, actor.at, u, Bores.yaw(unit.angle), actor.hall)
			actor.yaw = place.basis.get_euler().y
			actor.at = place.origin
			actor.spot = Vector2(place.origin.x, place.origin.z * Terrain.ASPECT) * Camera.UNITS
	if dt > 0.0 and unit.moving:
		tracks.drive(actor.id, "tank" if actor.kind == "vanguard" else actor.kind, actor.spot, actor.own, dt)
	actor.health = unit.hp
	actor.posed = clock
	actor.asleep = false
	if unit.refitting:
		_refit(actor, unit, place, clock)
		return
	_unrig(actor)
	actor.veiled = not shown
	var kick := 1.0 - smoothstep(0.0, 0.20, age)
	actor.asleep = placed and kick <= 0.0 and absf(angle_difference(actor.aim, bearing)) < 0.002
	if not shown:
		herd.leave(actor.stall)
		return
	_arrange(actor, place, clampf(actor.pace / 2.0, 0.0, 1.0), kick, clock)
	herd.enter(actor.stall)


func _arrange(actor: Actor, place: Transform3D, pace: float, kick: float, clock: float) -> void:
	var pose := actor.pose
	var poses := actor.stall.poses
	var rest := RunningGear.sway(actor.walked, pace, kick, clock + actor.phase, actor.aim)
	var lift := Vector3(0, rest.y, 0)
	var tilt := Basis.from_euler(Vector3(rest.x, 0, rest.z))
	poses.fill(place)
	poses[pose.hull] = place * Transform3D(tilt, lift)
	poses[pose.gun] = place * Transform3D(Basis.from_euler(RunningGear.leaning(rest, actor.aim)), tilt * pose.mount + lift)
	poses[pose.pad] = place * pose.shade
	actor.stall.motion = Color(actor.walked, kick, pace, 0.0)


func _squad(actor: Actor, unit: Dictionary, clock: float, dt: float, age: float, shown: bool, placed: bool) -> void:
	var node := actor.node
	var at := actor.at
	if actor.dozed:
		# It woke just now, and turns from here at its own pace.
		actor.dozed = false
		actor.posed = clock - dt
	if actor.door.is_finite():
		# They file out of the door while the order already counts from outside.
		var u := (clock - actor.released) / MARCH_OUT
		if u >= 1.0:
			actor.door = Vector3.INF
		else:
			at = actor.door.lerp(actor.at, u)
			actor.yaw = lerp_angle(actor.yaw, -Vector2(actor.at.x - actor.door.x, actor.at.z - actor.door.z).angle(), 0.4)
			actor.walked += actor.door.distance_to(actor.at) / MARCH_OUT * dt
			actor.pace = 0.95
			actor.at = at
			actor.spot = Vector2(at.x, at.z * Terrain.ASPECT) * Camera.UNITS
	node.transform = Transform3D(Basis(Vector3.UP, actor.yaw), at)
	if actor.way:
		node.transform.basis = node.transform.basis.scaled(Vector3.ONE * lerpf(0.6, 1.0, actor.way.size))
	var busy: bool = unit.order.type in TRADES
	if unit.moving or unit.order.type != actor.trade or age < 0.9 or actor.door.is_finite():
		actor.stirred = maxf(actor.stirred, clock)
		actor.trade = unit.order.type
	if unit.hp != actor.health:
		actor.stirred = clock + MOURN - SETTLE
		actor.health = unit.hp
	var alive := _standing(unit)
	var changed := alive != actor.alive
	actor.alive = alive
	# A dish blinks for as long as it has a connection.
	var linked := _kneeling.has(actor.id)
	if linked:
		actor.stirred = maxf(actor.stirred, clock)
	actor.asleep = placed and clock - actor.stirred > SETTLE
	# Whoever falls out of view has fallen by the time the camera comes back.
	node.visible = (shown or changed) and not (actor.way and actor.way.waits(clock))
	if not node.visible:
		actor.veiled = true
		return
	if _camera.zoom < SMALL and not changed and not actor.veiled and not actor.asleep and (_frame + actor.id) % 2:
		return
	var doing := "stand"
	if unit.moving or actor.door.is_finite() or actor.way:
		doing = "walk"
	elif age < 0.9:
		doing = "fire"
	elif linked:
		doing = "hack"
	elif busy:
		doing = "mend"
	_drill(actor, doing, clock, age)
	actor.veiled = false
	actor.dozed = actor.asleep


## The time since the last pose is how far soldiers have turned, aimed or fallen.
func _drill(actor: Actor, doing: String, clock: float, age: float) -> void:
	var state := actor.state
	state.walked = actor.walked
	state.speed = actor.pace
	state.alive = actor.alive
	state.aim = actor.aim
	state.shot_age = minf(age, 100.0)
	state.doing = doing
	state.phase = actor.phase
	state.live = true
	Library.animate_unit(actor.node, state, clock, maxf(0.0, clock - actor.posed))
	actor.posed = clock


## Operators who started or ended a connection since the last frame.
func _signal() -> void:
	for list: Dictionary in [dishes, _kneeling]:
		for id: int in list:
			if dishes.get(id) != _kneeling.get(id) and _actors.has(id):
				_actors[id].asleep = false
	_kneeling = dishes.duplicate()


## A squad that entered a Bunker this frame runs the last steps and drops in.
func _duck(actor: Actor, unit: Dictionary, clock: float) -> void:
	var shelter: Dictionary = _game.find(unit.inside)
	if shelter.is_empty():
		return
	var deck: Vector3 = armada.deck(shelter.id, clock, actor.id) if Armada.sails(shelter) else Vector3.INF
	if not actor.squad and not deck.is_finite():
		_dismiss(actor)
		_actors.erase(actor.id)
		_moved_on = true
		return
	_actors.erase(actor.id)
	_moved_on = true
	if actor.squad:
		actor.node.visible = true
	else:
		_unrig(actor)
	var start := clock
	if deck.is_finite():
		# Two who arrive together go aboard one behind the other.
		start = maxf(clock, _ramps.get(shelter.id, clock))
		_ramps[shelter.id] = start + Gangway.TICKET
		arrivals[actor.id] = start + WADES * 0.9
	_fallen.append({"actor": actor, "start": start, "life": WADES if deck.is_finite() else DUCK, "into": deck if deck.is_finite() else Camera.ground(shelter.pos)})


func _mended(actor: Actor, unit: Dictionary, clock: float) -> void:
	if unit.mending == actor.weld.is_empty():
		if unit.mending:
			actor.weld = {"arc": wear.air.plume("weld", actor.at, clock, 1.0, 0.8), "spray": wear.air.plume("spray", actor.at, clock)}
		else:
			wear.air.stop(actor.weld.arc, clock)
			wear.air.stop(actor.weld.spray, clock)
			actor.weld = {}
	if not actor.weld.is_empty():
		# The torch moves along the hull a seam at a time.
		var seam := floorf(clock * 0.9 + actor.phase * 7.0)
		var spot := actor.at + Basis(Vector3.UP, actor.yaw) * Vector3(0.24 * sin(seam * 2.1), 0.22 + 0.08 * sin(seam), 0.20 * signf(sin(seam * 1.3)))
		wear.air.move(actor.weld.arc, spot)
		wear.air.move(actor.weld.spray, spot)


# The rig closes over the old mark and opens on the new one.
func _refit(actor: Actor, unit: Dictionary, place: Transform3D, clock: float) -> void:
	if actor.rig == null:
		# The rig carries the vehicle now. Only its shadow stays in the rows.
		herd.leave(actor.stall)
		actor.stall = Herd.Stall.new([actor.pose.pens[actor.pose.pad]] as Array[Herd.Pen])
		actor.node = Library.unit(actor.kind, actor.level, actor.style)
		actor.next = Library.unit(actor.kind, actor.level + 1, actor.style)
		actor.next.name = "NextMark"
		actor.rig = Installation.new()
		actor.node.add_child(actor.next)
		actor.node.add_child(actor.rig)
		add_child(actor.node)
		actor.rig.setup(actor.next, actor.node, Workshop.SIZES.get(actor.kind, Workshop.SIZES.tank), 0)
	actor.node.transform = place
	actor.rig.advance(unit.refit_progress, clock)
	actor.stall.poses[0] = place * actor.pose.shade
	herd.enter(actor.stall)


func _unrig(actor: Actor) -> void:
	if actor.rig:
		actor.node.free()
		actor.node = null
		actor.rig = null
		actor.next = null
		_arm(actor)


# Losses -----------------------------------------------------------------------

func _lose(event: Dictionary, clock: float) -> void:
	var group := _trucks if event.type == "truck_lost" else _actors
	var actor: Actor = group.get(event.id)
	if actor == null:
		return
	group.erase(event.id)
	if actor.way:
		# It falls where the game had it.
		actor.at = Camera.ground(event.pos)
	if actor.squad:
		actor.alive = 0
		actor.node.transform = Transform3D(Basis(Vector3.UP, actor.yaw), actor.at)
		actor.node.visible = true
		actor.posed = clock
		wear.puff(actor.at, clock)
		_fallen.append({"actor": actor, "start": clock, "life": FALL})
		return
	_doomed.append(actor)


## A wreck takes most of a millisecond to make. After a strike on a column the last
## ones stand for a few frames more before their turn comes.
func _wreck(actor: Actor, clock: float) -> void:
	var hull := actor.node
	if actor.pose:
		hull = Library.unit(actor.kind, actor.level, actor.style)
		hull.transform = Transform3D(Basis(Vector3.UP, actor.yaw), actor.at)
		hull.get_node("Turret").rotation.y = actor.aim
	else:
		actor.node = null
	_dismiss(actor)
	wear.wreck(actor.id, hull, actor.radius, clock, actor.style)


func _bury(clock: float, dt: float) -> void:
	for i in range(_fallen.size() - 1, -1, -1):
		var row := _fallen[i]
		var actor: Actor = row.actor
		var u: float = maxf(0.0, (clock - row.start) / row.life)
		if u >= 1.0:
			_dismiss(actor)
			_fallen.remove_at(i)
		elif not _window.has_point(_sight * actor.spot):
			if actor.squad:
				actor.node.visible = false
			else:
				herd.leave(actor.stall)
		elif not actor.squad:
			_board(actor, row.into, u, clock, dt)
		elif row.has("into"):
			actor.node.visible = true
			actor.node.position = actor.at.lerp(row.into, smoothstep(0.0, 1.0, u))
			if row.life == WADES:
				actor.node.scale = Vector3.ONE * lerpf(1.0, 0.6, u)
			actor.walked += actor.at.distance_to(row.into) / DUCK * dt
			_drill(actor, "enter", clock, 100.0)
		else:
			actor.node.visible = true
			_drill(actor, "stand", clock, 100.0)


func _disembark(actor: Actor, craft: int, when: float) -> void:
	var foot: Vector3 = armada.deck(craft, clock)
	if not foot.is_finite():
		return
	var ship = armada.find(craft)
	actor.way = Gangway.new(craft, foot, ship.yaw, when)
	actor.at = foot


## Is it still in the hold, although the game has it on the beach already?
func waits(id: int) -> bool:
	var actor: Actor = _actors.get(id)
	return actor != null and actor.way != null and actor.way.waits(clock)


## A vehicle drives over the ramp onto the deck.
func _board(actor: Actor, deck: Vector3, u: float, clock: float, dt: float) -> void:
	var way := Vector2(deck.x - actor.at.x, deck.z - actor.at.z)
	actor.yaw = lerp_angle(actor.yaw, -way.angle(), 1.0 - exp(-9.0 * dt))
	actor.walked += way.length() / WADES * dt if u > 0.0 else 0.0
	_arrange(actor, Transform3D(Basis(Vector3.UP, actor.yaw).scaled(Vector3.ONE * lerpf(1.0, STOWED, u)), actor.at.lerp(deck, smoothstep(0.0, 1.0, u))), 0.5, 0.0, clock)
	herd.enter(actor.stall)


# Trucks -----------------------------------------------------------------------

func _haul(truck: Dictionary, clock: float, dt: float) -> void:
	var actor: Actor = _trucks.get(truck.id)
	if actor and (actor.level != truck.level or actor.own != (truck.owner == "player")):
		_dismiss(actor)
		actor = null
	if actor == null:
		actor = Actor.new()
		actor.id = truck.id
		actor.kind = "freighter" if truck.kind == "freight" else "harvester"
		actor.level = truck.level
		actor.own = truck.owner == "player"
		actor.style = "vale" if actor.own else "cinder"
		if actor.kind == "freighter":
			actor.node = Freighter.create(Forge.BLUE if actor.own else Forge.CRIMSON, actor.style)
		else:
			actor.node = Harvester.create(truck.level)
			if not actor.own:
				Livery.seize(actor.node)
		Details.ground(actor.node, Freighter.CONTACT if actor.kind == "freighter" else 0.43, "vehicle")
		add_child(actor.node)
		actor.before = truck.pos
		actor.after = truck.pos
		actor.at = Camera.ground(truck.pos)
		actor.yaw = -truck.angle
		_trucks[truck.id] = actor
	actor.named = _frame
	if actor.asleep and truck.pos == actor.after and truck.state == actor.errand:
		return
	visited += 1
	var was := actor.at
	_follow(actor, truck, dt)
	actor.yaw = lerp_angle(actor.yaw, -truck.angle, 1.0 - exp(-24.0 * dt)) if dt > 0.0 else actor.yaw
	var forward := Vector3(cos(actor.yaw), 0, -sin(actor.yaw))
	var travel := clampf((actor.at - was).dot(forward), -dt * 3.0, dt * 3.0)
	actor.rolled += travel
	if dt > 0.0:
		tracks.drive(actor.id, "harvester", actor.spot, actor.own, dt)
	actor.asleep = false
	if actor.kind == "freighter":
		_ship(actor, truck, travel, clock, dt)
		return
	actor.node.transform = Transform3D(Basis(Vector3.UP, actor.yaw), actor.at)
	if not _window.has_point(_sight * actor.spot):
		return
	Harvester.animate(actor.node, actor.rolled, travel / dt if dt > 0.0 else 0.0,
		truck.state, truck.progress, truck.cargo, clock)
	# One that waits for a road or for ore has nothing to show but itself.
	actor.errand = truck.state
	actor.asleep = truck.state in ["idle", "blocked"] and actor.before == actor.after and actor.pace < 0.01 \
		and absf(angle_difference(actor.yaw, -truck.angle)) < 0.002



## Freight leaves the map. While the game has the truck stand at the edge to trade,
## it drives on out of sight and comes back with what it got. At home it backs up to
## a door of its Terminal, wherever the game keeps it meanwhile.
func _ship(actor: Actor, truck: Dictionary, travel: float, clock: float, dt: float) -> void:
	var home: Dictionary = _game.find(truck.home)
	var parked: bool = truck.state in ["idle", "loading", "unloading"] and not home.is_empty() and home.ready
	actor.berth = move_toward(actor.berth, float(parked), dt / DOCKS_IN)
	if actor.errand == "":
		actor.berth = float(parked)
	var place := Transform3D(Basis(Vector3.UP, actor.yaw), actor.at)
	if actor.berth > 0.0 and not home.is_empty():
		var door := _berth(home, truck.id)
		place = place.interpolate_with(door, smoothstep(0.0, 1.0, actor.berth))
	actor.node.visible = true
	if truck.state == "trading":
		place = _offstage(actor, truck, place)
	actor.node.transform = place
	actor.errand = truck.state
	actor.asleep = (truck.state == "idle" and actor.berth >= 1.0 or truck.state == "blocked") and actor.before == actor.after and actor.pace < 0.01 \
		and absf(angle_difference(actor.yaw, -truck.angle)) < 0.002
	if not _window.has_point(_sight * actor.spot):
		return
	# Alloy one way, money the other. The goods change hands while nobody can see it.
	var bill: Dictionary = truck.rig.bill
	var cargo: float = truck.cargo
	if truck.state == "trading":
		cargo = float((bill.way == "sell") == (truck.progress < 0.5))
	Freighter.load(actor.node, cargo, "alloy" if cargo > 0.0 else ("" if parked or bill.is_empty() else "credits"))
	Freighter.drive(actor.node, actor.rolled, travel / dt if dt > 0.0 else 0.0, clock)


## Where a truck stands with its tail at one of the Terminal's doors.
func _berth(home: Dictionary, id: int) -> Transform3D:
	var docks: Array = Terminal.DOCKS[clampi(home.level, 1, 3) - 1]
	var door: Vector3 = docks[maxi(0, home.freight.find(id)) % docks.size()]
	return Transform3D(Basis(Vector3.UP, Library.heading(home.kind, home.angle)), Camera.ground(home.pos)) \
		* Transform3D(Basis(Vector3.UP, -PI * 0.5), door + Vector3(0, 0, TAIL))


## Past the nearest side of the map and back. The rim itself lies under a strip of
## fog, so the truck fades into that.
func _offstage(actor: Actor, truck: Dictionary, place: Transform3D) -> Transform3D:
	var out := Terrain.WORLD
	var side := Vector2(-1 if truck.pos.x < out.x - truck.pos.x else 1, 0)
	var far := minf(truck.pos.x, out.x - truck.pos.x)
	var down := minf(truck.pos.y, out.y - truck.pos.y) / Terrain.ASPECT
	if down < far:
		side = Vector2(0, -1 if truck.pos.y < out.y - truck.pos.y else 1)
	var beyond := BEYOND + minf(far, down) / Camera.UNITS
	var u: float = truck.progress
	var away := smoothstep(0.0, GONE, u) * (1.0 - smoothstep(1.0 - GONE, 1.0, u)) * beyond
	actor.node.visible = away < beyond * 0.98
	actor.yaw = -side.angle() if u < 0.5 else PI - side.angle()
	return Transform3D(Basis(Vector3.UP, actor.yaw), place.origin + Vector3(side.x, 0, side.y) * away)
