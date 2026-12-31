extends Node3D
## Geometry is persistent between frames. The simulation owns all positions and outcomes.
const Detail = preload("res://client/terrain/detail.gd")
const Camera = preload("res://client/input/camera.gd")
const Terrain = preload("res://game/terrain.gd")
const Streets = preload("res://client/terrain/streets.gd")
const Valley = preload("res://client/terrain/valley.gd")
const Arsenal = preload("res://client/models/arsenal.gd")
const Details = preload("res://client/world/details.gd")
const Cargo = preload("res://client/world/cargo.gd")
const Shroud = preload("res://client/world/shroud.gd")
const Indicators = preload("res://client/world/indicators.gd")

var lens := Camera3D.new()
var shroud := Shroud.new()
var _game
var _camera: Camera
var _terrain := Valley.new()
var _streets := Streets.new()
var _overlay := Indicators.new()
var _models := {}
var _cargo: Array[Node3D] = []
var _preview: Node3D
var _preview_kind := ""
var _valid := StandardMaterial3D.new()
var _invalid := StandardMaterial3D.new()
var _time := 0.0
var _planning := false


func setup(mission, camera: Camera) -> void:
	_game = mission
	_camera = camera
	_lighting()
	lens.projection = Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.apply_to(lens)
	add_child(lens)
	lens.make_current()
	add_child(_terrain)
	add_child(_streets)
	if mission.no_rush:
		_streets.index_cover(_terrain.ground_cover)
		_streets.rebuild(mission.buildings)
	for post in mission.outposts:
		_terrain.set_claimed(post)
	for pos in Terrain.SUPPLIES:
		var crate := Cargo.create_box()
		crate.position = Camera.ground(pos)
		_cargo.append(crate)
		add_child(crate)
	for paint in [_valid, _invalid]:
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.albedo_color = Color("50ffb8ab") if paint == _valid else Color("ff6354aa")
		paint.emission_enabled = true
		paint.emission = Color(paint.albedo_color, 1.0)
		paint.emission_energy_multiplier = 0.32
	add_child(shroud)
	add_child(_overlay)
	_overlay.setup(mission, camera)


func _lighting() -> void:
	if Detail.light:
		get_viewport().msaa_3d = Viewport.MSAA_2X
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
	var sky := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0d222b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c2daff")
	env.ambient_light_energy = 0.62
	# Keep the horizon off the tactical board, but let it reflect in metal.
	var dome := ProceduralSkyMaterial.new()
	dome.sky_top_color = Color("6491b4")
	dome.sky_horizon_color = Color("d3d8d4")
	dome.ground_bottom_color = Color("393d32")
	dome.ground_horizon_color = Color("8e987a")
	env.sky = Sky.new()
	env.sky.sky_material = dome
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	sky.environment = env
	add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffedcb")
	sun.light_energy = 1.15
	sun.rotation_degrees = Vector3(-46, -35, 0)
	sun.shadow_enabled = true
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.3
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 70
	add_child(sun)


func survey(plan) -> void:
	if not _planning:
		_planning = true
		_streets.visible = false
		for entry in _models.values():
			entry.node.visible = false
		for crate in _cargo:
			crate.visible = true
		shroud.visible = false
		_overlay.visible = false
	plan.camera.apply_to(lens)
	_ghost({"placing": "hq", "pointer": plan.preview, "valid": plan.problem == ""})


