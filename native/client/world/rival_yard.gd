extends Node3D
## The Cinder Union base as the player sees it. A site has a model, smoke and
## scorched ground only while it is in direct sight. Nothing in the scene stands
## in for a building in the fog. The simulation owns every value read here.
const Arsenal = preload("res://client/models/arsenal.gd")
const Camera = preload("res://client/input/camera.gd")
const Cinder = preload("res://client/models/cinder.gd")
const Forge = preload("res://client/models/cinder_forge.gd")
const Industry = preload("res://game/industry.gd")
const GROUND = preload("res://client/world/cinder_ground.gdshader")
const COLLAPSE := 2.4
const SMOLDER := 24.0
# Matches the lot array in the ground shader.
const LOTS := 4

## Places that catch fire as damage mounts, in the building's own frame. A
## sprite without an entry burns like a factory. Ruins burn at the embers.
const HEARTHS := {
	"hq": [Vector3(0.50, 0.62, 0.36), Vector3(-0.42, 0.66, 0.10), Vector3(0.24, 1.33, 0.20)],
	"factory": [Vector3(0.62, 0.70, -0.10), Vector3(-0.45, 0.80, 0.05), Vector3(0.05, 0.82, -0.45)],
	"refinery": [Vector3(0.52, 0.40, 0.20), Vector3(-0.36, 0.30, 0.02), Vector3(0.12, 0.98, 0.10)],
}
const EMBERS := [Vector3(0.28, 0.16, 0.18), Vector3(-0.34, 0.16, -0.10), Vector3(0.02, 0.18, -0.34)]

## Particle tuning. Pairs are minimum and maximum. Growth and tone run over life.
const PUFFS := {
	"smoke": {"amount": 18, "life": 1.9, "spread": 11.0, "speed": Vector2(0.50, 0.86), "size": Vector2(0.46, 0.72),
		"growth": [0.30, 1.0], "tones": ["332c2a3d", "332c2a52", "332c2a00"]},
	"soot": {"amount": 26, "life": 2.3, "spread": 11.0, "speed": Vector2(0.50, 0.86), "size": Vector2(0.46, 0.84),
		"growth": [0.30, 1.0], "tones": ["1d18173d", "1d181770", "1d181700"]},
	"flame": {"amount": 24, "life": 0.66, "spread": 13.0, "speed": Vector2(0.34, 0.78), "size": Vector2(0.11, 0.27),
		"growth": [0.7, 1.0, 0.7, 0.4, 0.1], "tones": ["ffa83dcc", "ff4d0d9e", "800a0300"], "width": 0.085},
	"dust": {"amount": 46, "life": 2.9, "spread": 74.0, "speed": Vector2(0.35, 1.05), "size": Vector2(0.60, 1.25),
		"growth": [0.35, 1.0], "tones": ["70615400", "66594f70", "4d454000"], "width": 0.8},
}

static var _quads := {}

var _game
var _actors := {}
var _lots := {}
var _ground: MeshInstance3D
var _newest := 0
var _launched := {}


func setup(mission) -> void:
	_game = mission
	if _game.factions == null:
		return
	# Build every mesh before play starts, not on first contact.
	for site: Dictionary in _game.factions.rival.sites:
		Cinder.building(site.sprite, site.level).free()
		Cinder.wreckage(site.radius / Camera.UNITS).free()
	for kind: String in Industry.UNITS:
		Arsenal.vehicle(kind, false).free()
	var ash := ShaderMaterial.new()
	ash.shader = GROUND
	# Tracks and contact shadows belong on top of the ash.
	ash.render_priority = -1
	ash.set_shader_parameter("grain", Cinder.grain())
	_ground = MeshInstance3D.new()
	_ground.name = "CinderGround"
	_ground.mesh = PlaneMesh.new()
	_ground.material_override = ash
	_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground.visible = false
	add_child(_ground)
	_survey()
	_muster()


## Return true when a newly charted footprint needs its ground cover cleared.
func present(clock: float, dt: float) -> bool:
	if _game.factions == null:
		return false
	_muster()
	var seen: Array[Dictionary] = []
	for site: Dictionary in _game.factions.rival.sites:
		if _game.intel.visible(site.pos):
			seen.append(site)
			_show(site, clock, dt)
		elif _actors.has(site.pos):
			_actors[site.pos].node.free()
			_actors.erase(site.pos)
	_scorch(seen, clock)
	if not seen.is_empty():
		Cinder.breathe(clock)
	return _survey()


