extends Node3D
## Geometry is persistent between frames. The simulation owns all positions and outcomes.
const Detail = preload("res://client/terrain/detail.gd")
const Camera = preload("res://client/input/camera.gd")
const Terrain = preload("res://game/terrain.gd")
const Workshop = preload("res://client/world/workshop.gd")
const Trails = preload("res://client/world/trails.gd")
const Streets = preload("res://client/terrain/streets.gd")
const Valley = preload("res://client/terrain/valley.gd")
const Arsenal = preload("res://client/models/arsenal.gd")
const Details = preload("res://client/world/details.gd")
const Hauling = preload("res://game/hauling.gd")
const Harvester = preload("res://client/models/harvester.gd")
const Intake = preload("res://client/models/intake.gd")
const Cargo = preload("res://client/world/cargo.gd")
const Shroud = preload("res://client/world/shroud.gd")
const Indicators = preload("res://client/world/indicators.gd")
const RivalYard = preload("res://client/world/rival_yard.gd")

var lens := Camera3D.new()
var shroud := Shroud.new()
var _game
var _camera: Camera
var _terrain := Valley.new()
var _streets := Streets.new()
var _trails := Trails.new()
var _rival := RivalYard.new()
var _overlay := Indicators.new()
var _models := {}
var _departures := {}
var _cargo: Array[Node3D] = []
var _preview: Node3D
var _preview_kind := ""
var _valid := StandardMaterial3D.new()
var _invalid := StandardMaterial3D.new()
var _time := 0.0
var _haul_revision := -1
var _planning := false
var _survey_land: Valley
var _survey_cover: Streets
var _survey_revision := -1


func model_for_pick(key) -> Node3D:
	return _models[key].node if _models.has(key) else _rival.model_for_pick(key)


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
	add_child(_trails)
	add_child(_rival)
	_rival.setup(mission)
	_streets.index_cover(_terrain.ground_cover)
	_rebuild_streets()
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


func backdrop() -> void:
	_overlay.visible = false
	shroud.visible = false


func survey(plan) -> void:
	if not _planning:
		_planning = true
		_terrain.visible = false
		_streets.visible = false
		_trails.visible = false
		_rival.visible = false
		for entry in _models.values():
			entry.node.visible = false
		for crate in _cargo:
			crate.visible = false
		shroud.visible = false
		_overlay.visible = false
	if _survey_revision != Terrain.revision:
		_survey_revision = Terrain.revision
		if _survey_land:
			_survey_land.free()
		_survey_land = Valley.new()
		add_child(_survey_land)
		_survey_cover = Streets.new()
		_survey_land.add_child(_survey_cover)
		_survey_cover.index_cover(_survey_land.ground_cover)
		for pos in Terrain.SUPPLIES:
			var crate := Cargo.create_box()
			crate.position = Camera.ground(pos)
			_survey_land.add_child(crate)
	plan.camera.apply_to(lens)
	_ghost({"placing": "hq", "pointer": plan.preview, "valid": plan.problem == ""})


