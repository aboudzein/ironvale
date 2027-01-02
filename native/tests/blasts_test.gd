extends SceneTree
## The two big explosions and what they leave: burnt ground for the rest of the match,
## clean ground under a shield, and buildings that fall when the wave gets to them.
const Aftermath = preload("res://client/world/wear/aftermath.gd")
const Air = preload("res://client/world/wear/air.gd")
const Blast = preload("res://client/world/wear/blast.gd")
const Burns = preload("res://client/terrain/burns.gd")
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


func _sources() -> void:
	for kind: String in ["missile", "reactor"]:
		var early := Wear.new()
		var late := Wear.new()
		early.blasts([_crater(kind)], 10.0)
		late.blasts([_crater(kind)], 11.0)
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
	_check(not wear._burning[6].fires.is_empty(), "Nothing burns after a missile")
	for source: Dictionary in wear._burning[5].fires:
		var pos := Vector2(source.at.x, source.at.z * Terrain.ASPECT) * 100.0
		_check(Terrain.distance(pos, dome.pos) > 350.0, "Something burns under a shield")
	for source: Dictionary in wear._burning[6].fires:
		var pos := Vector2(source.at.x, source.at.z * Terrain.ASPECT) * 100.0
		_check(Terrain.ORE.all(func(ore: Vector2) -> bool: return Terrain.distance(ore, pos) > 100.0), "Something burns on the ore")
	var late := _crater("missile", HERE, 300.0, [], 7)
	wear.blasts([late], 300.0)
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
