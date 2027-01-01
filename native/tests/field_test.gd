extends SceneTree
## The Skirmish field against the real simulation: it draws only what the player
## may know, stands still when the clock does, moves between ticks, and leaves
## nothing behind after a large battle.
const Camera = preload("res://client/input/camera.gd")
const Field = preload("res://client/skirmish/field.gd")
const Marks = preload("res://client/skirmish/marks.gd")
const Match = preload("res://tests/skirmish_match_test.gd")
const Skirmish = preload("res://game/skirmish/skirmish.gd")
const Stage = preload("res://tests/support/stage.gd")
const Terrain = preload("res://game/terrain.gd")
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
	for test: Callable in [_smooth, _rollout, _pause, _fog, _capture, _walls, _losses, _cancel, _load, _people, _ghosts, _bunker, _quiet, _awake, _next_frame, _view, _battle, _match]:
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
	field.free()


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
