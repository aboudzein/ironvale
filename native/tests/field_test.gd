extends SceneTree
## The Skirmish field against the real simulation: it draws only what the player
## may know, stands still when the clock does, moves between ticks, and leaves
## nothing behind after a large battle.
const Brush = preload("res://client/skirmish/brush.gd")
const Camera = preload("res://client/input/camera.gd")
const Estate = preload("res://client/skirmish/estate.gd")
const Field = preload("res://client/skirmish/field.gd")
const Freighter = preload("res://client/models/freighter.gd")
const Library = preload("res://client/models/library.gd")
const Marks = preload("res://client/skirmish/marks.gd")
const Match = preload("res://tests/skirmish_match_test.gd")
const Shelf = preload("res://client/skirmish/shelf.gd")
const Skirmish = preload("res://game/skirmish/skirmish.gd")
const Stage = preload("res://tests/support/stage.gd")
const Structures = preload("res://game/catalogs/structures.gd")
const Terrain = preload("res://game/terrain.gd")
const Whole = preload("res://client/models/whole.gd")
const OPEN := Vector2(2140, 1450)
const TICK := 1.0 / 60.0
var _passed := 0
var _failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for test: Callable in [_smooth, _rollout, _pause, _between_ticks, _fog, _capture, _walls, _losses, _cancel, _load, _people, _ghosts, _turned, _lives, _leaves, _in_line, _bunker, _quiet, _awake, _next_frame, _view, _wires, _secrets, _breaches, _operators, _finder, _outlines, _marks, _signs, _veils, _freight, _docks, _labs, _signals, _battle, _match, _yards, _packs, _order, _pace, _demand]:
		await test.call()
		await process_frame
	print("Field: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _raise(stage: Stage) -> Field:
	var camera := Camera.new()
	camera.size = Vector2(1600, 900)
	camera.center = stage.middle
	camera.zoom = 0.97
	var field := Field.new()
	root.add_child(field)
	field.setup(stage.game, camera)
	return field


func _play(stage: Stage, field: Field, seconds: float, dt := TICK, view := Marks.blank()) -> void:
	for i in roundi(seconds / dt):
		stage.game.update(dt)
		var events: Array = stage.game.events.duplicate()
		stage.game.events.clear()
		field.present(view, events, dt)


## Everything a player could see move, as numbers.
func _pose(field: Field) -> Array:
	var list := [field.clock]
	for id in field.ranks._actors:
		var actor = field.ranks._actors[id]
		list.append([id, actor.at, actor.yaw, actor.aim, actor.walked])
	for actor in field.estate.actors():
		for part in actor.node.find_children("*", "MeshInstance3D", true, false):
			list.append(part.transform)
	return list


func _smooth() -> void:
	# Three screen refreshes to two ticks, as on a 90 Hz display.
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 600, 0)
	var tank := stage.unit("player", "tank", -400, 0)
	stage.open()
	var field := _raise(stage)
	stage.game.player.move([tank.id], stage.middle + Vector2(250, 0))
	_play(stage, field, 0.5, TICK)
	var steps := []
	var last: Vector3 = field.ranks.find(tank.id).at
	for i in 45:
		_play(stage, field, TICK / 1.5, TICK / 1.5)
		var at: Vector3 = field.ranks.find(tank.id).at
		steps.append(at.distance_to(last))
		last = at
	var expected: float = tank.speed * TICK / 1.5 / Camera.UNITS
	_check(steps.all(func(step: float) -> bool: return absf(step - expected) < expected * 0.05),
		"A tank stutters between ticks: %s" % [steps.slice(0, 8)])
	_check(last.distance_to(Camera.ground(tank.pos)) < tank.speed * TICK * 1.1 / Camera.UNITS, "The drawn tank fell behind its own")
	field.free()


func _rollout() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 350, 0)
	stage.put("player", "power", 0, -270)
	stage.put("player", "factory", 0, 0, 2, {"queue": ["tank"], "progress": [0.98]})
	stage.open()
	var field := _raise(stage)
	_play(stage, field, 0.7)
	_check(stage.game.units.size() == 1, "The factory should have finished a tank")
	var tank: Dictionary = stage.game.units[0]
	var actor := field.ranks.find(tank.id)
	_check(actor.gate.is_finite(), "The tank should leave through the factory door")
	_play(stage, field, 1.5)
	_check(not actor.gate.is_finite() and actor.spot.is_equal_approx(tank.pos),
		"A tank with no rally point stayed in the factory door")
	field.free()


func _pause() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 0, 0)
	stage.put("player", "power", 260, -120, 3)
	stage.put("player", "factory", -300, 0, 2, {"queue": ["tank"], "progress": [0.3]})
	stage.site("player", "barracks", 0, 300, 0.5)
	stage.unit("player", "tank", -500, 200)
	stage.unit("player", "rifle", -500, 300)
	stage.unit("rival", "tank", -640, 210)
	stage.open(true)
	var field := _raise(stage)
	_play(stage, field, 1.0)
	var before := _pose(field)
	for i in 5:
		field.present(Marks.blank(), [], 0.0)
	_check(_pose(field) == before, "Something moved while the game was paused")
	field.free()


func _fog() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", -1000, 500)
	var seen := stage.put("rival", "factory", 200, 0)
	var hidden := stage.put("rival", "power", 1400, 0)
	var tank := stage.unit("rival", "tank", 1400, 200)
	var scout := stage.unit("player", "scout", -100, 0)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, 0.1)
	_check(field.estate.find(seen.id) != null and field.estate.find(seen.id).live, "A building in sight is missing")
	_check(field.estate.find(hidden.id) == null and field.ranks.find(tank.id) == null, "The fog gave something away")
	_check(field.model_for_pick(hidden.id) == null and field.model_for_pick(tank.id) == null, "Something in the fog can be picked")
	_check(field.estate.lots.all(func(lot: Dictionary) -> bool: return lot.id != hidden.id), "Concrete shows where a hidden building stands")
	stage.game.remove(scout)
	stage.game.refresh(stage.game.player, true)
	_play(stage, field, 0.1)
	var memory = field.estate.find(seen.id)
	_check(memory != null and not memory.live and memory.plumes.is_empty(), "A scouted building should stay as a still picture")
	# It falls unseen. The picture keeps standing until somebody looks.
	seen.hp = 0
	stage.game.dead.append(seen)
	stage.game.Weapon.resolve(stage.game)
	_play(stage, field, 0.1)
	_check(field.estate.find(seen.id) != null, "An unseen collapse was given away")
	stage.unit("player", "scout", -100, 0)
	stage.open()
	_play(stage, field, 0.1)
	_check(field.estate.find(seen.id) == null and field.estate.wear.census().ruins == 1, "A returning scout should find a ruin")
	field.free()


func _capture() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", -350, 0)
	stage.put("rival", "hq", 650, 0)
	var refinery := stage.hurt(stage.put("rival", "refinery", 0, 0), 0.2)
	var engineer := stage.unit("player", "engineer", -140, 0)
	stage.open(true)
	var field := _raise(stage)
	_play(stage, field, 0.1)
	_check(field.estate.find(refinery.id).node.has_node("Flag") and field.ranks.find(refinery.truck) != null,
		"The Union refinery and truck must be visible before capture")
	_check(stage.game.player.capture([engineer.id], refinery.id) == "", "Send engineers to the refinery")
	_play(stage, field, 1.0)
	var building := field.estate.find(refinery.id)
	var truck := field.ranks.find(refinery.truck)
	_check(refinery.owner == "player" and building.style == refinery.style and not building.node.has_node("Flag"),
		"A captured refinery still flies the Union flag")
	_check(truck != null and truck.own, "A captured truck still wears Union colours")
	field.free()


func _walls() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 0, -400)
	stage.wall("player", Vector2(-500, 0), Vector2(500, 0), 2, 9)
	var squad := stage.unit("player", "rifle", 0, 300)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, 0.1)
	var drawn: int = field.estate.herd.get_children().reduce(func(sum: int, pen: MultiMeshInstance3D) -> int:
		return sum + maxi(0, pen.multimesh.visible_instance_count), 0)
	_check(drawn >= 17 and field.estate.herd.count() <= 10, "%d wall parts took %d draws" % [drawn, field.estate.herd.count()])
	var door: Dictionary = stage.game.player.forts.filter(func(b: Dictionary) -> bool: return b.kind == "gate")[0]
	var leaf: Node3D = field.estate.find(door.id).node.get_node("InnerL")
	var shut := leaf.position.x
	stage.game.player.move([squad.id], stage.middle + Vector2(0, 80))
	_play(stage, field, 3.7)
	_check(door.open > 0.5 and not is_equal_approx(leaf.position.x, shut), "The gate should slide open for its own squad")
	var section: Dictionary = stage.game.player.forts.filter(func(b: Dictionary) -> bool: return b.kind == "wall")[3]
	stage.hurt(section, 0.3)
	_play(stage, field, 0.1)
	_check(field.estate.find(section.id).node.visible, "A broken section should stand on its own, where it can burn")
	field.free()


func _losses() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 0, 0)
	stage.put("rival", "hq", 1600, 0)
	var hall := stage.put("player", "district", 300, 0)
	var tank := stage.unit("player", "tank", -300, 0)
	var squad := stage.unit("player", "rifle", -300, 150)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, 0.2)
	for record: Dictionary in [hall, tank, squad]:
		record.hp = 0
		stage.game.dead.append(record)
	stage.game.phase = "combat"
	stage.game.Weapon.resolve(stage.game)
	_play(stage, field, 0.2)
	var life: Dictionary = field.estate.wear.census()
	_check(life.ruins == 1 and life.wrecks == 1, "A collapse and a wreck should follow: %s" % life)
	_check(field.ranks._fallen.size() == 1, "A lost squad should fall where it stood")
	_check(field.ranks.find(tank.id) == null and field.estate.find(hall.id) == null, "The dead are still counted among the living")
	_play(stage, field, 20.0, 0.1)
	_check(field.estate.wear.census().wrecks == 0 and field.ranks._fallen.is_empty(), "The wreck should have gone by now")
	field.free()


