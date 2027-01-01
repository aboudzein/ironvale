extends Node3D
## Every vehicle, squad and ore truck the player can see, of both sides. The
## simulation moves in fixed ticks. This draws each unit between its last two
## ticks, so motion is smooth at any frame rate and any game speed.
##
## Vehicles have no nodes of their own. One posed model per kind, mark and side is
## copied into shared draw calls, which is what keeps three hundred of them cheap.
## A vehicle gets its own model only while it is being refitted, and hands it over
## when it is destroyed. Squads and trucks bring their own moving meshes.
const Arsenal = preload("res://client/models/arsenal.gd")
const Bores = preload("bores.gd")
const Camera = preload("res://client/input/camera.gd")
const Detail = preload("res://client/terrain/detail.gd")
const Details = preload("res://client/world/details.gd")
const Harvester = preload("res://client/models/harvester.gd")
const Herd = preload("herd.gd")
const Installation = preload("res://client/world/installation.gd")
const Library = preload("res://client/models/library.gd")
const Livery = preload("livery.gd")
const RunningGear = preload("res://client/models/running_gear.gd")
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
## Below this zoom a soldier is a few pixels tall, and poses on every other frame.
const SMALL := 0.55

class Actor:
	var id := 0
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
	var released := -INF
	var door := Vector3.INF
	var rig: Installation
	var next: Node3D
	var weld := {}
	var alive := FIGURES
	# Time that passed while its pose was left alone.
	var skipped := 0.0
	var health := 0
	var phase := 0.0
	var radius := 40.0
	var named := 0
	# A parked vehicle's parts in the world, kept until it stirs.
	var parked: Array[Transform3D] = []
	var faced := INF
	var rested := -INF
	var motion := Color()


## One model of a kind, posed again for each vehicle that looks like it.
class Posed:
	var model: Node3D
	var body: MeshInstance3D
	var turret: MeshInstance3D
	var parts: Array[MeshInstance3D] = []
	var pad: MeshInstance3D
	var pens: Array[Herd.Pen] = []
	var mount := Vector3.ZERO


var herd := Herd.new()
var tracks := Tracks.new()
## Set by the field: wear owns smoke, sparks and wrecks.
var wear
## Given a building id, the place its new units come from, or INF.
var doorway: Callable
var drawn := 0
var _game
var _camera: Camera
var _poses := {}
var _actors := {}
var _trucks := {}
var _fallen: Array[Dictionary] = []
var _frame := 0
var _stamp := -1.0
var _from := 0.0
var _blend := 1.0


func setup(game, camera: Camera) -> void:
	_game = game
	_camera = camera
	add_child(herd)
	add_child(tracks)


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
	pose.turret.rotation.y = actor.aim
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
func present(events: Array, clock: float, show_at: float, dt: float) -> void:
	_frame += 1
	var ticked: bool = _game.time != _stamp
	var from: float = _stamp if _stamp >= 0.0 else _game.time
	_stamp = _game.time
	if ticked:
		_from = from
	_blend = clampf((show_at - _from) / maxf(_game.time - _from, 0.0001), 0.0, 1.0)
	var released := {}
	for event: Dictionary in events:
		match event.type:
			"trained": released[event.id] = event.get("site", 0)
			"left": released[event.id] = event.bunker
			"shot":
				var shooter: Actor = _actors.get(event.id)
				if shooter:
					shooter.shot = clock
					shooter.volley += 1
			"destroy", "truck_lost": _lose(event, clock)
	herd.begin(clock)
	if dt > 0.0:
		tracks.begin(dt)
	drawn = 0
	var view := _camera.field_rect().grow(70.0 * _camera.zoom + 40.0)
	for unit: Dictionary in _game.units:
		var actor: Actor = _actors.get(unit.id)
		if unit.inside:
			if actor:
				_duck(actor, unit, clock)
			continue
		if unit.owner != "player" and not _game.sees(unit.pos):
			continue
		if actor == null:
			actor = _enlist(unit)
			_actors[unit.id] = actor
			if released.has(unit.id):
				_release(actor, released[unit.id], clock)
		elif actor.level != unit.level:
			_regear(actor, unit)
		actor.named = _frame
		var shown := view.has_point(_camera.to_screen(actor.spot))
		if actor.squad and actor.node.visible == shown and _at_ease(actor, unit, clock):
			actor.skipped += dt
			continue
		if _resting(actor, unit):
			if shown:
				_line_up(actor)
			continue
		_follow(actor, unit, ticked, dt)
		_march(actor, unit, clock, dt, shown)
	for truck: Dictionary in _game.trucks:
		if Terrain.inside(truck.pos) and (truck.owner == "player" or _game.sees(truck.pos)):
			_haul(truck, clock, ticked, dt)
	for group: Dictionary in [_actors, _trucks]:
		for id: int in group.keys():
			if group[id].named != _frame:
				_dismiss(group[id])
				group.erase(id)
	_bury(clock, dt)
	herd.finish()
	if dt > 0.0:
		tracks.finish()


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
			pose.parts.append(part)
		Details.ground(pose.model, SHADE.get(kind, 0.40), "vehicle")
		pose.pad = pose.model.get_node("Contact")
		for part in pose.parts:
			pose.pens.append(herd.pen_for(part.mesh))
		pose.pens.append(herd.pen_for(pose.pad.mesh, false))
		_poses[key] = pose
	return _poses[key]


