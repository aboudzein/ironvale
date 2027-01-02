extends Node3D
## Every building the player can see, of both sides, at every point of its life.
## library.gd makes the models and wear.gd shows construction, damage, darkness
## and ruins. This decides what is in view, points the guns, runs the chimneys
## and keeps what the player last saw of the Union.
##
## A scouted building that leaves sight stays as its last known shape, unlit and
## still. It shows no health, fire or work, because the player can't know them.
##
## A building where nothing is happening falls asleep. Each frame only asks whether
## its health, work or owner is different. Its fans and cranes follow the clock, on
## every other frame unless the camera is close, and not at all out of view.
const Aloft = preload("sky.gd")
const Arsenal = preload("res://client/models/arsenal.gd")
const Bores = preload("bores.gd")
const Camera = preload("res://client/input/camera.gd")
const Cinder = preload("res://client/models/cinder.gd")
const CinderForge = preload("res://client/models/cinder_forge.gd")
const Details = preload("res://client/world/details.gd")
const Eyes = preload("eyes.gd")
const Herd = preload("herd.gd")
const Intake = preload("res://client/models/intake.gd")
const Library = preload("res://client/models/library.gd")
const Shelf = preload("shelf.gd")
const Structures = preload("res://game/catalogs/structures.gd")
const Terrain = preload("res://game/terrain.gd")
const Tidings = preload("tidings.gd")
const Pads = preload("res://game/skirmish/jobs/pads.gd")
const Wear = preload("res://client/world/wear/wear.gd")
const Wing = preload("wing.gd")
const FORTS := ["wall", "gate"]
## Who has somebody drive or walk in and out all day, by the jobs of a building.
const DOORS := ["produce", "mend", "builders", "truck", "trade"]
## Working chimneys of the player's original buildings, in the building's frame.
const STACKS := {
	"power": [Vector3(-0.269, 1.04, -0.105), Vector3(0.269, 1.04, -0.105)],
	"refinery": [Vector3(-0.052, 1.18, -0.38), Vector3(0.271, 0.967, -0.38)],
}
const SLOT := 0.52
const STILL := 100.0
const BATCH := 8
## From this zoom on, machinery moves on every frame.
const CLOSE := 1.5
## Seconds after a shot until a gun has settled on its target and come back into
## battery. What it does from there on is slow.
const CALM := 2.2
## Out of view, a building that is busy is looked after on one frame in so many.
const SELDOM := 8
## One building can turn into a ruin on each frame, or this many sections of wall.
const RUBBLE := 4
## With more than this many waiting to come down, two go at once.
const CROWDED := 12
## A hangar opens its door this far ahead of the aircraft, in metres, for as long as
## somebody is in front of it. Seconds it takes to open.
const GATEWAY := 0.75
const OPENS := 0.7
## Seconds for a battery to raise its barrel, and how far beyond its range a ship has to
## be for it to go down again, in map units.
const WAKES := 1.2
const LOSES := 80.0
## Ticks before a missile is ready in which the doors open, and in which it comes up.
const SLIDES := Vector2(600, 360)
const RISES := Vector2(400, 30)
## Seconds after a launch until they begin to shut, and until they are shut.
const SHUTS := Vector2(1.2, 3.6)
const FLIGHT := 720
## The bow of a ship on the slip meets the water here, in its progress and along the slip.
const DIPS := 0.91
const MOUTH := 1.05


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
	# How high a gun against aircraft points, and is to point.
	var lofty := false
	# Whose model it has. A building from a pack looks like one of the game's own.
	var look := ""
	# It fires with whoever is in it.
	var manned := false
	var pitch := 0.0
	var raise := INF
	var rest := 0.0
	# The measures of its mount, as its model's file has them.
	var known := {}
	var rounds := 0
	# A battery that sleeps under shutters, how far they are open, and whether anything
	# is there to open them for.
	var sleeps := false
	var open_wide := 0.0
	var roused := false
	# An Airfield's hangar door, and the last look at who stands on its pads.
	var hangar := false
	var slides := false
	var door := 0.0
	var opened := 0.0
	var plumes: Array = []
	var bay: Node3D
	var links: Array = []
	# How much of its yard has been poured, in eighths.
	var paved := 8
	# What Library.animate is told, filled in again on each visit.
	var pose := {}
	var visited := 0.0
	var watched := true
	var asleep := false
	# Its machinery runs by the clock, or its gun sweeps.
	var moves := false
	var sweeps := false
	var serves := false
	# It has a clock, a charge, rounds or a load, which change without any event.
	var strategic := false
	# The dimmed copy of its record while it is only remembered.
	var memory := {}
	# An event touched it. Look again on this frame, in view or not.
	var stale := false
	# Nothing but its health, work, power and repairs can change.
	var plain := true
	var simple := true
	# The record as it was on the last visit.
	var hp := 0
	var raising := 0
	var work := 1.0
	var working := false
	var mending := false
	var owner := ""
	var idle := true
	var garrison := 0
	var trade := ""
	var project := ""
	var finished := 0
	var docked := []
	# A hacker is in it, so it stands as a model of its own, and what they do there.
	var held := false
	var spell: Array = []
	# Walls: the neighbours this pose was made for, and its parts in the world.
	var joined: Variant = null
	var open := -1.0
	var stall: Herd.Stall
	var first := 0
	var named := 0
	var shown := 0
	# It has fallen, and waits for its turn to come down.
	var doomed := false
	var hurt := -INF
	# A big blast has hit it, and its wave gets here only then. Until that moment it
	# looks as it did.
	var later := -INF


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
# Models a building may need later.
var _shelf := Shelf.new()
# Ruins in sight, by the id of the building that stood there.
var _ruined := {}
var _frame := 0
var _clock := 0.0
var _raised := 0
## Buildings that needed more than a glance this frame, and those whose machinery
## was moved on, for tests and timings.
var visited := 0
var moved := 0
## Units under repair, as ranks.gd found them.
var patients: Array[Dictionary] = []
## Set by the field: signals.gd.
var signals
var fire
var tidings: Tidings
var _held := {}
var _seats := {}
var _sight := []
var _revision := -1
var _layout := -1
var _standing := 0
var _known := 0
var _depots: Array[Dictionary] = []
# Buildings that stand in plain sight, in the game's order.
var _roster: Array[Actor] = []
# What the player has just lost sight of, until its lights are out.
var _fading: Array[Actor] = []
var _restless := false
var _rubble := 0
# Something has fallen and is not a ruin yet.
var _waits := false
var _union := false
var _repave := false


