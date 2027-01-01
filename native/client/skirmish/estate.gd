extends Node3D
## Every building the player can see, of both sides, at every point of its life.
## library.gd makes the models and wear.gd shows construction, damage, darkness
## and ruins. This decides what is in view, points the guns, runs the chimneys
## and keeps what the player last saw of the Union.
##
## A scouted building that leaves sight stays as its last known shape, unlit and
## still. It shows no health, fire or work, because the player can't know them.
const Arsenal = preload("res://client/models/arsenal.gd")
const Bores = preload("bores.gd")
const Camera = preload("res://client/input/camera.gd")
const CinderForge = preload("res://client/models/cinder_forge.gd")
const Details = preload("res://client/world/details.gd")
const Herd = preload("herd.gd")
const Intake = preload("res://client/models/intake.gd")
const Library = preload("res://client/models/library.gd")
const Structures = preload("res://game/catalogs/structures.gd")
const Terrain = preload("res://game/terrain.gd")
const Wear = preload("res://client/world/wear/wear.gd")
const FORTS := ["wall", "gate"]
const GUNS := ["cannon", "gatling", "missile", "barrage", "mortar", "tesla", "bunker", "shield", "radar"]
const DOORS := ["factory", "barracks", "depot", "yard", "refinery"]
## Working chimneys of the player's original buildings, in the building's frame.
const STACKS := {
	"power": [Vector3(-0.269, 1.04, -0.105), Vector3(0.269, 1.04, -0.105)],
	"refinery": [Vector3(-0.052, 1.18, -0.38), Vector3(0.271, 0.967, -0.38)],
}
const SLOT := 0.52
const STILL := 100.0
const BATCH := 8


class Actor:
	var id := 0
	var kind := ""
	var level := 0
	var style := ""
	var own := true
	var fort := false
	var node: Node3D
	var turret: MeshInstance3D
	var mount := Vector3.ZERO
	# The building as the game or the player's memory has it.
	var record: Dictionary
	var live := true
	var shot := -INF
	var volley := 0
	var aim := 0.0
	var bearing := INF
	var plumes: Array = []
	var bay: Node3D
	var links: Array = []
	var paved := 1.0
	# Walls: the neighbours this pose was made for, and its parts in the world.
	var joined: Variant = null
	var open := -1.0
	var stall: Herd.Stall
	var first := 0
	var named := 0
	var hurt := -INF


var wear := Wear.new()
var herd := Herd.new()
var lots: Array[Dictionary] = []
## True when the set of buildings changed this frame, and when `lots` did.
var changed := false
var surveyed := false
var _game
var _camera: Camera
var _actors := {}
# Depots at work, with the kind of the vehicle in their bays.
var _serving := {}
# Models a building may need later, as [kind, level, style].
var _shelf := []
# Ruins in sight, by the id of the building that stood there.
var _ruined := {}
var _frame := 0
var _clock := 0.0
var _raised := 0


func setup(game, camera: Camera) -> void:
	_game = game
	_camera = camera
	add_child(wear)
	add_child(herd)
	for level in [1, 2, 3]:
		for style in ["vale", "cinder"]:
			for kind: String in Structures.ids():
				_shelf.append([kind, level, style])
	for record: Dictionary in game.structures:
		var kit := [record.kind, maxi(1, record.level), record.style]
		if kit in _shelf:
			_shelf.erase(kit)
			wear.prepare(kit[0], kit[1], kit[2], record.radius)


## Build one model of those a match can need, and say whether more are left. Each
## takes 20 to 60 milliseconds, so call it behind a menu or while the map loads.
## Without it, each new kind costs that once, when it first appears.
func warm() -> bool:
	if not _shelf.is_empty():
		var next: Array = _shelf.pop_front()
		wear.prepare(next[0], next[1], next[2], Structures.spec(next[0]).radius)
	return not _shelf.is_empty()


func find(id: int) -> Actor:
	return _actors.get(id)


## The building a round came from: a gun, or the Bunker around a squad.
func shooter(id: int) -> Actor:
	if _actors.has(id):
		return _actors[id]
	return _actors.get(_game.find(id).get("inside", 0))