func _enlist(unit: Dictionary) -> Actor:
	var actor := Actor.new()
	actor.id = unit.id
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
	if actor.squad:
		actor.node = Library.unit(unit.kind, unit.level, actor.style)
		if Detail.light:
			# The soft shade under their feet is enough on a small graphics chip.
			for part in actor.node.get_children():
				if part is GeometryInstance3D:
					part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(actor.node)
	else:
		actor.pose = _posed(unit.kind, unit.level, actor.style)
	return actor


static func _standing(unit: Dictionary) -> int:
	return ceili(float(unit.hp) / unit.max_hp * FIGURES)


func _regear(actor: Actor, unit: Dictionary) -> void:
	actor.level = unit.level
	if not actor.squad:
		_unrig(actor)
		actor.pose = _posed(unit.kind, unit.level, actor.style)


func _release(actor: Actor, site: int, clock: float) -> void:
	var door: Vector3 = doorway.call(site) if doorway.is_valid() else Vector3.INF
	if not door.is_finite() or door.distance_to(actor.at) > 2.6:
		return
	actor.released = clock
	if actor.squad:
		actor.door = door
	else:
		actor.gate = door


func _dismiss(actor: Actor) -> void:
	_unrig(actor)
	if not actor.weld.is_empty():
		wear.air.drop(actor.weld.arc)
		wear.air.drop(actor.weld.spray)
	if actor.node:
		actor.node.free()
		actor.node = null


# Motion -----------------------------------------------------------------------

func _follow(actor: Actor, unit: Dictionary, ticked: bool, dt: float) -> void:
	if ticked:
		# A loaded game or a sudden placement must not slide across the map.
		var leap := Terrain.distance(actor.after, unit.pos) > 90.0
		actor.before = unit.pos if leap else actor.after
		actor.after = unit.pos
	actor.spot = actor.before.lerp(actor.after, _blend)
	var at := Camera.ground(actor.spot)
	var step := at.distance_to(Vector3(actor.at.x, 0, actor.at.z))
	actor.at = at
	if dt > 0.0:
		step = minf(step, dt * 6.0)
		actor.walked += step
		actor.pace = lerpf(actor.pace, step / dt, 1.0 - exp(-14.0 * dt))


func _march(actor: Actor, unit: Dictionary, clock: float, dt: float, shown: bool) -> void:
	var turn := 1.0 - exp(-18.0 * dt)
	if unit.moving:
		actor.yaw = lerp_angle(actor.yaw, Bores.yaw(unit.angle), turn)
	var age := clock - actor.shot
	# A gun keeps its bearing in a fight and returns to the front on the road.
	var bearing := Bores.yaw(unit.aim) - actor.yaw
	if age > 1.6 and (unit.moving or not is_finite(actor.shot)):
		bearing = 0.0
	actor.aim = lerp_angle(actor.aim, bearing, 1.0 - exp(-(22.0 if age < 0.4 else 7.0) * dt))
	_mended(actor, unit, clock)
	if actor.squad:
		_squad(actor, unit, clock, dt, age, shown)
		return
	var place := Transform3D(Basis(Vector3.UP, actor.yaw), actor.at)
	if actor.gate.is_finite():
		var u := (clock - actor.released) / Workshop.ROLLOUT_SECONDS
		if u >= 1.0:
			actor.gate = Vector3.INF
		else:
			place = Workshop.leaving(actor.gate, actor.at, u, Bores.yaw(unit.angle))
			actor.yaw = place.basis.get_euler().y
			actor.at = place.origin
			actor.spot = Vector2(place.origin.x, place.origin.z * Terrain.ASPECT) * Camera.UNITS
	if dt > 0.0 and unit.moving:
		tracks.drive(actor.id, "tank" if actor.kind == "vanguard" else actor.kind, actor.spot, actor.own, dt)
	if unit.refitting:
		_refit(actor, unit, place, clock)
		return
	_unrig(actor)
	if not shown:
		return
	var pace := clampf(actor.pace / 2.0, 0.0, 1.0)
	var kick := 1.0 - smoothstep(0.0, 0.20, age)
	var pose := actor.pose
	var motion := Color(actor.walked, kick, pace, 0.0)
	var still: bool = pace < 0.01 and kick <= 0.0 and not unit.moving and not actor.gate.is_finite() \
		and absf(angle_difference(actor.aim, bearing)) < 0.002
	if not still or actor.parked.is_empty():
		pose.turret.rotation = Vector3(0, actor.aim, 0)
		RunningGear.rock(pose.body, pose.turret, actor.walked, pace, kick, clock + actor.phase)
		actor.parked.clear()
		for part in pose.parts:
			actor.parked.append(place * part.transform)
		actor.parked.append(place * pose.pad.transform)
	actor.motion = motion
	_line_up(actor)
	if still:
		actor.faced = unit.aim
		actor.rested = actor.shot
	else:
		actor.parked.clear()