func setup(game, camera: Camera) -> void:
	_game = game
	_camera = camera
	add_child(wear)
	add_child(herd)
	_shelf.fill(Structures.ids(), Terrain.coastal)
	var there := {}
	for record: Dictionary in game.structures:
		var kit := [record.kind, maxi(1, record.level), record.style]
		if not there.has(kit):
			there[kit] = true
			_shelf.made(kit[0], kit[1], kit[2])
			wear.prepare(kit[0], kit[1], kit[2], record.radius)


## Make the next half of a building model that a match can need, if this is a good moment,
## and say whether more are left. Call it once a frame, with the time the last one took.
## Without it, each new kind costs up to 60 milliseconds when it first appears.
func warm(passed: float, hurry := false) -> bool:
	var next := _shelf.next(passed, hurry)
	if not next.is_empty():
		var start := Time.get_ticks_usec()
		if next[3] == Shelf.MODEL:
			Library.structure(next[0], next[1], next[2]).free()
		else:
			wear.prepare(next[0], next[1], next[2], Structures.spec(next[0]).radius)
		_shelf.spent((Time.get_ticks_usec() - start) / 1e6)
	return _shelf.left() > 0


func find(id: int) -> Actor:
	return _actors.get(id)


## The building a round came from: a gun, or the Bunker around a squad.
func shooter(id: int) -> Actor:
	if _actors.has(id):
		return _actors[id]
	return _actors.get(_game.find(id).get("inside", 0))


## The building that stands at this place of the map, if the player sees it.
func at(pos: Vector2) -> Actor:
	for actor: Actor in _actors.values():
		if actor.record.pos == pos:
			return actor
	return null


## How high a finished missile stands in its Silo, in metres.
func deck(actor: Actor) -> float:
	var file := _file(actor)
	var stand: Variant = file.get_script_constant_map().get("STAND") if file else null
	# Out of another model it comes through the roof.
	return stand.y if stand is Vector3 else Library.height(actor.kind, maxi(actor.level, 1)) * 0.8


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
	if actor.look == "factory":
		return actor.node.position
	var file := _file(actor)
	var door: Vector3 = Vector3(0, 0, actor.record.radius / Camera.UNITS * 0.62)
	if file:
		door = file.get_script_constant_map().get("DOOR", door)
	return actor.node.position + _turned(actor) * door


## Where a round leaves this building on its way to `to`, in metres.
func muzzle(actor: Actor, to: Vector3) -> Vector3:
	var at := actor.node.position
	var yaw := -Vector2(to.x - at.x, to.z - at.z).angle()
	if actor.sleeps:
		return at + actor.mount + Basis(Vector3.UP, yaw) * _file(actor).muzzle(maxi(actor.level, 1), actor.volley)
	if actor.lofty:
		return at + actor.mount + Basis(Vector3.UP, yaw) * _tip(actor)
	if actor.look == "interceptor":
		# A pack can use the tubes for a gun that never runs out of rounds.
		var tubes: int = _file(actor).get_script_constant_map().COUNT[maxi(actor.level, 1) - 1]
		var tube: int = actor.record.get("rounds", actor.volley) if actor.own else actor.volley
		return at + actor.mount + Basis(Vector3.UP, yaw) * _file(actor).mouth(tube % tubes, tubes).origin
	if actor.turret:
		var bores := Bores.of(actor.turret.mesh)
		return at + actor.mount + Basis(Vector3.UP, yaw) * bores[actor.volley % bores.size()]
	if actor.look == "tesla":
		return at + Vector3(0, 1.20, 0)
	if actor.look == "bunker":
		var slit := sin(actor.volley * 2.4) * 0.14
		return at + Basis(Vector3.UP, yaw) * Vector3(0.54, 0.20 if actor.volley % 2 or actor.level == 1 else 0.40, slit)
	return at + Vector3(0, Library.height(actor.kind, maxi(actor.level, 1)) * 0.8, 0)


