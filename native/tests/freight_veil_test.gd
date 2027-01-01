extends SceneTree
## What the Veil Tower, the Freight Terminal, its truck and the Field Operator must
## show, whatever their meshes look like.
const Forge = preload("res://client/models/forge.gd")
const Freight = preload("res://client/models/structures/freight.gd")
const Freighter = preload("res://client/models/freighter.gd")
const Harvester = preload("res://client/models/harvester.gd")
const Library = preload("res://client/models/library.gd")
const Camera = preload("res://client/input/camera.gd")
const Coat = preload("res://client/models/coat.gd")
const Wear = preload("res://client/world/wear/wear.gd")
const Power = preload("res://client/world/wear/power.gd")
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
	var reach := 0.0
	var count := 0
	for level in [1, 2, 3]:
		var opened := _veil(level)
		_check(opened.x > reach + 0.02 and opened.y > count, "Level %d of the Veil Tower is not wider, with more panels" % level)
		reach = opened.x
		count = int(opened.y)
		_terminal(level)
		_wreckage(level)
		_parking(level)
		_owner(level)
	for style in ["vale", "cinder"]:
		_truck(style)
		_operator(style)
	print("Freight and veil: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _pose(model: Node3D) -> Array:
	return model.get_children().map(func(part): return [part.name, part.transform, part.visible])


# Veil Tower -------------------------------------------------------------------

## Share of a mesh's surface in its owner's hue.
func _worn(mesh: ArrayMesh, hue: float) -> float:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var all := 0.0
	var own := 0.0
	for i in range(0, corners.size(), 3):
		var area := (points[corners[i + 1]] - points[corners[i]]).cross(points[corners[i + 2]] - points[corners[i]]).length()
		var color := colors[corners[i]]
		all += area
		if color.s > 0.45 and absf(wrapf(color.h - hue, -0.5, 0.5)) < 0.05 and color.a > 0.9:
			own += area
	return own / all


# Nobody knew whose it was. Dark and folded, the base and the panels have to say it.
func _owner(level: int) -> void:
	for side: Array in [["vale", Forge.BLUE], ["cinder", Forge.CRIMSON]]:
		var model := Library.structure("veil", level, side[0])
		var base := _worn(model.get_node("Body").mesh, side[1].h)
		var panel := _worn(model.get_node("Panel0").mesh, side[1].h)
		_check(base > 0.08 and panel > 0.20, "Level %d of the %s Veil Tower wears %.2f and %.2f of its owner's colour" % [level, side[0], base, panel])
		model.free()


func _panels(model: Node3D) -> Array:
	return model.get_children().filter(func(part): return part.name.begins_with("Panel") or part.name.begins_with("Bud"))


## How far the tips of the panels stand from the mast. The first number is the
## shortest and the second the longest.
func _spread(model: Node3D) -> Vector2:
	var near := INF
	var far := 0.0
	for panel: MeshInstance3D in _panels(model):
		var tip: Vector3 = panel.transform * Vector3(0, panel.mesh.get_aabb().end.y, 0)
		near = minf(near, Vector2(tip.x, tip.z).length())
		far = maxf(far, Vector2(tip.x, tip.z).length())
	return Vector2(near, far)


func _veil(level: int) -> Vector2:
	var model := Library.structure("veil", level)
	_check(_spread(model).y < 0.10, "The veil is open on a card or a building site")
	Library.animate(model, 50.0, {"working": false})
	_check(_spread(model).y < 0.10 and not model.get_node("Glow").visible, "The veil is open or lit without power")
	var still := _pose(model)
	Library.animate(model, 58.0, {"working": false})
	_check(_pose(model) == still and Library.rests(model, {"working": false}), "A dark tower moves")
	model.free()

	# One that is first seen at work is open already, like every one in a saved game.
	model = Library.structure("veil", level)
	Library.animate(model, 50.0, {"working": true})
	var open := _spread(model)
	_check(open.x > 0.20 and open.y > 0.40 and model.get_node("Glow").visible, "A working tower is folded")
	var before := _pose(model)
	Library.animate(model, 51.0, {"working": true})
	var moved := 0
	for i in before.size():
		moved += int(_pose(model)[i] != before[i])
	_check(moved == 1, "%d parts of an open tower move" % moved)
	model.free()

	_cut(level, true)
	_cut(level, false)
	return Vector2(open.y, before.size())


## The clock of a building coasts to a stop after a cut, and nobody poses it any
## more once it has. It has to be folded by then, seen or unseen.
func _cut(level: int, watched: bool) -> void:
	var model := Library.structure("veil", level)
	var power := Power.new()
	power.begin(true, 10.0)
	var clock := 10.0
	var wide := 0.0
	while clock < 14.0:
		clock += TICK
		var on := clock < 11.0
		power.present(on, clock)
		if on or watched:
			Library.animate(model, power.time, {"working": on})
			if not on and clock < 11.3:
				wide = maxf(wide, _spread(model).y)
		if power.settled(clock):
			break
	_check(not watched or wide > 0.15, "The panels snap shut instead of folding")
	Library.animate(model, power.time, {"working": false})
	_check(_spread(model).y < 0.10, "Level %d stays open in the dark, %s" % [level, "watched" if watched else "unwatched"])
	# They take their time to open again.
	var start := clock
	while clock < start + 5.0:
		clock += TICK
		power.present(true, clock)
		Library.animate(model, power.time, {"working": true})
		if absf(clock - start - 1.0) < TICK * 0.6:
			_check(_spread(model).x < 0.20, "The panels jump open")
	_check(_spread(model).x > 0.20, "The panels never open again")
	model.free()


## The panels come down with the tower and end up lying across what is left of it.
func _wreckage(level: int) -> void:
	var wear := Wear.new()
	root.add_child(wear)
	var model := Library.structure("veil", level)
	Library.animate(model, 50.0, {"working": true})
	var at := Vector2(4000, 4000)
	model.position = Camera.ground(at)
	wear.add_child(model)
	var panels := _panels(model)
	var high: float = panels.map(func(panel: Node3D) -> float: return panel.position.y).max()
	var ruin := {"id": 7, "kind": "veil", "level": level, "radius": 60.0, "style": "vale", "pos": at, "angle": 0.0, "work": 1.0, "at": 60.0, "owner": "player"}
	wear.ruin(ruin, 60.1, model)
	var loose := Coat.loose(model)
	_check(panels.all(func(panel: Node3D) -> bool: return panel.visible and not Coat.is_loose(panel, loose)), "The panels vanish at the first blast")
	for step in 30:
		wear.ruin(ruin, 60.1 + step * 0.1)
	var resting := 0
	for panel: MeshInstance3D in panels:
		var hinge: Vector3 = (model.transform * panel.transform).origin - Camera.ground(at)
		var tip: Vector3 = model.transform * panel.transform * Vector3(0, panel.mesh.get_aabb().end.y, 0) - Camera.ground(at)
		resting += int(hinge.y < 0.5 and tip.y < hinge.y and tip.y > -0.05 and Vector2(tip.x, tip.z).length() < 1.0)
	_check(high > 0.5 and resting == panels.size(), "%d of %d panels lie on the ruin" % [resting, panels.size()])
	wear.free()


# Freight Terminal --------------------------------------------------------------

func _terminal(level: int) -> void:
	var model := Library.structure("freight", level)
	var signs := {"hold": "Hold", "sell": "Sell", "buy": "Buy", "auto": "Hold"}
	for trade: String in signs:
		for on: bool in [true, false]:
			Library.animate(model, 3.0, {"working": on, "trade": trade})
			var lit: Array = ["Hold", "Sell", "Buy"].filter(func(label: String) -> bool: return model.get_node(label).visible)
			_check(lit == ([signs[trade]] if on else []), "The board shows %s for %s" % [lit, trade])
	Library.animate(model, 3.0, {"working": true})
	_check(model.get_node("Hold").visible, "The board is blank before anyone has chosen")
	_check(Freight.DOCKS[level - 1].size() == (1 if level == 1 else 2) and model.has_node("Fork1") == (level > 1), "A second dock and forklift come with level two")
	_check(Library.rests(model, {"working": false}), "A dark yard asks for attention")

	# Forklifts keep to their round, at a walking pace and without a jump.
	for i in mini(level, 2):
		var fork: Node3D = model.get_node("Fork%d" % i)
		var cargo: Node3D = model.get_node("Load%d" % i)
		var last := Vector3.INF
		var calm := true
		var inside := true
		var right := true
		var trips := 0
		for step in 600:
			Library.animate(model, step * 0.05, {"working": true})
			var at := fork.position
			if last.is_finite():
				var way := at - last
				calm = calm and way.length() < 0.03
				right = right and way.normalized().dot(fork.basis.x) > 0.9
				if absf(way.x) > 0.012:
					# Full toward the warehouse, empty on the way back.
					right = right and cargo.visible == (way.x > 0.0)
					trips += int(way.x > 0.0)
			inside = inside and absf(at.x) < 0.80 and absf(at.z) < 0.72
			last = at
		_check(calm and inside, "A forklift jumps or leaves the yard")
		_check(right and trips > 20, "A forklift drives sideways, or with the wrong load")
	if level > 1:
		var nearest := INF
		for step in 400:
			Library.animate(model, step * 0.05, {"working": true})
			nearest = minf(nearest, model.get_node("Fork0").position.distance_to(model.get_node("Fork1").position))
		_check(nearest > 0.15, "The forklifts run into each other")
	model.free()


## Without power the forklifts leave the lane, or wait under a roof.
func _parking(level: int) -> void:
	for watched: bool in [true, false]:
		for cut in 12:
			var model := Library.structure("freight", level)
			var power := Power.new()
			power.begin(true, 10.0)
			var clock := 10.0
			var off := 10.5 + cut * 0.61
			var calm := true
			var last := Vector3.INF
			while clock < off + 3.0 and not power.settled(clock):
				clock += TICK
				var on := clock < off
				power.present(on, clock)
				if on or watched:
					Library.animate(model, power.time, {"working": on})
					var at: Vector3 = model.get_node("Fork0").position
					calm = calm and (not last.is_finite() or at.distance_to(last) < 0.012)
					last = at
			Library.animate(model, power.time, {"working": false})
			_check(calm, "A forklift leaps to its parking place")
			for i in mini(level, 2):
				var at: Vector3 = model.get_node("Fork%d" % i).position
				var beside := absf(at.z - Freight.LANE) > Freight.TURN + Freight.SHOULDER * 0.95
				_check(beside or at.x < -0.45 or at.x > 0.01, "A forklift stands in the lane at %.2f, %s" % [at.x, "watched" if watched else "unwatched"])
				_check(absf(absf(wrapf(model.get_node("Fork%d" % i).rotation.y, -PI, PI)) - PI * 0.5) > 1.5 or not beside, "A forklift is parked askew")
			model.free()


# Freight truck -----------------------------------------------------------------

func _truck(style: String) -> void:
	var team: Color = Forge.CRIMSON if style == "cinder" else Forge.BLUE
	var truck := Freighter.create(team, style)
	var twin := Freighter.create(team, style)
	var other := Freighter.create(Forge.BLUE if style == "cinder" else Forge.CRIMSON, "vale" if style == "cinder" else "cinder")
	var boxes := func() -> int: return int(Freighter.shows(truck, "Box0")) + int(Freighter.shows(truck, "Box1"))
	_check(boxes.call() == 0, "A new truck is loaded")
	for row: Array in [[0.0, 0], [0.1, 1], [0.5, 1], [0.6, 2], [1.0, 2], [0.0, 0]]:
		Freighter.load(truck, row[0])
		_check(boxes.call() == row[1], "%d containers for a load of %.1f" % [boxes.call(), row[0]])
	Freighter.load(truck, 0.0, "credits")
	_check(Freighter.shows(truck, "Credits") and not Freighter.shows(truck, "Alloy") and boxes.call() == 0, "An empty truck hides what it earned")
	Freighter.load(truck, 1.0, "alloy")
	_check(Freighter.shows(truck, "Alloy") and not Freighter.shows(truck, "Credits"), "The roof shows the wrong goods")
	_check(not Freighter.shows(twin, "Box0") and Freighter.shows(truck, "Body") and Freighter.shows(truck, "Gear"), "Two trucks share one load")
	var body: MeshInstance3D = truck.get_node("Body")
	var ride := func() -> Vector4: return body.get_instance_shader_parameter("ride")
	# The GPU reads the same bits that shows() answers from.
	_check(int(ride.call().w) == truck.get_meta("shown"), "The picture waits for the next move to show its load")
	Freighter.drive(truck, 4.0, 1.3, 7.0)
	var pose: Vector4 = ride.call()
	_check(body.get_instance_shader_parameter("run").x == 4.0 and int(pose.w) == truck.get_meta("shown"), "The wheels slide, or driving drops the load")
	Freighter.drive(truck, 9.0, 1.3, 8.0)
	_check(ride.call() != pose, "The springs never move")
	Freighter.drive(truck, 4.0, 1.3, 7.0)
	_check(ride.call() == pose, "The truck moves while the clock stands still")
	Freighter.drive(truck, 9.0, 0.0, 7.0)
	pose = ride.call()
	Freighter.drive(truck, 9.0, 0.0, 9.0)
	_check(ride.call() == pose, "A parked truck fidgets")
	_check(truck.get_child_count() == 1 and body.mesh.get_surface_count() == 1, "A freight truck takes more than one draw call and a shadow")
	_check(body.mesh == twin.get_node("Body").mesh, "Trucks do not share their meshes")
	_check(body.mesh != other.get_node("Body").mesh, "Both sides drive the same truck")
	var bounds := body.mesh.get_aabb()
	var triangles := body.mesh.get_faces().size() / 3
	_check(bounds.size.x > bounds.size.z * 3.0 and triangles < 6000, "The truck is not long and low, or costs %d triangles" % triangles)
	truck.free()
	twin.free()
	other.free()


# Field Operator -----------------------------------------------------------------

func _operator(style: String) -> void:
	var squad := Library.unit("operator", 1, style)
	var crew = squad.get_meta("crew")
	var figures: MultiMesh = squad.get_node("Figures").multimesh
	_check(figures.instance_count == 2 and figures.mesh.get_surface_count() <= 2 and squad.get_child_count() == 1, "An operator's team is two figures in two draw calls")
	# The field may still count in fives.
	Library.animate_unit(squad, {"alive": 5, "phase": 0.7, "doing": "stand"}, 1.0, 0.1)
	_check(crew.shown(0) > 0.99 and crew.shown(1) > 0.99, "Somebody is missing")
	_check(crew.place(0).origin.distance_to(crew.place(1).origin) > 0.12, "The two stand in each other's boots")
	_check(crew._mend == 0.0, "The dish is out while they stand about")
	for step in 20:
		Library.animate_unit(squad, {"alive": 2, "phase": 0.7, "doing": "hack", "aim": 0.8}, 1.1 + step * 0.1, 0.1)
	_check(crew._mend > 0.99 and absf(crew._heading - 0.8) < 0.01, "They never open the dish toward the target")
	for step in 20:
		Library.animate_unit(squad, {"alive": 2, "phase": 0.7, "doing": "walk", "speed": 0.95, "walked": step * 0.095}, 3.1 + step * 0.1, 0.1)
	_check(crew._mend < 0.01 and crew._run > 0.99, "They run with the dish open")
	for step in 40:
		Library.animate_unit(squad, {"alive": 1, "phase": 0.7, "doing": "stand"}, 5.1 + step * 0.1, 0.1)
	_check(crew.shown(0) > 0.99 and crew.shown(1) < 0.01, "The one with the dish should fall last")
	squad.free()
