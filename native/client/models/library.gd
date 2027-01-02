extends RefCounted
## One door to every model. A building or squad with its own file in structures/
## or units/ is found by its id. The thirteen original buildings and the vehicles
## still come from arsenal.gd, and the Union's own halls from cinder.gd. Nothing
## here reads the simulation. Callers describe what to show in a state dictionary.
const Aircraft = preload("res://client/models/aircraft.gd")
const Arsenal = preload("res://client/models/arsenal.gd")
const Cinder = preload("res://client/models/cinder.gd")
const Coat = preload("res://client/models/coat.gd")
const Forge = preload("res://client/models/forge.gd")
const Lumen = preload("res://client/models/lumen.gd")
const Whole = preload("res://client/models/whole.gd")
const STRUCTURES := "res://client/models/structures/%s.gd"
const UNITS := "res://client/models/units/%s.gd"
const CINDER := "cinder"
## Fortifications stand in rows that share their calls, part by part.
const ROWS := ["wall", "gate"]
## Lit surfaces that lie inside the walls.
const INNER: Array[StringName] = [&"Screens", &"Slag"]
## Roofs of the original buildings in metres, one height or one for each level.
const HEIGHT := {
	"hq": [1.42], "cannon": [0.65], "tesla": [1.28], "missile": [0.83], "power": [1.22],
	"refinery": [1.13], "radar": [1.55], "shield": [1.05], "barrage": [0.94], "mortar": [0.98],
	"gatling": [0.76], "district": [0.66, 1.03, 1.65], "factory": [0.95, 1.22, 1.49],
}
## A pack can reuse a built-in weapon model under its own id, in its own paint.
static var sprites := {}
static var tints := {}
static var _files := {}
static var _parts := {}
static var _stills := {}


static func _file(folder: String, id: String) -> GDScript:
	var path := folder % id
	if not _files.has(path):
		_files[path] = load(path) if ResourceLoader.exists(path) else null
	return _files[path]


## Is there a model for this building, its own or one that a pack borrows?
static func knows(kind: String) -> bool:
	kind = sprites.get(kind, kind)
	return HEIGHT.has(kind) or _file(STRUCTURES, kind) != null


## Which way a building's own frame looks on the field, as rotation.y, from the `angle` of
## its record. At 0 most turn a little to the camera, and the player turns them on from
## there. Walls and gates follow their line, and what its file calls SHORE looks out to
## sea along its +X, wherever the coast runs.
static func heading(kind: String, angle: float) -> float:
	return -angle if _follows(kind) else Arsenal.YAW - angle


## How far the player has turned it, and the yard and the people around it as well. The
## angle of what follows a line or the shore is no turn.
static func turned(kind: String, angle: float) -> float:
	return 0.0 if _follows(kind) else angle


static func _follows(kind: String) -> bool:
	kind = sprites.get(kind, kind)
	var file := _file(STRUCTURES, kind)
	return kind in ROWS or (file and file.get_script_constant_map().has("SHORE"))


## The same for the model itself. The parts of the original thirteen are turned to the
## camera one by one already, so only the rest is left to do.
static func stance(model: Node3D, kind: String, angle: float) -> float:
	return heading(kind, angle) if model.has_meta("file") else 0.0 - angle


## A building of either side. Files describe their parts in the building's own
## frame, with positive Z at the front, and the whole model turns to the camera.
## Walls and gates turn with their line instead, so their owner sets the angle.
static func structure(kind: String, level := 1, style := "vale") -> Node3D:
	var model := _model(kind, level, style)
	if kind not in ROWS:
		Whole.join(model, [sprites.get(kind, kind), level, style, tints.get(kind)])
		for part in model.get_children():
			# What shines from inside a building throws no shadow anyone could see.
			if part is MeshInstance3D and not part.has_meta(&"joined") and (part.name in INNER or part.mesh.surface_get_material(0) == Lumen.gleam()):
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return model


## A building seen from far away: everything painted is one mesh, held in the pose
## of a working day, and nothing is left to animate. Screens, glass, slag, banners
## and the flag keep the nodes and names they have in structure().
##
##   darkness   `working` in animate() switches screens off. Coat and Wear dim,
##              burn and blacken it like any other model.
##   guns       stay pointed the way they were built, and nothing recoils
##   squads     soldiers, cargo and hooks are part of the mesh. So a building site,
##              an upgrade and a ruin need structure(), which can leave them out
##   projects   a Lab shows its microscopes, not what it has finished, and no ring
##              climbs the mast of a Bureau
##
## Walls and gates have no far version. They are drawn in rows already.
static func still(kind: String, level := 1, style := "vale") -> Node3D:
	var model := _model(kind, level, style)
	_pose(model, 1.0, {"working": true})
	var gone := []
	var pieces := []
	for part in model.find_children("*", "MeshInstance3D", true, false):
		if not part.mesh is ArrayMesh or part.material_override:
			continue
		# A battery's barrels have a material of their own, which only moves them.
		var painted: bool = part.mesh.surface_get_material(0) == Coat.stock() or part.name == &"Turret"
		var flash: bool = part.name.begins_with("Arc") or part.name.begins_with("Sparks")
		if painted and part.visible:
			pieces.append([part.mesh, part.transform if part.get_parent() == model else part.get_parent().transform * part.transform])
		if painted or flash or not part.visible:
			gone.append(part)
	var key := [sprites.get(kind, kind), level, style, tints.get(kind)]
	if not _stills.has(key):
		_stills[key] = Whole.merge(pieces)
	for part in gone:
		if is_instance_valid(part):
			part.free()
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _stills[key]
	model.add_child(body)
	model.move_child(body, 0)
	model.set_meta(&"still", true)
	model.remove_meta(&"rig")
	model.remove_meta(&"bloom")
	return model