## The end of a barrel or tube that tilts on its mount, in the frame of the turret.
## Their files say where the hinge is and how long they are.
func _tip(actor: Actor) -> Vector3:
	var known := actor.known
	var tilt := Basis(Vector3.BACK, actor.pitch)
	if known.has("GAUGE"):
		return known.PIVOT + tilt * Vector3(known.LENGTH[actor.level - 1], 0, known.GAUGE * (1.0 if actor.volley % 2 else -1.0))
	var tubes: int = known.COUNT[actor.level - 1]
	return known.HINGE + tilt * (_file(actor).slot(clampi(actor.record.get("rounds", actor.volley % tubes), 0, tubes - 1), tubes) + Vector3(known.LONG, 0, 0))


func present(events: Array, clock: float, dt: float) -> void:
	_frame += 1
	_clock = clock
	_raised = 0
	changed = false
	surveyed = false
	visited = 0
	moved = 0
	var placed := false
	for event: Dictionary in events:
		if event.type == "shot":
			var gun := shooter(event.id)
			if gun:
				gun.shot = clock
				gun.volley += 1
				gun.bearing = Bores.bearing(event.from, event.to)
				if gun.lofty:
					gun.raise = _raised_at(event)
				gun.stale = true
		elif event.type == "sell" and _actors.has(event.id):
			# Sold buildings are struck and carted off in a cloud of their own dust.
			var size: float = _actors[event.id].record.radius / Camera.UNITS
			wear.air.burst("dust", Camera.ground(event.pos, 0.08), clock, clampf(size * 0.8, 0.35, 0.9), event.id)
		elif event.type == "build" and event.side == _game.player.id:
			placed = true
		elif event.type == "built" and _actors.has(event.id):
			_actors[event.id].stale = true
		elif event.type == "intercepted" and event.side == "player" and _actors.has(event.by):
			var battery: Actor = _actors[event.by]
			battery.shot = clock
			battery.volley += 1
			battery.bearing = Bores.bearing(event.from, event.pos)
			battery.stale = true
		elif event.type in ["hit", "held", "shield"] and _actors.has(event.id):
			var struck: Actor = _actors[event.id]
			struck.hurt = clock
			struck.stale = true
			struck.later = wear.arrival(struck.record.pos, struck.record.radius, _game.time, 0.1)
	_serve()
	if signals:
		_listen()
	_bury(clock)
	var panned := _look()
	# The Union's buildings can only come and go when the player's sight changes.
	var uncovered: bool = _game.intel.revision != _revision
	_revision = _game.intel.revision
	var full: bool = _camera.zoom >= CLOSE or _camera.inspecting
	if placed:
		# A new site must be visible even while the wave is crossing the base.
		_recount(clock, dt)
	elif (_rubble > 0 or _waits) and _game.scouted.size() <= _known:
		# Something is coming down. Counting who is left can wait a frame.
		_restless = true
	elif _restless or _game.layout_revision != _layout or _game.structures.size() != _standing or (uncovered and _uncovered()):
		_recount(clock, dt)
	for i in _roster.size():
		var actor := _roster[i]
		if actor.shown != _frame and actor.node and not actor.doomed:
			_glance(actor, panned, full, clock, dt)
			if actor.node == null:
				# It has grown a level, and stands there as another model.
				_roster[i] = _actors[actor.id]
	for i in range(_fading.size() - 1, -1, -1):
		var actor := _fading[i]
		if actor.node == null or actor.live:
			_fading.remove_at(i)
		elif actor.shown != _frame:
			_show(actor.record, false, clock, dt)
			if actor.asleep:
				_fading.remove_at(i)
	for truck: Dictionary in _game.trucks:
		_dock(truck)
	for id: int in _ruined:
		var left := _slab_left(_ruined[id])
		if left != _ruined[id].eighths:
			_ruined[id].eighths = left
			_repave = true
	if _union:
		Cinder.breathe(clock)
	herd.finish(clock)
	if changed or _repave:
		_survey()


## How high a gun has to point for what it shoots at.
func _raised_at(event: Dictionary) -> float:
	var target: Dictionary = _game.find(event.get("target", 0))
	var high := Aloft.lift(target) if not target.is_empty() else Aloft.USUAL
	return atan2(high - 0.3, maxf(0.1, Terrain.distance(event.from, event.to) / Camera.UNITS))


## Did the player's sight reach or leave any building of the Union?
func _uncovered() -> bool:
	if _game.scouted.size() != _known:
		return true
	for record: Dictionary in _game.rival.buildings:
		var actor: Actor = _actors.get(record.id)
		if Eyes.see(_game, record) != (actor != null and actor.live):
			return true
	return false


