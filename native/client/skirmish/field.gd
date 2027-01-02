extends Node3D
## The battlefield of a Skirmish, in place of battlefield.gd. It takes the same
## calls from the app: setup, present, survey, backdrop, model_for_pick and
## shroud. The camera, land, light and fog are the ones every mode shares.
##
## The simulation owns every position and outcome. This scene keeps its clock on
## the game's own time, so a paused game stands still and a loaded one shows the
## picture it was saved with. marks.gd describes the `view` both of them read.
##
##   estate.gd   buildings, walls, ruins and the last seen Union base
##   ranks.gd    vehicles, squads and ore trucks
##   wing.gd     aircraft, drawn at the height sky.gd gives them
##   armada.gd   ships, and who of them may be seen
##   fire.gd     everything that is shot, and where it lands
##   crowd.gd    people at work between the buildings
##   grounds.gd  concrete, roads and equipment that join a base
##   signals.gd  what the player may know about hackers, read once a frame
##   wire.gd     the lines from the player's hackers to their targets
##   grip.gd     what a hacker does to a building, on the building
##   veil.gd     the edge of what a Veil Tower hides
##   flash.gd    the light on whatever was just selected
##   marks.gd    selection, health, orders and the building ghost's labels
const Armada = preload("armada.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Launches = preload("launches.gd")
const Library = preload("res://client/models/library.gd")
const Camera = preload("res://client/input/camera.gd")
const Cargo = preload("res://client/world/cargo.gd")
const Daylight = preload("res://client/world/daylight.gd")
const Crowd = preload("crowd.gd")
const Domes = preload("domes.gd")
const Estate = preload("estate.gd")
const Eyes = preload("eyes.gd")
const Fire = preload("fire.gd")
const Flash = preload("flash.gd")
const Ghost = preload("ghost.gd")
const Grip = preload("grip.gd")
const Grounds = preload("grounds.gd")
const Marks = preload("marks.gd")
const Ranks = preload("ranks.gd")
const Rehearsal = preload("rehearsal.gd")
const Scans = preload("scans.gd")
const Shroud = preload("res://client/world/shroud.gd")
const Signals = preload("signals.gd")
const Streets = preload("res://client/terrain/streets.gd")
const Tidings = preload("tidings.gd")
const Terrain = preload("res://game/terrain.gd")
const Valley = preload("res://client/terrain/valley.gd")
const Veil = preload("veil.gd")
const Wing = preload("wing.gd")
const Wire = preload("wire.gd")
const TICK := 1.0 / 60.0
## Seconds without any movement before something else is rehearsed, and between two
## of them.
const CALM := 0.8
const SPACED := 2.5
## Seconds between two steps while somebody builds a missile, and while one is in the air,
## as in a game that is loaded in that moment.
const HURRIES := 1.0
const HURRIED := 0.4
## Frames between two looks at who drills where.
const SURVEYS := 12

var lens := Camera3D.new()
var shroud := Shroud.new()
var estate := Estate.new()
var ranks := Ranks.new()
var wing := Wing.new()
var armada := Armada.new()
var fire := Fire.new()
var launches := Launches.new()
var domes := Domes.new()
var scans := Scans.new()
var tidings := Tidings.new()
var crowd := Crowd.new()
var marks := Marks.new()
var grounds := Grounds.new()
var signals := Signals.new()
var wire := Wire.new()
var grip := Grip.new()
var veil := Veil.new()
var flash := Flash.new(self)
var clock := 0.0
var _game
var _camera: Camera
var _terrain := Valley.new()
var _ghost := Ghost.new()
var _cargo: Array[Node3D] = []
var _bank := 0.0
var _stamp := 0.0
var _epilogue := 0.0
var _held := []
var _haulers := {}
var _frame := 0
# The deposits that lost their buoy to a rig.
var _drilled := {}
var _planning := false
var _survey_land: Valley
var _survey_cover: Streets
var _survey_revision := -1
var _rehearsal: Rehearsal
var _rehearsed := 0
# What the curtain had to do when it came down.
var _steps := 0
var _since := 0
# Where the camera and the pointer were, and since when nothing has happened.
var _resting := []
var _calm := 0.0
var _waited := 0.0
var _curtain: Curtain
# Building models that no match has needed yet are still to be made, see shelf.gd.
var _shelf := false


func setup(game, camera: Camera) -> void:
	_game = game
	Library.sprites.clear()
	Library.tints.clear()
	for id in Buildings.ids():
		var rule := Buildings.spec(id)
		if rule.has("sprite"):
			Library.sprites[id] = rule.sprite
			if rule.color != "ffffff":
				Library.tints[id] = Color(rule.color)
	_camera = camera
	_stamp = game.time
	clock = game.time
	Daylight.shine(self)
	lens.projection = Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.apply_to(lens)
	add_child(lens)
	lens.make_current()
	for layer: Node in [_terrain, grounds, estate, ranks, wing, armada, fire, launches, domes, crowd, grip, veil, _ghost]:
		add_child(layer)
	grounds.setup(_terrain.ground_cover)
	estate.signals = signals
	estate.fire = fire
	estate.tidings = tidings
	estate.setup(game, camera)
	ranks.wear = estate.wear
	ranks.doorway = estate.doorway
	ranks.setup(game, camera)
	wing.wear = estate.wear
	wing.estate = estate
	wing.ranks = ranks
	wing.fire = fire
	wing.setup(game, camera)
	armada.wear = estate.wear
	armada.ranks = ranks
	armada.fire = fire
	armada.setup(game, camera)
	estate.patients = ranks.mending
	fire.wear = estate.wear
	fire.estate = estate
	fire.ranks = ranks
	fire.wing = wing
	fire.armada = armada
	ranks.armada = armada
	fire.setup(game)
	domes.ranks = ranks
	fire.domes = domes
	fire.launches = launches
	launches.fire = fire
	launches.wear = estate.wear
	launches.estate = estate
	_ghost.setup(game, grounds)
	_cargo.assign(_crates(self))
	add_child(shroud)
	add_child(scans)
	add_child(wire)
	add_child(marks)
	marks.setup(game, camera, self)


static func _crates(land: Node3D) -> Array:
	return Terrain.SUPPLIES.map(func(pos: Vector2) -> Node3D:
		var crate := Cargo.create_box()
		crate.position = Camera.ground(pos)
		land.add_child(crate)
		return crate)


## The model under a building's or unit's permanent id. Vehicles of one kind
## share theirs, so read it before asking for the next.
func model_for_pick(id: Variant) -> Node3D:
	if not id is int:
		return null
	var model := estate.model_for_pick(id)
	return model if model else ranks.model_for_pick(id)


## Prepare the next thing a match can need, and say whether more are left. Call it once
## a frame after setup(), whatever kind of game it is. Until it returns false the field
## covers itself and shows how far it is, and present() does nothing. So hold the game.
## It takes about three seconds, or as long as the first things of a match need. The rest
## of the building models follow bit by bit while the match is running, see shelf.gd.
func warm() -> bool:
	if _curtain == null:
		_curtain = Curtain.new()
		_curtain.camera = _camera
		add_child(_curtain)
		_rehearsal = Rehearsal.new()
		_rehearsal.scenery(Valley.samples())
		_steps = _rehearsal.left()
		if _steps == 0:
			_rehearsal.free()
			_rehearsal = null
		else:
			add_child(_rehearsal)
			_rehearsed = Rehearsal.done
			# The menus may have done a part of it already. This bar is about the rest.
			_curtain.share = 0.0
			_curtain.working = true
			_since = Time.get_ticks_msec()
			return true
	if _curtain.working:
		var waited := (Time.get_ticks_msec() - _since) / 1000.0
		if _rehearsal.step(waited >= Rehearsal.patience):
			_curtain.share = maxf(_curtain.share, clampf(1.0 - float(_rehearsal.left()) / _steps, 0.0, 1.0))
			_curtain.queue_redraw()
			return true
		_curtain.working = false
		if not Rehearsal.needed():
			_rehearsal.free()
			_rehearsal = null
		_curtain.share = 1.0
		_curtain.queue_redraw()
	if _curtain.last > 0:
		_curtain.last -= 1
		return true
	_curtain.free()
	_curtain = null
	_shelf = true
	return false


## What a match shows later on is rehearsed in moments when nothing moves on the screen,
## one thing at a time. Each may hold up a single picture. True if this was such a moment.
func _wait_for_calm(view: Dictionary, events: Array) -> bool:
	var resting := [_camera.center, _camera.zoom, _camera.yaw, view.pointer, view.selected.size(), view.placing]
	var fighting: bool = events.any(func(event: Dictionary) -> bool:
		return event.type in ["shot", "hit", "destroy", "collapse"] and Eyes.combat(_game, event))
	_calm = 0.0 if fighting or resting != _resting else _calm + get_process_delta_time()
	_resting = resting
	_waited += get_process_delta_time()
	# The heaviest picture of the game is at least three minutes away once somebody builds a
	# missile. By then everything has been drawn once, calm or not. It flies for twelve seconds.
	var hurry: bool = (not tidings.clocks.is_empty() and _waited >= HURRIES) or (not tidings.missiles.is_empty() and _waited >= HURRIED)
	if not hurry and (_calm < CALM or _waited < SPACED):
		return false
	_waited = 0.0
	if not _rehearsal.step():
		_rehearsal.free()
		_rehearsal = null
	return true


## Covers the battlefield while it is being prepared. The sidebar lies over it.
class Curtain extends Node2D:
	const FONT = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
	var camera: Camera
	var share := 1.0
	# Something is still rehearsed. After that the match itself is drawn behind it.
	var working := false
	var last := 2

	func _draw() -> void:
		var field := camera.field_rect()
		draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color("0b1319"))
		var at := field.get_center().round()
		draw_string(FONT, at + Vector2(-150, -16), "PREPARING THE BATTLEFIELD", HORIZONTAL_ALIGNMENT_CENTER, 300, 20, Color("aebcc4"))
		draw_rect(Rect2(at - Vector2(110, 0), Vector2(220, 3)), Color("2a3a44"))
		draw_rect(Rect2(at - Vector2(110, 0), Vector2(roundf(220.0 * share), 3)), Color("81eaff"))