func actors() -> Array:
	return _actors.values()


func model_for_pick(id: int) -> Node3D:
	var actor: Actor = _actors.get(id)
	return actor.node if actor else null


## Where vehicles and squads come out, or INF for a building out of sight.
func doorway(id: int) -> Vector3:
	var actor: Actor = _actors.get(id)
	if actor == null:
		return Vector3.INF
	if actor.kind == "factory":
		return actor.node.position
	var file := _file(actor)
	var door: Vector3 = Vector3(0, 0, actor.record.radius / Camera.UNITS * 0.62)
	if file:
		door = file.get_script_constant_map().get("DOOR", door)
	return actor.node.position + Basis(Vector3.UP, Arsenal.YAW) * door


## Where a round leaves this building on its way to `to`, in metres.
func muzzle(actor: Actor, to: Vector3) -> Vector3:
	var at := actor.node.position
	var yaw := -Vector2(to.x - at.x, to.z - at.z).angle()
	if actor.turret:
		var bores := Bores.of(actor.turret.mesh)
		return at + actor.mount + Basis(Vector3.UP, yaw) * bores[actor.volley % bores.size()]
	if actor.kind == "tesla":
		return at + Vector3(0, 1.20, 0)
	if actor.kind == "bunker":
		var slit := sin(actor.volley * 2.4) * 0.14
		return at + Basis(Vector3.UP, yaw) * Vector3(0.54, 0.20 if actor.volley % 2 or actor.level == 1 else 0.40, slit)
	return at + Vector3(0, Library.height(actor.kind, maxi(actor.level, 1)) * 0.8, 0)


func present(events: Array, clock: float, dt: float) -> void:
	_frame += 1
	_clock = clock
	_raised = 0
	changed = false
	surveyed = false
	for event: Dictionary in events:
		if event.type == "shot" and shooter(event.id) != null:
			var gun := shooter(event.id)
			gun.shot = clock
			gun.volley += 1
			gun.bearing = Bores.bearing(event.from, event.to)
		elif event.type == "sell" and _actors.has(event.id):
			# Sold buildings are struck and carted off in a cloud of their own dust.
			var size: float = _actors[event.id].record.radius / Camera.UNITS
			wear.air.burst("dust", Camera.ground(event.pos, 0.08), clock, clampf(size * 0.8, 0.35, 0.9), event.id)
		elif event.type in ["hit", "shield"] and _actors.has(event.id):
			_actors[event.id].hurt = clock
	_serve()
	_bury(clock)
	for record: Dictionary in _game.structures:
		if record.owner == "player" or _game.sees(record.pos):
			_show(record, true, clock, dt)
	for id: int in _game.scouted:
		var known: Actor = _actors.get(id)
		if known == null or known.named != _frame:
			if not _game.sees(_game.scouted[id].pos):
				_show(_game.scouted[id], false, clock, dt)
	for id: int in _actors.keys():
		if _actors[id].named != _frame:
			changed = changed or not _actors[id].fort
			_raze(_actors[id])
			_actors.erase(id)
	for truck: Dictionary in _game.trucks:
		_dock(truck)
	herd.finish(clock)
	if changed or lots.any(func(lot: Dictionary) -> bool: return lot.paved < 1.0):
		_survey()


## Last in the frame, once units and rounds have added their smoke.
func settle(clock: float) -> void:
	wear.present(clock)


# Buildings --------------------------------------------------------------------

