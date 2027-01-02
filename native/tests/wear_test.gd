extends SceneTree
## The life of a building on screen: rising, hurt, mended, dark, fallen and gone.
## Everything must be a pose of the saved numbers and the clock.
const Library = preload("res://client/models/library.gd")
const Camera = preload("res://client/input/camera.gd")
const Coat = preload("res://client/models/coat.gd")
const Wear = preload("res://client/world/wear/wear.gd")
const Game = preload("res://game/skirmish/skirmish.gd")
const Weapon = preload("res://game/skirmish/jobs/weapon.gd")
const Terrain = preload("res://game/terrain.gd")
const DT := 1.0 / 60.0
const RADII := {"hq": 117.0, "factory": 94.0, "cannon": 58.0, "power": 68.0, "wall": 30.0, "foundry": 80.0,
	"yard": 92.0, "barracks": 82.0, "depot": 90.0, "bunker": 62.0, "gate": 30.0}


## A building nobody has heard of, known only by its model file.
class Foundry:
	extends RefCounted
	const HEIGHT := [0.6, 0.8, 1.0]
	const LOOSE := ["Hook*"]

	static func parts(level: int, team: Color) -> Array:
		var hall = preload("res://client/models/forge.gd").new(team, level)
		hall.box(Vector3(0, HEIGHT[level - 1] * 0.5, 0), Vector3(1.0, HEIGHT[level - 1], 0.8), team, 0.03)
		var hook = preload("res://client/models/forge.gd").new(team, level)
		hook.box(Vector3(0, 3.0, 0), Vector3.ONE * 0.1, Color("646a6e"))
		return [{"name": "Body", "mesh": hall.finish(), "pos": Vector3.ZERO, "yaw": 0.0},
			{"name": "Hook1", "mesh": hook.finish(), "pos": Vector3.ZERO, "yaw": 0.0}]

	static func animate(_model: Node3D, _time: float, _state: Dictionary) -> void:
		pass

	static func fires(level: int) -> Array[Vector3]:
		return [Vector3(0.2, 0.3, 0.2), Vector3(-0.3, 0.4, 0.1), Vector3(0, HEIGHT[level - 1], 0)]


var passed := 0
var failed := 0
var _ids := 0


func _check(ok: bool, why: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(why)


func _initialize() -> void:
	Library._files[Library.STRUCTURES % "foundry"] = Foundry
	_run.call_deferred()


func _run() -> void:
	var before := _nodes()
	_barrel()
	for style in ["vale", "cinder"]:
		_healthy(style)
		for kind in ["factory", "cannon", "foundry", "depot", "bunker", "wall", "gate"]:
			_stages(kind, style)
			_loading(kind, style)
			_collapse(kind, style)
		_upgrade(style)
		_thresholds(style)
		_power(style)
		_wrecks(style)
	for kind in ["yard", "barracks"]:
		_stages(kind, "vale")
		_collapse(kind, "cinder")
	_loose()
	_half_built()
	_sight()
	_pause()
	_match()
	_check(_nodes() == before, "%d nodes were left behind" % (_nodes() - before))
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, "Wear left orphan nodes")
	print("Building wear: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


# Models prepared in advance have never aimed. A site on the field has
# already turned its barrel. Either may be the first one measured.
func _barrel() -> void:
	const Arsenal = preload("res://client/models/arsenal.gd")
	const Survey = preload("res://client/world/wear/survey.gd")
	var model := Library.structure("cannon")
	var turret := model.get_node("Turret") as Node3D
	var key := ["cannon", 1, "vale"]
	var radius: float = RADII.cannon / Camera.UNITS
	turret.rotation.y = Arsenal.REST
	var expected := Survey.of(model, "cannon", 1, "vale", radius)
	for yaw in [0.0, 1.2]:
		Survey._known.erase(key)
		turret.rotation.y = yaw
		var before := turret.transform
		var seen := Survey.of(model, "cannon", 1, "vale", radius)
		_check(seen == expected, "Cannon scaffolding changes with the first barrel angle")
		_check(turret.transform == before, "Measuring the Cannon turned the barrel")
	model.free()


func _nodes() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))


func _world() -> Wear:
	var wear := Wear.new()
	root.add_child(wear)
	return wear


func _structure(kind: String, style: String, changes := {}) -> Dictionary:
	_ids += 1
	return {"id": _ids, "kind": kind, "level": 1, "radius": RADII[kind], "hp": 1000.0, "max_hp": 1000.0, "ready": true,
		"work": 1.0, "raising": 0, "on": true, "powered": true, "mending": false, "style": style,
		"owner": "rival" if style == "cinder" else "player", "pos": Vector2(900, 700), "angle": 0.0}.merged(changes, true)


