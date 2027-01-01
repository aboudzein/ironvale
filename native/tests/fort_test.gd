extends SceneTree
## What the fort and its soldiers must show, whatever their meshes look like.
const Library = preload("res://client/models/library.gd")
const Bunker = preload("res://client/models/structures/bunker.gd")
const Wall = preload("res://client/models/structures/wall.gd")
var _passed := 0
var _failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	for level in [1, 2, 3]:
		_bunker(level)
		_walls(level)
		_gate(level)
	for kind in ["rifle", "rocket", "engineer"]:
		for style in ["vale", "cinder"]:
			_losses(kind, style)
			_loading(kind, style)
	print("Fort and soldiers: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


## How far a shutter has dropped from its closed pose, in radians.
func _opened(model: Node3D, closed: Node3D, label: String) -> float:
	return model.get_node(label).basis.get_rotation_quaternion().angle_to(closed.get_node(label).basis.get_rotation_quaternion())


func _bunker(level: int) -> void:
	var model := Library.structure("bunker", level)
	var closed := Library.structure("bunker", level)
	for turn in 8:
		# Face zero looks along +Z, which is where a +X bore points after -90 degrees.
		var aim := turn * TAU / 8 - PI / 2
		Library.animate(model, 1.0, {"garrison": 1, "shot_age": 0.1, "aim": aim})
		_check(_opened(model, closed, "Shutter0%d" % turn) > 1.0, "The shutter facing the target stayed shut")
		for away in [3, 4, 5]:
			_check(_opened(model, closed, "Shutter0%d" % ((turn + away) % 8)) < 0.01, "A shutter opened on the far side")
		Library.animate(model, 1.0, {"garrison": 0, "shot_age": 0.1, "aim": aim})
		_check(_opened(model, closed, "Shutter0%d" % turn) < 0.01, "An empty bunker opened its shutters")
	Library.animate(model, 1.0, {"garrison": 1, "shot_age": 5.0, "aim": -PI / 2})
	_check(_opened(model, closed, "Shutter00") < 0.01, "Shutters never closed after the fight")
	for squads in level + 2:
		Library.animate(model, 1.0, {"garrison": squads})
		var lit := model.get_children().filter(func(part): return part.name.begins_with("Lamp") and part.visible).size()
		_check(lit == squads, "%d lamps burn for %d squads" % [lit, squads])
	model.free()
	closed.free()


## The outer end of a half-wall, in its section's frame.
func _tip(half: Node3D) -> Vector2:
	var at := half.transform * Vector3(Wall.HALF, 0, 0)
	return Vector2(at.x, at.z)


func _shown(model: Node3D) -> Array:
	return model.get_children().filter(func(part): return part.visible)


func _walls(level: int) -> void:
	var model := Library.structure("wall", level)
	for angle in 12:
		var way := Vector2.from_angle(angle * 0.55) * Wall.PITCH
		Library.animate(model, 0.0, {"links": [way, -way]})
		_check(_shown(model).size() == 1 and _tip(_shown(model)[0]).distance_to(way * 0.5) < 0.001, "A straight section should be one piece")
		# Stretch to just below the 112-unit infantry clearance.
		var bend := way.rotated(1.1).normalized() * 1.119
		Library.animate(model, 0.0, {"links": [way, bend, -way]})
		_check(_shown(model).size() == 4, "A joint needs its post and three halves")
		for i in 3:
			_check(_tip(model.get_node("Arm%d" % i)).distance_to([way, bend, -way][i] * 0.5) < 0.001, "A half-wall misses the midpoint")
	Library.animate(model, 0.0, {"links": []})
	_check(_shown(model).size() == 1 and model.get_node("Post").visible, "A lone section is a post")
	model.free()


func _gate(level: int) -> void:
	var model := Library.structure("gate", level)
	var gap := func() -> float:
		var inner := INF
		for part: MeshInstance3D in model.get_children():
			if part.name.begins_with("Inner") or part.name.begins_with("Outer"):
				var box := part.transform * part.mesh.get_aabb()
				inner = minf(inner, minf(absf(box.position.x), absf(box.end.x)) if box.position.x * box.end.x > 0.0 else 0.0)
				_check(maxf(absf(box.position.x), absf(box.end.x)) < 1.56 * 0.5 + 0.04, "A leaf slid into the next section")
		return inner * 2.0
	Library.animate(model, 0.0, {"open": 0.0})
	_check(gap.call() < 0.02 and not model.get_node("BeaconL").visible, "A closed gate has a gap or a lamp on")
	Library.animate(model, 0.3, {"open": 0.5})
	var turn: float = model.get_node("BeaconL").rotation.y
	_check(model.get_node("BeaconL").visible and gap.call() > 0.3, "The gate moves without a warning")
	Library.animate(model, 0.5, {"open": 0.5})
	_check(model.get_node("BeaconL").rotation.y != turn, "The warning lamp doesn't turn")
	Library.animate(model, 0.0, {"open": 1.0})
	_check(gap.call() > 0.85 and not model.get_node("BeaconL").visible, "An open gate is too narrow for a vehicle")
	# The wall beside it may leave at any angle from the gate's last slot.
	var slot := Vector2(Wall.PITCH, 0)
	for angle in [-1.5, 0.0, 0.8]:
		var beside := slot + Vector2.from_angle(angle) * 1.119
		Library.animate(model, 0.0, {"links": [beside]})
		_check(_tip(model.get_node("Arm0")).distance_to((slot + beside) * 0.5) < 0.01, "The gate doesn't meet its wall")
	model.free()


func _figures(squad: Node3D) -> MultiMesh:
	return squad.get_node("Figures").multimesh


## Where a figure is on the ground, and how solid it still looks.
func _place(squad: Node3D, i: int) -> Vector3:
	return (squad.transform * squad.get_node("Figures").transform * squad.get_meta("crew").place(i)).origin


func _solid(squad: Node3D) -> int:
	var count := 0
	for i in 5:
		count += int(squad.get_meta("crew").shown(i) > 0.99)
	return count


func _losses(kind: String, style: String) -> void:
	var squad := Library.unit(kind, 1, style)
	_check(_figures(squad).mesh.get_surface_count() <= 2 and squad.get_child_count() == 1, "%s needs more than two draw calls" % kind)
	var state := {"doing": "walk", "speed": 0.95, "walked": 0.0, "alive": 5, "phase": 1.3}
	Library.animate_unit(squad, state, 0.0, 0.1)
	_check(_solid(squad) == 5, "A full squad shows five")
	for i in 5:
		_check(_place(squad, i).length() < 0.26, "A figure strays from its squad")
	state.alive = 3
	Library.animate_unit(squad, state, 0.1, 0.1)
	var spot := _place(squad, 4)
	for step in range(2, 20):
		squad.position.x += 0.095
		squad.rotation.y = step * 0.1
		Library.animate_unit(squad, state, step * 0.1, 0.1)
	_check(_place(squad, 4).distance_to(spot) < 0.001, "The fallen were dragged along")
	_check(squad.get_meta("crew").shown(4) > 0.5, "The fallen vanished at once")
	for step in range(20, 35):
		Library.animate_unit(squad, state, step * 0.1, 0.1)
	_check(squad.get_meta("crew").shown(4) < 0.01 and _solid(squad) == 3, "The fallen never faded")
	state.alive = 5
	for step in 10:
		Library.animate_unit(squad, state, 4.0 + step * 0.1, 0.1)
	_check(_solid(squad) == 5 and _place(squad, 4).distance_to(squad.position) < 0.26, "Replacements never joined the squad")
	state.alive = 0
	for step in 40:
		Library.animate_unit(squad, state, 6.0 + step * 0.1, 0.1)
	for i in _figures(squad).instance_count:
		_check(squad.get_meta("crew").shown(i) < 0.01, "Something of a dead squad remains")
	squad.free()


func _loading(kind: String, style: String) -> void:
	var squad := Library.unit(kind, 1, style)
	Library.animate_unit(squad, {"alive": 3, "phase": 0.4}, 10.0, 0.016)
	_check(_solid(squad) == 3, "A loaded squad of three shows %d" % _solid(squad))
	for i in [3, 4]:
		_check(squad.get_meta("crew").shown(i) < 0.01, "Somebody falls as the game loads")
	squad.free()