func _show(record: Dictionary, live: bool, clock: float, dt: float) -> void:
	var level: int = record.level if record.ready else 1
	var actor: Actor = _actors.get(record.id)
	if actor and (actor.level != level or actor.style != record.style):
		_raze(actor)
		actor = null
	if actor == null:
		# A long wall is ordered at once. Spread its models over a few frames.
		if record.kind in FORTS and not record.ready and _raised >= BATCH and _frame > 1:
			return
		_raised += 1
		actor = _raise(record, level)
		_actors[record.id] = actor
		changed = true
	actor.named = _frame
	actor.record = record
	actor.own = record.owner == "player"
	if live != actor.live:
		actor.live = live
	if actor.fort:
		_fortify(actor, live, clock)
		return
	var age := clock - actor.shot
	_point(actor, age, clock, dt)
	var pose := {"working": record.working and live, "work": record.work, "shot_age": minf(age, STILL),
		"garrison": record.garrison.size(), "open": record.open, "aim": actor.aim, "links": [], "level": level,
		"alarm": clock - actor.hurt < 4.0, "busy": "", "progress": 0.0}
	if live and not record.queue.is_empty() and not record.progress.is_empty():
		pose.busy = record.queue[0]
		pose.progress = record.progress.max()
	elif live and _serving.has(record.id):
		pose.busy = _serving[record.id]
		pose.progress = fposmod(clock / 9.0, 1.0)
	var time := wear.building(record if live else _remembered(record), actor.node, clock, pose)
	# Seen from far away, machinery can move on every other frame.
	if (_camera.zoom >= 0.55 or (_frame + actor.id) % 2 == 0 or actor.first == _frame) and _in_view(actor):
		Library.animate(actor.node, time, pose)
		if not pose.working and pose.busy != "":
			# The line keeps its half-built vehicle, but nobody is welding.
			for part in actor.node.get_children():
				if part.name.begins_with("Arc") or part.name.begins_with("Sparks"):
					part.visible = false
	_exhaust(actor, live and record.working and (actor.kind != "factory" or pose.busy != ""), clock)


## What is left of a building once it is out of sight: its shape and how far it
## had been built.
static func _remembered(record: Dictionary) -> Dictionary:
	var copy := record.duplicate()
	copy.hp = copy.max_hp
	copy.mending = false
	copy.on = false
	copy.powered = false
	return copy


func _in_view(actor: Actor) -> bool:
	var reach: float = (actor.record.radius + 110.0) * _camera.zoom
	return _camera.field_rect().grow(reach).has_point(_camera.to_screen(actor.record.pos))


func _raise(record: Dictionary, level: int) -> Actor:
	var actor := Actor.new()
	actor.id = record.id
	actor.kind = record.kind
	actor.level = level
	actor.style = record.style
	actor.own = record.owner == "player"
	actor.fort = record.kind in FORTS
	actor.record = record
	actor.first = _frame
	actor.node = Library.structure(record.kind, level, record.style)
	actor.node.position = Camera.ground(record.pos)
	if actor.fort:
		actor.node.rotation.y = -record.angle
	else:
		var file := _file(actor)
		var reach: float = record.radius / Camera.UNITS
		if file:
			reach = file.get_script_constant_map().get("CONTACT", reach)
		if reach > 0.0:
			# City and military buildings stand on a poured pad, guns in a ring of dirt.
			Details.ground(actor.node, reach, "gun" if Structures.spec(record.kind)["class"] == "defense" else "hq")
			# Models from their own file are turned as a whole already.
			actor.node.get_node("Contact").rotation.y -= actor.node.rotation.y
	actor.turret = actor.node.get_node_or_null("Turret")
	if actor.turret:
		actor.mount = actor.turret.position
		actor.turret.rotation.y = Arsenal.YAW - 0.9
		actor.aim = actor.turret.rotation.y
	add_child(actor.node)
	return actor


func _raze(actor: Actor) -> void:
	_damp(actor, -INF)
	if actor.stall:
		herd.leave(actor.stall)
	if actor.node:
		actor.node.free()
		actor.node = null


## Turrets follow their last target for a while, then sweep their sector slowly.
func _point(actor: Actor, age: float, clock: float, dt: float) -> void:
	if actor.turret == null and actor.kind != "bunker":
		return
	var record := actor.record
	if not actor.live or not record.working:
		return
	var home := Arsenal.YAW - 0.9 if not is_finite(actor.bearing) else actor.bearing - actor.node.rotation.y
	if age > 3.0 and record.raising == 0:
		home += sin(clock * 0.23 + actor.id * 1.7) * 0.42 * smoothstep(3.0, 6.0, age)
	actor.aim = lerp_angle(actor.aim, home, 1.0 - exp(-(24.0 if age < 0.5 else 2.2) * dt))
	if actor.turret:
		actor.turret.rotation.y = actor.aim