func _model(s: Dictionary) -> Node3D:
	var model := Library.structure(s.kind, s.level, s.style)
	model.position = Camera.ground(s.pos)
	root.add_child(model)
	return model


func _show(wear: Wear, s: Dictionary, model: Node3D, clock: float) -> float:
	var time := wear.building(s, model, clock)
	wear.present(clock)
	return time


## Painted parts are drawn together, and the rest one by one or in rows.
func _drawn(part: Node) -> bool:
	if part.has_meta("joined"):
		return part.get_parent().get_meta("whole").shows(part)
	return not part._bare if part.has_method("strip") else part.layers == 1


## The painted shell, whether its parts are joined or not.
func _shell(model: Node) -> MeshInstance3D:
	return model.get_node("Whole" if model.has_node("Whole") else "Body")


func _flames(wear: Wear, s: Dictionary) -> int:
	return _slots(wear, s, "_fires")


func _smokes(wear: Wear, s: Dictionary) -> int:
	return _slots(wear, s, "_smokes")


func _slots(wear: Wear, s: Dictionary, which: String) -> int:
	if not wear._records.has(s.id) or not wear._records[s.id].damage:
		return 0
	return wear._records[s.id].damage.get(which).filter(func(slot): return not slot.is_empty()).size()


## Everything a player could see, apart from particles.
func _picture(wear: Wear) -> Array:
	var seen := []
	for node in wear.find_children("*", "Node3D", true, false):
		if node.get_parent() != wear.air:
			seen.append([node.name.validate_node_name().rstrip("0123456789"), node.transform, node.visible])
			if node is MeshInstance3D and node.material_override:
				for key in ["hurt", "works", "body"]:
					seen.append(node.get_instance_shader_parameter(key))
	return seen


func _healthy(style: String) -> void:
	var wear := _world()
	var idle := wear.census()
	for kind in RADII:
		var s := _structure(kind, style)
		var model := _model(s)
		_check(_show(wear, s, model, 5.0) == 5.0, kind + " should run on the mission clock")
		_check(model.find_children("*", "MeshInstance3D", true, false).all(func(part): return part.material_override == null or part.name in ["Flag", "Slag"] or String(part.name).begins_with("Banner")),
			"A healthy %s lost its own finish" % kind)
		model.free()
	_check(wear.census() == idle, "Healthy buildings own something: %s" % wear.census())
	wear.free()


func _stages(kind: String, style: String) -> void:
	var wear := _world()
	var s := _structure(kind, style, {"ready": false, "raising": 1, "work": 0.0})
	var model := _model(s)
	var clad := -INF
	var steel := -INF
	var clock := 1.0
	for step in 101:
		s.work = step / 101.0
		clock += DT
		_check(_show(wear, s, model, clock) == 0.0, "Machinery runs on a site")
		var record = wear._records[s.id]
		_check(record.coat._works.x >= clad and record.coat._works.y >= steel, "%s came down while being built" % kind)
		clad = record.coat._works.x
		steel = record.coat._works.y
		var props: Dictionary = record.site._props
		if step == 1:
			_check(props.stakes.visible and clad < 0.0 and steel < 0.05, kind + " starts with more than stakes")
		elif step == 34:
			_check(steel > clad + 0.05, kind + " shows no steel ahead of its panels")
		elif step == 60 and kind not in ["wall", "gate"]:
			_check(props.mast.visible and props.scaffold.visible and not props.stakes.visible, kind + " has no crane or scaffolding")
		elif step == 96:
			_check(clad >= record.seen.top and (kind in ["wall", "gate"] or not props.mast.visible), kind + " keeps its crane while painting")
	_check(wear.census().nodes < 40, "A %s site uses %d nodes" % [kind, wear.census().nodes])
	if kind in ["wall", "gate"]:
		_check(wear._records[s.id].site.get_child_count() == 1, "A wall section should cost one extra mesh")
	s.merge({"ready": true, "raising": 0, "work": 1.0}, true)
	_show(wear, s, model, clock + DT)
	_check(not wear._records.has(s.id) and wear.census().nodes == 4, kind + " left its building site behind")
	for part in model.get_children():
		_check(_drawn(part) or not part.visible, "%s of %s never came back" % [part.name, kind])
	_show(wear, s, model, clock + 20.0)
	_check(wear.air.count() == 0, "Welding sparks outlived the %s site" % kind)
	model.free()
	wear.free()


