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
	await _menus()
	await _patient()
	await _rehearse()
	await _battle()
	await _again()
	await _scenery()
	await _hurry()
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


## In a menu it waits for the pointer to rest, and never takes two steps in a row.
func _menus() -> void:
	Rehearsal.done = 0
	var rehearsal := Rehearsal.new()
	root.add_child(rehearsal)
	for i in 120:
		rehearsal.idle(TICK, Vector2(i, 0))
	_check(Rehearsal.done == 0, "The menus stutter while the pointer moves")
	var last := -99
	var close := false
	for i in 120:
		var before := Rehearsal.done
		rehearsal.idle(TICK, Vector2.ZERO)
		if Rehearsal.done > before:
			close = close or i - last < 10
			last = i
		await process_frame
	_check(Rehearsal.done >= 5 and Rehearsal.done <= 8 and not close, "%d steps in two quiet seconds" % Rehearsal.done)
	rehearsal.free()


func _rehearse() -> void:
	# A curtain that is out of patience still does what a match can't start without.
	Rehearsal.done = 0
	Rehearsal.patience = 0.0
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
		covered = covered and field._curtain != null and field._curtain.visible
		frames += 1
		await process_frame
		if frames > 400:
			break
	_check(covered, "The rehearsal can be seen")
	_check(fills and bar == 1.0, "The bar doesn't fill once from empty to full, it ends at %.2f" % bar)
	_check(frames > 10 and frames < 20, "The rehearsal takes %d frames" % frames)
	_check(before == [game.tick, game.units.size(), game.structures.size(), game.rng.state, game.player.credits], "The rehearsal changed the match")
	_check(Rehearsal.done == Rehearsal.EARLY.size(), "The curtain opens after %d steps" % Rehearsal.done)
	_unseen(field)
	_later(field)
	_check(field._rehearsal == null and field._curtain == null and field.estate.visible and field.lens.current, "The curtain never opens")
	field.present(Marks.blank(), [], TICK)
	_check(field.estate.actors().size() > 0, "The match isn't on the field")
	field.free()
	await process_frame


## With time enough everything is done before it opens, and the match starts at once the
## next time.
func _patient() -> void:
	for round_ in 2:
		if round_ == 0:
			Rehearsal.done = 5
		Rehearsal.patience = 1e9
		var field := _raise(Skirmish.new({"seed": 3}))
		var frames := 0
		while field.warm() and frames < 200:
			field.present(Marks.blank(), [], TICK)
			frames += 1
		var all := Rehearsal.EARLY.size() + Rehearsal.LATE.size()
		_check(not Rehearsal.needed() and frames >= (all - 5 if round_ == 0 else 1) and frames < (all if round_ == 0 else 5), "%d frames behind the curtain, round %d" % [frames, round_])
		field.free()
		await process_frame


## The rest comes in quiet moments of the match, and only then.
func _later(field: Field) -> void:
	var view := Marks.blank()
	var steps := 0
	for i in 900:
		view.pointer = Vector2(i, 0) if i < 40 else Vector2.ZERO
		field.present(view, [], 0.0)
		# A moment of a real frame, whatever this machine makes of it.
		field._calm += 0.1
		field._waited += 0.25
		if i == 39:
			_check(Rehearsal.done == Rehearsal.EARLY.size(), "Something was rehearsed while the pointer moved")
		if field._rehearsal == null:
			break
		if Rehearsal.done > Rehearsal.EARLY.size() + steps:
			steps += 1
			_known.merge(Looks.of(field))
	_check(not Rehearsal.needed() and steps == Rehearsal.LATE.size(), "%d of %d later steps were taken" % [steps, Rehearsal.LATE.size()])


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
	while field.warm():
		pass
	# A missile that goes up, one that hits, one that is met, a shield and a scan.
	stage.launch("player", stage.middle + Vector2(-400, 0), stage.middle + Vector2(5000, 0))
	stage.launch("rival", Vector2.ZERO, stage.middle + Vector2(-300, 200), false, 300)
	for battery: Dictionary in stage.game.player.buildings:
		if battery.kind == "interceptor":
			battery.merge({"rounds": 5, "manual": true, "ration": true}, true)
			stage.launch("rival", Vector2.ZERO, battery.pos + Vector2(150, 0), false, 400)
	var missing := {}
	var seen := {}
	var view := Marks.blank()
	for i in 60 * 14:
		view.placing = ["", "tesla", "power", "wall"][(i / 40) % 4]
		view.valid = (i / 20) % 2 == 0
		view.pointer = stage.middle + Vector2(0, 300)
		if i % 40 == 20:
			# Whatever is selected lights up, one side and one kind of thing after the other.
			var s: Object = stage.game.sides[(i / 80) % 2]
			view.selected = (s.buildings if (i / 40) % 2 else s.units).map(func(record: Dictionary) -> int: return record.id)
		stage.game.update(TICK)
		match i:
			60: stage.shield("player", stage.middle + Vector2(-600, 0), 6.0)
			90: stage.scan(stage.middle + Vector2(900, 0), 5.0)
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


