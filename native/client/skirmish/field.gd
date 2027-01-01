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
##   fire.gd     everything that is shot, and where it lands
##   crowd.gd    people at work between the buildings
##   grounds.gd  concrete, roads and equipment that join a base
##   signals.gd  what the player may know about hackers, read once a frame
##   wire.gd     the lines from the player's hackers to their targets
##   grip.gd     what a hacker does to a building, on the building
##   veil.gd     the edge of what a Veil Tower hides
##   marks.gd    selection, health, orders and the building ghost's labels
const Buildings = preload("res://game/catalogs/structures.gd")
const Library = preload("res://client/models/library.gd")
const Camera = preload("res://client/input/camera.gd")
const Cargo = preload("res://client/world/cargo.gd")
const Daylight = preload("res://client/world/daylight.gd")
const Crowd = preload("crowd.gd")
const Estate = preload("estate.gd")
const Fire = preload("fire.gd")
const Ghost = preload("ghost.gd")
const Grip = preload("grip.gd")
const Grounds = preload("grounds.gd")
const Marks = preload("marks.gd")
const Ranks = preload("ranks.gd")
const Shroud = preload("res://client/world/shroud.gd")
const Signals = preload("signals.gd")
const Streets = preload("res://client/terrain/streets.gd")
const Terrain = preload("res://game/terrain.gd")
const Valley = preload("res://client/terrain/valley.gd")
const Veil = preload("veil.gd")
const Wing = preload("wing.gd")
const Wire = preload("wire.gd")
const TICK := 1.0 / 60.0

var lens := Camera3D.new()
var shroud := Shroud.new()
var estate := Estate.new()
var ranks := Ranks.new()
var wing := Wing.new()
var fire := Fire.new()
var crowd := Crowd.new()
var marks := Marks.new()
var grounds := Grounds.new()
var signals := Signals.new()
var wire := Wire.new()
var grip := Grip.new()
var veil := Veil.new()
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
var _planning := false
var _survey_land: Valley
var _survey_cover: Streets
var _survey_revision := -1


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
	for layer: Node in [_terrain, grounds, estate, ranks, wing, fire, crowd, grip, veil, _ghost]:
		add_child(layer)
	grounds.setup(_terrain.ground_cover)
	estate.signals = signals
	estate.setup(game, camera)
	ranks.wear = estate.wear
	ranks.doorway = estate.doorway
	ranks.setup(game, camera)
	wing.wear = estate.wear
	wing.estate = estate
	wing.ranks = ranks
	wing.fire = fire
	wing.setup(game, camera)
	estate.patients = ranks.mending
	fire.wear = estate.wear
	fire.estate = estate
	fire.ranks = ranks
	fire.wing = wing
	fire.setup(game)
	_ghost.setup(game, grounds)
	_cargo.assign(_crates(self))
	add_child(shroud)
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


## Prepare the next model a match can need. Returns false when all are ready.
func warm() -> bool:
	return estate.warm()


func backdrop() -> void:
	shroud.visible = false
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
	_ghost.survey(plan.preview, plan.problem == "", _survey_cover)


func _reveal(on: bool) -> void:
	for layer: Node in [_terrain, grounds, estate, ranks, wing, fire, crowd, grip, veil, shroud, wire, marks]:
		layer.visible = on


func present(view: Dictionary, events: Array, dt: float) -> void:
	if _planning:
		_planning = false
		_survey_land.free()
		_survey_land = null
		_survey_revision = -1
		_reveal(true)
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
	signals.read(_game)
	estate.present(events, clock, dt)
	ranks.dishes = signals.dishes
	ranks.present(events, clock, _game.time + _bank - TICK, dt)
	wing.present(events, clock, dt)
	fire.present(events, clock)
	estate.settle(clock)
	grip.present(signals, estate, clock)
	veil.present(_game.player.veils, clock)
	crowd.present(estate, clock)
	_land()
	_ghost.present(view)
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
