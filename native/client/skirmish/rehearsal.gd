extends Node3D
## Draws everything a battle can ever show, once, before the battle. The graphics chip
## compiles a shader the first time something with it is drawn, and that can take longer
## than ten frames. So it has to happen behind the picture that covers the loading.
##
## This is a small match of its own on the same map, played by the same field: every
## building and unit of both sides is put up, damaged, hacked, repaired and blown up in
## a few dozen frames. Nothing here lists a shader. Whoever adds a building or a unit
## has it in here already. Anything new that is drawn by other means needs an act, and
## rehearsal_test.gd says so.
##
##   var rehearsal := Rehearsal.new()
##   add_child(rehearsal)
##   while rehearsal.play(): ...      once a frame
##   rehearsal.progress()             0 to 1
##
## What has been compiled stays for as long as the program runs, so the next match, a
## loaded game and another map only need it if `played` is false.
const Camera = preload("res://client/input/camera.gd")
const Fog = preload("res://game/skirmish/fog.gd")
const Marks = preload("marks.gd")
const Skirmish = preload("res://game/skirmish/skirmish.gd")
const Structures = preload("res://game/catalogs/structures.gd")
const Terrain = preload("res://game/terrain.gd")
const Units = preload("res://game/catalogs/units.gd")
const STEP := 1.0 / 20.0
## The stage in map units, around the middle of the map, and the places on it.
const ZOOM := 0.42
const CELL := Vector2(185, 165)
const COLUMNS := 14
## Buildings that go up on one frame.
const BATCH := 3
## Without a screen nothing is ever compiled.
static var played := DisplayServer.get_name() == "headless"

var _field
var _game: Skirmish
var _acts: Array[Callable] = []
var _next := 0
var _places := 0
var _view := {}
var _seats := {}


func _ready() -> void:
	_game = Skirmish.new({"seed": 5, "commander": false})
	for list: Array in [_game.units, _game.structures]:
		for record: Dictionary in list.duplicate():
			if _game.find(record.id):
				_game.remove(record)
	_game.events.clear()
	var camera := Camera.new()
	camera.size = get_viewport().get_visible_rect().size
	camera.center = Terrain.WORLD * 0.5
	camera.zoom = ZOOM * minf(camera.size.y / 900.0, camera.size.x / 1600.0)
	# field.gd names this file, so it can't be named here before both are loaded.
	_field = load("res://client/skirmish/field.gd").new()
	_field.bare = true
	add_child(_field)
	_field.setup(_game, camera)
	_view = Marks.blank()
	_cast()


func progress() -> float:
	return float(_next) / _acts.size()


## One act, and one frame of what comes of it. False when it is over.
func play() -> bool:
	if _next >= _acts.size():
		played = true
		return false
	_acts[_next].call()
	_next += 1
	_game.update(STEP)
	var events: Array = _game.events.duplicate()
	_game.events.clear()
	_field.present(_view, events, STEP)
	return true


func _wait(frames: int) -> void:
	for i in frames:
		_acts.append(func() -> void: pass)


# The stage --------------------------------------------------------------------

func _spot() -> Vector2:
	var at := Vector2((_places % COLUMNS) - (COLUMNS - 1) * 0.5, (_places / COLUMNS) - 5.0)
	_places += 1
	return Terrain.WORLD * 0.5 + at * CELL


func _put(owner: String, kind: String, level := 1) -> Dictionary:
	var b := _game.structure(_game.side(owner), kind, _spot())
	for next in range(2, level + 1):
		b.raising = next
		_game.finish_site(b)
	return b


func _unit(owner: String, kind: String) -> Dictionary:
	return _game.spawn(_game.side(owner), kind, _spot())


func _settle() -> void:
	for side in _game.sides:
		_game.Power.refresh(_game, side)
	for side in _game.sides:
		_game.refresh(side, true)
	_game.fleet.discover(_game)


# The acts ---------------------------------------------------------------------

func _cast() -> void:
	_acts.append(_open)
	var kinds := Structures.ids().filter(func(id: String) -> bool: return id != "hq")
	for owner: String in ["player", "rival"]:
		for i in range(0, kinds.size(), BATCH):
			_acts.append(_build.bind(owner, kinds.slice(i, i + BATCH)))
	_acts.append(_enlist)
	for share: float in [0.15, 0.5, 0.9]:
		_acts.append(_work.bind(share))
	_acts.append(_build_on)
	_wait(2)
	_acts.append(_hurt)
	_acts.append(_hack)
	_wait(2)
	for valid: bool in [true, false]:
		_acts.append(_plan.bind(valid))
	_acts.append(_fight)
	_wait(3)
	_acts.append(_sink)
	_acts.append(_fall)
	# The field makes a wreck or two on each frame, and aircraft take a moment to land.
	_wait(16)