## A game loaded halfway shows what the running one shows.
func _loading(kind: String, style: String) -> void:
	for state: Dictionary in [{"ready": false, "raising": 1, "work": 0.55}, {"hp": 270.0}, {"powered": false}, {"raising": 2, "work": 0.45, "hp": 500.0}]:
		var s := _structure(kind, style)
		var played := _world()
		var loaded := _world()
		var model := _model(s)
		var clock := 40.0
		if state.has("raising"):
			s.merge({"raising": state.raising, "work": 0.0, "ready": state.get("ready", true)}, true)
		for tick in 240:
			if state.has("work"):
				s.work = state.work * minf(1.0, tick / 100.0)
			if state.has("hp"):
				s.hp = lerpf(1000.0, state.hp, minf(1.0, tick / 100.0))
			if tick == 90 and state.has("powered"):
				s.powered = false
			clock += DT
			_show(played, s, model, clock)
		var running := _picture(played)
		var twin := _model(s)
		_show(loaded, s, twin, clock)
		_check(_picture(loaded) == running, "A loaded %s %s looks different with %s" % [style, kind, state])
		for part in model.find_children("*", "MeshInstance3D", true, false):
			if part.material_override and part.get_instance_shader_parameter("hurt") != null:
				_check(part.get_instance_shader_parameter("hurt") == twin.get_node(model.get_path_to(part)).get_instance_shader_parameter("hurt"),
					"A loaded %s wears different soot" % kind)
		_check(_flames(loaded, s) == _flames(played, s) and _smokes(loaded, s) == _smokes(played, s), "A loaded %s burns differently" % kind)
		model.free()
		twin.free()
		played.free()
		loaded.free()


func _thresholds(style: String) -> void:
	var wear := _world()
	var s := _structure("factory", style)
	var model := _model(s)
	var clock := 1.0
	var last := 0
	for case: Array in [[0.96, 0, 0], [0.70, 0, 0], [0.64, 1, 0], [0.34, 2, 0], [0.32, 2, 1], [0.10, 3, 3]]:
		s.hp = case[0] * 1000.0
		clock += 1.0
		_show(wear, s, model, clock)
		_check(_smokes(wear, s) == case[1] and _flames(wear, s) == case[2], "%d%% health shows %d smokes and %d fires" % [case[0] * 100, _smokes(wear, s), _flames(wear, s)])
		_check(wear.air.count() >= last, "Damage should only add smoke as it grows")
		last = wear.air.count() if case[0] < 0.5 else 0
	s.mending = true
	_show(wear, s, model, clock + DT)
	_check(wear.air.find_child("WorkLamp", false, false) != null, "Mending shows no work lamp")
	s.hp = 1000.0
	s.mending = false
	_show(wear, s, model, clock + 2 * DT)
	_check(wear.air.count() > 0, "The last smoke should drift away, not vanish")
	_show(wear, s, model, clock + 20.0)
	_check(wear.census().worn == 0 and wear.air.count() == 0 and wear.census().nodes == 4, "A mended building keeps its scars")
	model.free()
	wear.free()


func _upgrade(style: String) -> void:
	var wear := _world()
	var s := _structure("factory", style, {"raising": 2, "work": 0.6})
	var model := _model(s)
	_show(wear, s, model, 3.0)
	_check(wear.has_node("Next") and _shell(model).material_override != null, "An upgrade replaces nothing")
	var before = _shell(model).get_instance_shader_parameter("works")
	var after = _shell(wear.get_node("Next")).get_instance_shader_parameter("works")
	_check(before.z == Coat.OLD and after.z == Coat.NEW and before.x == after.x, "Old and new walls should meet at one height")
	# Cancelling gives the old building back whole.
	s.merge({"raising": 0, "work": 1.0}, true)
	_show(wear, s, model, 3.1)
	_check(not wear.has_node("Next") and _shell(model).material_override == null, "A cancelled upgrade left its mark")
	# Finishing brings a new model, which the field scene swaps in.
	s.merge({"raising": 2, "work": 0.99}, true)
	_show(wear, s, model, 3.2)
	model.free()
	s.merge({"raising": 0, "work": 1.0, "level": 2, "hp": 300.0}, true)
	model = _model(s)
	_show(wear, s, model, 3.3)
	_check(not wear.has_node("Next") and _flames(wear, s) == 1, "A finished upgrade did not carry its damage over")
	model.free()
	wear.free()


