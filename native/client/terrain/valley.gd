extends Node3D
## Twin Lakes in metres. Share all static geometry between skirmishes.
const Detail = preload("res://client/terrain/detail.gd")
const Land = preload("res://game/terrain.gd")
const Relief = preload("res://client/terrain/relief.gd")
const Scenery = preload("res://client/terrain/scenery.gd")
const EARTH = preload("res://client/terrain/meadow.gdshader")
const LAKE = preload("res://client/terrain/lake.gdshader")
const GRANITE = preload("res://client/terrain/granite.gdshader")
const FOLIAGE = preload("res://client/terrain/foliage.gdshader")
const SURFACE = preload("res://client/terrain/textures/ground.webp")
const BUMPS = preload("res://client/terrain/textures/ground_normal.webp")
const MACRO = preload("res://client/terrain/textures/macro.webp")
const RIPPLE = preload("res://client/terrain/textures/ripple.webp")
const SPRAYS = preload("res://client/terrain/textures/foliage.webp")
const LITTLE := ["Grass", "Sward", "Sedge", "Shale"]

static var _ground: ArrayMesh
static var _water: PlaneMesh
static var _batches := {}
static var _flags: Array[ArrayMesh] = []
var ground_cover: Array[MultiMeshInstance3D] = []
var _posts: Array[MeshInstance3D] = []
var _rng := RandomNumberGenerator.new()
var _placements := {}


func _ready() -> void:
	if not _ground:
		_generate()
	var land := MeshInstance3D.new()
	land.name = "Land"
	land.mesh = _ground
	add_child(land)
	var sea := MeshInstance3D.new()
	sea.name = "Water"
	sea.mesh = _water
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea.position = Vector3(Relief.REGION.x * 0.5, -0.085, Relief.REGION.y * 0.5)
	add_child(sea)
	for type in _batches:
		for batch in _batches[type]:
			var cluster := MultiMeshInstance3D.new()
			cluster.name = type
			cluster.multimesh = batch
			if type.rstrip("0123456789") in LITTLE:
				cluster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				ground_cover.append(cluster)
			add_child(cluster)
	for i in Land.CAMPS.size():
		var marker := MeshInstance3D.new()
		marker.name = "Lookout%d" % i
		marker.mesh = _flags[0]
		marker.transform = _batches.Station[0].get_instance_transform(i)
		add_child(marker)
		_posts.append(marker)


func set_claimed(index: int) -> void:
	if index >= 0 and index < _posts.size():
		_posts[index].mesh = _flags[1]


