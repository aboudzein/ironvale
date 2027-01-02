extends SceneTree
## Every model file is checked the moment it is added to its folder.
const Library = preload("res://client/models/library.gd")
const Forge = preload("res://client/models/forge.gd")
const Batteries = preload("res://client/models/batteries.gd")
const Emblem = preload("res://client/models/emblem.gd")
const Silo = preload("res://client/models/structures/silo.gd")
const Rocketry = preload("res://client/models/rocketry.gd")
const Portraits = preload("res://client/ui/portraits.gd")
const Bores = preload("res://client/skirmish/bores.gd")
const Structures = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const MAX_TRIANGLES := 12000
const MAX_PARTS := 24
const ORIGINAL := ["hq", "power", "refinery", "district", "factory", "radar", "cannon", "gatling", "missile", "tesla", "barrage", "mortar", "shield"]
const STATES := [{}, {"working": true}, {"working": false}, {"working": true, "busy": "tank", "progress": 0.5},
	{"working": true, "shot_age": 0.05, "garrison": 2, "open": 1.0, "links": [Vector2(0.52, 0), Vector2(-0.52, 0)]},
	{"working": true, "hackers": 3, "project": "armor", "progress": 0.4}, {"working": false, "hackers": 3, "project": "grid"},
	{"working": true, "pads": ["ready", "arming", "away", "", "arming", "ready"], "armed": [1.0, 0.4, 0.0, 0.0, 0.8, 1.0], "door": 0.5},
	{"working": true, "rounds": 2, "shot_age": 0.2}, {"working": true, "rounds": 0, "reload": 0.6},
	{"working": true, "busy": "lander", "progress": 0.4, "open": 0.7}, {"working": true, "busy": "boat", "progress": 0.95},
	{"working": true, "progress": 0.99, "doors": 0.7, "rise": 0.4}, {"working": true, "progress": 0.0, "doors": 0.5, "rise": 1.0, "empty": true},
	{"working": true, "load": 0.8}, {"working": true, "ready": 0.5}]
var _passed := 0
var _failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	for id in ORIGINAL:
		for style in ["vale", "cinder"]:
			var model := Library.structure(id, 2, style)
			_check(model.get_child_count() > 0 and Library.height(id, 2) > 0.5, "No model for " + id)
			model.free()
	for id in _files("structures"):
		_structure(id)
	for id in _files("units"):
		_squad(id)
	_line()
	_hackers()
	_projects()
	_finished()
	_borrowed()
	_pads()
	_barrels()
	_tubes()
	_dish()
	_rails()
	_signs()
	_rack()
	_hours()
	_launch()
	_climb()
	_charge()
	print("Ironvale model library: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _files(folder: String) -> Array:
	var ids := []
	var path := "res://client/models/" + folder
	if not DirAccess.dir_exists_absolute(path):
		return ids
	for file in ResourceLoader.list_directory(path):
		if file.ends_with(".gd"):
			ids.append(file.trim_suffix(".gd"))
	return ids


## The parts as they were modelled. What draws them together is draws_test.gd's.
func _meshes(model: Node3D) -> Array:
	return model.find_children("*", "MeshInstance3D", true, false).filter(func(part): return part.name != "Whole")


func _pose(model: Node3D) -> Array:
	return _meshes(model).map(func(part): return [part.name, part.transform, part.visible])


func _structure(id: String) -> void:
	var roof := 0.0
	for level in [1, 2, 3]:
		var model := Library.structure(id, level)
		var twin := Library.structure(id, level)
		var rival := Library.structure(id, level, "cinder")
		var triangles := 0
		var top := 0.0
		for part: MeshInstance3D in _meshes(model):
			_check(twin.get_node(model.get_path_to(part)).mesh == part.mesh, "%s does not share its meshes" % id)
			var faces := part.mesh.get_faces()
			triangles += faces.size() / 3
			var sound := not faces.is_empty()
			for i in range(0, faces.size(), 3):
				var normal := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i])
				if not normal.is_finite() or normal.length_squared() < 1e-16:
					sound = false
					break
			_check(sound, "%s level %d, %s has broken faces" % [id, level, part.name])
			if part.visible:
				top = maxf(top, (part.transform * part.mesh.get_aabb()).end.y)
		_check(triangles <= MAX_TRIANGLES, "%s level %d uses %d triangles" % [id, level, triangles])
		_check(_meshes(model).size() <= MAX_PARTS, "%s level %d has too many parts" % [id, level])
		var said := Library.height(id, level)
		_check(said >= roof and said > 0.05, "%s should not shrink at level %d" % [id, level])
		_check(top > said * 0.6, "%s level %d is much lower than its stated roof" % [id, level])
		roof = said
		_check(rival.get_child_count() >= model.get_child_count(), "%s has no Union version" % id)
		for state: Dictionary in STATES:
			Library.animate(model, 3.7, state)
			var pose := _pose(model)
			Library.animate(model, 9.1, state)
			Library.animate(model, 3.7, state)
			_check(_pose(model) == pose, "%s level %d moves while the clock stands still" % [id, level])
		model.free()
		twin.free()
		rival.free()