func _cancel() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 0, 0)
	var site := stage.site("player", "power", 300, 0, 0.25)
	stage.open()
	var field := _raise(stage)
	stage.game.Weapon.hit(stage.game, site, 100, 0)
	_play(stage, field, 0.1)
	var wear := field.estate.wear
	_check(site.id in field.marks._hurt and site.id in wear._lag, "The site should have a hit and a paused clock")
	stage.game.player.cancel(site.id)
	_play(stage, field, 12.0, 0.1)
	_check(site.id not in field.marks._hurt, "A cancelled site still has a hit marker")
	_check(site.id not in wear._met and site.id not in wear._lag, "A cancelled site still has a machinery clock")
	field.free()


## A command can arrive on a frame before the next simulation tick.
func _between_ticks() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 0, 0)
	stage.open(true)
	var field := _raise(stage)
	_play(stage, field, TICK)
	stage.scan(OPEN, 10)
	var dome := stage.shield("player", OPEN, 10)
	var to := OPEN + Vector2(1800, 0)
	var missile := stage.launch("player", OPEN, to)
	stage.game.event(stage.game.player, "fired", {"id": missile, "to": to, "in": 12})
	field.present(Marks.blank(), stage.game.events, 0.0)
	_check(field.scans.count() == 1 and field.scans.list()[0].since == field.clock, "The scan opens on the frame of the command")
	_check(field.domes.count() == 1 and field.domes.find(dome).since == field.clock, "The shield rises on the frame of the command")
	_check(field.launches.count() == 1, "A missile rises before the next tick")
	field.free()


func _load() -> void:
	# A field built in the middle of a match shows where things stand, without
	# playing what led there.
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 0, 0)
	stage.put("player", "power", 260, -120, 3)
	stage.site("player", "barracks", 0, 300, 0.6)
	stage.hurt(stage.put("player", "cannon", -300, 0), 0.2)
	var squad := stage.unit("player", "rifle", -400, 200)
	stage.hurt(squad, 0.5)
	stage.unit("player", "tank", -400, 300)
	stage.open()
	stage.game.update(5.0)
	stage.game.events.clear()
	var field := _raise(stage)
	_play(stage, field, TICK)
	_check(absf(field.clock - stage.game.time) < TICK * 1.5, "The field keeps its own time")
	_check(field.ranks._fallen.is_empty() and field.estate.wear.census().wrecks == 0 and field.fire.count() == 0, "Loading replayed old losses or shots")
	_check(field.estate.wear.census().worn == 2, "The site and the burning gun should show at once")
	_check(field.ranks.find(squad.id).alive == 3, "Half a squad should be three soldiers")
	field.free()
	# The save has a ruin but no live model to hand over to it.
	var plant := stage.put("player", "reactor", 1000, 0)
	stage.game.Weapon.hit(stage.game, plant, plant.hp, 0)
	stage.game.Weapon.resolve(stage.game)
	stage.game.events.clear()
	field = _raise(stage)
	_play(stage, field, TICK)
	_check(field.estate.wear.buried(plant.id), "A fallen Reactor has a ruin on the first frame after loading")
	field.free()


func _people() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 0, 0)
	stage.put("player", "power", 260, -120, 3)
	stage.put("player", "district", -260, -120)
	var hall := stage.put("player", "factory", 0, 300)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, 0.5)
	var busy: int = field.crowd.count()
	_check(busy >= 5 and busy <= 20, "%d people in a base of four" % busy)
	stage.game.player.switch(hall.id)
	_play(stage, field, 0.6)
	var left: int = field.crowd.count()
	_check(left < busy, "Nobody left the hall that was switched off")
	stage.game.event(stage.game.player, "hit", {"id": hall.id, "amount": 5, "from": 0, "pos": hall.pos})
	var events: Array = stage.game.events.duplicate()
	stage.game.events.clear()
	field.present(Marks.blank(), events, TICK)
	_play(stage, field, 0.6)
	_check(field.crowd.count() < left, "People kept walking about under fire")
	field.free()


func _ghosts() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 0, 0)
	stage.open()
	var field := _raise(stage)
	var view := Marks.blank()
	view.merge({"placing": "wall", "from": stage.middle + Vector2(-400, 200), "pointer": stage.middle + Vector2(-100, 200), "valid": true}, true)
	field.present(view, [], TICK)
	_check(field._ghost._models.size() == stage.game.player.wall_line(view.from, view.pointer).size(), "The wall preview has the wrong length")
	view.placing = "power"
	field.present(view, [], TICK)
	_check(field._ghost._models.size() == 1, "One building, one ghost")
	view.placing = ""
	field.present(view, [], TICK)
	_check(field._ghost._models.is_empty(), "The ghost stayed after the card was put back")
	# What is in hand faces the way it will stand, body and barrel, in all eight ways.
	for kind: String in Structures.ids():
		if kind in ["wall", "gate"]:
			continue
		for turn in 8:
			var b := stage.put("player", kind, 0, 480, 1, {"angle": (turn - 3) * PI / 4.0})
			field.present(Marks.blank(), [], TICK)
			var built: Node3D = field.estate._actors[b.id].node
			view.merge({"placing": kind, "from": Vector2(-1, -1), "pointer": b.pos, "angle": b.angle}, true)
			field._ghost.present(view)
			var drawn: Node3D = field._ghost._models[0].get_node_or_null("Whole")
			_check(drawn == null or drawn.material_override.get_shader_parameter(&"table") != null, kind + " in hand is drawn without its moving parts")
			for part: String in ["Body", "Turret", "Cradle", "Pod", "Frame", "Barrel0"]:
				if built.has_node(part) and field._ghost._models[0].has_node(part):
					var off: float = rad_to_deg(_facing(built, part).angle_to(_facing(field._ghost._models[0], part)))
					_check(absf(off) < 0.5, "%s turned by %d: the %s in hand is %.0f degrees off" % [kind, (turn - 3) * 45, part.to_lower(), off])
			stage.game.remove(b)
			field.present(Marks.blank(), [], TICK)
	field.free()


## Everything about a building, in the world: its parts, its footing, its door, where its
## rounds leave and where it smokes.
func _places(field: Field, b: Dictionary) -> Array[Transform3D]:
	var list: Array[Transform3D] = []
	var actor = field.estate.find(b.id)
	for part: MeshInstance3D in actor.node.find_children("*", "MeshInstance3D", true, false):
		list.append(part.global_transform)
	list.append(Transform3D(Basis.IDENTITY, field.estate.doorway(b.id)))
	var to := Camera.ground(b.pos) + Vector3(5, 0, 2).rotated(Vector3.UP, -b.angle)
	list.append(Transform3D(Basis.IDENTITY, field.estate.muzzle(actor, to)))
	for vent: Array in field.estate._vents(actor):
		list.append(Transform3D(Basis.IDENTITY, vent[0]))
	return list


## A turned building is the same picture, turned. Of either side, at any level.
func _turned() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 1400, 0)
	stage.open()
	var field := _raise(stage)
	for kind: String in Structures.ids():
		if kind in ["wall", "gate"]:
			continue
		for owner: String in ["player", "rival"]:
			var plain: Array[Transform3D] = []
			for turn: int in [0, 1, 3, -2]:
				var b := stage.put(owner, kind, 0, 0, 3 if owner == "player" else 1, {"angle": turn * PI / 4.0})
				stage.unit("player", "drone", 0, 0)
				stage.game.refresh(stage.game.player, true)
				field.present(Marks.blank(), [], 0.0)
				var places := _places(field, b)
				if turn == 0:
					plain = places
				var about := Transform3D(Basis.IDENTITY, Camera.ground(b.pos))
				var spin := about * Transform3D(Basis(Vector3.UP, -b.angle), Vector3.ZERO) * about.affine_inverse()
				var off := 0
				for i in plain.size():
					var goal := spin * plain[i]
					# The last ones are points and have no way to look.
					if places[i].origin.distance_to(goal.origin) > 0.002 or plain[i].basis != Basis.IDENTITY and not places[i].basis.is_equal_approx(goal.basis):
						off += 1
				_check(places.size() == plain.size() and off == 0, "%s of the %s turned by %d: %d of %d places are elsewhere" % [kind, owner, turn * 45, off, plain.size()])
				for record in stage.game.player.units.duplicate():
					stage.game.remove(record)
				stage.game.remove(b)
				field.present(Marks.blank(), [], 0.0)
	field.free()


