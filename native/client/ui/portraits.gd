extends Node
## Render each visible build card once with its actual model and extension paint.
const Arsenal = preload("res://client/models/arsenal.gd")
const SIZE := Vector2i(192, 144)
var _icons := {}


func prepare(kinds: Array, catalog: Dictionary) -> void:
	for key in _icons.keys():
		if key != "vanguard" and not key.begins_with("unit/") and (key not in kinds or _icons[key].color != catalog[key].color):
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
	var axes := Basis(Vector3.UP, 0.55 if key != "power" else -0.32) * Basis(Vector3.RIGHT, -0.50)
	var bounds := AABB()
	for part: MeshInstance3D in model.get_children():
		var local := axes.inverse() * model.transform.basis
		var transform_to_view := Transform3D(local, Vector3.ZERO) * part.transform
		# Fit the actual silhouette, including projecting gun barrels and antennae.
		for point in part.mesh.get_faces():
			bounds = bounds.expand(transform_to_view * point)
	lens.size = maxf(bounds.size.y, bounds.size.x * SIZE.y / SIZE.x) * 1.07
	lens.transform = Transform3D(axes, axes * bounds.get_center() + axes.z * 6)
	port.add_child(lens)
	_icons[key] = {"viewport": port, "color": color}