func _squad(id: String) -> void:
	for style in ["vale", "cinder"]:
		var squad := Library.unit(id, 1, style)
		_check(squad.get_child_count() > 0, "No model for " + id)
		for doing in ["stand", "walk", "fire", "mend", "enter"]:
			for alive in [5, 3, 1]:
				Library.animate_unit(squad, {"doing": doing, "alive": alive, "speed": 0.95 if doing == "walk" else 0.0, "walked": 1.4, "aim": 0.5, "shot_age": 0.1, "phase": 0.2}, 2.0, 0.05)
		squad.free()


func _line() -> void:
	for style in ["vale", "cinder"]:
		var hall := Library.structure("factory", 2, style)
		Library.animate(hall, 1.0, {"working": true, "busy": "tank", "progress": 0.4})
		_check(hall.has_node("Workpiece"), "The line shows no vehicle")
		Library.animate(hall, 2.0, {"working": true, "busy": "", "progress": 0.0})
		_check(not hall.has_node("Workpiece"), "A finished vehicle stayed on the line")
		hall.free()


## Is this part shown, and does it stand elsewhere than it did?
func _seen(model: Node3D, pattern: String) -> Array:
	return _meshes(model).filter(func(part): return part.visible and String(part.name).match(pattern)).map(func(part): return String(part.name))


func _moved(before: Array, after: Array) -> Array:
	return range(before.size()).filter(func(i): return before[i][2] and before[i] != after[i]).map(func(i): return before[i][0])


# A player counts the hackers by their desks, and those at work by the rings.
func _hackers() -> void:
	for style in ["vale", "cinder"]:
		for level in [1, 2, 3]:
			var model := Library.structure("bureau", level, style)
			var screens: MeshInstance3D = model.get_node("Screens")
			var desks := {}
			for color: Color in screens.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
				desks[roundi(color.r * 8.0)] = true
			desks.erase(0)
			_check(desks.size() == level + 1, "A level %d Bureau shows %d desks" % [level, desks.size()])
			_check(_seen(model, "Vane*").size() == level, "A level %d Bureau has the wrong number of masts" % level)
			for hackers in 6:
				Library.animate(model, 4.0, {"working": true, "hackers": hackers})
				var lit := mini(hackers, level + 1)
				var feed: Vector3 = screens.get_instance_shader_parameter("feed")
				_check(_seen(model, "Ring*").size() == lit and roundi(feed.y) == lit and feed.z == 1.0,
					"%d hackers show %d rings at level %d" % [hackers, _seen(model, "Ring*").size(), level])
			var before := _pose(model)
			Library.animate(model, 4.5, {"working": true, "hackers": 5})
			var moving := _moved(before, _pose(model))
			_check(moving.has("Ring0") and moving.has("Vane0"), "Nothing climbs the mast")
			for part: MeshInstance3D in _meshes(model):
				if String(part.name).begins_with("Ring"):
					_check(part.position.y > Library.height("bureau", level) * 0.8 and part.position.y < 2.0, "A ring left the mast")
			Library.animate(model, 4.5, {"working": false, "hackers": 2})
			_check(_seen(model, "Ring*").is_empty() and screens.get_instance_shader_parameter("feed").z == 0.0, "A dark Bureau still shines")
			model.free()
	_check(not Library.rests(_kept("bureau"), {"working": true}), "The antennas would never turn")