## Soldiers standing about breathe and look around. Two frames in three can go by
## without asking them to.
func _at_ease(actor: Actor, unit: Dictionary, clock: float) -> bool:
	return (_frame + actor.id) % 3 != 0 and not unit.moving and unit.hp == actor.health and unit.pos == actor.before \
		and actor.before == actor.after and clock - actor.shot > 1.5 and not unit.mending and not actor.door.is_finite()


## A parked vehicle that nobody has ordered, aimed or touched since. Most of a
## large army is, and these need nothing but their place in the draw calls.
func _resting(actor: Actor, unit: Dictionary) -> bool:
	return not actor.parked.is_empty() and not unit.moving and unit.aim == actor.faced and actor.shot == actor.rested \
		and unit.pos == actor.after and not unit.mending and not unit.refitting and actor.level == unit.level


func _line_up(actor: Actor) -> void:
	drawn += 1
	var pens := actor.pose.pens
	for i in pens.size():
		herd.put(pens[i], actor.parked[i], actor.motion)


func _squad(actor: Actor, unit: Dictionary, clock: float, dt: float, age: float, shown: bool) -> void:
	var node := actor.node
	node.transform = Transform3D(Basis(Vector3.UP, actor.yaw), actor.at)
	if actor.door.is_finite():
		# They file out of the door while the order already counts from outside.
		var u := (clock - actor.released) / MARCH_OUT
		if u >= 1.0:
			actor.door = Vector3.INF
		else:
			var path := actor.door.lerp(actor.at, u)
			node.position = path
			actor.yaw = lerp_angle(actor.yaw, -Vector2(actor.at.x - actor.door.x, actor.at.z - actor.door.z).angle(), 0.4)
			actor.walked += actor.door.distance_to(actor.at) / MARCH_OUT * dt
			actor.pace = 0.95
			actor.at = path
			actor.spot = Vector2(path.x, path.z * Terrain.ASPECT) * Camera.UNITS
	var alive := _standing(unit)
	var changed := alive != actor.alive or actor.skipped > 0.25
	actor.alive = alive
	actor.health = unit.hp
	node.visible = shown or changed
	if not node.visible:
		actor.skipped += dt
		return
	drawn += 1
	if _camera.zoom < SMALL and not changed and (_frame + actor.id) % 2:
		actor.skipped += dt
		return
	dt += actor.skipped
	actor.skipped = 0.0
	var doing := "stand"
	if unit.moving or actor.door.is_finite():
		doing = "walk"
	elif age < 0.9:
		doing = "fire"
	elif unit.order.type in ["mend", "repair", "capture"]:
		doing = "mend"
	_drill(actor, doing, clock, dt, age)


func _drill(actor: Actor, doing: String, clock: float, dt: float, age: float) -> void:
	Library.animate_unit(actor.node, {"walked": actor.walked, "speed": actor.pace, "alive": actor.alive, "aim": actor.aim,
		"shot_age": minf(age, 100.0), "doing": doing, "phase": actor.phase}, clock, dt)