func _generate() -> void:
	_rng.seed = 479
	var relief := Relief.new()
	_ground = relief.mesh()
	_ground.surface_set_material(0, _paint(EARTH))
	_woods()
	_minerals()
	_perimeter(relief)
	_grass(relief)
	for point in Land.CAMPS:
		_add("Station", point * Land.GROUND / 100.0, Vector3.ONE, Color.WHITE, 0.0, _rng.randf_range(-0.66, -0.23))
	for trees in ["Pine0", "Pine1", "Pine2", "Pine3"]:
		for item in _placements.get(trees, []):
			var tree: Transform3D = item[0]
			relief.shade(Vector2(tree.origin.x, tree.origin.z), tree.origin.y + tree.basis.y.length() * 0.85)
	var water := _paint(LAKE)
	water.set_shader_parameter("depth_map", relief.bathymetry())
	water.set_shader_parameter("cells", Vector2(Relief.INNER))
	water.set_shader_parameter("padding", float(Relief.PAD))
	water.set_shader_parameter("region", Relief.REGION)
	water.set_shader_parameter("ripples", RIPPLE)
	_water = PlaneMesh.new()
	_water.size = Vector2(148.0, 148.0)
	_water.material = water
	var stone := _paint(GRANITE)
	var vein := _paint(GRANITE)
	vein.set_shader_parameter("gold", 1.0)
	var leaf := ShaderMaterial.new()
	leaf.shader = FOLIAGE
	leaf.set_shader_parameter("sprays", SPRAYS)
	leaf.set_shader_parameter("macro", MACRO)
	var meshes := {
		"Station": Scenery.new(927).station(),
		"Ore": Scenery.new(901).rock(vein, 1 if Detail.light else 2),
		"Grass": Scenery.new(412).tuft(leaf),
		"Sward": Scenery.new(97).tuft(leaf, 1),
		"Sedge": Scenery.new(55).tuft(leaf, 2),
		"Shrub": Scenery.new(318).shrub(leaf),
		"Deadfall": Scenery.new(77).deadfall(leaf),
	}
	for i in 5:
		meshes["Pine%d" % i] = Scenery.new(621 + i).pine(leaf, i)
	for i in 3:
		meshes["Granite%d" % i] = Scenery.new(904 + i).rock(stone, 2 if Detail.light else 3)
		meshes["Boulder%d" % i] = Scenery.new(944 + i).rock(stone, 2)
	for i in 2:
		meshes["Shale%d" % i] = Scenery.new(622 + i).rock(stone, 1)
	for type in _placements:
		# Godot culls MultiMeshes as a unit. Regional groups avoid drawing the
		# whole forest in the closer tactical view.
		var tiles := {}
		for item in _placements[type]:
			var p: Vector3 = item[0].origin
			var tile := Vector2i.ZERO
			if type != "Station":
				tile = Vector2i((p.x + 3.0) / 5.6, (p.z + 3.0) / 5.3)
			if not tiles.has(tile):
				tiles[tile] = []
			tiles[tile].append(item)
		_batches[type] = []
		for group: Array in tiles.values():
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.use_colors = true
			batch.mesh = meshes[type]
			batch.instance_count = group.size()
			for i in group.size():
				batch.set_instance_transform(i, group[i][0])
				batch.set_instance_color(i, group[i][1])
			_batches[type].append(batch)
	_placements.clear()
	for state in [false, true]:
		_flags.append(Scenery.new(72).pennant(state))


func _add(type: String, point: Vector2, size: Vector3, tint := Color.WHITE, y := 0.0, angle := INF) -> void:
	var yaw := _rng.randf() * TAU if is_inf(angle) else angle
	var axes := Basis(Vector3.UP, yaw) * Basis.from_scale(size)
	var transform3d := Transform3D(axes, Vector3(point.x, y, point.y))
	if not _placements.has(type):
		_placements[type] = []
	_placements[type].append([transform3d, tint])


func _scatter(at: Vector2, radius: float) -> Vector2:
	return at + Vector2.from_angle(_rng.randf() * TAU) * (radius * sqrt(_rng.randf()))