static func _model(kind: String, level: int, style: String) -> Node3D:
	var team: Color = Forge.CRIMSON if style == CINDER else tints.get(kind, Forge.BLUE)
	kind = sprites.get(kind, kind)
	var file := _file(STRUCTURES, kind)
	if file == null:
		return Cinder.building(kind, level) if style == CINDER else Arsenal.building(kind, level, team)
	var key := [kind, level, style, team]
	if not _parts.has(key):
		_parts[key] = file.parts(level, team)
	var model := Arsenal.spawn(kind, _parts[key])
	model.set_meta("file", file)
	model.rotation.y = Arsenal.YAW
	if style == CINDER:
		Cinder.dress(model, kind)
	animate(model, 0.0, {})
	return model


## A vehicle, a squad or an aircraft. Vanguard is a tank that only the player commands.
static func unit(kind: String, level := 1, style := "vale") -> Node3D:
	var file := _file(UNITS, kind)
	if file == null:
		return Arsenal.vehicle("tank" if kind == "vanguard" else kind, style != CINDER, level)
	var team: Color = Forge.CRIMSON if style == CINDER else Forge.BLUE
	# Only vehicles are refitted. Their files say how many marks they have.
	var model: Node3D = file.create(team, style, level) if file.get_script_constant_map().has("LEVELS") else file.create(team, style)
	model.set_meta("sprite", kind)
	model.set_meta("file", file)
	return model


## What wear.gd burns when a unit is lost. An aircraft leaves a broken hull and a wing
## or rotor that lands beside it, a vehicle is its own wreck.
static func wreck(kind: String, level := 1, style := "vale") -> Node3D:
	if kind in Aircraft.KINDS:
		return Aircraft.wreck(kind, Forge.CRIMSON if style == CINDER else Forge.BLUE, style)
	return unit(kind, level, style)


static func height(kind: String, level := 1) -> float:
	kind = sprites.get(kind, kind)
	var file := _file(STRUCTURES, kind)
	var roofs: Array = file.HEIGHT if file else HEIGHT.get(kind, [1.0])
	return roofs[mini(level, roofs.size()) - 1]


## The same time and state always give the same pose, so a paused or reloaded
## game shows the picture it left.
static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	if model.has_meta(&"still"):
		var screens := model.get_node_or_null(^"Screens") as GeometryInstance3D
		if screens:
			screens.set_instance_shader_parameter(&"feed", Vector3(1.0, state.get("hackers", 0), float(state.get("working", false))))
		return
	_pose(model, time, state)
	var whole: Variant = model.get_meta(&"whole", false)
	if whole:
		whole.update()


static func _pose(model: Node3D, time: float, state: Dictionary) -> void:
	if model.has_meta("file"):
		model.get_meta("file").animate(model, time, state)
		if model.has_node("Flag"):
			Cinder.breathe(time)
		return
	match model.get_meta("sprite"):
		"factory":
			_line(model, time, state)
		"hq", "refinery" when model.has_node("Mast"):
			Cinder.animate(model, time)
		_:
			Arsenal.animate(model, time, state.get("shot_age", 100.0))


## True when this model would look the same a moment later, as long as its state
## does. Callers can then leave it alone. A file of its own answers for itself.
static func rests(model: Node3D, state: Dictionary) -> bool:
	if model.has_meta(&"still"):
		return true
	if model.has_meta("file"):
		var file: GDScript = model.get_meta("file")
		return file.has_method("rests") and file.rests(state)
	match model.get_meta("sprite"):
		"district", "cannon", "tesla": return true
		"gatling", "barrage", "mortar": return state.get("shot_age", 100.0) > 2.0
	return false


## The assembly hall builds the actual vehicle on its line.
static func _line(model: Node3D, time: float, state: Dictionary) -> void:
	var kind: String = state.get("busy", "")
	var work := model.get_node_or_null("Workpiece") as Node3D
	if kind != model.get_meta("busy", ""):
		model.set_meta("busy", kind)
		if work:
			work.free()
			work = null
		if not kind.is_empty():
			work = unit(kind, 1, CINDER if model.has_node("Mast") else "vale")
			work.name = "Workpiece"
			model.add_child(work)
	Arsenal.production(model, state.get("progress", 0.0), kind, time, work)


static func animate_unit(model: Node3D, state: Dictionary, time: float, dt: float) -> void:
	if model.has_meta("file"):
		model.get_meta("file").animate(model, state, time, dt)
		return
	var recoil := 1.0 - smoothstep(0.0, 0.20, state.get("shot_age", 100.0))
	Arsenal.drive(model, state.get("walked", 0.0), state.get("speed", 0.0), recoil, time)