## Site, upgrade, ruin and rebuilt building all stand the way the finished one did, also
## in a picture that begins after the fall.
func _lives() -> void:
	for kind: String in ["power", "cannon", "barracks", "airfield"]:
		var stage := Stage.new("highland-reach", OPEN)
		stage.put("player", "hq", 700, 0)
		stage.put("player", "yard", 700, 320)
		stage.put("rival", "hq", 7080, 4450)
		for need: String in ["power", "power", "refinery", "barracks", "factory", "radar"]:
			stage.put("player", need, 1000, -600 + stage.game.structures.size() * 200, 2)
		var angle := -3 * PI / 4.0
		var b := stage.site("player", kind, 0, 0, 0.4, 1, angle)
		stage.open()
		var g := stage.game
		var field := _raise(stage)
		_play(stage, field, 0.2)
		var way := Basis(Vector3.UP, Library.heading(kind, angle))
		var stands := func(what: String, model: Node3D) -> void:
			var facing := model.global_basis if model.has_meta("file") else model.global_basis * Basis(Vector3.UP, Library.Arsenal.YAW)
			_check(facing.is_equal_approx(way), "%s: the %s looks another way" % [kind, what])
		stands.call("site", field.estate.find(b.id).node)
		_check(field.estate.wear._records[b.id].site.global_basis.is_equal_approx(way), kind + ": the scaffold looks another way")
		b.work = 0.9999
		_play(stage, field, 1.0)
		_check(b.ready, kind + " should be finished")
		stands.call("finished building", field.estate.find(b.id).node)
		_check(g.player.upgrade(b.id) == "", "Improve it")
		_play(stage, field, 0.3)
		stands.call("next level", field.estate.wear._records[b.id].next)
		b.hp = 0
		g.dead.append(b)
		g.Weapon.resolve(g)
		_play(stage, field, 0.5)
		stands.call("ruin", field.estate.wear._ruins[b.id][0]._model)
		var heap: Basis = field.estate.wear._ruins[b.id][0]._heap.global_basis.orthonormalized()
		_check(heap.is_equal_approx(way), kind + ": the heap looks another way")
		field.free()
		field = _raise(stage)
		_play(stage, field, 0.1)
		stands.call("ruin of a loaded game", field.estate.wear._ruins[b.id][0]._model)
		_check(field.estate.lots.any(func(lot: Dictionary) -> bool: return lot.id == b.id and lot.turn == angle), kind + ": the slab looks another way")
		var refused: String = g.player.rebuild(b.id)
		_check(refused == "", "Build the %s again: %s" % [kind, refused])
		_play(stage, field, 0.2)
		stands.call("rebuilt site", field.estate.find(g.player.buildings.back().id).node)
		field.free()


## A tank drives out of the doors of a turned hall, and a squad walks out of them.
func _leaves() -> void:
	for turn in 8:
		for kind: String in ["factory", "barracks"]:
			var stage := Stage.new("highland-reach", OPEN)
			stage.put("player", "hq", 700, 0)
			stage.put("player", "power", 700, -270)
			var hall := stage.put("player", kind, 0, 0, 2, {"angle": turn * PI / 4.0, "queue": ["tank" if kind == "factory" else "rifle"], "progress": [0.999]})
			stage.open()
			var field := _raise(stage)
			for i in 20:
				if stage.game.units.is_empty():
					_play(stage, field, TICK)
			var made: Dictionary = stage.game.units.back()
			var front := Vector3(0, 0, 1).rotated(Vector3.UP, Library.heading(kind, hall.angle))
			var astray := 0
			for i in 50:
				var at: Vector3 = field.ranks.find(made.id).at - Camera.ground(hall.pos)
				at.y = 0.0
				if at.length() > 0.45 and at.normalized().dot(front) < 0.85:
					astray += 1
				_play(stage, field, TICK)
			_check(astray == 0, "%s turned by %d: what it made left through a wall on %d frames" % [kind, turn * 45, astray])
			field.free()


## A line shows each of its buildings, and those that will be left out in red.
func _in_line() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 700, 0)
	stage.open()
	var field := _raise(stage)
	var view := Marks.blank()
	var row := [stage.middle, stage.middle + Vector2(150, 0), stage.middle + Vector2(300, 0)]
	view.merge({"placing": "power", "laying": "line", "pointer": row[2], "angle": PI / 2.0, "valid": true, "row": row, "blocked": [row[1]], "row_cost": 600}, true)
	field.present(view, [], TICK)
	var models: Array = field._ghost._models
	_check(models.size() == 3 and models[2].position.is_equal_approx(Camera.ground(row[2], 0.04)), "A line of three shows %d" % models.size())
	_check(models.all(func(model: Node3D) -> bool: return is_equal_approx(model.rotation.y, -PI / 2.0)), "They don't all stand alike")
	_check(models.map(func(model: Node3D) -> bool: return model.get_meta("valid")) == [true, false, true], "The one without room isn't marked")
	view.row = []
	view.pointer = row[0]
	field.present(view, [], TICK)
	_check(field._ghost._models.size() == 1 and field._ghost._models[0].get_meta("valid"), "The line stayed")
	field.free()


func _facing(model: Node3D, part: String) -> Vector3:
	return (model.global_basis * model.get_node(part).basis).x * Vector3(1, 0, 1)


## Two squads take cover, fire from inside, and come out again.
func _bunker() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 600, 0)
	var shelter := stage.put("player", "bunker", 0, 0)
	var ids := [stage.unit("player", "rifle", -150, 0).id, stage.unit("player", "rocket", -150, 120).id]
	stage.open(true)
	var field := _raise(stage)
	_check(stage.game.player.enter(ids, shelter.id) == "", "The squads can't reach the Bunker")
	_play(stage, field, 4.0)
	_check(shelter.garrison.size() == 2 and ids.all(func(id: int) -> bool: return field.ranks.find(id) == null), "Squads in a Bunker should be out of sight")
	var foe := stage.unit("rival", "tank", 0, 190)
	foe.damage = 0
	stage.game.refresh(stage.game.rival, true)
	_play(stage, field, 1.0)
	var post = field.estate.find(shelter.id)
	_check(field.clock - post.shot < 1.0, "The Bunker should open its shutters for the squads inside")
	stage.game.player.leave(shelter.id)
	_play(stage, field, TICK)
	var squad = field.ranks.find(ids[0])
	_check(squad != null and squad.door.is_finite(), "A squad should walk out of the Bunker, not appear beside it")
	_play(stage, field, 1.5)
	_check(field.ranks._fallen.is_empty() and not squad.door.is_finite(), "The squad never finished coming out")
	field.free()


## What is wrong with the picture right now, or "" when everything stands where the
## game and the player's sight say it should.
func _fault(field: Field) -> String:
	var game = field._game
	for unit: Dictionary in game.units:
		var actor = field.ranks.find(unit.id)
		var due: bool = not unit.inside and (unit.owner == "player" or game.sees(unit.pos))
		if due != (actor != null):
			return "%s %d is %s" % [unit.kind, unit.id, "missing" if due else "still drawn"]
		if not due:
			continue
		if actor.level != unit.level or actor.after != unit.pos:
			return "%s %d is out of date" % [unit.kind, unit.id]
		var shown: bool = field.ranks._window.has_point(field.ranks._sight * actor.spot)
		if actor.squad:
			if shown and (not actor.node.visible or actor.alive != ceili(float(unit.hp) / unit.max_hp * 5.0)):
				return "%s %d shows %d soldiers" % [unit.kind, unit.id, actor.alive if actor.node.visible else 0]
		elif shown != actor.stall.inside:
			return "%s %d has %s rows" % [unit.kind, unit.id, "no" if shown else "left-over"]
		elif shown and actor.rig == null and actor.stall.poses[actor.pose.pad].origin.distance_to(actor.at) > 0.25:
			return "%s %d is drawn somewhere else" % [unit.kind, unit.id]
	if field.ranks._actors.size() != game.units.filter(func(u: Dictionary) -> bool: return field.ranks.find(u.id) != null).size():
		return "Somebody is drawn who has left the match"
	for record: Dictionary in game.structures:
		var actor = field.estate.find(record.id)
		if record.owner != "player" and not game.sees(record.pos):
			if actor and actor.live:
				return "%s %d shows through the fog" % [record.kind, record.id]
			continue
		if actor == null or not actor.live:
			return "%s %d is missing" % [record.kind, record.id]
		if actor.watched and (actor.level != (record.level if record.ready else 1) or actor.hp != record.hp or actor.style != record.style):
			return "%s %d is out of date" % [record.kind, record.id]
	for herd in [field.ranks.herd, field.estate.herd]:
		for pen in herd._pens.values():
			if pen.stalls.size() != pen.used or pen.parts.size() != pen.used:
				return "A shared draw call lost count"
			for row in pen.used:
				if pen.stalls[row].slots[pen.parts[row]] != row:
					return "Two things share a row"
	return ""


## Two rows of everything, standing about.
func _parade() -> Stage:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 0, 0, 2)
	stage.put("player", "power", 260, -130, 3)
	stage.put("player", "power", 260, 130, 3)
	stage.put("player", "district", -260, -130)
	stage.put("player", "cannon", -260, 130)
	stage.put("player", "barracks", 0, -300, 2)
	for i in 40:
		stage.unit("player", ["tank", "rifle", "siege", "rocket", "scout"][i % 5], -500 + (i % 20) * 50, 330 + (i / 20) * 80)
	stage.open()
	return stage


## Nobody does anything, so nobody is asked for more than a glance.
func _quiet() -> void:
	var stage := _parade()
	var field := _raise(stage)
	_play(stage, field, 4.0)
	var units := 0
	var buildings := 0
	var most := 0
	for i in 60:
		_play(stage, field, TICK)
		units += field.ranks.visited
		buildings += field.estate.visited
		most = maxi(most, field.estate.moved)
	_check(units == 0, "%d visits to forty units at ease" % units)
	_check(buildings == 0, "%d visits to six buildings with nothing to do" % buildings)
	_check(most > 0 and most <= 4, "Fans and radars should turn by halves, not %d at once" % most)
	_check(_fault(field) == "", _fault(field))
	# Out of view there is no machinery to move either.
	field._camera.center += Vector2(0, 2600)
	_play(stage, field, TICK * 2)
	_play(stage, field, TICK)
	_check(field.estate.moved == 0 and field.ranks.herd.rows() == 0, "Something runs where nobody looks")
	field.free()