## One building that stood here on the last frame. Nearly always there is nothing to
## do, or only its machinery to move on.
func _glance(actor: Actor, panned: bool, full: bool, clock: float, dt: float) -> void:
	var record := actor.record
	# Out of view, even news can wait for its turn. The camera arriving there is
	# what matters, and then everything is brought up to date at once.
	if not actor.watched and not panned and (_frame + actor.id) % SELDOM:
		return
	if clock < actor.later:
		if actor.watched and actor.moves and full:
			_run(actor, clock)
		return
	if not actor.stale and record.working == actor.working and record.raising == actor.raising \
			and record.mending == actor.mending and (actor.plain or _same(actor, record)):
		var arrives := false
		if panned:
			var was := actor.watched
			actor.watched = _in_view(actor)
			arrives = actor.watched and not was
		if not arrives:
			if actor.asleep:
				if actor.watched and (actor.moves or actor.sweeps) and dt > 0.0 and (full or (_frame + actor.id) % 2 == 0):
					_run(actor, clock)
				return
			if not actor.watched and (_frame + actor.id) % SELDOM:
				return
	elif panned and not _in_view(actor) and (_frame + actor.id) % SELDOM:
		actor.watched = false
		return
	_show(record, true, clock, dt)


## Something was built, lost or taken, or the player sees more or less than before.
## Go through everything that stands, and then through what is only remembered.
func _recount(clock: float, dt: float) -> void:
	_layout = _game.layout_revision
	_standing = _game.structures.size()
	_known = _game.scouted.size()
	_restless = false
	_depots.clear()
	_union = false
	_roster.clear()
	for record: Dictionary in _game.structures:
		if Eyes.see(_game, record):
			var actor: Actor = _actors.get(record.id)
			if actor == null or not actor.live or actor.owner != record.owner:
				if not _show(record, true, clock, dt):
					# Its model has to wait for the next frame.
					_restless = true
					continue
				actor = _actors[record.id]
			actor.named = _frame
			_roster.append(actor)
			if record.jobs.has("mend"):
				_depots.append(record)
	for id: int in _game.scouted:
		var known: Actor = _actors.get(id)
		if (known == null or known.named != _frame) and not _game.sees(_game.scouted[id].pos):
			if known and not known.live and is_same(known.record, _game.scouted[id]):
				known.named = _frame
			elif _show(_game.scouted[id], false, clock, dt) and not _actors[id].asleep:
				_fading.append(_actors[id])
	for id: int in _actors.keys():
		var actor: Actor = _actors[id]
		if actor.doomed:
			continue
		if actor.named != _frame:
			changed = changed or not actor.fort
			_raze(actor)
			_actors.erase(id)
		elif actor.style == "cinder":
			_union = true


## Last in the frame, once units and rounds have added their smoke.
func settle(clock: float) -> void:
	wear.present(clock)


# Buildings --------------------------------------------------------------------

func _look() -> bool:
	var sight := [_camera.center, _camera.zoom, _camera.yaw, _camera.size]
	if sight == _sight:
		return false
	_sight = sight
	return true


## Nothing about this building has changed since it was last visited.
func _same(actor: Actor, record: Dictionary) -> bool:
	if record.hp != actor.hp or record.raising != actor.raising or record.work != actor.work or record.working != actor.working \
			or record.mending != actor.mending or record.owner != actor.owner:
		return false
	if actor.fort:
		return record.open == actor.open and record.links == actor.joined and record.ready == (actor.raising != 1)
	return record.queue.is_empty() == actor.idle and record.garrison.size() == actor.garrison \
			and _trading(actor, record) == actor.trade and record.project == actor.project \
			and record.finished.size() == actor.finished and record.get("rounds", 0) == actor.rounds


## What the board of a Terminal says. One that decides for itself shows what its
## trucks are out for. Out of sight the player can't know, so it shows nothing.
func _trading(actor: Actor, record: Dictionary) -> String:
	if record.trade != "auto":
		return record.trade
	if not actor.live:
		return "hold"
	for id: int in record.freight:
		var bill: Dictionary = _game.find(id).rig.bill
		if bill:
			return bill.way
	return "hold"


func _note(actor: Actor, record: Dictionary, clock: float) -> void:
	actor.hp = record.hp
	actor.raising = record.raising
	actor.work = record.work
	actor.working = record.working
	actor.mending = record.mending
	actor.owner = record.owner
	actor.idle = record.queue.is_empty()
	actor.garrison = record.garrison.size()
	actor.trade = _trading(actor, record)
	actor.project = record.project
	actor.finished = record.finished.size()
	actor.rounds = record.get("rounds", 0)
	actor.visited = clock
	actor.stale = false
	actor.plain = actor.simple and record.raising == 0


## Move on the machinery of a building where nothing else is happening.
func _run(actor: Actor, clock: float) -> void:
	moved += 1
	var pose := actor.pose
	if actor.sweeps:
		var age := clock - actor.shot
		_point(actor, age, clock, clock - actor.visited)
		pose.aim = actor.aim
		pose.pitch = actor.pitch
		pose.shot_age = minf(age, STILL)
	if actor.hangar:
		_stands(actor, clock)
	var stirs := actor.sleeps and _rouse(actor, clock - actor.visited)
	if actor.serves:
		pose.progress = fposmod(clock / 9.0, 1.0)
	if actor.strategic:
		_charge(actor)
		stirs = true
	actor.visited = clock
	if actor.moves or stirs or clock - actor.shot < CALM:
		Library.animate(actor.node, wear.time(actor.id, clock), pose)