func present(view: Dictionary, events: Array, dt: float) -> void:
	if _planning:
		_planning = false
		_streets.visible = true
		for entry in _models.values():
			entry.node.visible = true
		shroud.visible = true
		_overlay.visible = true
	_time += dt
	_camera.apply_to(lens)
	var alive := {}
	for b: Dictionary in _game.buildings:
		alive[b.pos] = true
		if _models.has(b.pos) and _models[b.pos].level != b.level:
			_remove(b.pos)
		if not _models.has(b.pos):
			var tint := Color.from_string(_game.catalog[b.kind].color, Color.WHITE)
			var mesh := Arsenal.building(b.sprite, b.level, tint)
			mesh.position = Camera.ground(b.pos)
			Details.ground(mesh, b.radius / Camera.UNITS, b.sprite)
			_attach(b.pos, mesh, b.level)
			_models[b.pos].vents = Details.vents(mesh, b.sprite, b.level)
		var working: bool = b.kind == "factory" and not _game.industry.queue_for(b.pos).is_empty()
		for emitter in _models[b.pos].vents:
			emitter.emitting = b.kind != "factory" or working
			emitter.speed_scale = 1.0 if dt > 0 else 0.0
		Arsenal.animate(_models[b.pos].node, _time, working)
	alive[-1] = true
	_vehicle(-1, "tank", _game.tank, dt)
	for unit: Dictionary in _game.army.units:
		alive[unit.id] = true
		_vehicle(unit.id, unit.kind, unit, dt)
	for unit: Dictionary in _game.enemies:
		if _game.intel.visible(unit.pos):
			alive[unit.id] = true
			_vehicle(unit.id, unit.kind, unit, dt)
	for key in _models.keys():
		if not alive.has(key):
			_remove(key)
	for i in _cargo.size():
		_cargo[i].visible = i not in _game.claimed and _game.intel.known(Terrain.SUPPLIES[i])
	if _game.no_rush and events.any(func(e): return e.type == "build" or e.type == "sell"):
		_streets.rebuild(_game.buildings)
	for event: Dictionary in events:
		match event.type:
			"capture": _terrain.set_claimed(event.site)
			"shot": _aim(event)
			"build":
				if _models.has(event.pos):
					_models[event.pos].built = _time
	for actor in _models.values():
		if actor.turret:
			var turn := 1.0 - exp(-29 * dt)
			actor.turret.rotation.y = lerp_angle(actor.turret.rotation.y, actor.aim, turn)
		if actor.has("built"):
			var t := clampf((_time - actor.built) / 0.38, 0.0, 1.0)
			actor.node.position.y = -1.4 * (1.0 - t) * (1.0 - t)
			if t >= 1:
				actor.erase("built")
	_ghost(view)
	shroud.present(_game.intel, _camera)
	_overlay.present(view, events, _time)


func _attach(key, mesh: Node3D, level := 1) -> void:
	add_child(mesh)
	var turret := mesh.get_node_or_null("Turret") as Node3D
	_models[key] = {"node": mesh, "level": level, "turret": turret, "aim": turret.rotation.y if turret else 0.0}


func _remove(key) -> void:
	_models[key].node.free()
	_models.erase(key)


func _vehicle(id: int, kind: String, unit: Dictionary, dt: float) -> void:
	var heading := -atan2(sin(unit.angle) / Terrain.ASPECT, cos(unit.angle))
	if not _models.has(id):
		var model := Arsenal.vehicle(kind, id < 0)
		model.rotation.y = heading
		Details.ground(model, 0.48 if kind == "siege" else 0.40, "vehicle")
		_attach(id, model)
	var actor: Dictionary = _models[id]
	var body: Node3D = actor.node
	body.position = Camera.ground(unit.pos)
	if id > 0 or unit.moving:
		body.rotation.y = lerp_angle(body.rotation.y, heading, 1.0 - exp(-18.0 * dt))
	if id < 0 and unit.moving and _time - actor.get("shot", -1.0) > 0.65:
		actor.aim = 0.0
	Arsenal.animate(body, _time)


func _aim(event: Dictionary) -> void:
	var key: Variant = event.site if event.site < 0 else event.from
	if not _models.has(key):
		return
	var actor: Dictionary = _models[key]
	if actor.turret:
		var offset: Vector2 = (event.to - event.from) * Terrain.GROUND
		actor.aim = -offset.angle() - actor.node.rotation.y
		actor.shot = _time


func _ghost(view: Dictionary) -> void:
	if _preview_kind != view.placing:
		if _preview:
			_preview.free()
			_preview = null
		_preview_kind = view.placing
		if not _preview_kind.is_empty():
			_preview = Arsenal.building(_game.catalog[_preview_kind].sprite)
			add_child(_preview)
	if not _preview:
		return
	_preview.visible = Terrain.inside(view.pointer) and (_planning or _game.intel.known(view.pointer))
	if not _preview.visible:
		return
	_preview.position = Camera.ground(view.pointer, 0.04)
	var material := _valid if view.valid else _invalid
	if _preview.has_meta("paint") and _preview.get_meta("paint") == material:
		return
	for part: MeshInstance3D in _preview.find_children("*", "MeshInstance3D", true, false):
		part.material_override = material
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview.set_meta("paint", material)