func _awake() -> void:
	var stage := _parade()
	var field := _raise(stage)
	_play(stage, field, 4.0)
	var tank: Dictionary = stage.game.player.units[0]
	stage.game.player.move([tank.id], stage.middle + Vector2(-700, 200))
	_play(stage, field, TICK * 2)
	for i in 20:
		_play(stage, field, TICK)
		_check(field.ranks.visited == 1, "One tank moved and %d units woke" % field.ranks.visited)
	_check(field.ranks.find(tank.id).at.distance_to(Camera.ground(tank.pos)) < 0.05, "The tank was left behind")
	_play(stage, field, 8.0)
	_check(field.ranks.visited == 0 and not tank.moving, "The tank never came to rest")
	# One hit wakes one building and one squad.
	var squad: Dictionary = stage.game.player.units[1]
	stage.game.phase = "combat"
	stage.game.Weapon.hit(stage.game, squad, 40, 0)
	_play(stage, field, TICK)
	_check(field.ranks.visited == 1 and _fault(field) == "", "A hit on one squad: %d visits. %s" % [field.ranks.visited, _fault(field)])
	stage.game.Weapon.hit(stage.game, stage.game.player.buildings[3], 700, 0)
	_play(stage, field, TICK)
	_check(field.estate.visited == 1 and _fault(field) == "", "A hit on one building: %d visits. %s" % [field.estate.visited, _fault(field)])
	field.free()


## Whatever happens to those at rest shows on the very next frame.
func _next_frame() -> void:
	var stage := _parade()
	var game := stage.game
	stage.put("rival", "hq", 2600, 1500)
	var plant := stage.put("rival", "refinery", 620, 420)
	var lurker := stage.unit("rival", "tank", 1900, 0)
	stage.open(true)
	for u: Dictionary in game.units:
		u.cooldown = 1000.0
	var field := _raise(stage)
	_play(stage, field, 3.0)
	var ids: Array = game.player.units.map(func(u: Dictionary) -> int: return u.id)
	# Killed, and the last of its kind takes its row.
	var tank: Dictionary = game.find(ids[0])
	tank.hp = 0
	game.dead.append(tank)
	game.Weapon.resolve(game)
	_play(stage, field, TICK)
	_check(_fault(field) == "" and field.estate.wear.census().wrecks == 1, "After a death: " + _fault(field))
	# Improved in the field.
	var siege: Dictionary = game.find(ids[2])
	var issue: String = game.player.refit(siege.id)
	_check(issue == "", "The siege vehicle can't be refitted: " + issue)
	_play(stage, field, TICK)
	_check(field.ranks.find(siege.id).rig != null and _fault(field) == "", "After a refit began: " + _fault(field))
	while siege.refitting:
		_play(stage, field, TICK)
	_check(siege.level == 2 and field.ranks.find(siege.id).rig == null and _fault(field) == "", "After a refit: " + _fault(field))
	# Selected. The ring belongs around the spot where it is drawn.
	var view := Marks.blank()
	view.selected = [ids[5]]
	_play(stage, field, TICK, TICK, view)
	_check(field.marks._spot(game.find(ids[5])) == game.find(ids[5]).pos, "A resting unit is marked somewhere else")
	# Upgraded, and damaged while nobody works on it.
	var hall: Dictionary = game.player.buildings[3]
	game.player.upgrade(hall.id)
	_play(stage, field, TICK)
	_check(field.estate.wear.census().worn == 1, "No crane over an upgrade")
	hall.work = 0.99999
	_play(stage, field, TICK * 2)
	_check(field.estate.find(hall.id).level == 2 and _fault(field) == "", "After an upgrade: " + _fault(field))
	# Dark, on the frame the switch is thrown.
	issue = game.player.switch(hall.id)
	_play(stage, field, TICK)
	_check(issue == "", "The hall can't be switched off: " + issue)
	_check(field.estate.wear.census().worn > 0 and not field.estate.find(hall.id).moves, "The lights stayed on")
	# Out of the fog, and back into it.
	_check(field.ranks.find(lurker.id) == null, "The fog hides nothing")
	var spy := stage.unit("player", "scout", 1750, 0)
	game.refresh(game.player, true)
	_play(stage, field, TICK)
	_check(field.ranks.find(lurker.id) != null and _fault(field) == "", "Out of the fog: " + _fault(field))
	game.remove(spy)
	game.refresh(game.player, true)
	_play(stage, field, TICK)
	_check(field.ranks.find(lurker.id) == null and _fault(field) == "", "Back in the fog: " + _fault(field))
	# Taken by engineers standing at its door.
	stage.hurt(plant, 0.1)
	var crew := stage.unit("player", "engineer", 620, 640)
	game.refresh(game.player, true)
	issue = game.player.capture([crew.id], plant.id)
	_check(issue == "", "The engineers can't take the refinery: " + issue)
	for i in 600:
		_play(stage, field, TICK)
		if plant.owner == "player":
			break
	_check(plant.owner == "player" and field.estate.find(plant.id).style == "vale" and _fault(field) == "", "After a capture: " + _fault(field))
	field.free()


## The camera jumps across the map and back. Nothing may be a frame late.
func _view() -> void:
	var stage := _parade()
	var field := _raise(stage)
	_play(stage, field, 3.0)
	var home := field._camera.center
	for jump: Vector2 in [Vector2(3000, 1500), Vector2.ZERO, Vector2(700, 300), Vector2.ZERO]:
		field._camera.center = home + jump
		_play(stage, field, TICK)
		_check(_fault(field) == "", "After a jump of the camera: " + _fault(field))
	# A squad that lost men out of view has buried them by the time it is seen.
	field._camera.center = home + Vector2(3000, 1500)
	_play(stage, field, TICK)
	var squad: Dictionary = stage.game.player.units[1]
	stage.game.phase = "combat"
	stage.game.Weapon.hit(stage.game, squad, 70, 0)
	_play(stage, field, 4.0)
	field._camera.center = home
	_play(stage, field, TICK)
	var crew = field.ranks.find(squad.id).node.get_meta("crew")
	_check(crew._fell[4] >= 3.0 and _fault(field) == "", "Men fell again when the camera came back")
	# A paused game is brought into view complete, and then holds still.
	field._camera.center = home + Vector2(700, 300)
	field.present(Marks.blank(), [], 0.0)
	_check(_fault(field) == "", "After a jump while paused: " + _fault(field))
	var before := _pose(field)
	for i in 4:
		field.present(Marks.blank(), [], 0.0)
	_check(_pose(field) == before, "Something moved on after the jump")
	field.free()


# Hackers ----------------------------------------------------------------------

## A player's Bureau with everything a hacker can work on around it.
func _outpost() -> Dictionary:
	var stage := Stage.new("highland-reach", OPEN)
	var at := {"stage": stage}
	stage.put("player", "hq", -700, 0)
	stage.put("player", "power", -700, -220, 3)
	stage.put("player", "power", -700, 220, 3)
	at.bureau = stage.put("player", "bureau", -350, 0, 3)
	at.power = stage.put("rival", "power", 130, -270, 3)
	at.factory = stage.put("rival", "factory", 420, 40, 2)
	at.cannon = stage.put("rival", "cannon", 60, 60, 2)
	at.barracks = stage.put("rival", "barracks", 130, 310, 2)
	stage.put("rival", "hq", 800, 100)
	at.hidden = stage.put("rival", "power", 1500, 900)
	# Neither side goes dark when one plant does.
	for i in 3:
		stage.put("rival", "power", 1900 + i * 230, 900, 3)
		stage.put("player", "power", -1300 - i * 230, 0, 3)
	at.scout = stage.unit("player", "scout", 200, 130)
	stage.unit("player", "scout", 20, -140)
	return at


## By command, as either side would do it in a war.
func _break_in(stage: Stage, hacker: Dictionary, op: String, target: Dictionary) -> void:
	var side = stage.side(hacker.owner)
	stage.game.phase = "combat"
	for record: Dictionary in stage.game.units + stage.game.structures:
		record.cooldown = 1000.0
	stage.game.Hack.Fog.remember(side, target)
	var issue: String = side.hack(hacker.id, op, target.id)
	_check(issue == "", "Nobody can break in: " + issue)


func _wires() -> void:
	var at := _outpost()
	var stage: Stage = at.stage
	var old := stage.hacker(at.bureau, "blackout", at.power, "connected", 1.0, 0.3)
	var fresh := stage.hacker(at.bureau, "lock", at.barracks, "breaking", 0.5)
	stage.hacker(at.bureau, "defend", {}, "connected")
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK)
	_check(field.wire.count() == 2, "%d lines for two connections and one guard" % field.wire.count())
	var line = field.wire.find(old.id)
	_check([at.power, at.barracks].all(func(b: Dictionary) -> bool: return not field.grip.find(b.id).clad.is_empty()), "A building in the player's hands has no outline")
	_check(line.phase == field.wire.CONNECTED and line.since < 0.0, "A connection from before the picture began flashes like a new one")
	_check(field.wire.find(fresh.id).phase == field.wire.BREAKING, "A break-in looks like a connection")
	_check(absf(line.to.x - field.estate.find(at.power.id).node.position.x) < 0.01, "The line ends somewhere else")
	_check(field.estate.find(at.bureau.id).pose.hackers == 2, "The Bureau doesn't know who is connected")
	_check(field.grip.count() == 2 and not field.estate.find(at.power.id).pose.working, "The plant still runs")
	# The moment it gets in, and the moment it is pulled out.
	fresh.work = 0.9999
	_play(stage, field, TICK * 2)
	line = field.wire.find(fresh.id)
	_check(line.phase == field.wire.CONNECTED and line.since > 0.0, "The line didn't come alive")
	_check(field.grip.find(at.barracks.id).props.size() > 0, "A locked hall has no bar at its door")
	stage.game.player.unhack(fresh.id)
	_play(stage, field, TICK)
	_check(field.wire.find(fresh.id) == null and field.wire._ending[0].phase == field.wire.LEFT, "A line that was given up should be drawn in")
	_check(field.grip.find(at.barracks.id) == null, "The hall keeps its mark after the hacker left")
	old.trace = 0.9999
	_play(stage, field, TICK * 2)
	_check(field.wire._ending.any(func(end) -> bool: return end.phase == field.wire.CUT), "A line that was cut should snap")
	_play(stage, field, TICK)
	_check(field.estate.find(at.power.id).pose.working, "The plant stays dark")
	_play(stage, field, 1.2)
	_check(field.wire.count() == 0 and field.grip.count() == 0 and field.grip.get_child_count() == 0, "Hackers leave something behind")
	# A target that falls while it is held.
	_break_in(stage, fresh, "takeover", at.cannon)
	fresh.work = 0.9999
	_play(stage, field, TICK * 2)
	_check(field.grip.find(at.cannon.id).tips != null, "A taken gun looks like any other")
	at.cannon.hp = 0
	stage.game.dead.append(at.cannon)
	stage.game.Weapon.resolve(stage.game)
	_play(stage, field, TICK * 2)
	_check(field.grip.count() == 0 and field.wire.find(fresh.id) == null, "A fallen gun is still held")
	_play(stage, field, 2.0)
	field.free()