## A rig stands where the buoy was. This goes by what the player knows: a rig that nobody
## has found leaves its buoy alone, and after one that is gone the buoy is back as soon as
## somebody looks there, and not before.
func _drill() -> void:
	if Terrain.DEPOSITS.is_empty():
		return
	var free: Array = _game.player.offshore_deposits()
	for i in Terrain.DEPOSITS.size():
		var taken: bool = i not in free and _game.intel.known(Terrain.DEPOSITS[i])
		if taken != _drilled.has(i) and (taken or _game.sees(Terrain.DEPOSITS[i])):
			_terrain.set_drilled(i, taken)
			if taken:
				_drilled[i] = true
			else:
				_drilled.erase(i)


## The fog over a scan goes off with its ring.
func _lids() -> void:
	shroud.lids.clear()
	for scan in scans.list():
		if scan.radius <= 0.0:
			var gone: float = (clock - scan.since - Scans.WAITS) * Scans.RUNS
			if gone < Terrain.WORLD.length() * 1.4:
				shroud.lids.append([scan.pos, -1.0, maxf(0.0, gone)])
		elif scan.open(clock) < 1.0:
			shroud.lids.append([scan.pos, scan.radius, scan.open(clock)])


func backdrop() -> void:
	shroud.visible = false
	scans.visible = false
	wire.visible = false
	marks.visible = false