# Each project has a rig of its own, in the bay that its level opens.
func _projects() -> void:
	const PAIRS := [["mining", "armor"], ["loaders", "ghost"], ["grid", "barrels"]]
	for style in ["vale", "cinder"]:
		for level in [1, 2, 3]:
			var model := Library.structure("lab", level, style)
			_check(_seen(model, "Rig_*").is_empty() and _seen(model, "Gauge").is_empty(), "An idle Lab has a rig out")
			var bays := []
			for tier in 3:
				for project: String in PAIRS[tier]:
					var state := {"working": true, "project": project, "progress": 0.25}
					Library.animate(model, 3.0, state)
					var open: bool = tier < level
					_check(_seen(model, "Rig_*") == (["Rig_" + project] if open else []), "Level %d shows %s for %s" % [level, _seen(model, "Rig_*"), project])
					if not open:
						continue
					_check(not Library.rests(model, state), "%s would stand still" % project)
					var gauge: Node3D = model.get_node("Gauge")
					var early := gauge.scale.x
					if project == PAIRS[tier][0]:
						bays.append(gauge.position.x)
					_check(gauge.position.x == bays[tier], "Both projects of a level belong in one bay")
					# A hologram shimmers in its shader, and turns as well.
					var before := _pose(model)
					var stirred := false
					for later in [3.3, 3.8, 4.4]:
						Library.animate(model, later, state)
						stirred = stirred or _moved(before, _pose(model)).any(func(name): return name.begins_with("Move_"))
					_check(stirred, "The %s rig does not work" % project)
					state.progress = 0.75
					Library.animate(model, 3.0, state)
					_check(gauge.scale.x > early * 2.5, "The board does not follow the progress of " + project)
			for i in range(1, bays.size()):
				_check(bays[i] > bays[i - 1], "Two levels share a bay")
			Library.animate(model, 5.0, {"working": true, "project": ""})
			var still := _pose(model)
			Library.animate(model, 9.0, {"working": true, "project": ""})
			_check(_seen(model, "Rig_*").is_empty() and _pose(model) == still and Library.rests(model, {"project": ""}), "An idle Lab is not at rest")
			model.free()


# Most of a match no project runs. Every open bay still has something to say: what
# was finished there, or a bench that waits. The rest are shuttered.
func _finished() -> void:
	const PAIRS := [["mining", "armor"], ["loaders", "ghost"], ["grid", "barrels"]]
	for style in ["vale", "cinder"]:
		for level in [1, 2, 3]:
			var model := Library.structure("lab", level, style)
			var halls := [[]]
			for tier in level:
				for known: Array in halls.duplicate():
					for id: String in PAIRS[tier]:
						halls.append(known + [id])
			for done: Array in halls:
				var label := "Level %d with %s" % [level, done]
				var state := {"working": true, "project": "", "finished": done}
				Library.animate(model, 2.0, state)
				var bays := []
				for tier in 3:
					var shown := _seen(model, "Idle%d" % tier) + _seen(model, "Rig_" + PAIRS[tier][0]) + _seen(model, "Rig_" + PAIRS[tier][1])
					bays.append(shown.size())
				_check(bays == [1, int(level > 1), int(level > 2)], "%s fills its bays %s" % [label, bays])
				_check(_seen(model, "Rig_*").size() == done.size() and done.all(func(id): return _seen(model, "Rig_" + id).size() == 1), label + " hides what it knows")
				_check(_seen(model, "Gauge").is_empty() and _seen(model, "Halo").is_empty() and _seen(model, "Sparks").is_empty() and _seen(model, "Arc").is_empty()
					and _seen(model, "Move_gh*").is_empty() and _seen(model, "Move_gr*").is_empty(), label + " left a machine on")
				_check(_seen(model, "Done_ghost").size() == int("ghost" in done), label + " lost the cloak")
				var still := _pose(model)
				Library.animate(model, 7.7, state)
				_check(_pose(model) == still and Library.rests(model, state), label + " does not rest")
				# The next project starts beside them, and what stood in its bay makes room.
				for tier in level:
					for id: String in PAIRS[tier]:
						if PAIRS[tier].any(func(other): return other in done):
							continue
						Library.animate(model, 2.0, {"working": true, "project": id, "progress": 0.5, "finished": done})
						_check(_seen(model, "Rig_*").size() == done.size() + 1 and _seen(model, "Idle%d" % tier).is_empty() and _seen(model, "Gauge").size() == 1,
							"%s cannot run %s" % [label, id])
				Library.animate(model, 2.0, state)
				_check(_moved(still, _pose(model)).is_empty(), label + " kept something of the last project")
			# The rules never let one Lab finish both of a pair. If it came to that, the newer shows.
			Library.animate(model, 2.0, {"working": true, "finished": ["mining", "armor"]})
			_check(_seen(model, "Rig_*") == ["Rig_armor"], "Two rigs share a bay")
			model.free()