func _open() -> void:
	for owner: String in ["player", "rival"]:
		_put(owner, "hq", 3)
		for i in 5:
			_put(owner, "power", 3)
	var eyes := _unit("player", "scout")
	eyes.sight = 5000.0
	_settle()


func _build(owner: String, kinds: Array) -> void:
	for kind: String in kinds:
		var b := _put(owner, kind, 3)
		if b.jobs.has("hack"):
			_seats[owner] = b
	_settle()


func _enlist() -> void:
	for owner: String in ["player", "rival"]:
		for kind: String in Units.ids():
			if kind != "vanguard":
				_unit(owner, kind)
	_settle()


## Every hall has something on its line.
func _work(share: float) -> void:
	for b: Dictionary in _game.structures:
		if b.jobs.has("produce"):
			b.queue = [b.jobs.produce.units[0]]
			b.progress[0] = share


## Sites and upgrades half way, trucks with their load, repairs, refits, and an army on
## the move.
func _build_on() -> void:
	for owner: String in ["player", "rival"]:
		for kind: String in ["power", "cannon", "wall"]:
			var side = _game.side(owner)
			var site := _game.structure(side, kind, _spot(), 0.0, false)
			site.work = 0.55
			side.projects.append([site.id])
			var old := _put(owner, kind)
			old.raising = 2
			old.work = 0.5
			side.projects.append([old.id])
		var fixed := _unit(owner, "tank")
		fixed.refitting = true
		fixed.refit_progress = 0.5
		_unit(owner, "siege").mending = true
		var army: Array = _game.side(owner).units.filter(func(u: Dictionary) -> bool: return u.layer == "ground" and not u.refitting)
		for u: Dictionary in army:
			u.merge({"moving": true, "path": [u.pos + CELL], "destination": u.pos + CELL}, true)
	for truck: Dictionary in _game.trucks:
		truck.pos = _spot()
		truck.rig.cargo = 1.0
	_settle()


func _hurt() -> void:
	for b: Dictionary in _game.structures:
		if b.kind != "hq":
			b.hp = maxi(1, roundi(b.max_hp * [0.6, 0.25][b.id % 2]))
	for u: Dictionary in _game.units:
		if u.layer == "air":
			u.hp = roundi(u.max_hp * 0.25)


## Every operation, on either side.
func _hack() -> void:
	var targets := {"investigate": "barracks", "blackout": "power", "lock": "factory", "takeover": "cannon", "open": "gate", "siphon": "refinery"}
	for owner: String in ["player", "rival"]:
		var side = _game.side(owner)
		var foe = _game.enemy(owner)
		for op: String in targets:
			var b: Dictionary = foe.buildings.filter(func(each: Dictionary) -> bool: return each.kind == targets[op] and each.ready)[0]
			Fog.remember(side, b)
			_game.Hack.create(_game, side, _seats[owner].id, 0)
			side.hackers[-1].merge({"op": op, "target": b.id, "state": "connected", "work": 1.0}, true)
	_game.Hack.sync(_game)


## A building under the pointer, where it fits and where it doesn't.
func _plan(valid: bool) -> void:
	_view.merge({"placing": "tesla" if valid else "power", "pointer": _spot(), "valid": valid}, true)


func _fight() -> void:
	_view.placing = ""
	_game.phase = "combat"
	var gun: Dictionary = _game.player.buildings[1]
	var prey: Dictionary = _game.rival.buildings[1]
	for kind: String in ["tank", "missile", "mortar", "tesla"]:
		_game.Weapon._shot(_game, gun, kind, gun.pos, prey, 0.1)
	_game.event(_game.player, "shield", {"id": gun.id, "pos": gun.pos, "from": prey.pos, "amount": 1})


## Aircraft that are shot down low are on the ground before the curtain opens.
func _sink() -> void:
	for u: Dictionary in _game.units:
		if u.layer == "air":
			# On open ground, because on a roof it leaves no wreck.
			u.merge({"height": 0.0, "speed": 0.0, "pos": _spot()}, true)


## One of everything comes down.
func _fall() -> void:
	for owner: String in ["player", "rival"]:
		var gone := {}
		for record: Dictionary in _game.side(owner).trucks + _game.side(owner).buildings + _game.side(owner).units:
			if record.kind != "hq" and not gone.has(record.kind):
				gone[record.kind] = true
				record.hp = 0
				_game.dead.append(record)
	_game.Weapon.resolve(_game)