func _paint(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("surface", SURFACE)
	material.set_shader_parameter("bumps", BUMPS)
	material.set_shader_parameter("macro", MACRO)
	return material


func _tree(at: Vector2, height: float, base := 0.0) -> void:
	var pick := _rng.randf()
	var form := 0
	if height < 0.62:
		form = 2
	elif pick > 0.97:
		form = 4
	elif pick > 0.83:
		form = 3
	elif pick > 0.46:
		form = 1
	var width := height * _rng.randf_range(0.86, 1.22)
	var tint := Color(0.80, 0.94, 1.0).lerp(Color(1.24, 1.12, 0.82), _rng.randf()) * _rng.randf_range(0.82, 1.14)
	_add("Pine%d" % form, at, Vector3(width, height, width), Color(tint, 1.0), base)


func _stone(kind: String, forms: int, at: Vector2, size: Vector3, y := 0.0, tint := Color.WHITE) -> void:
	var shade := _rng.randf_range(0.80, 1.14)
	_add(kind + str(_rng.randi() % forms), at, size, Color(tint.r * shade, tint.g * shade, tint.b * shade), y)


func _woods() -> void:
	for zone in Land.GROVES:
		var center := Vector2(zone.x, zone.y) * Land.GROUND / 100.0
		var radius: float = zone.z / 100.0
		var count := maxi(9, roundi(radius * radius * 17))
		var phase := _rng.randf() * TAU
		for i in count:
			var r := sqrt((i + 0.3) / count) * radius * 0.90
			var point := center + Vector2.from_angle(phase + i * 2.4 + _rng.randf_range(-0.2, 0.2)) * r
			var h := _rng.randf_range(0.80, 1.52) * (1.12 - 0.42 * r / radius)
			_tree(point, h)
		for i in ceili(radius * 7):
			var edge := center + Vector2.from_angle(_rng.randf() * TAU) * radius * _rng.randf_range(0.78, 1.0)
			_tree(edge, _rng.randf_range(0.24, 0.56))
		for i in ceili(radius * 6):
			var edge := center + Vector2.from_angle(_rng.randf() * TAU) * radius * _rng.randf_range(0.70, 1.0)
			_add("Shrub", edge, Vector3.ONE * _rng.randf_range(0.34, 0.72))
		for i in 2:
			var edge := center + Vector2.from_angle(_rng.randf() * TAU) * radius * 0.86
			_add("Deadfall", edge, Vector3.ONE * _rng.randf_range(0.5, 0.86))
		for i in 13:
			var edge := center + Vector2.from_angle(TAU * i / 13.0 + _rng.randf()) * radius * _rng.randf_range(0.74, 1.04)
			var w := _rng.randf_range(0.06, 0.25)
			_stone("Shale", 2, edge, Vector3(w, w * 0.7, w))
		for i in ceili(radius * 26):
			var edge := center + Vector2.from_angle(_rng.randf() * TAU) * radius * _rng.randf_range(0.8, 1.16)
			_add("Sward" if i % 3 == 0 else "Grass", edge, Vector3.ONE * _rng.randf_range(0.9, 1.7))


func _minerals() -> void:
	for p in Land.ROCKS:
		var at := Vector2(p.x, p.y) * Land.GROUND / 100.0
		var radius: float = p.z / 100.0
		for i in 7:
			var width := radius * (1.55 if i == 0 else _rng.randf_range(0.52, 1.02))
			var point := at + Vector2.from_angle(i * 2.4 + p.x) * radius * sqrt(i / 7.0) * 0.72
			_stone("Granite", 3, point, Vector3(width, width * (1.18 - i * 0.07), width * _rng.randf_range(0.74, 0.98)))
		_rubble(at, radius)
		for i in 5:
			_add("Shrub", at + Vector2.from_angle(_rng.randf() * TAU) * radius * 0.95, Vector3.ONE * _rng.randf_range(0.25, 0.5))
	for p in Land.ORE:
		var at: Vector2 = p * Land.GROUND / 100.0
		_rubble(at, 0.62)
		for i in 8:
			var point := at + Vector2.from_angle(i * 2.4) * sqrt(i / 8.0) * 0.46
			var h := (1.0 - i * 0.08) * _rng.randf_range(0.56, 0.86)
			_stone("Boulder", 3, point, Vector3(0.56, h, 0.46), 0.0, Color(0.95, 0.80, 0.62))
			_add("Ore", _scatter(point, 0.09), Vector3(0.42, h * 0.74, 0.36), Color.WHITE, h * 0.30)
		for i in 38:
			var point := _scatter(at, 0.67)
			var w := _rng.randf_range(0.05, 0.19)
			_add("Ore", point, Vector3(w, 1.1 * w, w), Color.WHITE, 0.33 * maxf(0, 1.0 - at.distance_to(point) / 0.53))


func _rubble(at: Vector2, radius: float) -> void:
	for i in 34:
		var w := _rng.randf_range(0.03, 0.11) if i % 3 else _rng.randf_range(0.10, 0.24)
		var ring := at + Vector2.from_angle(_rng.randf() * TAU) * radius * _rng.randf_range(0.62, 1.16)
		_stone("Shale", 2, ring, Vector3(w, w * 0.75, w))
	for i in 12:
		var ring := at + Vector2.from_angle(_rng.randf() * TAU) * radius * _rng.randf_range(0.9, 1.25)
		_add("Grass", ring, Vector3.ONE * _rng.randf_range(0.9, 1.5))


func _slope(relief: Relief, at: Vector2) -> float:
	return Vector2(relief.elevation(at + Vector2(0.14, 0)) - relief.elevation(at - Vector2(0.14, 0)),
		relief.elevation(at + Vector2(0, 0.14)) - relief.elevation(at - Vector2(0, 0.14))).length() / 0.28


func _perimeter(relief: Relief) -> void:
	for i in Land.EDGES.size():
		var e: Vector4 = Land.EDGES[i]
		var at := Vector2(e.x, e.y) * Land.GROUND / 100.0
		var radius := Vector2(e.z, e.w) * Land.GROUND / 100.0
		if i in Relief.LAKES:
			_shoreline(relief, at, radius)
			continue
		for j in ceili((radius.x + radius.y) * 3.4 + radius.x * radius.y * 4.6):
			var point := at + Vector2.from_angle(_rng.randf() * TAU) * radius * sqrt(_rng.randf_range(0.03, 0.95))
			_highland(relief, point)
	for j in 620:
		var margin := 2.6
		var p := Vector2(_rng.randf_range(-margin, Relief.REGION.x + margin), _rng.randf_range(-margin, Relief.REGION.y + margin))
		if not Rect2(Vector2.ZERO, Relief.REGION).has_point(p):
			_highland(relief, p)


func _highland(relief: Relief, point: Vector2) -> void:
	# Trees root on benches and lee slopes. Bare rock is left to the cliffs.
	var y := relief.elevation(point)
	if y < -0.06:
		return
	var steep := _slope(relief, point)
	if y > 0.02 and steep < 1.7 and _rng.randf() < 0.92 - steep * 0.3:
		_tree(point, _rng.randf_range(0.50, 1.42) * (1.0 - 0.12 * y), y - 0.05)
		if _rng.randf() < 0.3:
			_add("Shrub", _scatter(point, 0.25), Vector3.ONE * _rng.randf_range(0.3, 0.6), Color.WHITE, y - 0.03)
	elif _rng.randf() < 0.40:
		var w := _rng.randf_range(0.16, 0.66)
		_stone("Boulder", 3, point, Vector3(w, w * _rng.randf_range(0.62, 1.05), w * 0.86), y - w * 0.14)
		for k in 3:
			var chip := _scatter(point, w * 0.85)
			var s := _rng.randf_range(0.05, 0.16)
			_stone("Shale", 2, chip, Vector3(s, s * 0.8, s), relief.elevation(chip))


func _shoreline(relief: Relief, at: Vector2, radius: Vector2) -> void:
	for j in ceili((radius.x + radius.y) * 12.0):
		var angle := _rng.randf() * TAU
		var point := at + Vector2.from_angle(angle) * (radius + Vector2.ONE * _rng.randf_range(-0.46, 0.10))
		var y := relief.elevation(point)
		if y < -0.52 or y > 0.05:
			continue
		# Rocks gather in natural groups with open beach in between.
		var group := sin(point.x * 1.7 + point.y * 0.6) + sin(point.y * 2.1 - point.x * 0.5)
		if group > 0.35 and _rng.randf() < 0.42:
			var w := _rng.randf_range(0.14, 0.52)
			_stone("Boulder", 3, point, Vector3(w, w * 0.66, w * 0.85), y - w * 0.04, Color(0.86, 0.90, 0.94))
		elif group < -0.5 and y > -0.24:
			for k in 3:
				_add("Sedge", _scatter(point, 0.14), Vector3.ONE * _rng.randf_range(0.7, 1.3), Color.WHITE, y)
		elif y > -0.3:
			var w := _rng.randf_range(0.04, 0.15)
			_stone("Shale", 2, point, Vector3(w, w * 0.6, w), y)


func _grass(relief: Relief) -> void:
	for i in (850 if Detail.light else 1700):
		var at := Vector2(_rng.randf(), _rng.randf()) * Relief.REGION
		if absf(relief.elevation(at)) > 0.01 or relief.worn(at) > 0.35:
			continue
		for j in _rng.randi_range(2, 6):
			var tint := Color.WHITE.lerp(Color(1.35, 1.15, 0.9), _rng.randf() * 0.6)
			_add("Sward" if i % 5 == 0 else "Grass", _scatter(at, 0.24), Vector3.ONE * _rng.randf_range(0.6, 1.3), tint)