## Bring one building up to date. False when its model has to wait a frame.
func _show(record: Dictionary, live: bool, clock: float, dt: float) -> bool:
	var level: int = record.level if record.ready else 1
	var actor: Actor = _actors.get(record.id)
	if actor and (actor.level != level or actor.style != record.style):
		_raze(actor)
		actor = null
	if actor == null:
		# A long wall is ordered at once. Spread its models over a few frames.
		if record.kind in FORTS and not record.ready and _raised >= BATCH and _frame > 1:
			_actors.erase(record.id)
			return false
		_raised += 1
		actor = _raise(record, level)
		_actors[record.id] = actor
		changed = true
		_union = _union or actor.style == "cinder"
	visited += 1
	actor.named = _frame
	actor.shown = _frame
	actor.record = record
	actor.own = record.owner == "player"
	if live != actor.live:
		actor.live = live
		actor.memory = {}
	actor.watched = _in_view(actor)
	if record.raising == 1 or actor.raising == 1:
		var poured := roundi(clampf(record.work * 10.0, 0.0, 1.0) * 8.0) if record.raising == 1 else 8
		if poured != actor.paved:
			actor.paved = poured
			_repave = true
	if actor.fort:
		_fortify(actor, live, clock)
		_note(actor, record, clock)
		return true
	var age := clock - actor.shot
	# A gun that nobody watched has long finished turning.
	_point(actor, age, clock, maxf(dt, clock - actor.visited) if actor.first != _frame else dt)
	var pose := actor.pose
	# A plant whose lights were taken, and a hall whose doors were barred.
	pose.working = record.working and live and "blackout" not in actor.spell
	pose.locked = "lock" in actor.spell
	pose.hackers = _seats.get(record.id, 0)
	pose.trade = _trading(actor, record)
	pose.project = record.project
	pose.finished = record.finished
	pose.work = record.work
	pose.shot_age = minf(age, STILL)
	pose.garrison = record.garrison.size()
	pose.open = record.open
	pose.aim = actor.aim
	pose.level = level
	if actor.lofty:
		pose.pitch = actor.pitch
		if record.has("rounds"):
			pose.rounds = record.rounds
			pose.reload = 1.0 - clampf(record.cooldown / maxf(record.stats.get("reload", 10), 0.1), 0.0, 1.0) if record.rounds == 0 else 0.0
	if actor.hangar:
		_stands(actor, clock)
	if actor.sleeps:
		_rouse(actor, dt)
	pose.alarm = clock - actor.hurt < 4.0
	pose.busy = ""
	pose.progress = 0.0
	if live and pose.project != "":
		pose.progress = record.research
	elif live and not record.queue.is_empty() and not record.progress.is_empty():
		pose.busy = record.queue[0]
		pose.progress = record.progress.max()
	if actor.look == "shipyard":
		var slides: bool = pose.busy != "" and pose.progress >= DIPS
		if slides and not actor.slides and actor.first != _frame:
			for side: float in [-0.16, 0.16]:
				fire.splash(actor.node.to_global(Vector3(MOUTH, 0.0, side)), clock, 0.8)
		actor.slides = slides
	if actor.strategic:
		_charge(actor)
	actor.serves = live and pose.busy == "" and _serving.has(record.id)
	if actor.serves:
		pose.busy = _serving[record.id]
		pose.progress = fposmod(clock / 9.0, 1.0)
	if not live and actor.memory.is_empty():
		actor.memory = _remembered(record)
	var time := wear.building(record if live else actor.memory, actor.node, clock, pose, "blackout" in actor.spell)
	wear.hold(actor.id)
	# Seen from far away, machinery can move on every other frame.
	if actor.watched and (_camera.zoom >= 0.55 or (_frame + actor.id) % 2 == 0 or actor.first == _frame):
		Library.animate(actor.node, time, pose)
		if (not pose.working or pose.locked) and pose.busy != "":
			# The line keeps its half-built vehicle, but nobody is welding.
			for part in actor.node.get_children():
				if part.name.begins_with("Arc") or part.name.begins_with("Sparks"):
					part.visible = false
	_exhaust(actor, live and pose.working and not pose.locked and (actor.look != "factory" or pose.busy != ""), clock)
	_note(actor, record, clock)
	# The current drives every machine, so one without it stands still. A gun that is
	# firing only turns and recoils, and that is no reason to go through everything.
	actor.sweeps = pose.working and (actor.turret != null or actor.manned)
	actor.asleep = wear.settled(actor.id, clock) and (not live or ((pose.busy == "" or actor.serves) and pose.project == "" and not record.mending and (age > CALM or actor.sweeps) and pose.get("reload", 0.0) <= 0.0))
	actor.moves = pose.working and not Library.rests(actor.node, pose)
	return true