func present(view: Dictionary, events: Array, dt: float) -> void:
	if _planning:
		_planning = false
		_survey_land.free()
		_survey_revision = -1
		_terrain.visible = true
		_streets.visible = true
		_trails.visible = true
		_rival.visible = true
		for entry in _models.values():
			entry.node.visible = true
		shroud.visible = true
		_overlay.visible = true
	if _game.factions != null and _game.phase == "won":
		# Results stop the mission clock on the winning shot. Let the fallen
		# headquarters burn and come down behind them.
		dt = get_process_delta_time()
	_time += dt
	_camera.apply_to(lens)
	_trails.update(_game, dt)
	var alive := {}
	var builds := {}
	var releases := {}
	for event: Dictionary in events:
		match event.type:
			"build", "upgrade": builds[event.pos] = event
			"incoming":
				if _models.has(event.id):
					_models[event.id].shot = _time
			"trained": releases[event.id] = event.site
	for b: Dictionary in _game.buildings:
		alive[b.pos] = true
		if _models.has(b.pos) and (_models[b.pos].level != b.level or builds.has(b.pos)):
			_remove(b.pos)
		if not _models.has(b.pos):
			var tint := Color.from_string(_game.catalog[b.kind].color, Color.WHITE)
			var mesh := Arsenal.building(b.sprite, b.level, tint)
			mesh.position = Camera.ground(b.pos)
			Details.ground(mesh, b.radius / Camera.UNITS, b.sprite)
			_attach(b.pos, mesh, b.level)
			_models[b.pos].vents = Details.vents(mesh, b.sprite, b.level)
			if builds.has(b.pos):
				var old: Node3D
				if builds[b.pos].type == "upgrade" and b.level > 1:
					old = Arsenal.building(b.sprite, b.level - 1, tint)
				Workshop.construction(_models[b.pos], b, old, _time)
		Workshop.present(_models[b.pos], b, _game.industry, _time, dt)
	for home in _game.hauling.trucks:
		var truck: Dictionary = _game.hauling.trucks[home]
		if not Terrain.inside(truck.pos):
			continue
		var key := Vector3(home.x, home.y, -1)
		alive[key] = true
		_harvester(key, truck, dt)
	var charted := _rival.present(_time, dt)
	alive[-1] = true
	_vehicle(-1, "tank", _game.tank, dt)
	for unit: Dictionary in _game.army.units:
		alive[unit.id] = true
		_vehicle(unit.id, unit.kind, unit, dt, releases.get(unit.id))
	_departures.clear()
	for unit: Dictionary in _game.enemies:
		if _game.intel.visible(unit.pos):
			alive[unit.id] = true
			_vehicle(unit.id, unit.kind, unit, dt, _rival.gate_for(unit))
	for key in _models.keys():
		if not alive.has(key):
			_remove(key)
	for i in _cargo.size():
		_cargo[i].visible = i not in _game.claimed and _game.intel.known(Terrain.SUPPLIES[i])
	if charted or _haul_revision != _game.hauling.revision or events.any(func(e): return e.type == "build" or e.type == "sell"):
		_rebuild_streets()
	for event: Dictionary in events:
		match event.type:
			"capture": _terrain.set_claimed(event.site)
			"shot": _aim(event)
	for actor in _models.values():
		if actor.turret:
			var turn := 1.0 - exp(-29 * dt)
			actor.turret.rotation.y = lerp_angle(actor.turret.rotation.y, actor.aim, turn)
	_ghost(view)
	shroud.present(_game.intel, _camera)
	# The model is briefly inside the factory while the route already starts
	# on the apron. Keep display positions out of orders and simulation state.
	if not _departures.is_empty():
		view = view.duplicate()
		view.departures = _departures
	_overlay.present(view, events, _time)


func _attach(key, mesh: Node3D, level := 1) -> void:
	add_child(mesh)
	var turret := mesh.get_node_or_null("Turret") as Node3D
	_models[key] = {"node": mesh, "level": level, "turret": turret, "aim": turret.rotation.y if turret else 0.0}


func _remove(key) -> void:
	_models[key].node.free()
	_models.erase(key)


func _rebuild_streets() -> void:
	_haul_revision = _game.hauling.revision
	_streets.rebuild(_game.buildings + _rival.lots(), _game.no_rush, _game.hauling.trucks)