## Nothing on the field may say more than the rules do.
func _secrets() -> void:
	var at := _outpost()
	var stage: Stage = at.stage
	var far := stage.put("rival", "bureau", 700, 420, 3)
	stage.unit("player", "scout", 600, 380)
	stage.hacker(far, "blackout", stage.game.player.buildings[1], "connected", 1.0, 0.2)
	stage.hacker(far, "defend", {}, "connected")
	var blind := stage.hacker(at.bureau, "blackout", at.hidden, "breaking", 0.2)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, 0.2)
	_check(field.estate.find(far.id) != null, "The scout should see their Bureau")
	_check(field.wire.count() == 0, "A line leads to somebody the player doesn't know")
	_check(field.estate.find(far.id).pose.hackers == 0, "Their Bureau shows that its hackers are connected")
	_check(field.grip.count() == 1 and field.grip.find(at.hidden.id) == null, "A building that wasn't scouted is marked")
	_check(not field.signals.links.has(blind), "A target the player can't know counts")
	# Scouted once, then out of sight: the line stays, and says nothing new.
	var spy := stage.unit("player", "scout", 1400, 800)
	stage.game.refresh(stage.game.player, true)
	_play(stage, field, TICK)
	_check(field.wire.count() == 1, "A scouted target has no line")
	stage.game.remove(spy)
	stage.game.refresh(stage.game.player, true)
	_play(stage, field, TICK * 2)
	_check(field.wire.count() == 1 and field.grip.find(at.hidden.id) != null and not field.estate.find(at.hidden.id).live, "The line was lost with the sight of its target")
	# The board of a Terminal out of sight doesn't follow its trucks.
	var shop := stage.put("rival", "freight", 1500, 500, 1, {"trade": "auto"})
	stage.game.fleet.plan(stage.game)
	stage.game.Hack.Fog.remember(stage.game.player, shop)
	stage.game.find(shop.freight[0]).rig.bill = {"id": shop.id, "way": "sell", "amount": 120, "alloy": 10}
	_play(stage, field, TICK * 2)
	_check(field.estate.find(shop.id).pose.trade == "hold", "The board of a remembered Terminal knows where its truck is")
	# A breach says what it does only once somebody is connected.
	stage.hacker(far, "siphon", stage.game.player.buildings[2], "breaking", 0.4)
	_play(stage, field, TICK * 9)
	var hold = field.signals.holds[stage.game.player.buildings[2].id]
	_check(hold.guests[0].op == "" and hold.spells == [""], "The operation shows before they are in")
	field.free()


func _breaches() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 0, 0)
	for side: int in [-1, 1]:
		stage.put("player", "power", 300, side * 170, 3)
	var gun := stage.put("player", "cannon", -300, 0, 2)
	stage.wall("player", Vector2(-600, -200), Vector2(-600, 200), 1, 4)
	var gate: Dictionary = stage.game.player.forts.filter(func(b: Dictionary) -> bool: return b.kind == "gate")[0]
	var far := stage.put("rival", "bureau", 1100, 500, 3)
	stage.put("rival", "hq", 2400, 900)
	stage.put("rival", "power", 2400, 600, 3)
	var hacker := stage.hacker(far)
	var second := stage.hacker(far)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, 2.0)
	_check(field.grip.count() == 0, "Somebody is in before anyone tried")
	_break_in(stage, hacker, "takeover", gun)
	_play(stage, field, TICK)
	var grip = field.grip.find(gun.id)
	_check(grip != null and grip.props.is_empty() and not grip.clad.is_empty(), "A break-in shows on the frame of its alert")
	_play(stage, field, 1.0)
	_check(field.grip.find(gun.id).work > 0.05, "The outline doesn't hear how far they are")
	hacker.work = 0.9999
	_play(stage, field, TICK * 2)
	grip = field.grip.find(gun.id)
	_check(grip.tips != null and field.grip.count() == 1, "A gun in other hands has no sign on it")
	# The barrels turn, and the sleeves with them.
	field.estate.find(gun.id).turret.rotation.y += 0.7
	_play(stage, field, TICK)
	_check(grip.tips.transform.basis.is_equal_approx(field.estate.find(gun.id).node.transform.basis * field.estate.find(gun.id).turret.transform.basis), "The sleeves stayed behind")
	# Two at once, one of them in a gate that is usually part of a shared row.
	_break_in(stage, second, "open", gate)
	second.work = 0.9999
	_play(stage, field, TICK * 2)
	_check(field.estate.find(gate.id).node.visible and field.grip.find(gate.id).glows.size() == 2, "A held gate has no lamps")
	_check(_fault(field) == "", "With hackers in the base: " + _fault(field))
	stage.game.rival.unhack(second.id)
	_play(stage, field, TICK * 2)
	_check(not field.estate.find(gate.id).node.visible and _fault(field) == "", "The gate doesn't return to its row: " + _fault(field))
	# An upgrade puts another model there in the middle of it.
	gun.raising = 3
	stage.game.finish_site(gun)
	_play(stage, field, TICK * 2)
	_check(field.grip.find(gun.id).model == field.estate.find(gun.id).node and field.grip.find(gun.id).clad[0].material_overlay != null, "The new model isn't marked")
	# A paused game holds the picture.
	var before := [field.grip.find(gun.id).edges[0].get_shader_parameter("clock"), field.grip.count()]
	for i in 3:
		field.present(Marks.blank(), [], 0.0)
	_check([field.grip.find(gun.id).edges[0].get_shader_parameter("clock"), field.grip.count()] == before, "A break-in goes on while the game is paused")
	field.free()


func _operators() -> void:
	var at := _outpost()
	var stage: Stage = at.stage
	var squad := stage.unit("player", "operator", -100, 180)
	var hacker := stage.hacker(squad)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, 3.0)
	_check(field.ranks.visited == 0 and field.ranks.find(squad.id).alive == 2, "Two operators at ease need attention")
	_break_in(stage, hacker, "lock", at.barracks)
	_play(stage, field, TICK)
	var actor = field.ranks.find(squad.id)
	_check(actor.state.doing == "hack" and field.wire.count() == 1, "Nobody knelt on the frame it began")
	_play(stage, field, 1.5)
	var way: float = angle_difference(actor.yaw + actor.aim, field.ranks.Bores.bearing(squad.pos, at.barracks.pos))
	_check(absf(way) < 0.02 and field.ranks.visited == 1, "The dish looks elsewhere, by %.2f" % way)
	stage.game.player.unhack(hacker.id)
	_play(stage, field, TICK)
	_check(actor.state.doing == "stand", "The operators stay on their knees")
	_play(stage, field, 3.0)
	_check(field.ranks.visited == 0, "The operators never came to rest")
	field.free()


func _finder() -> void:
	var at := _outpost()
	var stage: Stage = at.stage
	var squad := stage.unit("player", "operator", -120, 20)
	var near := stage.hacker(squad)
	var seated := stage.hacker(at.bureau)
	stage.put("rival", "power", 700, -330, 2)
	stage.unit("player", "scout", 600, -250)
	stage.open()
	stage.game.phase = "combat"
	var field := _raise(stage)
	_play(stage, field, 0.1)
	_check(field.marks._answers.is_empty(), "Targets are looked for before anyone asked")
	var view := Marks.blank()
	view.merge({"aim": "hack", "hack": {"hacker": near.id, "op": "blackout"}}, true)
	_play(stage, field, TICK, TICK, view)
	var answers: Dictionary = field.marks._answers
	_check(answers[at.power.id] == "" and answers.values().count("Out of reach") == 1, "Wrong targets for a blackout: %s" % [answers])
	_check(not answers.has(at.hidden.id), "The finder gives a hidden plant away")
	view.hack = {"hacker": seated.id, "op": "blackout"}
	_play(stage, field, TICK, TICK, view)
	_check(field.marks._answers.values().count("") == 2, "A Bureau reaches further than that")
	view.aim = ""
	_play(stage, field, TICK, TICK, view)
	_check(field.marks._answers.is_empty(), "The finder stays after the order")
	field.free()