func _power(style: String) -> void:
	var wear := _world()
	var s := _structure("hq", style)
	var model := _model(s)
	var clock := 10.0
	_show(wear, s, model, clock)
	s.powered = false
	var flickered := false
	for tick in 180:
		clock += DT
		_show(wear, s, model, clock)
		var dark: float = wear._records[s.id].coat._wear.z
		flickered = flickered or (tick > 2 and tick < 30 and dark < 0.5)
	_check(flickered and wear._records[s.id].coat._wear.z == 1.0, "The lights should stutter and go out")
	var stopped := _show(wear, s, model, clock)
	clock += 5.0
	_check(is_equal_approx(_show(wear, s, model, clock), stopped), "Machinery turns without power")
	var late := _world()
	_show(late, s, model, clock)
	_check(late._records[s.id].coat._wear.z == 1.0, "A building first seen in the dark should be dark at once")
	late.free()
	s.powered = true
	var shades := {}
	for tick in 120:
		clock += DT
		_show(wear, s, model, clock)
		if wear._records.has(s.id):
			shades[snappedf(wear._records[s.id].coat._wear.z, 0.5)] = true
	_check(shades.size() > 1 and not wear._records.has(s.id), "Power should return with a flicker and then leave nothing behind")
	var running := _show(wear, s, model, clock)
	_check(running > stopped and running < clock and is_equal_approx(_show(wear, s, model, clock + 1.0), running + 1.0),
		"Machinery should carry on from where it stopped")
	s.on = false
	_show(wear, s, model, clock + 2.0)
	_show(wear, s, model, clock + 4.0)
	_check(wear._records[s.id].coat._wear.z == 1.0, "A building switched off keeps its lights")
	model.free()
	wear.free()


func _collapse(kind: String, style: String) -> void:
	var wear := _world()
	var s := _structure(kind, style)
	var model := _model(s)
	_show(wear, s, model, 50.0)
	var ruin := {"id": s.id, "kind": kind, "owner": s.owner, "pos": s.pos, "radius": s.radius, "angle": 0.0, "level": 1, "at": 50.0}
	var clock := 50.0
	while clock < 53.0:
		clock += DT
		wear.ruin(ruin, clock, model)
		wear.present(clock)
	_check(wear._ruins[s.id][0]._coat._wear.y == 1.0, kind + " never came all the way down")
	_check(model.get_parent() == wear._ruins[s.id][0], "The ruin should own the fallen model")
	# The explosion is over for a game loaded later, and the rubble is the same.
	wear.ruin(ruin, 70.0)
	wear.present(70.0)
	var loaded := _world()
	loaded.ruin(ruin, 70.0)
	loaded.present(70.0)
	_check(loaded._ruins[s.id][0]._coat._wear == wear._ruins[s.id][0]._coat._wear, "A loaded %s ruin looks different" % kind)
	_check(loaded.air._scrap.busy() == 0 and loaded.air._ending.is_empty(), "A loaded %s ruin explodes again" % kind)
	loaded.free()
	wear.ruin(ruin, 109.9)
	wear.present(109.9)
	_check(wear._ruins[s.id][0]._coat._body.z == 1.0, kind + " rubble should have worn away by the end")
	wear.present(110.0)
	_check(wear.census() == {"worn": 0, "ruins": 0, "wrecks": 0, "puffs": 0, "nodes": 4}, "%s leaves %s behind" % [kind, wear.census()])
	wear.free()


## A model file's loose parts stay off a site and a ruin, and off its height.
func _loose() -> void:
	var wear := _world()
	var s := _structure("foundry", "vale", {"ready": false, "raising": 1, "work": 0.7})
	var model := _model(s)
	_show(wear, s, model, 5.0)
	var hook: MeshInstance3D = model.get_node("Hook1")
	_check(not _drawn(hook) and wear._records[s.id].seen.top < 1.0, "A loose hook hangs over a building site")
	s.merge({"ready": true, "raising": 0, "work": 1.0}, true)
	_show(wear, s, model, 5.1)
	_check(_drawn(hook), "A finished building lost its hook")
	wear.ruin(s.merged({"at": 5.2}), 7.0, model)
	_check(not _drawn(hook), "A loose hook hangs over a ruin")
	wear.free()


