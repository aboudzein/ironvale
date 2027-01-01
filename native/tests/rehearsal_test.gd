extends SceneTree
## Whatever a battle draws was drawn before it, behind the curtain. Otherwise the
## graphics chip compiles a shader in the middle of a fight, which took 150 ms on a Mac.
## When this names something new, add an act for it to rehearsal.gd.
const Camera = preload("res://client/input/camera.gd")
const Field = preload("res://client/skirmish/field.gd")
const Looks = preload("res://tests/support/looks.gd")
const Marks = preload("res://client/skirmish/marks.gd")
const Rehearsal = preload("res://client/skirmish/rehearsal.gd")
const Skirmish = preload("res://game/skirmish/skirmish.gd")
const Stage = preload("res://tests/support/stage.gd")
const Structures = preload("res://game/catalogs/structures.gd")
const Terrain = preload("res://game/terrain.gd")
const Units = preload("res://game/catalogs/units.gd")
const TICK := 1.0 / 60.0
var _passed := 0
var _failed := 0
var _known := {}


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Terrain.use_map(Terrain.decode(load("res://maps/highland-reach.json").data))
	await _rehearse()
	await _battle()
	await _again()
	print("Rehearsal: %d passed, %d failed, %d ways of drawing" % [_passed, _failed, _known.size()])
	quit(1 if _failed else 0)


func _raise(game, zoom := 0.97, center := Vector2.INF) -> Field:
	var camera := Camera.new()
	camera.size = Vector2(1600, 900)
	camera.center = Terrain.START[0] if center == Vector2.INF else center
	camera.zoom = zoom
	var field := Field.new()
	root.add_child(field)
	field.setup(game, camera)
	return field


func _rehearse() -> void:
	Rehearsal.played = false
	var game := Skirmish.new({"seed": 3})
	var before := [game.tick, game.units.size(), game.structures.size(), game.rng.state, game.player.credits]
	var field := _raise(game)
	var frames := 0
	var covered := true
	var bar := 0.0
	var fills := true
	while field.warm():
		fills = fills and field._curtain.share >= bar and (frames > 0 or field._curtain.share == 0.0)
		bar = field._curtain.share
		field.present(Marks.blank(), [], TICK)
		_known.merge(Looks.of(field))
		covered = covered and field._curtain != null and field._curtain.visible and field.get_child(-1) == field._curtain
		frames += 1
		await process_frame
		if frames > 400:
			break
	_check(covered, "The rehearsal can be seen")
	_check(fills and bar == 1.0, "The bar doesn't fill once from empty to full, it ends at %.2f" % bar)
	_check(frames > 10 and frames < 90, "The rehearsal takes %d frames" % frames)
	_check(before == [game.tick, game.units.size(), game.structures.size(), game.rng.state, game.player.credits], "The rehearsal changed the match")
	_check(field._rehearsal == null and field._curtain == null and field.estate.visible and field.lens.current, "The curtain never opens")
	field.present(Marks.blank(), [], TICK)
	_check(field.estate.actors().size() > 0 and not field.estate.actors().any(func(actor) -> bool: return game.find(actor.id).is_empty()), "Something of the rehearsal is left on the field")
	field.free()
	await process_frame


## Everything in the catalogs, on both sides, in every trouble a match has for it.
func _battle() -> void:
	var stage := Stage.new("highland-reach", Terrain.WORLD * 0.5)
	stage.battlefield()
	stage.scramble(24)
	for s in 2:
		var owner: String = ["player", "rival"][s]
		var way := -1.0 if s == 0 else 1.0
		var kinds := Structures.ids()
		for i in kinds.size():
			var b := stage.put(owner, kinds[i], way * (250 + (i % 5) * 210), -800 + (i / 5) * 190, 1 + i % 3)
			if i % 4 == 1:
				stage.hurt(b, 0.3)
			if b.jobs.has("produce"):
				b.queue = [b.jobs.produce.units[-1], b.jobs.produce.units[0]]
				b.progress[0] = 0.9
		for i in Units.ids().size():
			if Units.ids()[i] != "vanguard":
				stage.unit(owner, Units.ids()[i], way * (100 + i * 70), 150)
		stage.site(owner, "district", way * 300, 760, 0.3)
		stage.site(owner, "gatling", way * 520, 760, 0.7)
		stage.site(owner, "lab", way * 740, 760, 0.5, 2)
		stage.wall(owner, Vector2(way * 200, 500), Vector2(way * 700, 500), 2, 4)
		for i in 6:
			stage.put(owner, "power", way * (1300 + (i % 2) * 180), -500 + (i / 2) * 200, 3)
		var fixed := stage.unit(owner, "tank", way * 900, 420)
		fixed.merge({"refitting": true, "refit_progress": 0.4}, true)
		stage.hurt(stage.unit(owner, "siege", way * 980, 420), 0.5).mending = true
	for s in 2:
		var owner: String = ["player", "rival"][s]
		var desk := stage.put(owner, "bureau", (-1 if s == 0 else 1) * 1100, 760, 3)
		var ops := {"power": "blackout", "factory": "lock", "refinery": "siphon", "cannon": "takeover", "gate": "open", "barracks": "investigate"}
		for b: Dictionary in stage.side(["rival", "player"][s]).buildings:
			if ops.has(b.kind):
				stage.game.Hack.Fog.remember(stage.side(owner), b)
				stage.hacker(desk, ops[b.kind], b, "connected", 1.0, 0.05)
				ops.erase(b.kind)
	stage.explore("player")
	stage.open(true)
	var field := _raise(stage.game, 0.35, stage.middle)
	_check(not field.warm() or Rehearsal.played, "A second match is rehearsed again")
	while field.warm():
		pass
	var missing := {}
	var seen := {}
	var view := Marks.blank()
	for i in 60 * 14:
		view.placing = ["", "tesla", "power", "wall"][(i / 40) % 4]
		view.valid = (i / 20) % 2 == 0
		view.pointer = stage.middle + Vector2(0, 300)
		stage.game.update(TICK)
		var events: Array = stage.game.events.duplicate()
		stage.game.events.clear()
		field.present(view, events, TICK)
		if i % 4 == 0:
			var now := Looks.of(field)
			for key: Array in now:
				seen[key] = true
				if not _known.has(key):
					missing[key] = now[key]
		if i % 30 == 0:
			await process_frame
	_check(seen.size() > 40, "The battle only has %d ways of drawing" % seen.size())
	for key: Array in missing:
		_check(false, "Drawn for the first time in battle: " + missing[key])
	_check(missing.is_empty(), "%d of %d ways of drawing were never rehearsed" % [missing.size(), seen.size()])
	field.free()
	await process_frame


## The next match, a loaded game or another map must not bring shaders of its own.
func _again() -> void:
	Terrain.use_map(Terrain.decode(load("res://maps/twin-lakes.json").data))
	var game := Skirmish.new({"seed": 9})
	var field := _raise(game)
	var frames := 0
	while field.warm():
		field.present(Marks.blank(), [], TICK)
		_known.merge(Looks.of(field))
		frames += 1
	_check(frames < 5, "The second match waits for %d frames" % frames)
	var fresh := {}
	for i in 30:
		game.update(TICK)
		field.present(Marks.blank(), [], TICK)
	var now := Looks.of(field)
	for key: Array in now:
		if not _known.has(key):
			fresh[key] = now[key]
	_check(fresh.is_empty(), "A second match draws for the first time: %s" % [fresh.values()])
	field.free()
	await process_frame