# One model of a kind, freed with the suite.
func _kept(id: String) -> Node3D:
	var model := Library.structure(id)
	root.add_child(model)
	return model


# A pack's weapon takes a built-in look, on the field and on its card.
func _borrowed() -> void:
	var cards := Portraits.new()
	root.add_child(cards)
	_check(cards.building("harbor.watch") == null and not cards.is_processing(), "A card waited for a model nobody has")
	Library.sprites["harbor.watch"] = "cannon"
	cards.building("harbor.watch")
	cards._process(0.0)
	_check(cards.building("harbor.watch") != null, "A pack's card has no picture")
	for look in ["cannon", "missile"]:
		Library.sprites["harbor.watch"] = look
		Library.tints.clear()
		var plain := Library.structure("harbor.watch")
		Library.tints["harbor.watch"] = Color("79edcf")
		var painted := Library.structure("harbor.watch")
		_check(_meshes(plain)[0].mesh != _meshes(painted)[0].mesh, "A pack's %s ignored its paint" % look)
		plain.free()
		painted.free()
	Library.sprites.clear()
	Library.tints.clear()
	cards.free()


# The lamps of a pad say whether its aircraft can fly, and a tug drives while it cannot.
func _pads() -> void:
	for style in ["vale", "cinder"]:
		for level in [1, 2, 3]:
			var model := Library.structure("airfield", level, style)
			var pads: int = level * 2
			_check(_meshes(model).filter(func(part): return String(part.name).match("Lamps*")).size() == pads, "An Airfield of level %d has %d pads" % [level, pads])
			for i in pads:
				var stands := []
				var armed := []
				for k in pads:
					stands.append("ready")
					armed.append(1.0)
				Library.animate(model, 2.0, {"working": true, "pads": stands, "armed": armed})
				var before := _pose(model)
				stands[i] = "arming"
				armed[i] = 0.5
				Library.animate(model, 2.0, {"working": true, "pads": stands, "armed": armed})
				var moved := _moved(before, _pose(model))
				_check("Lamps%d" % i in moved and "Tug%d" % i in moved, "Nobody can see pad %d being armed" % i)
				_check(moved.size() == 2, "Arming pad %d changed more than that pad: %s" % [i, moved])
			Library.animate(model, 2.0, {"working": true})
			var shut := _pose(model)
			Library.animate(model, 2.0, {"working": true, "door": 1.0})
			_check(_moved(shut, _pose(model)).size() == 2, "The hangar door does not open")
			model.free()


## How high a part points, in radians.
func _rise(model: Node3D, part: String) -> float:
	return asin(clampf((model.get_node(part).transform.basis.x as Vector3).normalized().y, -1.0, 1.0))