func _half_built() -> void:
	var wear := _world()
	var s := _structure("factory", "vale", {"ready": false, "raising": 1, "work": 0.5, "hp": 200.0})
	var model := _model(s)
	_show(wear, s, model, 5.0)
	var record = wear._records[s.id]
	for slot: Dictionary in record.damage._fires:
		if not slot.is_empty():
			_check(slot.sources[0].at.y <= record.site.clad + 0.01, "A fire burns above a half-built wall")
	var works: Vector4 = record.coat._works
	wear.ruin(s.merged({"at": 5.0}), 5.1, model)
	wear.present(5.1)
	_check(wear._ruins[s.id][0]._coat._works.x == works.x and wear._records.is_empty(), "A half-built site should fall half-built")
	wear.free()


## Something that leaves sight goes at once, and comes back as it is.
func _sight() -> void:
	var wear := _world()
	var s := _structure("power", "cinder", {"hp": 300.0, "mending": true})
	var model := _model(s)
	_show(wear, s, model, 5.0)
	_check(wear.air.count() > 0, "A burning building shows no fire")
	wear.present(5.1)
	_check(wear.census() == {"worn": 0, "ruins": 0, "wrecks": 0, "puffs": 0, "nodes": 4}, "Fog did not hide %s" % wear.census())
	model.free()
	model = _model(s)
	_show(wear, s, model, 6.0)
	_check(wear._records[s.id].damage._fires[0].sources[0].since < 0.0, "A fire coming into view should already be burning")
	model.free()
	wear.present(6.1)
	wear.free()


func _wrecks(style: String) -> void:
	var wear := _world()
	for i in 30:
		var hull := Library.unit(["tank", "scout", "siege"][i % 3], 1, style)
		root.add_child(hull)
		wear.wreck(i, hull, 40.0, 3.0 + i * 0.01, style)
	_check(wear.census().wrecks == Wear.WRECKS, "Wrecks pile up without limit")
	wear.present(13.0)
	_check(wear.census().wrecks == Wear.WRECKS, "A hull should burn for 12 seconds")
	wear.puff(Vector3.ZERO, 13.0)
	wear.present(25.0)
	_check(wear.census().wrecks == 0 and wear.air.count() == 0, "Wrecks never sink away")
	wear.free()


func _pause() -> void:
	var wear := _world()
	var s := _structure("hq", "vale", {"hp": 200.0, "mending": true, "raising": 2, "work": 0.5})
	var model := _model(s)
	var ruin := _structure("cannon", "cinder", {"at": 8.5})
	var shots := []
	for frame in 3:
		wear.ruin(ruin, 9.0)
		_show(wear, s, model, 9.0)
		shots.append([_picture(wear), wear.air._fire._rows.duplicate(), wear.air._murk._rows.duplicate()])
	_check(shots[0] == shots[1] and shots[1] == shots[2], "The picture moves while the clock stands still")
	model.free()
	wear.free()


## The real rules drive it as the field scene does: build, lose and bury.
func _match() -> void:
	var game := Game.new({}, Terrain.START[0])
	var wear := _world()
	var models := {}
	var frame := func() -> void:
		for s: Dictionary in game.player.buildings:
			if not models.has(s.id):
				models[s.id] = Library.structure(s.kind, s.level, s.style)
				models[s.id].position = Camera.ground(s.pos)
				root.add_child(models[s.id])
			wear.building(s, models[s.id], game.time)
		for entry: Dictionary in game.ruins:
			if models.has(entry.id):
				wear.ruin(entry, game.time, models[entry.id])
				models.erase(entry.id)
			else:
				wear.ruin(entry, game.time)
		wear.present(game.time)
	_check(game.player.place("power", Terrain.START[0] - Vector2(0, 245)) == "", "The test match cannot build")
	var site: Dictionary = game.player.buildings.back()
	while site.work < 0.5:
		game.update(0.1)
		frame.call()
	_check(wear.has_node("Site") and wear.census().worn == 1, "A paid site does not rise")
	Weapon.hit(game, site, site.max_hp, 0)
	Weapon.resolve(game)
	frame.call()
	_check(wear.buried(site.id) and not wear.has_node("Site"), "A destroyed site leaves no ruin")
	_check(wear._ruins[site.id][0]._coat._works.x < 1.0, "A destroyed site fell as a whole building")
	for i in 61:
		game.update(1.0)
		frame.call()
	_check(wear.census() == {"worn": 0, "ruins": 0, "wrecks": 0, "puffs": 0, "nodes": 4}, "A minute later %s remains" % wear.census())
	for id: int in models:
		models[id].free()
	wear.free()