## Orders looks up a model by map position. A site in fog has none.
func model_for_pick(key: Variant) -> Node3D:
	return _actors[key].node if _actors.has(key) else null


## Footprints the player has charted. The street layer clears their ground
## cover, and keeps its roads to sprites it knows.
func lots() -> Array:
	return _lots.values()


func _survey() -> bool:
	var before := _lots.size()
	for site: Dictionary in _game.factions.rival.sites:
		if not _lots.has(site.pos) and _game.intel.known(site.pos):
			_lots[site.pos] = {"pos": site.pos, "radius": site.radius + 12.0, "sprite": "rival"}
	return _lots.size() != before


## A vehicle launched on this frame drives out through an open blast door. One
## already in the field when it comes into view must not repeat the trip.
func gate_for(unit: Dictionary) -> Variant:
	if _launched.has(unit.id) and not _game.factions.rival.producing.is_empty():
		for site: Dictionary in _game.factions.rival.sites:
			if site.kind == "factory" and _actors.has(site.pos):
				return site.pos
	return null


func _muster() -> void:
	_launched.clear()
	var newest := _newest
	for unit: Dictionary in _game.enemies:
		if unit.id > _newest:
			_launched[unit.id] = true
			newest = maxi(newest, unit.id)
	_newest = newest


# Buildings --------------------------------------------------------------------

func _show(site: Dictionary, clock: float, dt: float) -> void:
	if not _actors.has(site.pos) or _actors[site.pos].level != site.level:
		_raise(site)
	var actor: Dictionary = _actors[site.pos]
	if site.hp > 0:
		_operate(actor, site, clock)
	else:
		if not actor.has("fell"):
			# A ruin first seen after the fact is already cold.
			actor.fell = clock if actor.hp > 0 else -INF
			_topple(actor, site)
		_settle(actor, clock)
	actor.hp = site.hp
	for emitter: CPUParticles3D in actor.emitters:
		emitter.speed_scale = 1.0 if dt > 0 else 0.0


func _raise(site: Dictionary) -> void:
	if _actors.has(site.pos):
		_actors[site.pos].node.free()
	var model := Cinder.building(site.sprite, site.level)
	model.position = Camera.ground(site.pos)
	add_child(model)
	var actor := {"node": model, "level": site.level, "hp": site.hp, "hurt": 0.0, "job": "",
		"plumes": [], "fires": [], "emitters": []}
	for mouth in Forge.chimneys(site.sprite, site.level):
		actor.plumes.append(_emit(actor, mouth + Vector3(0, 0.03, 0), "smoke"))
	_kindle(actor, HEARTHS.get(site.sprite, HEARTHS.factory))
	_actors[site.pos] = actor


func _kindle(actor: Dictionary, places: Array) -> void:
	actor.fires = []
	for at: Vector3 in places:
		actor.fires.append([_emit(actor, at, "soot"), _emit(actor, at, "flame")])


func _operate(actor: Dictionary, site: Dictionary, clock: float) -> void:
	var working := true
	Cinder.animate(actor.node, clock)
	if site.kind == "factory":
		working = not _game.factions.rival.producing.is_empty()
		_assemble(actor, clock)
	for emitter: CPUParticles3D in actor.plumes:
		emitter.emitting = working
	var hurt: float = 1.0 - float(site.hp) / site.max_hp
	if hurt != actor.hurt:
		actor.hurt = hurt
		Cinder.scorch(actor.node, smoothstep(0.15, 0.9, hurt))
		for i in actor.fires.size():
			for emitter: CPUParticles3D in actor.fires[i]:
				emitter.emitting = hurt > 0.27 + 0.24 * i


## The stock line, building the Union's own vehicles.
func _assemble(actor: Dictionary, clock: float) -> void:
	var rival = _game.factions.rival
	if actor.job != rival.producing:
		_clear_line(actor)
		actor.job = rival.producing
		if not actor.job.is_empty():
			actor.product = Arsenal.vehicle(actor.job, false)
			actor.product.name = "Workpiece"
			actor.node.add_child(actor.product)
	Arsenal.production(actor.node, rival.progress(), actor.job, clock, actor.get("product"))


func _clear_line(actor: Dictionary) -> void:
	if actor.has("product"):
		actor.product.free()
		actor.erase("product")