# A building with a model file of its own may add constants for its door and the
# ground around it.
static func _file(actor: Actor) -> GDScript:
	return actor.node.get_meta("file") if actor.node.has_meta("file") else null


# Chimneys ---------------------------------------------------------------------

func _vents(actor: Actor) -> Array:
	var file := _file(actor)
	var turn := Basis(Vector3.UP, Arsenal.YAW)
	var list := []
	if file:
		for row: Array in file.vents(actor.level):
			list.append([actor.node.position + turn * (row[0] as Vector3), row[1]])
		return list
	var mouths: Array = STACKS.get(actor.kind, [])
	if actor.style == "cinder" or actor.kind == "factory":
		mouths = CinderForge.chimneys(actor.kind, actor.level) if actor.kind != "power" else mouths
	for mouth: Vector3 in mouths:
		list.append([actor.node.position + turn * mouth, "steam" if actor.kind == "power" else "smoke"])
	return list


func _exhaust(actor: Actor, working: bool, clock: float) -> void:
	if working != actor.plumes.is_empty():
		return
	if not working:
		_damp(actor, clock)
		return
	# A chimney already smoking when it comes into view has a full column.
	var since := -INF if actor.first == _frame else clock
	for vent: Array in _vents(actor):
		match vent[1]:
			"steam": actor.plumes.append(wear.air.plume("steam", vent[0], since, 0.8, 1.25))
			"spark": actor.plumes.append(wear.air.plume("spray", vent[0], since, 0.7, 0.8))
			_: actor.plumes.append(wear.air.plume("ember", vent[0], since, 1.0, 0.9))


func _damp(actor: Actor, clock: float) -> void:
	for plume: Dictionary in actor.plumes:
		if is_finite(clock):
			wear.air.stop(plume, clock)
		else:
			wear.air.drop(plume)
	actor.plumes.clear()


# Walls ------------------------------------------------------------------------

## A hundred sections share a few draw calls. Only a section that is being built,
## hurt or opened stands as a model of its own.
func _fortify(actor: Actor, live: bool, clock: float) -> void:
	var record := actor.record
	if actor.joined != record.links or record.open != actor.open:
		actor.joined = record.links.duplicate()
		actor.open = record.open
		actor.links = _offsets(record)
		Library.animate(actor.node, clock, {"links": actor.links, "open": record.open, "working": record.working})
		if actor.stall:
			herd.leave(actor.stall)
		var pens: Array[Herd.Pen] = []
		var poses: Array[Transform3D] = []
		for part in actor.node.get_children():
			if part is MeshInstance3D and part.visible:
				pens.append(herd.pen_for(part.mesh))
				poses.append(actor.node.transform * part.transform)
		actor.stall = Herd.Stall.new(pens)
		actor.stall.poses = poses
	var moving: bool = record.open > 0.0 and record.open < 1.0
	var sound: bool = record.raising == 0 and not record.mending and record.hp >= record.max_hp * 0.94
	if live and not sound:
		wear.building(record, actor.node, clock, {"links": actor.links, "open": record.open})
	actor.node.visible = (live and not sound) or moving
	if moving:
		Library.animate(actor.node, clock, {"links": actor.links, "open": record.open, "working": true})
	if actor.node.visible:
		herd.leave(actor.stall)
	else:
		herd.enter(actor.stall)


## Neighbours in the section's own frame, in metres. A gate three slots wide is
## met at its nearest slot.
func _offsets(record: Dictionary) -> Array:
	var list := []
	for id: int in record.links:
		var other: Dictionary = _game.find(id)
		if other.is_empty():
			other = _game.scouted.get(id, {})
		if other.is_empty():
			continue
		var way: Vector2 = (other.pos - record.pos) * Terrain.GROUND / Camera.UNITS
		if other.kind == "gate" and record.kind != "gate":
			var step := Vector2.from_angle(other.angle) * SLOT
			way = way + step if (way + step).length() < (way - step).length() else way - step
		list.append(way.rotated(-record.angle))
	return list