## Everything that stands on a map is shown behind the curtain, one shader at a time, and
## on no map after that.
func _scenery() -> void:
	Terrain.use_map(Terrain.decode(load("res://maps/kestrel-sound.json").data))
	Rehearsal._met.clear()
	Rehearsal.blind = false
	var waits := []
	for round_ in 2:
		var field := _raise(Skirmish.new({"seed": 4}))
		var shown := {}
		var frames := 0
		var bar := 0.0
		var fills := true
		while field.warm() and frames < 60:
			if field._rehearsal:
				shown.merge(Looks.of(field._rehearsal))
			fills = fills and field._curtain.share >= bar
			bar = field._curtain.share
			frames += 1
		waits.append(frames)
		_check(fills and bar == 1.0, "The bar for the scenery ends at %.2f" % bar)
		_check(field._rehearsal == null, "The pieces for the rehearsal are kept")
		if round_ == 0:
			for piece: MultiMeshInstance3D in field._terrain.find_children("*", "MultiMeshInstance3D", false, false):
				# The gulls are in every picture from the first one on.
				if piece.name.begins_with("Gull"):
					continue
				for key: Array in Looks.of(piece):
					_check(shown.has(key), "Drawn for the first time when somebody looks there: " + str(piece.name))
		field.free()
		await process_frame
	Rehearsal.blind = true
	_check(waits[0] > waits[1] and waits[0] < 10 and waits[1] < 5, "The scenery takes %s frames" % [waits])


## Once a missile is being built nobody waits for a calm moment any more, and everything is
## done long before it can land.
func _hurry() -> void:
	Terrain.use_map(Terrain.decode(load("res://maps/highland-reach.json").data))
	var stage := Stage.new("highland-reach", Terrain.WORLD * 0.5)
	var hq := stage.put("player", "hq", 0, 0)
	stage.put("rival", "hq", 3000, 0)
	stage.open(true)
	Rehearsal.done = Rehearsal.EARLY.size()
	Rehearsal.patience = 0.0
	var field := _raise(stage.game)
	while field.warm():
		pass
	var hit := [{"type": "hit", "side": "player", "id": hq.id, "pos": hq.pos}]
	var view := Marks.blank()
	for round_ in 2:
		if round_ == 1:
			stage.put("rival", "silo", 2600, 0, 1, {"started": true})
		var before := Rehearsal.done
		for i in 30:
			stage.game.update(TICK)
			stage.game.events.clear()
			# A third of a second, in the middle of a fight.
			field._waited += 1.0 / 3.0
			field.present(view, hit, TICK)
		var steps := Rehearsal.done - before
		_check(steps == 0 if round_ == 0 else steps >= 9 and steps <= 11, "%d steps in ten seconds of fighting, %s a missile being built" % [steps, "with" if round_ else "without"])
	_check(Rehearsal.LATE.size() < 120, "One step a second takes longer than the quickest missile")
	field.free()
	Rehearsal.done = Rehearsal.EARLY.size() + Rehearsal.LATE.size()
	await process_frame


## A distant battle must not change which preview is drawn in a quiet frame.
func _unseen(field: Field) -> void:
	var view := Marks.blank()
	var g = field._game
	var far: Vector2 = g.find(g.rival.hq).pos
	_check(not g.sees(far), "The rival's headquarters must be out of sight")
	field._wait_for_calm(view, [])
	var before := Rehearsal.done
	for events: Array in [[], [{"type": "shot", "side": "rival", "from": far, "to": far + Vector2(20, 0), "kind": "torpedo"}],
			[{"type": "collapse", "side": "rival", "pos": far, "kind": "offshore"}]]:
		Rehearsal.done = before
		field._calm = Field.CALM
		field._waited = Field.SPACED
		field._wait_for_calm(view, events)
		_check(Rehearsal.done == before + 1, "Unseen combat changed the draw schedule: %s" % [events])
	Rehearsal.done = before
	field._calm = Field.CALM
	field._waited = Field.SPACED
	field._wait_for_calm(view, [{"type": "hit", "side": "player", "pos": g.find(g.player.hq).pos}])
	_check(Rehearsal.done == before, "A visible battle must still defer preparation")
