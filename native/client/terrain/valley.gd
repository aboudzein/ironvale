extends Node3D
## Twin Lakes in metres. Share all static geometry between skirmishes.
const Land = preload("res://game/terrain.gd")
const Relief = preload("res://client/terrain/relief.gd")
const Scenery = preload("res://client/terrain/scenery.gd")
const FIELD = preload("res://assets/frontier.webp")
const EARTH = preload("res://client/terrain/meadow.gdshader")
const LAKE = preload("res://client/terrain/lake.gdshader")

static var _ground: ArrayMesh
static var _water: PlaneMesh
static var _batches := {}
static var _flags: Array[ArrayMesh] = []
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
			if type in ["Grass", "Shale"]:
				cluster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	var noise := FastNoiseLite.new()
	noise.seed = 128
	noise.frequency = 0.092
	noise.fractal_octaves = 3
	var grain := noise.get_seamless_image(256, 256)
	grain.generate_mipmaps()
	var grain_map := ImageTexture.create_from_image(grain)
	var grass := ShaderMaterial.new()
	grass.shader = EARTH
	grass.set_shader_parameter("grain", grain_map)
	grass.set_shader_parameter("field", FIELD)
	_ground = relief.mesh()
	_ground.surface_set_material(0, grass)
	var water := ShaderMaterial.new()
	water.shader = LAKE
	water.set_shader_parameter("depth_map", relief.bathymetry())
	water.set_shader_parameter("cells", Vector2(Relief.INNER))
	water.set_shader_parameter("padding", float(Relief.PAD))
	water.set_shader_parameter("region", Relief.REGION)
	water.set_shader_parameter("grain", grain_map)
	_water = PlaneMesh.new()
	_water.size = Vector2(148.0, 148.0)
	_water.material = water
	_woods()
	_minerals()
	_perimeter(relief)
	_grass(relief)
	for point in Land.CAMPS:
		_add("Station", point * Land.GROUND / 100.0, Vector3.ONE, Color.WHITE, 0.0, _rng.randf_range(-0.66, -0.23))
	var meshes := {
		"Station": Scenery.new(927).station(),
		"Pine": Scenery.new(621).pine(),
		"Granite": Scenery.new(904).rock(),
		"Shale": Scenery.new(622).rock(),
		"Ore": Scenery.new(901).rock(true),
		"Grass": Scenery.new(412).tuft(),
	}
	for type in _placements:
		# Godot culls MultiMeshes as a unit. Regional groups avoid drawing the
		# whole forest in the closer tactical view.
		var tiles := {}
		for item in _placements[type]:
			var p: Vector3 = item[0].origin
			var tile := Vector2i.ZERO
			if type in ["Pine", "Granite", "Shale", "Grass"]:
				tile = Vector2i((p.x + 3.0) / 11.2, (p.z + 3.0) / 10.6)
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


func _tree(at: Vector2, height: float, base := 0.0) -> void:
	var width := height * _rng.randf_range(0.78, 1.12)
	var tint := Color("e3faff").lerp(Color("fff9a8"), _rng.randf())
	_add("Pine", at, Vector3(width, height, width), tint, base)


func _woods() -> void:
	for zone in Land.GROVES:
		var center := Vector2(zone.x, zone.y) * Land.GROUND / 100.0
		var radius: float = zone.z / 100.0
		var count := maxi(5, roundi(radius * radius * 9))
		var phase := _rng.randf() * TAU
		for i in count:
			var r := sqrt(float(i) / count) * radius * 0.88
			var point := center + Vector2.from_angle(phase + i * 2.4) * r
			var h := _rng.randf_range(0.74, 1.31) * (1.20 - 0.48 * r / radius)
			_tree(point, h)
		for i in 15:
			var edge := center + Vector2.from_angle(TAU * i / 15.0) * radius * _rng.randf_range(0.84, 1.06)
			var w := _rng.randf_range(0.10, 0.34)
			_add("Shale", edge, Vector3(w, w * 0.66, w))
			_add("Grass", _scatter(edge,0.15), Vector3.ONE * 1.62)