# Flak watches the sky, aims where it is told and follows its mount around.
func _barrels() -> void:
	for level in [1, 2, 3]:
		var model := Library.structure("flak", level)
		Library.animate(model, 2.0, {"working": true})
		_check(_rise(model, "Barrel0") > 0.6 and is_equal_approx(_rise(model, "Barrel0"), _rise(model, "Barrel1")), "Idle Flak does not watch the sky")
		Library.animate(model, 2.0, {"working": true, "pitch": 0.3, "shot_age": 0.1})
		_check(absf(_rise(model, "Barrel0") - 0.3) < 0.01, "Flak does not aim at the height it is given")
		var before := _pose(model)
		Library.animate(model, 2.0, {"working": true, "pitch": 0.3, "shot_age": 0.15})
		var moved := _moved(before, _pose(model))
		_check("Belt0" in moved and "Belt1" in moved, "The belts stand still while Flak fires")
		(model.get_node("Turret") as Node3D).rotation.y = 1.0
		Library.animate(model, 2.0, {"working": true, "pitch": 0.0})
		_check(absf(model.get_node("Barrel1").transform.basis.x.signed_angle_to(Vector3.RIGHT, Vector3.DOWN) - 1.0) < 0.06, "The barrels did not turn with the mount")
		model.free()


# A player counts the shots a Skyguard has left by its closed tubes.
func _tubes() -> void:
	for level in [1, 2, 3]:
		var model := Library.structure("skyguard", level)
		var all: int = 2 + level * 2
		_check(not model.has_node("Tube%d" % all) and model.has_node("Tube%d" % (all - 1)), "A Skyguard of level %d has %d tubes" % [level, all])
		Library.animate(model, 2.0, {"working": true})
		var full := _pose(model)
		for left in range(all, -1, -1):
			Library.animate(model, 2.0, {"working": true, "rounds": left})
			var spent := _moved(full, _pose(model)).filter(func(part): return String(part).match("Tube*")).size()
			_check(spent == all - left, "%d of %d shots left, but %d tubes look spent" % [left, all, spent])
		_check("Pod" not in _seen(model, "Pod"), "The fresh pod shows before the old tubes are gone")
		Library.animate(model, 2.0, {"working": true, "rounds": 0, "reload": 0.6})
		_check(_seen(model, "Tube*").is_empty() and _seen(model, "Pod").size() == 1, "No fresh pod comes up")
		# At the very end the pod has to lie exactly where the loaded tubes will stand.
		Library.animate(model, 2.0, {"working": true, "rounds": 0, "reload": 1.0})
		var pod: Transform3D = model.get_node("Pod").transform
		var frame: Transform3D = model.get_node("Frame").transform
		_check(pod.is_equal_approx(frame), "The fresh pod does not reach the frame")
		Library.animate(model, 2.0, {"working": true, "rounds": all})
		_check(_pose(model) == full, "A reloaded Skyguard differs from a fresh one")
		model.free()


# The dish over a Skyguard looks around while there is power.
func _dish() -> void:
	var model := Library.structure("skyguard", 1)
	for on in [true, false]:
		Library.animate(model, 2.0, {"working": on})
		var before := _pose(model)
		Library.animate(model, 2.6, {"working": on})
		_check(("Dish" in _moved(before, _pose(model))) == on, "The dish does not say whether a Skyguard works")
	model.free()


# Missiles lie level and low, and shots leave from the end of every rail.
func _rails() -> void:
	for level in [1, 2, 3]:
		var model := Library.structure("missile", level)
		Library.animate(model, 2.0, {"working": true})
		var turret: MeshInstance3D = model.get_node("Turret")
		_check(Bores.of(turret.mesh).size() == [2, 3, 2][level - 1], "Missiles of level %d have %d rails side by side" % [level, Bores.of(turret.mesh).size()])
		_check(_seen(model, "Round*").size() == level + 1, "Missiles of level %d do not show every round" % level)
		for label: String in _seen(model, "Round*"):
			_check(absf(_rise(model, label)) < 0.05 and model.get_node(label).position.y < 0.5, "Missiles point at the sky")
		model.free()


# Whatever shoots at nothing but aircraft carries their sign, and nothing else does. The
# same goes for guns that only reach ships, and for what shoots down missiles.
func _signs() -> void:
	for id in _files("structures"):
		var sign: StringName = load("res://client/models/structures/%s.gd" % id).get_script_constant_map().get("SIGN", &"")
		var aims: Array = Structures.stats(id, 1).get("aims", [])
		_check((sign == &"aircraft") == (aims == ["air"]), "The %s carries the wrong sign for what it shoots at" % id)
		_check((sign == &"ship") == (aims == ["hull"]), "The %s carries the wrong sign for what it shoots at" % id)
		var rules := Structures.spec(id)
		_check(rules.is_empty() or (sign == &"missile") == rules.jobs.has("intercept"), "The %s carries the wrong sign for what it meets in the air" % id)
	for id in _files("units"):
		var sign: StringName = load("res://client/models/units/%s.gd" % id).get_script_constant_map().get("SIGN", &"")
		_check((sign == &"aircraft") == (Units.stats(id, 1).get("aims", []) == ["air"]), "The %s carries the wrong sign for what it shoots at" % id)