## How far a missile, a scan, a shield or the next round is, for the model to show. What
## the player's side doesn't know of somebody else's building looks finished.
func _charge(actor: Actor) -> void:
	var record := actor.record
	var pose := actor.pose
	if record.has("clock"):
		var row: Dictionary = Tidings.find(tidings.clocks, record.id)
		var left: float = row.get("left", INF) if actor.live else INF
		pose.progress = clampf(1.0 - left / (record.stats.build * 60.0), 0.0, 1.0)
		pose.doors = smoothstep(SLIDES.x, SLIDES.y, left)
		pose.rise = smoothstep(RISES.x, RISES.y, left)
		pose.empty = false
		for missile: Dictionary in tidings.missiles:
			var gone: float = (FLIGHT - missile.left) / 60.0
			if missile.get("from", Vector2.INF) == record.pos and gone < SHUTS.y:
				pose.doors = 1.0 - smoothstep(SHUTS.x, SHUTS.y, gone)
				pose.empty = true
	elif record.has("ration"):
		if actor.own:
			pose.rounds = record.rounds
			pose.reload = 1.0 - clampf(record.cooldown / maxf(record.stats.reload, 0.1), 0.0, 1.0) if record.rounds < record.stats.rounds else 0.0
	elif record.has("ready_in"):
		pose.busy = "" if Tidings.find(tidings.domes if record.stats.has("away") else tidings.scans, record.id).is_empty() else "on"
		var wait: float = record.stats.wait + (record.stats.lasts if record.stats.has("away") else 0)
		pose.ready = 1.0 - clampf(record.ready_in / (wait * 60.0), 0.0, 1.0) if actor.own else 1.0
	else:
		pose.load = clampf(float(_game.player.demand) / maxf(_game.player.supply, 1.0), 0.0, 1.0) if actor.own else 0.5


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
	actor.look = Library.sprites.get(record.kind, record.kind)
	actor.manned = record.get("jobs", {}).has("garrison")
	actor.level = level
	actor.style = record.style
	actor.own = record.owner == "player"
	actor.fort = record.kind in FORTS
	actor.record = record
	actor.first = _frame
	actor.pose = {"links": []}
	actor.opened = _clock
	actor.simple = not actor.fort
	for job: String in record.get("jobs", {}):
		if job in ["produce", "garrison", "trade", "research"] or record.has("rounds"):
			actor.simple = false
	if signals and signals.holds.has(actor.id):
		_possess(actor)
	actor.visited = _clock
	actor.node = Library.structure(record.kind, level, record.style)
	_shelf.needed(record.kind, level, record.style)
	actor.node.position = Camera.ground(record.pos)
	if actor.fort:
		actor.node.rotation.y = -record.angle
	else:
		var file := _file(actor)
		var reach: float = record.radius / Camera.UNITS
		if file:
			reach = file.get_script_constant_map().get("CONTACT", reach)
			# Most turn to the camera, and what stands on the shore looks out to sea. The
			# original thirteen are turned part by part already.
			actor.node.rotation.y = Library.heading(record.kind, record.angle)
		if reach > 0.0:
			# City and military buildings stand on a poured pad, guns in a ring of dirt.
			Details.ground(actor.node, reach, "gun" if Structures.spec(record.kind)["class"] == "defense" else "hq")
			# Models from their own file are turned as a whole already.
			actor.node.get_node("Contact").rotation.y -= actor.node.rotation.y
	actor.turret = actor.node.get_node_or_null("Turret")
	actor.sleeps = actor.turret != null and _file(actor) != null and _file(actor).has_method("muzzle")
	actor.hangar = record.get("jobs", {}).has("pads")
	actor.strategic = _file(actor) != null and (record.has("clock") or record.has("ration") or record.has("ready_in") or record.get("stats", {}).has("blast"))
	actor.lofty = actor.turret != null and Structures.stats(record.kind, level).get("aims", []) == ["air"] \
			and actor.look in ["flak", "skyguard"]
	if actor.lofty:
		actor.known = _file(actor).get_script_constant_map()
		actor.rest = actor.known.REST
		actor.pitch = actor.rest
	if actor.turret:
		actor.mount = actor.turret.position
		actor.turret.rotation.y = Arsenal.REST
		actor.aim = actor.turret.rotation.y
	add_child(actor.node)
	return actor


func _raze(actor: Actor) -> void:
	_damp(actor, -INF)
	wear.release(actor.id)
	if actor.stall:
		herd.leave(actor.stall)
	if actor.node:
		actor.node.free()
		actor.node = null


## Turrets follow their last target for a while, then sweep their sector slowly.
func _point(actor: Actor, age: float, clock: float, dt: float) -> void:
	if actor.turret == null and not actor.manned:
		return
	var record := actor.record
	if not actor.live or not record.working:
		return
	var home := Arsenal.REST if not is_finite(actor.bearing) else actor.bearing - actor.node.rotation.y
	if age > 3.0 and record.raising == 0:
		home += sin(clock * 0.23 + actor.id * 1.7) * 0.42 * smoothstep(3.0, 6.0, age)
	actor.aim = lerp_angle(actor.aim, home, 1.0 - exp(-(24.0 if age < 0.5 else 2.2) * dt))
	if actor.turret:
		actor.turret.rotation.y = actor.aim
	if actor.lofty:
		actor.pitch = lerpf(actor.pitch, actor.rest if age > 3.0 or not is_finite(actor.raise) else actor.raise, 1.0 - exp(-(16.0 if age < 0.5 else 2.2) * dt))