# A map being chosen for the next game covers this one without touching it.
func survey(plan) -> void:
	if not _planning:
		_planning = true
		_reveal(false)
		for crate in _cargo:
			crate.visible = false
	if _survey_revision != Terrain.revision:
		_survey_revision = Terrain.revision
		if _survey_land:
			_survey_land.free()
		_survey_land = Valley.new()
		add_child(_survey_land)
		_survey_cover = Streets.new()
		_survey_land.add_child(_survey_cover)
		_survey_cover.index_cover(_survey_land.ground_cover)
		_crates(_survey_land)
	plan.camera.apply_to(lens)
	_ghost.survey(plan.preview, plan.problem == "", _survey_cover, plan.angle)


func _reveal(on: bool) -> void:
	for layer: Node in [_terrain, grounds, estate, ranks, wing, armada, fire, launches, domes, crowd, grip, veil, shroud, scans, wire, marks]:
		layer.visible = on


func present(view: Dictionary, events: Array, dt: float) -> void:
	if _curtain and _curtain.working:
		return
	var rehearsed: bool = _rehearsal != null and _curtain == null and _wait_for_calm(view, events)
	if _planning:
		_planning = false
		_survey_land.free()
		_survey_land = null
		_survey_revision = -1
		_reveal(true)
	# One thing at a time: never both in one picture.
	if _shelf and not rehearsed:
		_shelf = estate.warm(get_process_delta_time(), not tidings.clocks.is_empty())
	if _game.phase in ["won", "lost"]:
		# Results stop the mission on the last shot. Let the headquarters burn
		# and come down behind them.
		_epilogue += get_process_delta_time()
	# The game moves in whole ticks. Keep the part of a tick it still owes, and
	# draw one tick behind, where both ends of every step are known.
	_bank = clampf(_bank + dt - (_game.time - _stamp), 0.0, TICK)
	_stamp = _game.time
	var now: float = _game.time + _bank + _epilogue
	dt = maxf(0.0, now - clock)
	clock = now
	_camera.apply_to(lens)
	var craters: Array = _game.player.craters()
	estate.wear.blasts(craters, clock)
	_terrain.burn(craters, clock)
	lens.position += estate.wear.tremor(clock, _camera.center, _camera.size.length() * 0.5 / _camera.zoom)
	if _frame % SURVEYS == 0:
		_drill()
	signals.read(_game)
	tidings.read(_game, events)
	estate.present(events, clock, dt)
	ranks.dishes = signals.dishes
	ranks.present(events, clock, _game.time + _bank - TICK, dt)
	wing.present(events, clock, dt)
	armada.present(events, clock, dt)
	domes.present(tidings.domes, events, clock)
	launches.present(tidings.missiles, events, clock)
	fire.present(events, clock)
	estate.settle(clock)
	grip.present(signals, estate, clock)
	veil.present(_game.player.veils, clock)
	# One slow picture must not swallow all of it.
	flash.present(_game, view.selected, minf(get_process_delta_time(), 0.1))
	crowd.present(estate, clock)
	_land()
	_ghost.present(view)
	scans.present(tidings.scans, events, _camera, clock)
	_lids()
	shroud.present(_game.intel, _camera)
	wire.present(signals, estate, ranks, _camera, clock)
	marks.present(view, events, clock)


func _land() -> void:
	_frame += 1
	if _held != _game.outposts:
		for i in Terrain.CAMPS.size():
			_terrain.set_claimed(i, i in _game.outposts)
		_held = _game.outposts.duplicate()
	for i in _cargo.size():
		_cargo[i].visible = i not in _game.claimed and _game.intel.known(Terrain.SUPPLIES[i])
	# Trucks pick a new road now and then. Buildings change the ground at once.
	if not estate.surveyed and _frame % 20:
		grounds.advance()
		return
	# Only the player's own roads are cleared. Others would give their ore away.
	_haulers.clear()
	for truck: Dictionary in _game.trucks:
		if truck.kind == "freight":
			continue
		var home: Dictionary = _game.find(truck.home)
		if truck.owner == "player" and not home.is_empty() and Terrain.inside(truck.dock):
			_haulers[home.pos] = {"path": Estate.route(truck)}
	grounds.present(estate.lots, _haulers, _frame == 1)