# The Rocket Rack points up and hits nothing but the ground. A tank on a board says so, at
# every level and for both sides, and nothing of the building stands in front of it.
func _rack() -> void:
	_check(Batteries.SIGNS.get("barrage") == &"tank" and Structures.stats("barrage", 1).aims == ["ground"], "The Rocket Rack carries the wrong sign for what it shoots at")
	# The camera looks down at about 46 degrees from the front.
	var eye := (Basis(Vector3.UP, Batteries.FRONT) * Vector3(0, 0, 1) + Vector3.UP * 1.03).normalized()
	for style in ["vale", "cinder"]:
		for level in [1, 2, 3]:
			var model := Library.structure("barrage", level, style)
			var mesh: ArrayMesh = model.get_node("Body").mesh
			var faces := mesh.generate_triangle_mesh()
			var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			var box := AABB()
			var chalk := 0
			var hidden := 0
			for i in points.size():
				if absf(colors[i].h - Emblem.CHALK.h) + absf(colors[i].s - Emblem.CHALK.s) + absf(colors[i].v - Emblem.CHALK.v) > 0.03:
					continue
				box = AABB(points[i], Vector3.ZERO) if chalk == 0 else box.expand(points[i])
				chalk += 1
				hidden += int(not faces.intersect_ray(points[i] + eye * 0.01, eye).is_empty())
			_check(chalk >= 16 and hidden == 0, "%d of %d corners of the sign on a Rocket Rack of level %d are hidden" % [hidden, chalk, level])
			_check(box.size.length() > 0.28 and box.size.length() < 0.50 and box.get_center().normalized().dot(eye) > 0.6, "The sign on a Rocket Rack of level %d is too small or looks away: %s" % [level, box])
			model.free()


# Anyone can read a Silo's clock by its lamps, and no lamp hides behind something tall.
func _hours() -> void:
	for level in [1, 2, 3]:
		var model := Library.structure("silo", level)
		for lit in 13:
			# A moment at which the lamp in turn is dark.
			Library.animate(model, 0.9, {"working": true, "progress": lit / 12.0})
			var bright := range(12).filter(func(i: int) -> bool: return (model.get_node("Hour%d" % i).transform.basis.y as Vector3).y > 0.0)
			_check(bright == range(lit), "%d twelfths of the clock light the lamps %s" % [lit, bright])
		Library.animate(model, 0.1, {"working": true, "progress": 0.5})
		_check((model.get_node("Hour6").transform.basis.y as Vector3).y > 0.0, "The hour in turn does not blink")
		# The camera looks down at about 46 degrees from the front.
		var eye := (Basis(Vector3.UP, Silo.NOON) * Vector3(0, 0, 1) + Vector3.UP * 1.03).normalized()
		var faces := (model.get_node("Body") as MeshInstance3D).mesh.generate_triangle_mesh()
		for i in 12:
			_check(faces.intersect_ray(Silo.hour(i) + Vector3.UP * 0.03, eye).is_empty(), "Lamp %d of a Silo of level %d stands behind something" % [i, level])
		model.free()