func _topple(actor: Dictionary, site: Dictionary) -> void:
	_clear_line(actor)
	if site.kind == "factory":
		Arsenal.production(actor.node, 0.0, "", 0.0, null)
	for emitter: CPUParticles3D in actor.emitters:
		emitter.emitting = false
	_kindle(actor, EMBERS)
	for fire: Array in actor.fires:
		fire[0].emitting = true
	var radius: float = site.radius / Camera.UNITS
	actor.rubble = Cinder.wreckage(radius)
	actor.node.add_child(actor.rubble)
	if is_finite(actor.fell):
		# One rolling cloud of masonry dust as the walls come down.
		var dust := _emit(actor, Vector3(0, 0.2, 0), "dust")
		dust.emission_sphere_radius = radius * 0.8
		dust.gravity = Vector3(0.30, -0.02, 0.0)
		dust.damping_min = 0.5
		dust.damping_max = 0.9
		dust.explosiveness = 0.62
		dust.one_shot = true
		dust.emitting = true


func _settle(actor: Dictionary, clock: float) -> void:
	var age: float = clock - actor.fell
	for fire: Array in actor.fires:
		fire[1].emitting = age < SMOLDER
	var u := clampf(age / COLLAPSE, 0.0, 1.0)
	if actor.get("down", -1.0) != u:
		actor.down = u
		Cinder.crumble(actor.node, u)
		actor.rubble.position.y = lerpf(-0.50, 0.0, smoothstep(0.20, 0.85, u))


# Ground and air ---------------------------------------------------------------

func _scorch(seen: Array[Dictionary], clock: float) -> void:
	_ground.visible = not seen.is_empty()
	if seen.is_empty():
		return
	var rows := PackedVector4Array()
	var area := Rect2()
	for site in seen:
		var at := Camera.ground(site.pos)
		var radius: float = site.radius / Camera.UNITS
		var lot := Rect2(at.x, at.z, 0, 0).grow(radius + 1.6)
		area = area.merge(lot) if rows.size() else lot
		rows.append(Vector4(at.x, at.z, radius, 1.0))
	rows.resize(LOTS)
	if _ground.mesh.size != area.size:
		_ground.mesh.size = area.size
	_ground.position = Vector3(area.get_center().x, 0.0045, area.get_center().y)
	var ash: ShaderMaterial = _ground.material_override
	ash.set_shader_parameter("lots", rows)
	ash.set_shader_parameter("alert", 1.0 if _game.phase == "combat" else 0.0)
	ash.set_shader_parameter("pulse", 0.5 + 0.5 * sin(clock * 3.2))


func _emit(actor: Dictionary, at: Vector3, kind: String) -> CPUParticles3D:
	var tune: Dictionary = PUFFS[kind]
	var emitter := CPUParticles3D.new()
	emitter.mesh = _quad(kind == "flame")
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.position = at.rotated(Vector3.UP, Cinder.YAW)
	emitter.emitting = false
	emitter.amount = tune.amount
	emitter.lifetime = tune.life
	emitter.randomness = 0.35
	emitter.spread = tune.spread
	# The same wind that carries the player's exhaust.
	emitter.direction = Vector3(0.4, 1.0, -0.16)
	emitter.gravity = Vector3(0.42, 0.10, 0.0)
	emitter.initial_velocity_min = tune.speed.x
	emitter.initial_velocity_max = tune.speed.y
	if tune.has("width"):
		emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		emitter.emission_sphere_radius = tune.width
	emitter.scale_amount_min = tune.size.x
	emitter.scale_amount_max = tune.size.y
	emitter.scale_amount_curve = Curve.new()
	for i in tune.growth.size():
		emitter.scale_amount_curve.add_point(Vector2(i / (tune.growth.size() - 1.0), tune.growth[i]))
	emitter.color_ramp = Gradient.new()
	emitter.color_ramp.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	emitter.color_ramp.colors = PackedColorArray(tune.tones.map(func(tone: String) -> Color: return Color(tone)))
	actor.node.add_child(emitter)
	actor.emitters.append(emitter)
	return emitter


static func _quad(glow: bool) -> QuadMesh:
	if not _quads.has(glow):
		var disc := GradientTexture2D.new()
		disc.fill = GradientTexture2D.FILL_RADIAL
		disc.fill_from = Vector2(0.5, 0.5)
		disc.fill_to = Vector2(1.0, 0.5)
		disc.width = 64
		disc.height = 64
		disc.gradient = Gradient.new()
		disc.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
		disc.gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
		var paint := StandardMaterial3D.new()
		paint.albedo_texture = disc
		paint.vertex_color_use_as_albedo = true
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		paint.billboard_keep_scale = true
		if glow:
			paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var quad := QuadMesh.new()
		quad.material = paint
		_quads[glow] = quad
	return _quads[glow]