## Which way the front of a building looks.
static func _turned(actor: Actor) -> Basis:
	return Basis(Vector3.UP, Library.heading(actor.kind, actor.record.get("angle", 0.0)))


## A battery opens as soon as it has something to shoot at, and not only for the shot.
## What the player can't see in front of somebody else's gun doesn't open it either.
func _rouse(actor: Actor, dt: float) -> bool:
	var record := actor.record
	if (_frame + actor.id) % 12 == 0 or not actor.live:
		actor.roused = false
		var reach: float = record.stats.range + (LOSES if actor.open_wide > 0.0 else 0.0)
		if actor.live and record.working and _game.phase == "combat":
			for ship: Dictionary in (_game.rival if actor.own else _game.player).ships:
				if ship.hp > 0 and not ship.get("hidden", false) and Eyes.see(_game, ship) and Terrain.distance(ship.pos, record.pos) <= reach:
					actor.roused = true
					break
	var was := actor.open_wide
	actor.open_wide = move_toward(was, float(actor.roused), dt / WAKES)
	actor.pose.open = actor.open_wide
	actor.pose.volley = actor.volley
	return actor.open_wide != was


## Who stands on the pads of an Airfield, how far each is armed, and whether the
## hangar has to open for one. What is only remembered has empty pads.
func _stands(actor: Actor, clock: float) -> void:
	var record := actor.record
	var pads := []
	var armed := []
	var gate := false
	if actor.live:
		for id: int in record.pads:
			var craft: Dictionary = _game.find(id) if id else {}
			var share := 1.0
			if craft.is_empty():
				pads.append("")
			elif craft.flight != "parked":
				pads.append("away")
				gate = gate or (craft.flight == "rolling" and Terrain.distance(craft.pos, Pads.door(record)) < GATEWAY * Camera.UNITS)
			else:
				share = Wing.loaded(craft)
				pads.append("ready" if share >= 1.0 else "arming")
			armed.append(share)
		gate = gate or (not record.progress.is_empty() and record.progress[0] > 0.96 and not record.queue.is_empty())
	actor.door = move_toward(actor.door, float(gate), maxf(0.0, clock - actor.opened) / OPENS)
	actor.opened = clock
	actor.pose.pads = pads
	actor.pose.armed = armed
	actor.pose.door = actor.door


# A building with a model file of its own may add constants for its door and the
# ground around it.
static func _file(actor: Actor) -> GDScript:
	return actor.node.get_meta("file") if actor.node.has_meta("file") else null


# Chimneys ---------------------------------------------------------------------

func _vents(actor: Actor) -> Array:
	var file := _file(actor)
	var turn := _turned(actor)
	var list := []
	if file:
		for row: Array in file.vents(actor.level):
			list.append([actor.node.position + turn * (row[0] as Vector3), row[1]])
		return list
	var mouths: Array = STACKS.get(actor.look, [])
	if actor.style == "cinder" or actor.look == "factory":
		mouths = CinderForge.chimneys(actor.look, actor.level) if actor.look != "power" else mouths
	for mouth: Vector3 in mouths:
		list.append([actor.node.position + turn * mouth, "steam" if actor.look == "power" else "smoke"])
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
	if live and (not sound or actor.held):
		wear.building(record, actor.node, clock, {"links": actor.links, "open": record.open})
		wear.hold(actor.id)
	else:
		wear.release(actor.id)
	actor.node.visible = (live and not sound) or moving or actor.held
	if moving:
		Library.animate(actor.node, clock, {"links": actor.links, "open": record.open, "working": true})
	if actor.node.visible:
		herd.leave(actor.stall)
	else:
		herd.enter(actor.stall)
	actor.asleep = not moving and not record.mending and wear.settled(actor.id, clock)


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


## Hackers wake the building they go into, work on or leave, and the one they sit in.
func _listen() -> void:
	for id: int in signals.holds:
		if _actors.has(id):
			_possess(_actors[id])
	for id: int in _held:
		if not signals.holds.has(id) and _actors.has(id):
			_possess(_actors[id])
	if not signals.holds.is_empty() or not _held.is_empty():
		_held.clear()
		for id: int in signals.holds:
			_held[id] = true
	if signals.seats != _seats:
		for list: Dictionary in [signals.seats, _seats]:
			for id: int in list:
				if _actors.has(id):
					_actors[id].stale = true
		_seats = signals.seats.duplicate()


func _possess(actor: Actor) -> void:
	var held: bool = signals.holds.has(actor.id)
	var spell: Array = signals.holds[actor.id].spells if held else []
	if actor.held == held and actor.spell == spell:
		return
	actor.held = held
	actor.spell = spell
	actor.stale = true
	if not actor.live and actor not in _fading:
		_fading.append(actor)