## The sign over a building follows its state, whatever sentence explains it.
func _signs() -> void:
	var g := Skirmish.new({"seed": 5})
	var s: Object = g.player
	s.credits = 20000
	var plant: Dictionary = s.buildings.filter(func(b): return b.kind == "power")[0]
	var second: Dictionary = s.buildings.filter(func(b): return b.kind == "refinery")[0]
	_check(Marks._trouble(plant, s.active) == "", "A working plant carries a sign")
	s.upgrade(plant.id)
	_check(s.builders_total == 1 and Marks._trouble(plant, s.active) == "", "An upgrade with a crew carries a sign")
	second.raising = 2
	second.why = "Words nobody compares"
	_check(Marks._trouble(second, s.active) == "crew", "An upgrade without a crew carries no sign")
	second.raising = 0
	second.why = ""
	second.on = false
	_check(Marks._trouble(second, s.active) == "off", "A building that was switched off carries no sign")


## However much there is to say about a battle, it is said in a few draw calls.
func _marks() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.battlefield()
	for side: String in ["player", "rival"]:
		for i in 8:
			stage.put(side, "power", (-900 if side == "player" else 900) - i * 150, 1100, 3)
	var desk := stage.put("rival", "bureau", 900, 900, 3)
	var ours: Array = stage.game.player.buildings.filter(func(b: Dictionary) -> bool: return b.kind in ["cannon", "refinery", "factory"])
	for i in 5:
		stage.hacker(desk, "investigate", ours[i], "connected" if i % 2 else "breaking", 1.0 if i % 2 else 0.4, 0.5)
	stage.open(true)
	var field := _raise(stage)
	field._camera.center = stage.middle - Vector2(620, 0)
	var army := Marks.blank()
	army.selected = stage.game.player.units.map(func(u: Dictionary) -> int: return u.id)
	stage.game.player.move(army.selected, stage.middle + Vector2(-300, 0))
	var placing := Marks.blank()
	placing.merge({"placing": "veil", "pointer": stage.middle + Vector2(-620, 420), "valid": true, "hint": "Right click puts it away"}, true)
	var aiming := Marks.blank()
	var hacker := stage.hacker(stage.put("player", "bureau", -900, 900, 3))
	aiming.merge({"aim": "hack", "hack": {"hacker": hacker.id, "op": "blackout"}, "hover": stage.game.rival.buildings[0].id}, true)
	for scene: Array in [["a battle", Marks.blank()], ["a whole army selected", army], ["a building in hand", placing], ["a target to choose", aiming]]:
		var most := 0
		for i in 20:
			_play(stage, field, TICK, TICK, scene[1])
			field.marks.queue_redraw()
			await process_frame
			most = maxi(most, field.marks._brush.calls)
		_check(most > 0, "Nothing was drawn for " + scene[0])
		_check(most <= 16, "%s takes the marks %d draw calls" % [scene[0], most])
	# A picture that stands still is not worked out again.
	field.present(army, [], 0.0)
	await process_frame
	field.present(army, [], 0.0)
	await process_frame
	_check(field.marks._brush.made == 0, "%d shapes were worked out again for the same picture" % field.marks._brush.made)
	# Whatever goes around the brush costs a call of its own.
	var around := RegEx.create_from_string(r"(?m)^[^#\n]*(?<![\w.])draw_(?!set)\w+\(")
	_check(around.search(field.marks.get_script().source_code) == null, "marks.gd draws something without its brush")
	field.free()
	# Shapes may share a layer with text until one of them lies over it.
	var canvas := Node2D.new()
	root.add_child(canvas)
	canvas.draw.connect(func() -> void:
		for over: bool in [false, true]:
			var brush := Brush.new()
			brush.begin(canvas)
			brush.draw_rect(Rect2(0, 0, 90, 20), Color.BLACK)
			brush.draw_string(Marks.FONT, Vector2(4, 15), "TEXT")
			brush.draw_circle(Vector2(20, 10) if over else Vector2(300, 10), 9, Color.RED, true, -1, true)
			brush.draw_string(Marks.FONT, Vector2(304, 65), "MORE")
			brush.flush(canvas)
			_check(brush.layers == (2 if over else 1) and brush.calls == (4 if over else 2), "%d layers and %d calls for a shape %s a text" % [brush.layers, brush.calls, "over" if over else "beside"]))
	await process_frame
	await process_frame
	canvas.free()


## Everybody has visitors: every kind and level, on either side. However a building is
## put together, what is drawn of it has to carry the outline.
func _outlines() -> void:
	var kinds := Structures.ids()
	for level in [1, 2, 3]:
		for owner: String in ["player", "rival"]:
			var stage := Stage.new("highland-reach", OPEN)
			var foe: String = "rival" if owner == "player" else "player"
			var all := []
			for i in kinds.size():
				var b := stage.put(owner, kinds[i], -900 + (i % 8) * 260, -600 + (i / 8) * 260, level)
				if b.jobs.has("produce") and "tank" in b.jobs.produce.units:
					b.merge({"queue": ["tank"], "progress": [0.5]}, true)
				all.append(b)
			for side: String in ["player", "rival"]:
				for i in 8:
					stage.put(side, "power", (-1500 if side == "player" else 1700) + (i % 2) * 230, -900 + (i / 2) * 230, 3)
			var desk := stage.put(foe, "bureau", 0, 900, 3)
			for i in all.size():
				stage.game.Hack.Fog.remember(stage.side(foe), all[i])
				stage.hacker(desk, "investigate", all[i], "connected" if i % 2 else "breaking", 1.0 if i % 2 else 0.5)
			stage.open()
			var field := _raise(stage)
			field._camera.zoom = 0.3
			_play(stage, field, 1.5)
			for b: Dictionary in all:
				var label := "%s %d of the %s" % [b.kind, level, owner]
				var gap := _bare(field, b.id)
				_check(gap == "", "%s: %s" % [label, gap])
			field.free()
			await process_frame


## What is missing from the outline of a building with somebody in it.
func _bare(field: Field, id: int) -> String:
	var grip = field.grip.find(id)
	if grip == null:
		return "nobody seems to be inside"
	var model: Node3D = field.estate.find(id).node
	var drawn := 0
	var outlined := 0
	var laid := 0
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.name == &"Contact" or part.get_parent().name == &"Workpiece" or not part.is_visible_in_tree() or part.layers == 0:
			continue
		var faces := part.mesh.get_faces().size()
		drawn += faces
		if part.material_overlay == null:
			continue
		outlined += faces
		laid += 1
		var mask := part.material_overlay as ShaderMaterial
		for paint: ShaderMaterial in [mask, mask.next_pass]:
			var table: Variant = paint.get_shader_parameter("table")
			if part.has_method("stands") and table != Whole._table.texture:
				return "the outline doesn't follow the parts that move"
			if not part.has_method("stands") and "instance uniform" in paint.shader.code:
				return "the outline takes the numbers of " + part.name
	# Glass, screens, slag and sparks have no outline. They are never half of a building.
	if outlined < drawn * 0.6:
		return "only %d of %d triangles have an outline" % [outlined, drawn]
	# A wall has an arm for each neighbour, and a gate its leaves and lamps.
	if not field.estate.find(id).fort and laid > 2:
		return "the outline takes %d meshes" % laid
	for part in model.find_children("*", "MeshInstance3D", true, false):
		if part.has_meta("joined") and part.is_visible_in_tree() and not model.get_meta("whole").shows(part):
			return "%s isn't in the picture" % part.name
	return ""


func _veils() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 0, 0)
	stage.put("player", "power", 260, -170, 2)
	var tower := stage.put("player", "veil", -260, 0, 2)
	stage.put("rival", "power", 300, 300, 2)
	stage.put("rival", "veil", 500, 300)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK)
	_check(field.veil.count() == 1, "%d veils are drawn, and one is the player's" % field.veil.count())
	var shroud = field.veil._shrouds[tower.id]
	_check(shroud.on and is_equal_approx(shroud.node.scale.x, 5.5), "The veil has another size than its cover")
	stage.game.player.switch(tower.id)
	_play(stage, field, TICK)
	_check(not shroud.on, "The veil outlives its power")
	_play(stage, field, 0.5)
	_check(field.veil.count() == 0, "The veil never came down")
	stage.game.player.switch(tower.id)
	_play(stage, field, TICK)
	_check(field.veil.count() == 1, "The veil doesn't come back")
	stage.game.player.sell(tower.id)
	_play(stage, field, 0.6)
	_check(field.veil.count() == 0, "A sold tower still hides something")
	field.free()


func _freight() -> void:
	# A pass to the foot of the map.
	var stage := Stage.new("highland-reach", OPEN)
	var home := stage.put("player", "freight", 900, 5700)
	stage.put("player", "hq", 1200, 5700)
	stage.open()
	stage.explore("player")
	var truck := stage.freight(home, 0, 900, 6020, "outbound", "sell", PI * 0.5)
	var field := _raise(stage)
	field._camera.center = stage.middle + Vector2(900, 5900)
	_play(stage, field, 0.2)
	var actor = field.ranks.find(truck.id)
	_check(actor != null and actor.node.visible, "A freight truck isn't drawn")
	# The rules choose the place. It has to be past the rim while it trades there.
	var hidden := 0
	var outside := false
	var laden := true
	var world := Camera.ground(Terrain.WORLD)
	for i in 3600:
		_play(stage, field, TICK)
		if truck.state == "trading":
			var at: Vector3 = actor.node.position
			outside = outside or at.x < -0.9 or at.z < -0.9 or at.x > world.x + 0.9 or at.z > world.z + 0.9
			hidden += int(not actor.node.visible)
			laden = laden and (Freighter.shows(actor.node, "Box1") or truck.progress >= 0.5)
		elif truck.state == "returning":
			break
	_check(laden, "The goods vanish while everybody can see them")
	_check(outside and hidden > 20, "It turns around on the map instead of leaving")
	_play(stage, field, TICK * 2)
	_check(truck.state == "returning" and actor.node.visible and actor.node.position.distance_to(Camera.ground(truck.pos)) < 0.1, "It didn't come back")
	_check(_fault(field) == "", "With freight on the road: " + _fault(field))
	stage.game.event(stage.game.player, "truck_lost", {"id": truck.id, "pos": truck.pos, "kind": "freight", "level": 1})
	stage.game.trucks.erase(truck)
	_play(stage, field, TICK)
	_check(field.ranks.find(truck.id) == null and field.estate.wear.census().wrecks == 1, "A lost truck leaves no wreck")
	field.free()