# The missile stays out of sight until the doors open, comes up between them without
# touching and ends where the battlefield takes over.
func _launch() -> void:
	for level in [1, 3]:
		var model := Library.structure("silo", level)
		var missile: MeshInstance3D = model.get_node("Missile")
		Library.animate(model, 1.0, {"working": true, "progress": 0.9})
		_check(not missile.visible, "The missile shows under shut doors")
		Library.animate(model, 1.0, {"working": true, "progress": 0.97, "doors": 0.02, "rise": 0.0})
		_check(missile.position.y + Rocketry.TALL < Silo.STAND.y, "The missile sticks through the doors")
		Library.animate(model, 1.0, {"working": true, "progress": 1.0, "doors": 1.0, "rise": 1.0})
		_check(missile.visible and missile.position.is_equal_approx(Silo.STAND), "The missile stands at %s" % missile.position)
		var wide := missile.mesh.get_aabb().end.x
		for i in 2:
			var door: MeshInstance3D = model.get_node("Door%d" % i)
			var box := door.transform * door.mesh.get_aabb()
			_check(minf(absf(box.position.x), absf(box.end.x)) > wide, "Door %d stands in the way" % i)
		if level == 3:
			var arm: MeshInstance3D = model.get_node("Arm")
			for point in arm.mesh.get_faces():
				var at := arm.transform * point
				if Vector2(at.x, at.z).length() < wide + 0.02:
					_check(false, "The arm hangs over the missile")
					break
		Library.animate(model, 1.0, {"working": true, "progress": 0.0, "doors": 1.0, "rise": 1.0, "empty": true})
		_check(not missile.visible, "A fired missile still stands on its Silo")
		model.free()


# The rings of a Reactor climb with the demand, one more of them on each level. When the
# demand changes they go on from where they are, and without power they stand.
func _climb() -> void:
	for level in [1, 2, 3]:
		var model := Library.structure("reactor", level)
		_check(model.has_node("Ring%d" % level) and not model.has_node("Ring%d" % (level + 1)), "A Reactor of level %d has another number of rings" % level)
		var went := func(load: float, from: float) -> float:
			Library.animate(model, from, {"working": true, "load": load})
			# One that goes out at the top starts again below, so look for one on its way.
			var before := range(level + 1).map(func(i: int) -> float: return model.get_node("Ring%d" % i).position.y)
			Library.animate(model, from + 0.05, {"working": true, "load": load})
			var best := 0.0
			for i in level + 1:
				best = maxf(best, model.get_node("Ring%d" % i).position.y - before[i])
			return best
		var idle: float = went.call(0.0, 5.0)
		var full: float = went.call(1.0, 5.05)
		_check(idle > 0.0 and full > idle * 5.0, "The rings climb %.4f idle and %.4f at full load" % [idle, full])
		for i in 20:
			Library.animate(model, 6.0 + i * 0.37, {"working": true, "load": 0.2})
			var before := _pose(model).filter(func(part: Array) -> bool: return String(part[0]).begins_with("Ring"))
			Library.animate(model, 6.0 + i * 0.37, {"working": true, "load": 0.9})
			var after := _pose(model).filter(func(part: Array) -> bool: return String(part[0]).begins_with("Ring"))
			for k in before.size():
				_check((before[k][1] as Transform3D).origin.distance_to((after[k][1] as Transform3D).origin) < 0.001, "A ring jumps when the demand changes")
		Library.animate(model, 20.0, {"working": false, "load": 0.9})
		var still := _pose(model)
		Library.animate(model, 21.0, {"working": false, "load": 0.9})
		_check(_pose(model) == still, "A Reactor without power still turns")
		model.free()


# The arms of a Projector charge one after the other, and open while it holds a shield.
func _charge() -> void:
	for level in [1, 2, 3]:
		var model := Library.structure("bastion", level)
		for share in 16:
			Library.animate(model, 0.5, {"working": true, "ready": share / 15.0})
			var lit := _seen(model, "Cell*")
			_check(lit.size() == share and lit == range(share).map(func(i: int) -> String: return "Cell%d" % i), "At %d of 15 a Projector lights %s" % [share, lit])
		_check(not model.get_node("Beam").visible, "An idle Projector shows its beam")
		var shut: float = model.get_node("Arm0").transform.basis.y.y
		Library.animate(model, 0.5, {"working": true, "busy": true, "ready": 0.0})
		_check(model.get_node("Beam").visible and model.get_node("Arm0").transform.basis.y.y < shut - 0.02, "Nobody can see that the shield stands")
		Library.animate(model, 0.5, {"working": false, "ready": 1.0})
		_check(_seen(model, "Cell*").is_empty() and not model.get_node("Eye").visible, "A Projector without power still glows")
		model.free()
