extends Node
## Render each visible build card once with its actual model and extension paint.
## The wave modes prepare a page of cards at a time. A Skirmish asks for any
## building or unit by id, and its picture appears a frame or two later.
const Arsenal = preload("res://client/models/arsenal.gd")
const Library = preload("res://client/models/library.gd")
const SIZE := Vector2i(192, 144)
## Models that the library still builds without a file of their own.
const VEHICLES := ["scout", "tank", "siege", "vanguard"]
## Building a mesh for the first time takes a moment. Two a frame stays smooth.
const PER_FRAME := 2
## A picture shows the thing at work: squads stand, walls join their neighbours.
const POSE := {"working": true, "work": 1.0, "links": [Vector2(0.52, 0), Vector2(-0.52, 0)], "open": 0.0, "garrison": 0, "shot_age": 100.0}
const STANCE := {"alive": 5, "doing": "stand", "walked": 0.0, "speed": 0.0, "aim": 0.0, "shot_age": 100.0, "phase": 0.0}
## The room one standing soldier takes. The mesh of a squad holds its limbs in
## pieces, and the shader puts them together, so it can't tell.
const FIGURE := AABB(Vector3(-0.09, 0.0, -0.09), Vector3(0.18, 0.20, 0.18))
var _icons := {}
var _wanted := []


func _ready() -> void:
	set_process(false)


func prepare(kinds: Array, catalog: Dictionary) -> void:
	for key in _icons.keys():
		if key != "vanguard" and not key.contains("/") and (key not in kinds or _icons[key].color != catalog[key].color):
			_icons[key].viewport.free()
			_icons.erase(key)
	for key in kinds:
		if _icons.has(key):
			continue
		var spec: Dictionary = catalog[key]
		var model := Arsenal.building(spec.sprite, 1, Color.from_string(spec.color, Color.WHITE))
		var turret := model.get_node_or_null("Turret")
		if turret:
			turret.rotation.y = PI
		_render(key, spec.color, model)
	if catalog.has("factory"):
		for id in ["scout", "tank", "siege"]:
			if not _icons.has("unit/" + id):
				var vehicle := Arsenal.vehicle(id, true)
				vehicle.rotation.y = PI
				_render("unit/" + id, "", vehicle)
	if not _icons.has("vanguard"):
		var tank := Arsenal.vehicle("tank", true)
		tank.rotation.y = PI
		_render("vanguard", "", tank)


func get_icon(key: String) -> Texture2D:
	return _icons[key].viewport.get_texture()


func get_vehicle(kind: String, level: int) -> Texture2D:
	if level == 1:
		return get_icon("vanguard" if kind == "tank" else "unit/" + kind)
	# Only generate upper-tier portraits once a player has actually seen them.
	var key := "unit/%s/%d" % [kind, level]
	if not _icons.has(key):
		var model := Arsenal.vehicle(kind, true, level)
		model.rotation.y = PI
		_render(key, "", model)
	return get_icon(key)


# --- Any building or unit by id ----------------------------------------------------

## Null while the picture is on its way, and for a kind without a model yet.
func building(kind: String, level := 1, style := "vale") -> Texture2D:
	if not Library.knows(kind):
		return null
	return _picture(["structure", kind, level, style])


## Pictures taken so far. Whoever drew an outline in their place can draw again.
func count() -> int:
	return _icons.size()


func soldier(kind: String, level := 1, style := "vale") -> Texture2D:
	if kind not in VEHICLES and not ResourceLoader.exists(Library.UNITS % kind):
		return null
	return _picture(["squad", kind, level, style])


func _picture(subject: Array) -> Texture2D:
	var key := "%s/%s/%d/%s" % subject
	if _icons.has(key):
		return get_icon(key)
	if subject not in _wanted:
		_wanted.append(subject)
		set_process(true)
	return null


func _process(_dt: float) -> void:
	for i in mini(PER_FRAME, _wanted.size()):
		var subject: Array = _wanted.pop_front()
		_render("%s/%s/%d/%s" % subject, "", _pose(subject))
	set_process(not _wanted.is_empty())


func _pose(subject: Array) -> Node3D:
	if subject[0] == "squad":
		var unit := Library.unit(subject[1], subject[2], subject[3])
		unit.rotation.y = PI
		if unit.has_meta("file"):
			var file: GDScript = unit.get_meta("file")
			unit.rotation.y = 0.35
			Library.animate_unit(unit, STANCE, 1.0, 0.0)
			# Some have a better side, or look like nothing until they fly.
			if file.has_method("portrait"):
				file.portrait(unit)
		return unit
	var model := Library.structure(subject[1], subject[2], subject[3])
	var turret := model.get_node_or_null("Turret")
	if turret and not model.has_meta("file"):
		turret.rotation.y = PI
	elif model.has_meta("file"):
		# A building that hides what it is for has a pose of its own, called CARD.
		Library.animate(model, 1.0, POSE.merged(model.get_meta("file").get_script_constant_map().get("CARD", {}), true))
	return model


func _render(key: String, color: String, model: Node3D) -> void:
	var port := SubViewport.new()
	port.size = SIZE
	port.own_world_3d = true
	port.transparent_bg = true
	port.render_target_update_mode = SubViewport.UPDATE_ONCE
	port.msaa_3d = Viewport.MSAA_4X
	add_child(port)
	port.add_child(model)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -36, 0)
	sun.light_energy = 1.32
	port.add_child(sun)
	var lens := Camera3D.new()
	lens.projection = Camera3D.PROJECTION_ORTHOGONAL
	lens.environment = Environment.new()
	lens.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	lens.environment.ambient_light_color = Color("dce9ff")
	lens.environment.ambient_light_energy = 0.73
	# The cooling towers hide each other from the usual side.
	var axes := Basis(Vector3.UP, 0.55 if not key.trim_prefix("structure/").begins_with("power") else -0.32) * Basis(Vector3.RIGHT, -0.50)
	var bounds := _silhouette(model, axes.inverse() * model.transform.basis)
	lens.size = maxf(bounds.size.y, bounds.size.x * SIZE.y / SIZE.x) * 1.07
	lens.transform = Transform3D(axes, axes * bounds.get_center() + axes.z * 6)
	port.add_child(lens)
	_icons[key] = {"viewport": port, "color": color}


## Fit what is really there, including gun barrels, antennae and every soldier.
static func _silhouette(model: Node3D, view: Basis) -> AABB:
	var bounds := AABB()
	for part in model.find_children("*", "GeometryInstance3D", true, false):
		# A file may hide parts that only appear in use. They shouldn't shrink the rest.
		if not part.visible and model.has_meta("file"):
			continue
		# The joined mesh still has the pose it was made in. Its parts know better.
		if part.name == &"Whole":
			continue
		var local := Transform3D.IDENTITY
		var node: Node = part
		while node != model:
			local = node.transform * local
			node = node.get_parent()
		local = Transform3D(view, Vector3.ZERO) * local
		if part is MeshInstance3D and part.mesh:
			for point in part.mesh.get_faces():
				bounds = bounds.expand(local * point)
		elif part is MultiMeshInstance3D and part.multimesh:
			var box: AABB = part.multimesh.mesh.get_aabb()
			if part.name == "Figures":
				box = FIGURE
			for i in part.multimesh.instance_count:
				var at: Transform3D = local * part.multimesh.get_instance_transform(i)
				for corner in 8:
					bounds = bounds.expand(at * box.get_endpoint(corner))
	return bounds