## At home a truck has its tail at a door, and the board says what is traded.
func _docks() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 300, 0)
	stage.put("player", "power", 300, -260, 2)
	var home := stage.put("player", "freight", 0, 0, 2)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, 3.0)
	var hall = field.estate.find(home.id)
	var spots := []
	for id: int in home.freight:
		var truck = field.ranks.find(id)
		var tail: Vector3 = hall.node.transform.affine_inverse() * (truck.node.transform * Vector3(-field.ranks.TAIL, 0, 0))
		var docks: Array = field.ranks.Terminal.DOCKS[1]
		_check(docks.any(func(door: Vector3) -> bool: return door.distance_to(tail) < 0.01), "A truck parks with its tail at %s" % tail)
		spots.append(truck.node.position)
	_check(spots.size() == 2 and spots[0].distance_to(spots[1]) > 0.2, "Two trucks share one door")
	_check(field.ranks.visited == 0 and hall.pose.trade == "hold", "A Terminal on hold isn't at rest")
	stage.game.player.trade(home.id, "sell")
	_play(stage, field, TICK)
	_check(hall.node.get_node("Sell").visible, "The board tells the trade too late")
	# One that decides for itself shows what its trucks are out for.
	stage.game.player.trade(home.id, "auto")
	_play(stage, field, TICK)
	_check(hall.node.get_node("Hold").visible, "The board of an idle Terminal shows a trade")
	var truck: Dictionary = stage.game.find(home.freight[0])
	stage.explore("player")
	stage.game.player.alloy = 0
	stage.game.player.orders.stock = [20, 60]
	for i in 600:
		_play(stage, field, TICK)
		if truck.state == "outbound":
			break
	_check(truck.state == "outbound" and hall.node.get_node("Buy").visible, "A truck left with money, and the board doesn't say so")
	var before: Vector3 = field.ranks.find(truck.id).node.position
	_play(stage, field, TICK)
	_check(field.ranks.find(truck.id).node.position.distance_to(before) < 0.06, "The truck jumped out of its dock")
	field.free()


func _labs() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 300, 0)
	stage.put("player", "power", 300, -260, 3)
	var lab := stage.put("player", "lab", 0, 0)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, 3.0)
	_check(field.estate.visited == 0, "An idle Lab needs attention")
	_check(stage.game.player.research(lab.id, "armor") == "", "The Lab won't start")
	_play(stage, field, TICK)
	var actor = field.estate.find(lab.id)
	_check(actor.pose.project == "armor", "The rig comes too late")
	lab.research = 0.5
	_play(stage, field, TICK)
	_check(absf(actor.pose.progress - 0.5) < 0.01, "The rig doesn't follow the work")
	stage.game.player.abandon(lab.id)
	_play(stage, field, TICK)
	_check(actor.pose.project == "", "The rig stays after the project was given up")
	_play(stage, field, 3.0)
	_check(field.estate.visited == 0, "The Lab never came to rest")
	# The work is done while nobody looks. Its rig stays, and the Lab sleeps again.
	lab.finished.append("mining")
	_play(stage, field, TICK)
	var rig := func(id: String) -> bool: return actor.node.get_node("Rig_" + id).visible
	_check(rig.call("mining") and not rig.call("armor") and not actor.node.get_node("Idle0").visible, "A finished project left no trace")
	_play(stage, field, 3.0)
	_check(rig.call("mining") and field.estate.visited == 0, "A finished project keeps the Lab awake")
	field.free()


## Twelve connections, a base full of intruders and four trucks: how much of it has
## to be looked at again on a frame where nothing new happens.
func _signals() -> void:
	var at := _outpost()
	var stage: Stage = at.stage
	var far := stage.put("rival", "bureau", 900, 500, 3)
	var targets := [at.power, at.factory, at.cannon, at.barracks]
	var ops := ["blackout", "lock", "takeover", "investigate"]
	for i in 12:
		stage.hacker(at.bureau, ops[i % 4] if i < 4 else "investigate", targets[i % 4], "connected", 1.0, i * 0.02)
	for i in 3:
		stage.hacker(far, "investigate", stage.game.player.buildings[i], "connected", 1.0, 0.1)
	var homes := [stage.put("player", "freight", -350, 420, 2), stage.put("player", "freight", -620, 420, 2)]
	stage.open()
	stage.explore("player")
	for i in 4:
		stage.freight(homes[i / 2], i % 2, -100 - i * 90, 560, "outbound", "sell", PI)
	var field := _raise(stage)
	_play(stage, field, 5.0)
	var told := 0
	var dressed := 0
	var visited := 0
	for i in 60:
		_play(stage, field, TICK)
		told += field.wire.touched
		dressed += field.grip.dressed
		visited += field.estate.visited
		_check(field.ranks.visited <= 4, "%d units are awake, and only four trucks move" % field.ranks.visited)
	_check(field.wire.count() == 12 and field.grip.count() == 7, "%d lines and %d buildings in other hands" % [field.wire.count(), field.grip.count()])
	_check(told <= 24, "Twelve steady lines were told something new %d times in a second" % told)
	_check(dressed == 0 and visited == 0, "%d new looks and %d visits for connections that only go on" % [dressed, visited])
	# Without anybody, nothing of it exists.
	for hacker: Dictionary in stage.game.hackers.duplicate():
		stage.side(hacker.owner).dismiss(hacker.id)
	_play(stage, field, 1.5)
	_check(field.wire.count() == 0 and field.grip.get_child_count() == 0 and field.signals._quiet, "An untouched base still pays for hackers")
	field.free()


## Sixty buildings and a hundred and fifty units to a side, at war.
func _battle() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.battlefield()
	stage.open(true)
	var field := _raise(stage)
	_play(stage, field, 0.1, 0.05)
	var events := 0
	for i in 60:
		stage.game.update(TICK * 2.0)
		var batch: Array = stage.game.events.duplicate()
		stage.game.events.clear()
		events += batch.size()
		field.present(Marks.blank(), batch, TICK * 2.0)
	_check(events > 300, "Nobody fought")
	_check(_fault(field) == "", "In the middle of a battle: " + _fault(field))
	_check(field.ranks.herd.count() <= 40, "Vehicles take %d draws" % field.ranks.herd.count())
	_play(stage, field, 6.0, 0.1)
	field.free()


## Twelve minutes of a real match between two scripted commanders, from the first
## building site to the siege.
func _match() -> void:
	Terrain.use_map(Terrain.decode(Terrain.DEFAULT.data))
	var game := Skirmish.new({"seed": 42, "rival_size": "large"})
	game.player.commander = Match.Scripted.new(game.find(game.rival.hq).pos, false)
	game.rival.commander = Match.Scripted.new(game.find(game.player.hq).pos, true)
	var camera := Camera.new()
	camera.center = game.find(game.player.hq).pos
	camera.zoom = camera.scale_min()
	var field := Field.new()
	root.add_child(field)
	field.setup(game, camera)
	var view := Marks.blank()
	var seen := {}
	for i in 3600:
		game.update(0.2)
		var events: Array = game.events.duplicate()
		game.events.clear()
		for event: Dictionary in events:
			seen[event.type] = true
		view.selected = game.player.units.slice(0, 3).map(func(u: Dictionary) -> int: return u.id)
		field.present(view, events, 0.2)
		if i % 60 == 0:
			_check(_fault(field) == "", "%d seconds into a match: %s" % [i / 5, _fault(field)])
		if i % 300 == 0:
			_check(game.player.buildings.all(func(b: Dictionary) -> bool: return b.fort or field.estate.find(b.id) != null), "One of the player's buildings isn't drawn")
			_check(field.ranks._actors.keys().all(func(id: int) -> bool: return not game.find(id).is_empty()), "A unit is drawn after it is gone")
		if game.finished():
			break
	_check(["built", "trained", "shot", "destroy"].all(func(type: String) -> bool: return seen.has(type)), "The match was too quiet to prove anything: %s" % [seen.keys()])
	field.free()


## The ground around a building goes by its jobs. For the game's own 32 that is what two
## lists of names said before.
func _yards() -> void:
	var guns := ["cannon", "gatling", "missile", "barrage", "mortar", "tesla", "bunker", "shield", "radar", "veil", "flak", "skyguard", "coastal", "interceptor"]
	var doors := ["factory", "barracks", "depot", "yard", "refinery", "freight", "bureau", "airfield"]
	for kind: String in Structures.ids():
		_check(Estate.guns(kind) == (kind in guns), "The ground around a %s is that of %s" % [kind, "a gun" if kind not in guns else "a hall"])
		_check(Estate.drives(kind) == (kind in doors), "The yard of a %s is worn, or should be" % kind)