func _serve() -> void:
	_serving.clear()
	for unit: Dictionary in _game.units:
		if unit.mending:
			for b: Dictionary in _game.structures:
				if b.owner == unit.owner and b.working and b.jobs.has("mend") and Terrain.distance(b.pos, unit.pos) < b.radius + 170.0:
					_serving[b.id] = unit.kind


# The grate a truck backs up to, on the side of its refinery that faces the ore.
func _dock(truck: Dictionary) -> void:
	var plant: Actor = _actors.get(truck.home)
	if plant == null or not plant.live:
		return
	var inside := Terrain.inside(truck.dock)
	if plant.bay and not inside:
		plant.bay.free()
		plant.bay = null
	elif inside and plant.bay == null:
		plant.bay = Intake.create()
		plant.node.add_child(plant.bay)
	if inside:
		var road := ((route(truck)[1] - truck.dock) * Terrain.GROUND as Vector2).angle()
		var away := ((truck.dock - plant.record.pos) * Terrain.GROUND as Vector2).angle()
		plant.bay.transform = plant.node.transform.affine_inverse() * Transform3D(
			Basis(Vector3.UP, -rotate_toward(road, away, 0.67)), Camera.ground(truck.dock))


## The road between the dock and the ore.
static func route(truck: Dictionary) -> Array:
	var path: Array = truck.get("path", truck.get("rig", {}).get("path", []))
	return path if path.size() > 1 else [truck.dock, truck.ore]


# Ruins and ground -------------------------------------------------------------

func _bury(clock: float) -> void:
	for ruin: Dictionary in _game.ruins:
		var actor: Actor = _actors.get(ruin.id)
		if ruin.owner != "player" and not _game.sees(ruin.pos):
			continue
		if wear.buried(ruin.id):
			wear.ruin(ruin, clock)
			continue
		var model: Node3D
		if actor == null:
			# It fell before this field existed. The remains still need a shape.
			actor = _raise(ruin.merged({"style": "vale" if ruin.owner == "player" else "cinder"}), ruin.level)
			if actor.fort:
				Library.animate(actor.node, clock, {"links": [Vector2(SLOT, 0), Vector2(-SLOT, 0)], "open": 0.0})
			model = actor.node
		else:
			_damp(actor, clock)
			if actor.stall:
				herd.leave(actor.stall)
			model = actor.node
			model.visible = true
			_actors.erase(ruin.id)
			# A breach is no reason to lay the roads again.
			changed = changed or not actor.fort
		wear.ruin(ruin, clock, model)
		if not _ruined.has(ruin.id) and ruin.kind not in FORTS:
			var entry := ruin.duplicate()
			entry.merge({"style": "vale" if ruin.owner == "player" else "cinder"})
			_ruined[ruin.id] = entry
			changed = true
	for id: int in _ruined.keys():
		if clock - _ruined[id].at > 60.0 or not _game.ruins.any(func(ruin: Dictionary) -> bool: return ruin.id == id):
			_ruined.erase(id)
			changed = true


## What grounds.gd paves. Walls stand on open ground that is only cleared.
func _survey() -> void:
	surveyed = true
	lots.clear()
	for actor: Actor in _actors.values():
		var record := actor.record
		var lot := {"id": actor.id, "pos": record.pos, "radius": record.radius, "kind": actor.kind, "style": actor.style,
			"paved": clampf(record.work * 10.0, 0.0, 1.0) if record.raising == 1 else 1.0,
			"guns": actor.kind in GUNS, "doors": actor.kind in DOORS}
		if actor.fort:
			lot.bare = true
		lots.append(lot)
	# The slab outlives the building and breaks up with the last of its ruin.
	for ruin: Dictionary in _ruined.values():
		if not _actors.has(ruin.id):
			lots.append({"id": ruin.id, "pos": ruin.pos, "radius": ruin.radius, "kind": ruin.kind, "style": ruin.style,
				"paved": clampf((60.0 - _clock + ruin.at) / 6.0, 0.0, 0.99), "guns": ruin.kind in GUNS})
	lots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id)