func _serve() -> void:
	var before := _serving
	_serving = {}
	for b in _depots:
		for unit in patients:
			if b.owner == unit.owner and b.working and Terrain.distance(b.pos, unit.pos) < b.radius + 170.0:
				_serving[b.id] = unit.kind
	for list: Dictionary in [before, _serving]:
		for id: int in list:
			if before.get(id) != _serving.get(id) and _actors.has(id):
				_actors[id].stale = true


# The grate a truck backs up to, on the side of its refinery that faces the ore.
func _dock(truck: Dictionary) -> void:
	if truck.kind == "freight":
		return
	var plant: Actor = _actors.get(truck.home)
	if plant == null or not plant.live:
		return
	# It only moves when the truck is sent to another field.
	var berth := [truck.dock, route(truck)[1]]
	if plant.docked == berth:
		return
	plant.docked = berth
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
	_rubble = 0
	_waits = false
	var due := []
	for ruin: Dictionary in _game.ruins:
		if _ruined.has(ruin.id):
			_ruined[ruin.id].named = _frame
		var actor: Actor = _actors.get(ruin.id)
		if ruin.owner != "player" and not _game.sees(ruin.pos):
			if actor and actor.doomed:
				actor.doomed = false
				_restless = true
			continue
		if wear.buried(ruin.id):
			wear.ruin(ruin, clock)
			continue
		if actor == null:
			_fell(ruin, null, clock)
			continue
		# Whatever a big blast brings down stands until its wave is there.
		due.append([wear.arrival(ruin.pos, ruin.radius, ruin.at), ruin])
	if due.size() > 1:
		due.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1].id < b[1].id))
	var room := RUBBLE * (2 if due.size() > CROWDED else 1)
	for next: Array in due:
		var actor: Actor = _actors[next[1].id]
		# Two that fall together come down a frame apart.
		if clock < next[0] or _rubble >= room:
			actor.doomed = true
			_waits = true
			continue
		_rubble += 1 if next[1].kind in FORTS else RUBBLE
		_fell(next[1], actor, clock)
	for id: int in _ruined.keys():
		if clock - _ruined[id].at > 60.0 or _ruined[id].named != _frame:
			_ruined.erase(id)
			changed = true


func _fell(ruin: Dictionary, actor: Actor, clock: float) -> void:
	var model: Node3D
	var stood := actor != null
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
		wear.release(actor.id)
		model = actor.node
		model.visible = true
		actor.node = null
		_actors.erase(ruin.id)
		# A breach is no reason to lay the roads again.
		changed = changed or not actor.fort
	wear.ruin(ruin, clock, model, stood)
	if not _ruined.has(ruin.id) and ruin.kind not in FORTS:
		var entry := ruin.duplicate()
		entry.merge({"style": "vale" if ruin.owner == "player" else "cinder"})
		entry.named = _frame
		entry.eighths = _slab_left(entry)
		_ruined[ruin.id] = entry
		changed = true


## The slab breaks up with the last of its ruin.
func _slab_left(ruin: Dictionary) -> int:
	return roundi(clampf((60.0 - _clock + ruin.at) / 6.0, 0.0, 0.99) * 8.0)


## Is this one of those that stand in a ring of sandbags and not on a clean slab? By what
## it does, so that the building of a pack gets the ground it needs.
static func guns(kind: String) -> bool:
	var spec := Structures.spec(kind)
	return spec["class"] == "defense" and kind not in FORTS or spec.jobs.has("radar")


## A headquarters has its crews inside, and a yard at the shore has its own quay.
static func drives(kind: String) -> bool:
	var spec := Structures.spec(kind)
	return kind != "hq" and not spec.jobs.has("dock") and DOORS.any(func(job: String) -> bool: return spec.jobs.has(job))


## What grounds.gd paves. Walls stand on open ground that is only cleared.
func _survey() -> void:
	surveyed = true
	_repave = false
	lots.clear()
	var ids := _actors.keys()
	for id: int in _ruined:
		if not _actors.has(id):
			ids.append(id)
	ids.sort()
	for id: int in ids:
		var actor: Actor = _actors.get(id)
		var site: String = Structures.spec(actor.kind if actor else _ruined[id].kind).get("site", "")
		if site == "deposit" or (site == "shore" and actor == null):
			# Nobody paves the sea, and a yard on the shore brings its own quay.
			continue
		if actor == null:
			# The slab outlives the building. Just short of whole, it carries no equipment.
			var ruin: Dictionary = _ruined[id]
			lots.append({"id": id, "pos": ruin.pos, "radius": ruin.radius, "kind": ruin.kind, "style": ruin.style,
				"paved": minf(0.99, ruin.eighths / 8.0), "guns": guns(ruin.kind)})
			continue
		var lot := {"id": id, "pos": actor.record.pos, "radius": actor.record.radius, "kind": actor.kind, "style": actor.style,
			"paved": actor.paved / 8.0, "guns": guns(actor.kind), "doors": drives(actor.kind)}
		if actor.fort or site == "shore":
			lot.bare = true
		lots.append(lot)
