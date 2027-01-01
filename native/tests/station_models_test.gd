extends SceneTree
## What a player reads on a Satellite Station and on an Interceptor Battery: how far the
## next scan is, when one is running, how many rounds are left and when the next one comes.
const Interceptor = preload("res://client/models/structures/interceptor.gd")
const Library = preload("res://client/models/library.gd")
const Rocketry = preload("res://client/models/rocketry.gd")
const Satellite = preload("res://client/models/structures/satellite.gd")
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
	for style in ["vale", "cinder"]:
		for level in [1, 2, 3]:
			_lamps(level, style)
			_bowls(level, style)
			_dark(level, style)
			_ruin(level, style)
			_rounds(level, style)
			_shots(level, style)
			_plot("satellite", 0.90, level, style)
			_plot("interceptor", 0.68, level, style)
	print("Station models: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


# Satellite Station ------------------------------------------------------------------------

func _ways(model: Node3D) -> Array:
	return range(3).map(func(i: int) -> Vector3: return model.get_node("Dish%d" % i).transform.basis.y)


## The widest angle between two bowls.
func _spread(model: Node3D) -> float:
	var ways := _ways(model)
	return maxf(ways[0].angle_to(ways[1]), maxf(ways[1].angle_to(ways[2]), ways[2].angle_to(ways[0])))


func _lit(model: Node3D) -> int:
	return range(Satellite.LAMPS).filter(func(i: int) -> bool: return model.get_node("Lamp%d" % i).visible).size()


func _lamps(level: int, style: String) -> void:
	var model := Library.structure("satellite", level, style)
	for row: Array in [[0.0, 0], [0.09, 0], [0.1, 1], [0.55, 5], [0.99, 9], [1.0, 10]]:
		Library.animate(model, 3.0, {"working": true, "ready": row[0]})
		_check(_lit(model) == row[1], "%d lamps are lit at %.2f" % [_lit(model), row[0]])
	Library.animate(model, 3.0, {"working": true, "ready": 0.2, "busy": true})
	_check(_lit(model) == Satellite.LAMPS, "The ring goes out during a scan")
	model.free()


func _bowls(level: int, style: String) -> void:
	var model := Library.structure("satellite", level, style)
	Library.animate(model, 5.0, {"working": true, "ready": 1.0})
	_check(_spread(model) < 0.01, "One that is first seen ready still has to turn")
	model.free()
	model = Library.structure("satellite", level, style)
	Library.animate(model, 5.0, {"working": true, "ready": 0.2})
	_check(_spread(model) > 0.9, "The bowls look the same way long before a scan")
	# Through a wait, a pause, a scan and the next wait, without a jump.
	var clock := 5.0
	var before := _ways(model)
	var seats := range(3).map(func(i: int) -> Vector3: return model.get_node("Dish%d" % i).position)
	var far := 0.0
	var together := INF
	var wide := 0.0
	var turned := 0.0
	for i in 60 * 30:
		clock += TICK
		var age := clock - 5.0
		var state := {"working": true, "ready": clampf(0.2 + age * 0.1, 0.0, 1.0) if age < 14.0 else clampf((age - 14.0) * 0.03, 0.0, 1.0), "busy": age >= 14.0 and age < 22.0}
		Library.animate(model, clock, state)
		var now := _ways(model)
		for k in 3:
			far = maxf(far, maxf(now[k].angle_to(before[k]), model.get_node("Dish%d" % k).position.distance_to(seats[k])))
			seats[k] = model.get_node("Dish%d" % k).position
		if age > 10.0 and age < 21.9:
			wide = maxf(wide, _spread(model))
		if state.busy:
			turned += now[0].angle_to(before[0])
		if state.ready >= 1.0 and _spread(model) < 0.02:
			together = minf(together, age)
		before = now
	_check(far < 0.06, "A bowl jumps by %.2f" % far)
	_check(together < 10.5, "The bowls aren't together when a scan can begin, but %.1f s later" % (together - 8.0))
	_check(wide < 0.02, "They part by %.2f before the scan is over" % wide)
	_check(turned > 2.0, "They only turn by %.2f during a scan" % turned)
	_check(_spread(model) > 0.9, "They stay together after a scan")
	model.free()


func _dark(level: int, style: String) -> void:
	var model := Library.structure("satellite", level, style)
	Library.animate(model, 5.0, {"working": true, "ready": 0.5})
	var ways := _ways(model)
	for time in [5.1, 8.0, 60.0]:
		Library.animate(model, time, {"working": false, "ready": 0.5})
		_check(_ways(model) == ways, "The bowls of a dark station turn")
	_check(Library.rests(model, {"working": false}) and not Library.rests(model, {"working": true}), "A dark station asks for attention, or a working one stands still")
	model.free()


## The tower comes down, and no bowl may hang in the air above the ruin.
func _ruin(level: int, style: String) -> void:
	var model := Library.structure("satellite", level, style)
	Library.animate(model, 5.0, {"working": true, "ready": 0.5})
	var before := _ways(model)
	Satellite.fall(model, 0.0)
	_check(range(3).all(func(i: int) -> bool: return _ways(model)[i].angle_to(before[i]) < 0.002), "The bowls jump when the tower begins to fall")
	Satellite.fall(model, 1.0)
	for label in ["Dish0", "Dish1", "Dish2", "Crown"]:
		_check(model.get_node(label).position.y < 0.40, "%s hangs in the air" % label)
	model.free()


# Interceptor Battery ----------------------------------------------------------------------

func _tip(model: Node3D, index: int) -> Vector3:
	var tube: MeshInstance3D = model.get_node("Tube%d" % index)
	var mouth: Vector3 = tube.transform * Vector3(Interceptor.LONG, 0, 0)
	var foot: Vector3 = tube.transform * Vector3.ZERO
	return mouth if mouth.y > foot.y else foot


## The yellow nose is at the far end, and a spent tube is turned around.
func _loaded(model: Node3D, index: int) -> bool:
	return model.get_node("Tube%d" % index).transform.basis.x.y > 0.0


func _rounds(level: int, style: String) -> void:
	var model := Library.structure("interceptor", level, style)
	var tubes: int = Interceptor.COUNT[level - 1]
	_check(model.has_node("Tube%d" % (tubes - 1)) and not model.has_node("Tube%d" % tubes), "Level %d has the wrong number of tubes" % level)
	for rounds in tubes + 1:
		Library.animate(model, 2.0, {"working": true, "rounds": rounds})
		for i in tubes:
			var up := _tip(model, i).y > 0.70
			_check(up == (i < rounds) and _loaded(model, i) == (i < rounds), "Tube %d shows the wrong thing with %d rounds left" % [i, rounds])
			_check(_tip(model, i).y > Interceptor.MOUNT + Interceptor.RIM, "A spent tube disappears")
	# The next round comes up bit by bit, and only that one.
	var before := 0.0
	for k in range(1, 11):
		Library.animate(model, 2.0, {"working": true, "rounds": 1, "reload": k / 10.0})
		var high := _tip(model, 1).y
		_check(high > before and _loaded(model, 1), "The next round doesn't rise")
		_check(tubes < 3 or _tip(model, 2).y < 0.40, "Two rounds come up at once")
		before = high
	_check(before > 0.70, "A new round stops halfway")
	_check(Library.rests(model, {"rounds": 2}) and not Library.rests(model, {"rounds": 2, "reload": 0.3}) and not Library.rests(model, {"shot_age": 0.5}), "It rests at the wrong moment")
	model.free()


func _shots(level: int, style: String) -> void:
	var tubes: int = Interceptor.COUNT[level - 1]
	# One round for a bomb, three for a strategic missile.
	for spent in [1, 3]:
		var model := Library.structure("interceptor", level, style)
		Library.animate(model, 1.0, {"working": true, "rounds": tubes})
		var tips := range(tubes).map(func(i: int) -> Vector3: return _tip(model, i))
		var far := 0.0
		var leaned := 0.0
		for k in 200:
			var age := k * TICK
			Library.animate(model, 1.0 + age, {"working": true, "rounds": tubes - spent, "shot_age": age})
			for i in tubes:
				far = maxf(far, _tip(model, i).distance_to(tips[i]))
				tips[i] = _tip(model, i)
			leaned = maxf(leaned, (model.get_node("Tube0").transform.basis.x.abs() as Vector3).angle_to(Vector3.UP))
			if k == 6:
				for i in range(tubes - spent, tubes):
					_check(_tip(model, i).y > 0.60, "A tube is gone before its dart has left")
		_check(far < 0.12, "A tube jumps by %.2f after %d shots" % [far, spent])
		_check(leaned > 0.35, "The tubes don't lean toward what they shoot at")
		for i in tubes:
			_check((_tip(model, i).y > 0.70) == (i < tubes - spent), "Tube %d is wrong after %d shots" % [i, spent])
		model.free()
	# A dart leaves from the mouth one sees, however the battery looks.
	var model := Library.structure("interceptor", level, style)
	model.get_node("Turret").rotation.y = 0.9
	Library.animate(model, 1.0, {"working": true, "pitch": 1.2})
	for i in tubes:
		var mouth: Transform3D = model.get_node("Turret").transform * Interceptor.mouth(i, tubes, 1.2)
		_check(mouth.origin.distance_to(_tip(model, i)) < 0.002 and mouth.basis.x.angle_to(model.get_node("Tube%d" % i).transform.basis.x) < 0.001, "A dart leaves beside its tube")
	var room := Interceptor.SLIM * 2.0
	var dart := Rocketry.dart(Color.BLUE).get_aabb()
	_check(dart.size.z < Interceptor.LONG and Rocketry.SLIM * 2.0 < room, "A dart is too large for its tube")
	model.free()


# Both --------------------------------------------------------------------------------------

## Nothing sticks out of the plot, whatever moves.
func _plot(kind: String, radius: float, level: int, style: String) -> void:
	var model := Library.structure(kind, level, style)
	var far := 0.0
	for time in [0.0, 3.0, 9.0, 14.0]:
		Library.animate(model, time, {"working": true, "ready": 0.4, "shot_age": 0.6})
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if part.name in ["Whole", "Flag", "Mast"] or not part.visible:
				continue
			for point: Vector3 in part.mesh.get_faces():
				var at: Vector3 = part.transform * point
				far = maxf(far, Vector2(at.x, at.z).length())
	_check(far <= radius, "A %s of level %d reaches %.2f m out of its middle" % [kind, level, far])
	model.free()