func _minerals() -> void:
	for p in Land.ROCKS:
		var at := Vector2(p.x, p.y) * Land.GROUND / 100.0
		var radius: float = p.z / 100.0
		for i in 6:
			var width := radius * _rng.randf_range(0.66, 1.2)
			var point := at + Vector2.from_angle(i * 2.4) * radius * sqrt(i / 6.0) * 0.68
			_add("Granite", point, Vector3(width, width * (1.7 - i * 0.22), width * 0.84))
		_rubble(at, radius)
	for p in Land.ORE:
		var at: Vector2 = p * Land.GROUND / 100.0
		_rubble(at, 0.62)
		for i in 8:
			var point := at + Vector2.from_angle(i * 2.4) * sqrt(i / 8.0) * 0.46
			var h := (1.0 - i * 0.08) * _rng.randf_range(0.51, 0.88)
			_add("Granite", point, Vector3(0.49, h, 0.39), Color("dbc7af"))
			_add("Ore", _scatter(point,0.09), Vector3(0.34, h * 0.73, 0.29), Color.WHITE, h * 0.34)
		for i in 34:
			var point := _scatter(at, 0.67)
			var w := _rng.randf_range(0.05, 0.17)
			_add("Ore", point, Vector3(w, 1.3 * w, w), Color.WHITE, 0.35 * maxf(0, 1.0 - at.distance_to(point) / 0.53))


func _rubble(at: Vector2, radius: float) -> void:
	for i in 17:
		var w := _rng.randf_range(0.05, 0.22)
		_add("Shale", _scatter(at, radius + 0.13), Vector3(w, w * 0.68, w))


func _perimeter(relief: Relief) -> void:
	for i in Land.EDGES.size():
		var e: Vector4 = Land.EDGES[i]
		var at := Vector2(e.x, e.y) * Land.GROUND / 100.0
		var radius := Vector2(e.z, e.w) * Land.GROUND / 100.0
		var count := ceili((radius.x + radius.y) * 5.2)
		var lake := i in Relief.LAKES
		for j in count:
			var angle := TAU * j / count
			var offset := Vector2.from_angle(angle) * radius
			var point := at + offset * (_rng.randf_range(0.77, 0.98) if lake else _rng.randf_range(0.44, 0.98))
			var y := relief.elevation(point)
			if y < -0.42 or point.x < 0 or point.y < 0 or point.x > Relief.REGION.x or point.y > Relief.REGION.y:
				continue
			if not lake and y > 0.02 and _rng.randf() < 0.51:
				_tree(point, _rng.randf_range(0.55, 1.43), y - 0.14)
			else:
				var w := _rng.randf_range(0.31, 0.75 if lake else 1.13)
				_add("Granite", point, Vector3(w, w * (0.71 if lake else 1.21), w), Color.WHITE, y)


	for side in 4:
		for j in 85:
			var u := _rng.randf()
			var d := _rng.randf_range(0.0, 1.8)
			var p := Vector2(u * Relief.REGION.x, -d if side == 0 else Relief.REGION.y + d)
			if side >= 2:
				p = Vector2(-d if side == 2 else Relief.REGION.x + d, u * Relief.REGION.y)
			var h := relief.elevation(p)
			if h < -0.28:
				continue
			if h > 0.1 and _rng.randf() < 0.33:
				_tree(p, _rng.randf_range(0.64, 1.36), h - 0.1)
			else:
				var w := _rng.randf_range(0.3, 0.88)
				_add("Granite", p, Vector3(w, 0.78 * w, w), Color.WHITE, h)


func _grass(relief: Relief) -> void:
	for i in 1250:
		var at := Vector2(_rng.randf(), _rng.randf()) * Relief.REGION
		if absf(relief.elevation(at)) > 0.01:
			continue
		for j in _rng.randi_range(2, 5):
			var width := _rng.randf_range(0.44, 1.15)
			var color := Color("ffffd8") if i % 4 == 0 else Color("94c083")
			_add("Grass", _scatter(at, 0.16), Vector3.ONE * width, color)