func _harvester(key: Vector3, truck: Dictionary, dt: float) -> void:
	var at := Camera.ground(truck.pos)
	if _models.has(key) and _models[key].level != truck.level:
		_remove(key)
	if not _models.has(key):
		var node := Harvester.create(truck.level)
		node.position = at
		Details.ground(node, 0.43, "vehicle")
		_attach(key, node, truck.level)
		_models[key].distance = 0.0
	var actor: Dictionary = _models[key]
	var model: Node3D = actor.node
	var forward := Vector3(cos(truck.angle), 0, sin(truck.angle))
	var travel := clampf((at - model.position).dot(forward), -dt, dt)
	actor.distance += travel
	model.position = at
	model.rotation.y = -truck.angle
	Harvester.animate(model, actor.distance, travel / dt if dt > 0 else 0.0,
		truck.state, truck.progress, truck.cargo, _time)
	var plant: Node3D = _models[truck.home].node
	var bay := plant.get_node_or_null("ReceivingBay") as Node3D
	if not Terrain.inside(truck.dock):
		if bay:
			bay.free()
		return
	if not bay:
		bay = Intake.create()
		plant.add_child(bay)
	bay.position = Camera.ground(truck.dock - truck.home)
	bay.rotation.y = -Hauling.dock_heading(truck)


func _vehicle(id: int, kind: String, unit: Dictionary, dt: float, works = null) -> void:
	var heading := -atan2(sin(unit.angle) / Terrain.ASPECT, cos(unit.angle))
	var level: int = _game.buildings[0].level if id == -1 else unit.get("level", 1)
	var refitting: bool = unit.get("refitting", false)
	# Hostiles have a route instead of a destination, and never park.
	var moving: bool = unit.get("moving", true)
	var destination := Camera.ground(unit.pos)
	if _models.has(id) and _models[id].level != level:
		heading = _models[id].node.rotation.y
		_remove(id)
	if not _models.has(id):
		var model := Arsenal.vehicle(kind, id < 0, level)
		model.rotation.y = heading
		model.position = destination
		Details.ground(model, 0.48 if kind == "siege" else 0.40, "vehicle")
		_attach(id, model, level)
		if works is Vector2 and Terrain.distance(works, unit.pos) < 255.0:
			_models[id].gate = Camera.ground(works)
			_models[id].released = _time
			# An arrival may already have an automatic order on this frame.
			_models[id].departure = unit.get("destination")
	var actor: Dictionary = _models[id]
	var body: Node3D = actor.node
	var previous := body.position
	if actor.has("gate") and not refitting and (not moving or unit.get("destination") == actor.departure):
		Workshop.rollout(actor, destination, _time, heading if moving else INF)
		if id > 0 and actor.has("gate"):
			_departures[id] = body.position
	else:
		if actor.has("gate"):
			actor.erase("gate")
			body.scale = Vector3.ONE
		body.position = destination
		if moving:
			body.rotation.y = lerp_angle(body.rotation.y, heading, 1.0 - exp(-18.0 * dt))
	if id > 0:
		actor.aim = 0.0
		if unit.get("action", "advance") != "advance":
			var offset: Vector2 = (unit.target - unit.pos) * Terrain.GROUND
			actor.aim = -offset.angle() - body.rotation.y
	if refitting:
		Workshop.field_service(actor, unit, _time)
	var age: float = _time - actor.get("shot", -1.0)
	if id < 0 and moving and age > 0.65:
		actor.aim = 0.0
	var travel := minf(previous.distance_to(body.position), dt * 5.0)
	actor.distance = actor.get("distance", 0.0) + travel
	Arsenal.drive(body, actor.distance, travel / dt if dt > 0 else 0.0, 1.0 - smoothstep(0.0,0.20,age), _time)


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
	var cover := _survey_cover if _planning else _streets
	if not _preview:
		cover.preview()
		return
	_preview.visible = Terrain.inside(view.pointer) and (_planning or _game.intel.known(view.pointer))
	if not _preview.visible:
		cover.preview()
		return
	cover.preview(view.pointer, _game.catalog[_preview_kind].radius)
	_preview.position = Camera.ground(view.pointer, 0.04)
	var material := _valid if view.valid else _invalid
	if _preview.has_meta("paint") and _preview.get_meta("paint") == material:
		return
	for part: MeshInstance3D in _preview.find_children("*", "MeshInstance3D", true, false):
		part.material_override = material
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview.set_meta("paint", material)