## A gun and a Bunker from a pack, which look like something else.
func _packs() -> void:
	var extras := {}
	for row: Array in [["test_nest", "bunker", "yard"], ["test_hail", "flak", "depot"], ["test_shaft", "silo", "power"],
			["test_tower", "flak", "skyguard"], ["test_plant", "reactor", "interceptor"]]:
		var spec: Dictionary = Structures.spec(row[1]).duplicate(true)
		spec.merge({"model": row[2], "color": "63efbd", "needs": [], "pack": "Test"}, true)
		extras[row[0]] = spec
	extras.test_plant.jobs.weapon = Structures.spec("flak").jobs.weapon.duplicate(true)
	var before := Structures.use_packs(extras)
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 0, 0)
	stage.put("rival", "hq", 6000, 3000)
	for i in 3:
		stage.put("player", "power", -900 + i * 200, -500, 3)
	var plant := stage.put("player", "test_plant", -300, -300)
	var tower := stage.put("player", "test_tower", 460, 0)
	var nest := stage.put("player", "test_nest", 300, 0)
	var hail := stage.put("player", "test_hail", 300, 300)
	var shaft := stage.put("player", "test_shaft", -300, 300, 1, {"started": true, "clock": 0})
	var squad := stage.unit("player", "rifle", 300, 0, {"inside": nest.id})
	nest.garrison.append(squad.id)
	stage.unit("rival", "tank", 480, 0)
	stage.craft("rival", "gunship", 420, 320)
	stage.open(true)
	var field := _raise(stage)
	_play(stage, field, 2.0)
	for b: Dictionary in [nest, hail, shaft, tower, plant]:
		var actor = field.estate.find(b.id)
		var mouth: Vector3 = field.estate.muzzle(actor, actor.node.position + Vector3(3, 0, 0))
		_check(mouth.y > 0.2 and mouth.y < 2.5, "A %s fires from %.2f m above the ground" % [b.kind, mouth.y])
	_check(stage.game.player.fire_silo(shaft.id, stage.middle + Vector2(4000, 0)) == "", "The Silo of a pack can't fire")
	_play(stage, field, 1.0)
	_check(field.launches.count() == 1 and field.launches._missiles.values()[0].tail.y > 0.5, "The missile of a pack's Silo doesn't rise")
	field.free()
	Structures.use_packs(before)


## Models are made in the order in which a match can need them: what can be built at once,
## then what follows from it, and the third tier and the Union's rare ones last.
func _order() -> void:
	Shelf._done.clear()
	var shelf := Shelf.new()
	shelf.fill(Structures.ids(), true)
	_check(shelf.left() == Structures.ids().size() * 12, "%d halves on the shelf" % shelf.left())
	var at := {}
	var halves := {}
	for i in shelf.left():
		var job: Array = shelf._jobs[i]
		at[[job[0], job[1], job[2]]] = i
		if job[3] == Shelf.WEAR:
			_check(halves.has([job[0], job[1], job[2]]) and i == halves[[job[0], job[1], job[2]]] + 1, "The fires of %s come without its model" % [job])
		else:
			halves[[job[0], job[1], job[2]]] = i
	for kind: String in Structures.ids():
		for need: String in Structures.spec(kind).get("needs", []):
			_check(at[[need, 1, "vale"]] < at[[kind, 1, "vale"]], "A %s is made before the %s it needs" % [kind, need])
		_check(at[[kind, 1, "vale"]] < at[[kind, 2, "vale"]] and at[[kind, 2, "vale"]] < at[[kind, 3, "vale"]] and at[[kind, 1, "vale"]] < at[[kind, 1, "cinder"]], "The %s is made in the wrong order" % kind)
	var early: int = ["power", "refinery", "barracks", "cannon", "gatling", "district"].map(func(kind: String) -> int: return at[[kind, 1, "vale"]]).max()
	_check(early < 30, "What can be built at once takes until half %d" % early)
	var third := ["reactor", "satellite", "silo", "bastion", "interceptor"]
	for kind: String in third:
		_check(at[[kind, 1, "vale"]] > at[["lab", 1, "cinder"]] and at[[kind, 3, "cinder"]] > shelf.left() * 0.9, "A %s is made too early" % kind)
	shelf.fill(Structures.ids(), false)
	_check(not shelf._jobs.any(func(job: Array) -> bool: return job[0] in ["shipyard", "coastal", "offshore"]), "Harbors are made for a map without a coast")


## Cheap ones fill every frame up to the budget. Dear ones come alone, four frames apart at
## least, none in a frame that is long already, and with a pause after one that took its
## time. In between it makes up its mind, and sticks to it.
func _pace() -> void:
	# So many frames, where each half takes what `cost` says for that frame. What was made,
	# as [frame, seconds].
	var run := func(shelf: Shelf, frames: int, cost: Callable, long := [], hurry := false) -> Array:
		var made := []
		for i in frames:
			var used := 0.0
			var job := shelf.next(0.05 if i in long else 1.0 / 60.0, hurry)
			while not job.is_empty():
				used += cost.call(i)
				shelf.spent(cost.call(i))
				made.append([i, cost.call(i)])
				job = shelf.more(used)
		return made
	var full := func() -> Shelf:
		Shelf._done.clear()
		var shelf := Shelf.new()
		shelf.fill(Structures.ids(), true)
		return shelf
	var gap := func(made: Array) -> int:
		var least := 1000
		for i in range(1, made.size()):
			least = mini(least, made[i][0] - made[i - 1][0])
		return least
	# A quick computer: done in a few seconds, with no frame far over the budget.
	var shelf: Shelf = full.call()
	var made: Array = run.call(shelf, 240, func(_i: int) -> float: return 0.006)
	var most := {}
	for row: Array in made:
		most[row[0]] = most.get(row[0], 0.0) + row[1]
	_check(shelf.left() == 0 and shelf.quick and most.values().max() <= Shelf.BUDGET + 0.004, "After four seconds %d halves are left, with up to %.0f ms in a frame" % [shelf.left(), most.values().max() * 1000.0])
	# A slow one finds out within a second, and then spaces them.
	shelf = full.call()
	run.call(shelf, 30, func(_i: int) -> float: return 0.05)
	_check(not shelf.quick, "Halves of 50 ms still count as cheap after half a second")
	made = run.call(shelf, 600, func(_i: int) -> float: return 0.05)
	_check(not shelf.quick and gap.call(made) >= 12 and made.size() > 40, "Halves of 50 ms come every %d frames, %d of them" % [gap.call(made), made.size()])
	var long := range(200, 500, 5)
	made = run.call(shelf, 600, func(_i: int) -> float: return 0.05, long)
	_check(not made.any(func(row: Array) -> bool: return row[0] in long), "One was made in a frame that is long already")
	made = run.call(shelf, 200, func(_i: int) -> float: return 0.05, long, true)
	_check(gap.call(made) == Shelf.APART, "In a hurry they come every %d frames" % gap.call(made))
	# Something heavy for two seconds: it gives way, tries again, and gets there.
	shelf = full.call()
	var turns := [0, true]
	made = run.call(shelf, 900, func(i: int) -> float:
		if shelf.quick != turns[1]:
			turns[0] += 1
			turns[1] = shelf.quick
		return 0.045 if i > 30 and i < 150 else 0.005)
	_check(shelf.left() == 0 and turns[0] == 2, "After something heavy %d halves are left, and it has changed its mind %d times" % [shelf.left(), turns[0]])
	# Right on the edge it can't go back and forth for ever.
	shelf = full.call()
	turns = [0, true]
	for round_ in 20:
		for i in 300:
			var job := shelf.next(1.0 / 60.0)
			while not job.is_empty():
				shelf._jobs.append(job)
				shelf.spent(0.0235 if shelf.quick else 0.019)
				job = shelf.more(1.0)
			if shelf.quick != turns[1]:
				turns[0] += 1
				turns[1] = shelf.quick
	_check(turns[0] <= 5, "It changes its mind %d times in a hundred seconds" % turns[0])
	# A machine that is always slow gets there as well.
	shelf = full.call()
	for i in 4000:
		if not shelf.next(0.05).is_empty():
			shelf.spent(0.06)
	_check(shelf.left() == 0, "%d halves are never made at twenty pictures a second" % shelf.left())
	Shelf._done.clear()


## In a match: nothing that stands there is made again, and what somebody needs is made on
## the spot and loses its turn. A Silo's clock lets the rest hurry.
func _demand() -> void:
	Shelf._done.clear()
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 0, 0)
	stage.put("rival", "hq", 6000, 3000)
	stage.put("player", "power", 400, 0, 2)
	stage.open(true)
	var field := _raise(stage)
	var shelf: Shelf = field.estate._shelf
	var waits := func(kind: String, level: int) -> Array: return shelf._jobs.filter(func(job: Array) -> bool: return job[0] == kind and job[1] == level and job[2] == "vale")
	_check(waits.call("power", 2).is_empty() and waits.call("power", 1).size() == 2, "What stands on the map is made once more")
	_play(stage, field, TICK * 2)
	stage.put("player", "lab", -400, 0)
	_play(stage, field, TICK * 2)
	_check(field.estate.actors().any(func(actor) -> bool: return actor.kind == "lab" and actor.node != null), "A Lab has to wait for its turn")
	_check(waits.call("lab", 1).size() == 1 and shelf._jobs[0] == ["lab", 1, "vale", Shelf.WEAR], "A Lab that stands already still has its turn")
	# Nothing is made before the curtain is up, and then at the pace of the shelf.
	var before := shelf.left()
	_check(before > 300, "Only %d halves are left behind the curtain" % before)
	while field.warm():
		pass
	shelf.quick = false
	shelf._tries = Shelf.PATIENCE.size()
	for i in 40:
		_play(stage, field, TICK)
	var made := before - shelf.left()
	_check(made > 0 and made <= 10, "%d halves in 40 frames" % made)
	field.free()
	# The next match goes on where this one stopped.
	field = _raise(stage)
	_check(field.estate._shelf.left() <= before - made, "The next match makes some of them again")
	field.free()
