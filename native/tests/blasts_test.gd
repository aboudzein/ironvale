extends SceneTree
## The two big explosions and what they leave: burnt ground for the rest of the match,
## clean ground under a shield, and buildings that fall when the wave gets to them.
const Aftermath = preload("res://client/world/wear/aftermath.gd")
const Air = preload("res://client/world/wear/air.gd")
const Blast = preload("res://client/world/wear/blast.gd")
const Burns = preload("res://client/terrain/burns.gd")
const Camera = preload("res://client/input/camera.gd")
const Field = preload("res://client/skirmish/field.gd")
const Stage = preload("res://tests/support/stage.gd")
const Terrain = preload("res://game/terrain.gd")
const Valley = preload("res://client/terrain/valley.gd")
const Wear = preload("res://client/world/wear/wear.gd")
const HERE := Vector2(2140, 1450)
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
	_map("highland-reach")
	_ground()
	_shield()
	_shared()
	_found_out()
	_sources()
	_falls()
	await _spread()
	_build_during_blast()
	await _hurry()
	_jolt()
	_aftermath()
	_heard()
	print("Blasts: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _map(id: String) -> void:
	Terrain.use_map(Terrain.decode(load("res://maps/%s.json" % id).data))


func _crater(kind := "missile", pos := HERE, at := 10.0, domes := [], id := 1) -> Dictionary:
	return {"id": id, "kind": kind, "pos": pos, "reach": 300.0 if kind == "reactor" else 350.0, "at": at, "domes": domes}


func _ground() -> void:
	Burns.clear()
	var first := _crater()
	var second := _crater("reactor", HERE + Vector2(900, 0), 20.0, [], 2)
	Burns.show([first], 10.0)
	_check(Burns.at(HERE) == 0.0, "The ground is black before the blast has covered it")
	Burns.show([first], 10.4)
	_check(Burns.at(HERE) > 0.9, "The middle of a hit is not burnt")
	_check(Burns.at(HERE + Vector2(0, 216)) > 0.15, "Ground within reach is not burnt")
	_check(Burns.at(HERE + Vector2(450, 0)) == 0.0, "Ground far out of reach is burnt")
	# The rules measure on the ground, where a map unit from north to south is longer.
	var astray := 0
	for i in 720:
		var pos := HERE + Vector2.from_angle(i * 2.4) * (1.0 + i * 0.75)
		var far := Terrain.distance(pos, HERE)
		astray += int((far < 385.0 and Burns.at(pos) == 0.0) or (far > 450.0 and Burns.at(pos) > 0.0))
	_check(astray == 0, "The scar has another shape than the harm, at %d of 720 places" % astray)
	Burns.show([first, second], 400.0)
	_check(Burns.at(HERE) > 0.9 and Burns.at(second.pos) > 0.9, "A second scar wipes the first")
	var played := Burns._bytes.duplicate()
	Burns.clear()
	_check(Burns.at(HERE) == 0.0, "A cleared map keeps a scar")
	Burns.show([first, second], 400.0)
	_check(Burns._bytes == played, "A loaded game shows other scars than the one that was played")
	# One that somebody finds later can be older than the last.
	Burns.show([first], 400.0)
	_check(Burns.at(second.pos) == 0.0, "A scar nobody knows of is shown")
	Burns.show([second], 400.0)
	Burns.show([first, second], 400.0)
	_check(Burns._bytes == played, "The order in which scars are found changes them")
	# On the edge of the map the last cells stay clean, or the scar would run on outside.
	Burns.show([_crater("missile", Vector2(0, 1450), 10.0, [], 3)], 400.0)
	_check(Burns.at(Vector2(60, 1450)) > 0.5 and Burns.at(Vector2(0, 1450)) == 0.0, "A scar runs off the map")
	Burns.clear()


func _shield() -> void:
	var dome := {"pos": HERE + Vector2(200, 0), "radius": 350.0}
	Burns.show([_crater("missile", HERE, 10.0, [dome])], 400.0)
	var known := Burns._bytes.duplicate()
	Burns.clear()
	Burns.show([_crater()], 400.0)
	_check(Burns.at(HERE) > 0.9, "An unseen shield gave itself away")
	Burns.show([_crater("missile", HERE, 10.0, [dome])], 401.0)
	_check(Burns._bytes == known, "Scouting a shielded crater must restore the protected ground")
	var clean := true
	for i in 200:
		var off := Vector2.from_angle(i * 2.4) * 345.0 * sqrt(i / 200.0) / Terrain.GROUND
		clean = clean and Burns.at(dome.pos + off) < 0.08
	_check(clean, "Ground under a shield that held is burnt")
	_check(Burns.at(dome.pos - Vector2(400, 0)) > 0.6, "Nothing shows where the fire broke on the shield")
	Burns.clear()


# A map that is being looked at in the menu shares the materials of the match behind it.
func _shared() -> void:
	var land := Valley.new()
	root.add_child(land)
	land.burn([_crater()], 400.0)
	_check(Burns.at(HERE) > 0.9, "The land does not take the craters")
	var painted := 0
	for tile in land.get_node("Land").get_children():
		var paint: ShaderMaterial = tile.mesh.surface_get_material(0)
		painted += int(paint.get_shader_parameter("burns") == Burns.sheet())
	_check(painted == land.get_node("Land").get_child_count(), "Some of the land never burns")
	for type: String in ["Pine0", "Grass", "Shrub"]:
		var paint: ShaderMaterial = Valley._batches[type][0].mesh.surface_get_material(0)
		_check(paint.get_shader_parameter("burns") == Burns.sheet(), "%s never burns" % type)
		_check((paint.get_shader_parameter("upright") == true) == (type == "Pine0"), "%s falls over, or doesn't" % type)
	var other := Valley.new()
	root.add_child(other)
	_check(Burns.at(HERE) == 0.0, "The next map starts with the scars of the last")
	land.burn([_crater()], 400.0)
	_check(Burns.at(HERE) > 0.9, "Scars are lost when somebody looked at another map")
	other.free()
	land.free()
	Burns.clear()


# A shield in the fog stays a secret until the player sees the ground. Its circle joins a
# crater that is drawn already.
func _found_out() -> void:
	var dome := {"pos": HERE + Vector2(200, 0), "radius": 350.0}
	# Nine more around it, all on the same base.
	var others := []
	for i in 9:
		others.append(_crater(["missile", "reactor"][i % 2], HERE + Vector2.from_angle(i * 0.7) * 260.0, 5.0 + i, [], 20 + i))
	for near: Array in [[], others]:
		var hit := _crater("missile", HERE, 20.0, [], 7)
		var all: Array = near + [hit]
		Burns.clear()
		Burns.show(all, 30.0)
		_check(Burns.at(HERE) > 0.9, "A shield nobody knows of shows in the ground")
		var before := Burns._bytes.duplicate()
		hit.domes.append(dome)
		var start := Time.get_ticks_usec()
		Burns.show(all, 30.0)
		print("  A circle found later among %d scars takes %.1f ms" % [all.size(), (Time.get_ticks_usec() - start) / 1000.0])
		if near.is_empty():
			_check(Burns.at(HERE) < 0.05 and Burns.at(dome.pos) < 0.05, "Ground stays burnt although a shield held there")
		_check(Burns._bytes != before, "A circle that arrives later changes nothing")
		var after := Burns._bytes.duplicate()
		Burns.clear()
		Burns.show(all, 30.0)
		_check(Burns._bytes == after, "A circle that arrives later looks different after loading")
		# An older scar that is found later, and one that is taken away.
		Burns.show(all.slice(1), 30.0)
		Burns.show(all, 30.0)
		_check(Burns._bytes == after, "Finding an old scar late changes the ground")
	Burns.clear()
	# The fire on that ground goes out, the rest burns on and nothing explodes again.
	var wear := Wear.new()
	var hit := _crater("missile", HERE, 10.0, [], 7)
	wear.blasts([hit], 10.0)
	wear.present(10.0)
	wear.blasts([hit], 20.0)
	wear.present(20.0)
	var aloft: int = wear.air.count()
	var fires: int = wear._burning[7].fires.size()
	hit.domes.append(dome)
	wear.blasts([hit], 20.1)
	wear.present(20.1)
	_check(wear.air.count() < aloft, "The explosion starts anew when a shield is found out")
	_check(wear._burning[7].fires.size() < fires and not wear._burning[7].fires.is_empty(), "The wrong fires go out")
	for source: Dictionary in wear._burning[7].fires:
		_check(Terrain.distance(Vector2(source.at.x, source.at.z * Terrain.ASPECT) * 100.0, dome.pos) > 350.0, "Something burns on ground that a shield held")
	_check(wear.air._ending.all(func(source: Dictionary) -> bool: return not source.has("tune") or source.tune.kind != Air.Kind.CINDERS),
		"The ground still glows under the shield")
	aloft = wear.air.count()
	wear.blasts([hit], 20.2)
	wear.present(20.2)
	_check(wear.air.count() <= aloft, "A known shield is found out again")
	wear.blasts([hit], 70.0)
	wear.present(70.0)
	_check(wear.air.count() == 0, "A shield found out late leaves puffs behind")
	wear.free()


# As many frames as it takes until every piece of a blast is there.
func _put_up(wear: Wear, craters: Array, clock: float) -> void:
	for i in 30:
		wear.blasts(craters, clock)


func _sources() -> void:
	for kind: String in ["missile", "reactor"]:
		var early := Wear.new()
		var late := Wear.new()
		early.blasts([_crater(kind)], 10.0)
		_check(early.air.count() > 0 and early.air.count() < 320, "The first frame of a %s makes %d puffs" % [kind, early.air.count()])
		var tardy := 0
		for i in 60:
			for step: Array in early._burning[1].steps:
				tardy += int(step[0] < 10.0 + i / 60.0 - 0.001)
			early.blasts([_crater(kind)], 10.0 + (i + 1) / 60.0)
		_check(tardy == 0, "%d pieces of a %s come too late" % [tardy, kind])
		late.blasts([_crater(kind)], 11.0)
		_put_up(late, [_crater(kind)], 11.0)
		_check(early.air.count() > 200, "A %s makes no blast" % kind)
		_check(early.air._murk._rows == late.air._murk._rows and early.air._fire._rows == late.air._fire._rows,
			"A %s looks different in a game loaded in the middle of it" % kind)
		var clock := 10.0
		while clock < 10.0 + Blast.FROTH + 6.0:
			clock += 0.5
			early.blasts([_crater(kind)], clock)
			early.present(clock)
			if clock == 14.0:
				var aloft: int = early.air._murk.busy()
				_check(aloft < 140, "The smoke of a %s still hides the battle, %d puffs" % [kind, aloft])
		_check(early.air.count() == 0, "A %s leaves %d puffs behind" % [kind, early.air.count()])
		early.free()
		late.free()
	# An old one is only a scar, and a fire never burns where it must not.
	var wear := Wear.new()
	wear.blasts([_crater()], 300.0)
	_check(wear.air.count() == 0, "An old crater explodes again after loading")
	var dome := {"pos": HERE + Vector2(200, 0), "radius": 350.0}
	wear.blasts([_crater("missile", HERE, 300.0, [dome], 5)], 300.0)
	wear.blasts([_crater("missile", Terrain.ORE[0], 300.0, [], 6)], 300.0)
	_put_up(wear, [_crater("missile", HERE, 300.0, [dome], 5), _crater("missile", Terrain.ORE[0], 300.0, [], 6)], 300.0)
	_check(not wear._burning[6].fires.is_empty(), "Nothing burns after a missile")
	for source: Dictionary in wear._burning[5].fires:
		var pos := Vector2(source.at.x, source.at.z * Terrain.ASPECT) * 100.0
		_check(Terrain.distance(pos, dome.pos) > 350.0, "Something burns under a shield")
	for source: Dictionary in wear._burning[6].fires:
		var pos := Vector2(source.at.x, source.at.z * Terrain.ASPECT) * 100.0
		_check(Terrain.ORE.all(func(ore: Vector2) -> bool: return Terrain.distance(ore, pos) > 100.0), "Something burns on the ore")
	var late := _crater("missile", HERE, 300.0, [], 7)
	_put_up(wear, [late], 300.0)
	_check(not wear._burning[7].fires.is_empty(), "The unscouted impact has no flames")
	late.domes.append({"pos": HERE, "radius": 350.0})
	wear.blasts([late], 302.0)
	_check(wear._burning[7].fires.is_empty(), "A newly scouted shield must clear fires under it")
	wear.free()


func _falls() -> void:
	for kind: String in ["missile", "reactor"]:
		var crater := _crater(kind)
		var fuse := Blast.fuse(crater)
		_check(Blast.wave(crater, HERE) == fuse, "The middle of a %s waits" % kind)
		var edge := Blast.wave(crater, HERE + Vector2(crater.reach, 0)) - fuse
		_check(edge > 0.25 and edge < 0.36, "The wave of a %s takes %.2f seconds" % [kind, edge])
		_check(fuse <= 0.5, "A %s shines for too long" % kind)
	var wear := Wear.new()
	root.add_child(wear)
	var crater := _crater("reactor")
	wear.blasts([crater], 10.0)
	var fallen := {"id": 40, "kind": "power", "level": 1, "radius": 74.0, "pos": HERE + Vector2(250, 0), "angle": 0.0, "at": 10.0, "owner": "player"}
	wear.ruin(fallen, 10.0)
	var heap = wear._ruins[40][0]
	_check(is_equal_approx(heap.at, 10.0 + Blast.wave(crater, fallen.pos)), "A building falls before the wave is there")
	_check(heap._coat._wear.y == 0.0 and heap._coat._wear.x < 0.01, "It is black before the wave is there")
	wear.ruin(fallen, 13.5)
	_check(heap._coat._wear.y == 1.0, "It never comes down")
	# The game takes the ruin away by its own time, and it has faded by then.
	wear.ruin(fallen, 69.8)
	_check(heap._coat._body.z == 1.0, "A ruin is still there when the game takes it away")
	# One that fell for another reason at another time does not wait.
	wear.ruin(fallen.merged({"id": 41, "at": 9.0}, true), 10.0)
	_check(wear._ruins[41][0].at == 9.0, "A building waits for a blast that did not hit it")
	wear.ruin(fallen.merged({"id": 42, "pos": HERE + Vector2(900, 0)}, true), 10.0)
	_check(wear._ruins[42][0].at == 10.0, "A building out of reach waits for the wave")
	wear.free()


func _raise(game, center: Vector2) -> Field:
	var camera := Camera.new()
	camera.size = Vector2(1600, 900)
	camera.center = center
	camera.zoom = 0.6
	var field := Field.new()
	root.add_child(field)
	field.setup(game, camera)
	while field.warm():
		pass
	return field


# A hit on a full base is a lot of work. None of it may be done before its time: each
# building stands until the wave gets there, and then comes down once.
func _spread() -> void:
	var stage := Stage.new("highland-reach", HERE)
	stage.put("player", "hq", -900, 0)
	stage.put("rival", "hq", 4000, 2000)
	for i in 14:
		var spot := Vector2.from_angle(i * 2.4) * 84.0 * sqrt(i + 0.5) / Terrain.GROUND
		stage.put("player", ["power", "district", "cannon", "depot"][i % 4], spot.x, spot.y)
	stage.open(true)
	var game := stage.game
	var field := _raise(game, HERE)
	var view := Field.Marks.blank()
	var step := func() -> void:
		game.update(1.0 / 60.0)
		var events: Array = game.events.duplicate()
		game.events.clear()
		field.present(view, events, 1.0 / 60.0)
	for i in 4:
		step.call()
	var tough: Dictionary = game.player.buildings[2]
	tough.merge({"hp": 4000, "max_hp": 4000}, true)
	game.strategic._blast(game, 1000, "rival", "missile", HERE, 350.0, 3000.0, 2500.0)
	game.Weapon.resolve(game)
	var crater: Dictionary = game.player.craters()[0]
	var wear: Wear = field.estate.wear
	var fell: int = game.ruins.size()
	_check(fell > 8, "Only %d buildings fall" % fell)
	step.call()
	_check(wear._ruins.size() <= 1, "%d ruins are made in the frame of the hit" % wear._ruins.size())
	_check(wear._records.is_empty(), "%d buildings burn before they are hit" % wear._records.size())
	var when := {}
	var most := 0
	var hurt_at := INF
	for i in 60:
		var before := when.size()
		for id: int in wear._ruins:
			if not when.has(id):
				when[id] = field.clock
		most = maxi(most, when.size() - before)
		if wear._records.has(tough.id) and is_inf(hurt_at):
			hurt_at = field.clock
		if when.size() == fell and i > 32:
			break
		step.call()
	_check(when.size() == fell, "%d of %d buildings came down" % [when.size(), fell])
	_check(most <= 2, "%d come down in one frame" % most)
	var early := 0
	var late := 0.0
	var order := []
	for ruin: Dictionary in game.ruins:
		var due := wear.arrival(ruin.pos, ruin.radius, ruin.at)
		early += int(when[ruin.id] < due - 0.001)
		late = maxf(late, when[ruin.id] - due)
		order.append([when[ruin.id], due])
	_check(early == 0, "%d buildings fall before the wave is there" % early)
	_check(late < 0.2, "A building falls %.2f seconds after the wave" % late)
	order.sort()
	for i in order.size() - 1:
		_check(order[i][1] <= order[i + 1][1] + 0.001, "A building further away falls first")
	var reached := Blast.wave(crater, tough.pos)
	_check(hurt_at >= crater.at + reached - 0.02 and hurt_at < crater.at + reached + 0.3,
		"A building that survives shows its damage after %.2f seconds, the wave takes %.2f" % [hurt_at - crater.at, reached])
	# Half a second after the hit, a loaded game shows the same collapse.
	var other := _raise(game, HERE)
	other.present(view, [], 0.0)
	var loaded: Wear = other.estate.wear
	_check(loaded._ruins.size() == fell, "A loaded game shows %d of %d ruins" % [loaded._ruins.size(), fell])
	for id: int in loaded._ruins:
		_check(absf(loaded._ruins[id][0].at - wear._ruins[id][0].at) < 0.2, "A ruin is at another moment in a loaded game")
	var nodes := {}
	for id: int in wear._ruins:
		nodes[id] = wear._ruins[id][0]
	for i in 60:
		step.call()
	_check(wear._ruins.size() == fell and nodes.keys().all(func(id: int) -> bool: return wear._ruins[id][0] == nodes[id]), "A building comes down twice")
	other.free()
	field.free()
	Burns.clear()
	await process_frame


# The wave can take several frames to bring the last building down. A site the
# player buys in the meantime must show up as soon as the order is accepted.
func _build_during_blast() -> void:
	var stage := Stage.new("highland-reach", HERE)
	var home := stage.put("player", "hq", -740, 0)
	stage.put("rival", "hq", 4000, 2000)
	for i in 8:
		var spot := Vector2.from_angle(i * 2.4) * 100.0 * sqrt(i + 0.5) / Terrain.GROUND
		stage.put("player", "district", spot.x, spot.y)
	stage.open(true)
	var game := stage.game
	var field := _raise(game, HERE)
	var view := Field.Marks.blank()
	field.present(view, [], 0.0)
	game.strategic._blast(game, 1000, "rival", "missile", HERE, 350.0, 3000.0, 2500.0)
	game.Weapon.resolve(game)
	field.present(view, game.events, 0.0)
	game.events.clear()
	_check(field.estate._waits and game.player.place("power", home.pos + Vector2(285, 0)) == "", "Build while the wave travels")
	var site: Dictionary = game.player.buildings.back()
	field.present(view, game.events, 0.0)
	_check(site.kind == "power" and field.estate.find(site.id) != null, "The new Power Plant must appear on its first frame")
	field.free()
	Burns.clear()


# The curtain may open before everything was drawn once. While a missile flies the rest is
# caught up with, even if the player never holds still.
func _hurry() -> void:
	var stage := Stage.new("highland-reach", HERE)
	stage.put("player", "hq", 0, 0)
	stage.put("rival", "hq", 4000, 2000)
	stage.open(true)
	var rehearsal := Field.Rehearsal
	rehearsal.done = rehearsal.EARLY.size()
	rehearsal.patience = 0.0
	var field := _raise(stage.game, HERE)
	var view := Field.Marks.blank()
	var steps := []
	for launched: bool in [false, true]:
		if launched:
			stage.launch("rival", HERE + Vector2(4000, 2000), HERE, false)
		var before: int = rehearsal.done
		# Twelve seconds of a player who is always busy.
		for i in 120:
			view.pointer = Vector2(i, 0)
			stage.game.update(1.0 / 60.0)
			stage.game.events.clear()
			field._waited += 0.1
			field.present(view, [], 1.0 / 60.0)
		steps.append(rehearsal.done - before)
	_check(steps[0] == 0, "%d steps disturb a busy player" % steps[0])
	_check(not rehearsal.needed(), "A missile lands after %d of %d steps" % [rehearsal.done, rehearsal.EARLY.size() + rehearsal.LATE.size()])
	rehearsal.done = rehearsal.EARLY.size() + rehearsal.LATE.size()
	field.free()
	await process_frame


func _jolt() -> void:
	var wear := Wear.new()
	wear.blasts([_crater()], 10.0)
	var most := 0.0
	for i in 60:
		most = maxf(most, wear.tremor(10.0 + i / 60.0, HERE, 600.0).length())
	_check(most > 0.03 and most < 0.13, "The picture jumps by %.2f m" % most)
	_check(wear.tremor(11.0, HERE, 600.0) == Vector3.ZERO, "It shakes for more than a second")
	_check(wear.tremor(10.1, HERE + Vector2(4000, 0), 600.0) == Vector3.ZERO, "It shakes far away from the blast")
	Wear.still = true
	_check(wear.tremor(10.1, HERE, 600.0) == Vector3.ZERO, "It shakes although the player said no")
	Wear.still = false
	wear.free()


# Every strategic building burns in its own way, and all of it ends before the ruin goes.
func _aftermath() -> void:
	var seen := {"half": Vector2(0.8, 0.7)}
	for kind: String in ["reactor", "silo", "interceptor", "bastion", "satellite", "power"]:
		var air := Air.new()
		var fires := Aftermath.start(air, kind, Transform3D.IDENTITY, seen, 10.0, 10.0, 3.0)
		_check((air.count() > 0) == (kind != "power"), "The ruin of a %s burns like any other, or any other like it" % kind)
		for fire in fires:
			_check(fire.until <= 10.0 + 52.0, "A %s burns longer than its ruin stands" % kind)
			air.drop(fire)
		air.advance(40.0)
		_check(air.count() == 0, "The ruin of a %s leaves %d puffs" % [kind, air.count()])
		_check(Aftermath.start(air, kind, Transform3D.IDENTITY, seen, 10.0, 60.0, 3.0).is_empty() and air.count() == 0,
			"An old ruin of a %s catches fire again after loading" % kind)
		air.free()


func _heard() -> void:
	var file := "res://modules/sound/module.gd"
	if not ResourceLoader.exists(file):
		return
	var sound: Node = load(file).new()
	root.add_child(sound)
	for what: String in ["impact", "meltdown"]:
		for side: String in ["player", "rival"]:
			_check(sound._cue({"type": what, "side": side}) == what, "Nobody hears the %s of the %s" % [what, side])
		_check(sound._clips[what].get_length() > 2.5, "The %s is over too soon" % what)
	# Ten walls that fall after it must not cut it off.
	var big: AudioStreamPlayer = sound._voices[sound._next]
	big.stream = sound._clips.impact
	_check(sound._lesser(big), "A voice that has finished counts as taken")
	_check(sound._grand(sound._clips.impact) and sound._grand(sound._clips.meltdown) and not sound._grand(sound._clips.strike),
		"A small sound may cut off the impact")
	sound.free()