## A squad that entered a Bunker this frame runs the last steps and drops in.
func _duck(actor: Actor, unit: Dictionary, clock: float) -> void:
	if not actor.squad:
		return
	var shelter: Dictionary = _game.find(unit.inside)
	if shelter.is_empty():
		return
	_actors.erase(actor.id)
	_fallen.append({"actor": actor, "start": clock, "life": DUCK, "into": Camera.ground(shelter.pos)})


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
		actor.node = Library.unit(actor.kind, actor.level, actor.style)
		actor.next = Library.unit(actor.kind, actor.level + 1, actor.style)
		actor.next.name = "NextMark"
		actor.rig = Installation.new()
		actor.node.add_child(actor.next)
		actor.node.add_child(actor.rig)
		add_child(actor.node)
		actor.rig.setup(actor.next, actor.node, Workshop.SIZES.get(actor.kind, Workshop.SIZES.tank), 0)
	drawn += 1
	actor.node.transform = place
	actor.rig.advance(unit.refit_progress, clock)
	herd.add(actor.pose.pad.mesh, place * actor.pose.pad.transform, Color(0, 0, 0, 0), false)


func _unrig(actor: Actor) -> void:
	if actor.rig:
		actor.node.free()
		actor.node = null
		actor.rig = null
		actor.next = null


# Losses -----------------------------------------------------------------------

func _lose(event: Dictionary, clock: float) -> void:
	var group := _trucks if event.type == "truck_lost" else _actors
	var actor: Actor = group.get(event.id)
	if actor == null:
		return
	group.erase(event.id)
	if actor.squad:
		actor.alive = 0
		wear.puff(actor.at, clock)
		_fallen.append({"actor": actor, "start": clock, "life": FALL})
		return
	var hull := actor.node if event.type == "truck_lost" else Library.unit(actor.kind, actor.level, actor.style)
	if event.type == "truck_lost":
		actor.node = null
	else:
		hull.transform = Transform3D(Basis(Vector3.UP, actor.yaw), actor.at)
		hull.get_node("Turret").rotation.y = actor.aim
	_dismiss(actor)
	wear.wreck(event.id, hull, actor.radius, clock, actor.style)


func _bury(clock: float, dt: float) -> void:
	for i in range(_fallen.size() - 1, -1, -1):
		var row := _fallen[i]
		var actor: Actor = row.actor
		var u: float = (clock - row.start) / row.life
		if u >= 1.0:
			_dismiss(actor)
			_fallen.remove_at(i)
		elif row.has("into"):
			actor.node.position = actor.at.lerp(row.into, smoothstep(0.0, 1.0, u))
			actor.walked += actor.at.distance_to(row.into) / DUCK * dt
			_drill(actor, "enter", clock, dt, 100.0)
		else:
			_drill(actor, "stand", clock, dt, 100.0)


# Ore trucks -------------------------------------------------------------------

func _haul(truck: Dictionary, clock: float, ticked: bool, dt: float) -> void:
	var actor: Actor = _trucks.get(truck.id)
	if actor and (actor.level != truck.level or actor.own != (truck.owner == "player")):
		_dismiss(actor)
		actor = null
	if actor == null:
		actor = Actor.new()
		actor.id = truck.id
		actor.kind = "harvester"
		actor.level = truck.level
		actor.own = truck.owner == "player"
		actor.style = "vale" if actor.own else "cinder"
		actor.node = Harvester.create(truck.level)
		if not actor.own:
			Livery.seize(actor.node)
		Details.ground(actor.node, 0.43, "vehicle")
		add_child(actor.node)
		actor.before = truck.pos
		actor.after = truck.pos
		actor.at = Camera.ground(truck.pos)
		actor.yaw = -truck.angle
		_trucks[truck.id] = actor
	actor.named = _frame
	var was := actor.at
	_follow(actor, truck, ticked, dt)
	actor.yaw = lerp_angle(actor.yaw, -truck.angle, 1.0 - exp(-24.0 * dt)) if dt > 0.0 else actor.yaw
	var forward := Vector3(cos(actor.yaw), 0, -sin(actor.yaw))
	var travel := clampf((actor.at - was).dot(forward), -dt * 3.0, dt * 3.0)
	actor.rolled += travel
	actor.node.transform = Transform3D(Basis(Vector3.UP, actor.yaw), actor.at)
	drawn += 1
	Harvester.animate(actor.node, actor.rolled, travel / dt if dt > 0.0 else 0.0,
		truck.state, truck.progress, truck.cargo, clock)
	if dt > 0.0:
		tracks.drive(actor.id, "harvester", actor.spot, actor.own, dt)
