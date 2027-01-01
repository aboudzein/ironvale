extends Node3D
## Cache one survey at a time. Existing scenes keep their own mesh references.
const Burns = preload("res://client/terrain/burns.gd")
const Detail = preload("res://client/terrain/detail.gd")
const Land = preload("res://game/terrain.gd")
const Relief = preload("res://client/terrain/relief.gd")
const Scenery = preload("res://client/terrain/scenery.gd")
const EARTH = preload("res://client/terrain/meadow.gdshader")
const STRAND = preload("res://client/terrain/strand.gdshader")
const SEA = preload("res://client/terrain/sea.gdshader")
const LAKE = preload("res://client/terrain/lake.gdshader")
const GRANITE = preload("res://client/terrain/granite.gdshader")
const OUTPOST = preload("res://client/terrain/outpost.gdshader")
const FOLIAGE = preload("res://client/terrain/foliage.gdshader")
const GULL = preload("res://client/terrain/gull.gdshader")
const Flotsam = preload("res://client/terrain/flotsam.gd")
const SURFACE = preload("res://client/terrain/textures/ground.webp")
const BUMPS = preload("res://client/terrain/textures/ground_normal.webp")
const MACRO = preload("res://client/terrain/textures/macro.webp")
const RIPPLE = preload("res://client/terrain/textures/ripple.webp")
const SPRAYS = preload("res://client/terrain/textures/foliage.webp")
# Too low to throw a shadow anyone would miss.
const LITTLE := ["Gull", "Block", "Grass", "Sward", "Sedge", "Shale", "Deadfall"]
# Horizontal reach from a root to the outer leaves, measured before scaling.
const SPREAD := {"Pine": 0.29, "Shrub": 0.44, "Deadfall": 0.52,
	"Grass": 0.06, "Sward": 0.06, "Sedge": 0.09, "Shale": 0.52}

## Triangles that are worth a draw call of their own. A small graphics chip would
## rather have more calls than triangles nobody sees.
static var _worth := 3000.0 if Detail.light else 18000.0

## A coast brings cliffs, reefs and breakers of its own. Inland it makes do with this
## share of the trees and stones, so that the whole map costs no more than another one.
const SHARE := 0.76

static var _revision := -1
# The land's tiles, as what is seen of each and what throws its shadow.
static var _ground := []
static var _water: PlaneMesh
static var _batches := {}
var ground_cover: Array[MultiMeshInstance3D] = []
# Who holds each lookout, and the one draw call that shows all of them.
var _posts: Array[bool] = []
var _outposts: MultiMesh
# The buoys over the offshore deposits, until somebody drills there.
var _buoys: MultiMesh
var _rng := RandomNumberGenerator.new()
var _placements := {}
var _grove_ground: Relief


func _ready() -> void:
	# Another match may have left its scars on the materials that this land shares.
	Burns.clear()
	if _ground.is_empty() or _revision != Land.revision:
		_batches.clear()
		_generate()
		_revision = Land.revision
	var land := Node3D.new()
	land.name = "Land"
	add_child(land)
	for tile: Array in _ground:
		var whole: bool = tile[0] == tile[1]
		_lay(land, tile[0], GeometryInstance3D.SHADOW_CASTING_SETTING_ON if whole else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		if tile[1] and not whole:
			_lay(land, tile[1], GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	var sea := MeshInstance3D.new()
	sea.name = "Water"
	sea.mesh = _water
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var center := Land.WORLD * Land.GROUND / 200.0
	sea.position = Vector3(center.x, -0.085, center.y)
	add_child(sea)
	for type in _batches:
		for batch in _batches[type]:
			var cluster := MultiMeshInstance3D.new()
			cluster.name = type
			cluster.multimesh = batch
			if type == "Station":
				# Posts change hands, and another scene may share this survey.
				_outposts = _batch(batch.mesh, batch.get_meta("places"), true)
				cluster.multimesh = _outposts
			elif type == "Buoy":
				_buoys = _batch(batch.mesh, batch.get_meta("places"))
				cluster.multimesh = _buoys
			var kind: String = type.rstrip("0123456789")
			if kind in LITTLE:
				cluster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if batch.has_meta("roots"):
				ground_cover.append(cluster)
			add_child(cluster)
	_posts.resize(Land.CAMPS.size())


static func _lay(land: Node3D, mesh: ArrayMesh, shadow: GeometryInstance3D.ShadowCastingSetting) -> void:
	var tile := MeshInstance3D.new()
	tile.mesh = mesh
	tile.cast_shadow = shadow
	land.add_child(tile)


func set_claimed(index: int, held := true) -> void:
	if index >= 0 and index < _posts.size():
		_posts[index] = held
		_outposts.set_instance_custom_data(index, Color(1.0 if held else 0.0, 0, 0, 0))


## A rig takes the place of the buoy. `index` is the deposit's in Terrain.DEPOSITS.
func set_drilled(index: int, drilled := true) -> void:
	if _buoys and index >= 0 and index < _buoys.instance_count:
		var at := Land.DEPOSITS[index] * Land.GROUND / 100.0
		_buoys.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * (0.0001 if drilled else 1.0)), Vector3(at.x, -2.0 if drilled else -0.085, at.y)))


## Ground that missiles and reactors have burnt stays burnt. Call it every frame with what
## side.craters() says.
func burn(craters: Array, clock: float) -> void:
	Burns.show(craters, clock)


func _generate() -> void:
	_rng.seed = 479
	var relief := Relief.new()
	_ground = relief.tiles()
	var earth := _paint(STRAND if relief.coast else EARTH)
	relief.dress(earth)
	Burns.dress(earth)
	for tile: Array in _ground:
		for mesh: ArrayMesh in tile:
			if mesh:
				mesh.surface_set_material(0, earth)
	_grove_ground = relief
	_woods()
	_grove_ground = null
	_minerals()
	_perimeter(relief)
	_grass(relief)
	if relief.coast:
		_beaches(relief)
		_cliffs(relief)
		_landmarks(relief)
	for point in Land.CAMPS:
		_add("Station", point * Land.GROUND / 100.0, Vector3.ONE, Color.WHITE, 0.0, _rng.randf_range(-0.66, -0.23))
	for trees in ["Pine0", "Pine1", "Pine2", "Pine3"]:
		for item in _placements.get(trees, []):
			var tree: Transform3D = item[0]
			relief.shade(Vector2(tree.origin.x, tree.origin.z), tree.origin.y + tree.basis.y.length() * 0.85)
	var water := _paint(SEA if relief.coast else LAKE)
	if relief.coast:
		water.set_shader_parameter("soundings", relief.soundings())
		water.set_shader_parameter("chart_map", relief.coast.chart())
		water.set_shader_parameter("chart_size", Vector2(relief.coast.size))
	else:
		water.set_shader_parameter("depth_map", relief.bathymetry())
	water.set_shader_parameter("cells", Vector2(relief.inner))
	water.set_shader_parameter("padding", float(relief.pad))
	water.set_shader_parameter("region", relief.region)
	water.set_shader_parameter("ripples", RIPPLE)
	_water = PlaneMesh.new()
	_water.size = Vector2.ONE * maxf(148.0, relief.region.length() * 4.0)
	_water.material = water
	var stone := _paint(GRANITE)
	var vein := _paint(GRANITE)
	vein.set_shader_parameter("gold", 1.0)
	var leaf := ShaderMaterial.new()
	leaf.shader = FOLIAGE
	leaf.set_shader_parameter("sprays", SPRAYS)
	leaf.set_shader_parameter("macro", MACRO)
	Burns.dress(leaf)
	var timber := leaf.duplicate() as ShaderMaterial
	timber.set_shader_parameter("upright", true)
	var lookout := ShaderMaterial.new()
	lookout.shader = OUTPOST
	var meshes := {
		"Station": Scenery.new(927).outpost(lookout),
		"Ore": Scenery.new(901).rock(vein, 1 if Detail.light else 2),
		"Grass": Scenery.new(412).tuft(leaf),
		"Sward": Scenery.new(97).tuft(leaf, 1),
		"Sedge": Scenery.new(55).tuft(leaf, 2),
		"Shrub": Scenery.new(318).shrub(leaf),
		"Deadfall": Scenery.new(77).deadfall(leaf),
	}
	for i in 5:
		meshes["Pine%d" % i] = Scenery.new(621 + i).pine(timber, i)
	for i in 3:
		meshes["Granite%d" % i] = Scenery.new(904 + i).rock(stone, 2 if Detail.light else 3)
		meshes["Boulder%d" % i] = Scenery.new(944 + i).rock(stone, 2)
	for type: String in ["Wreck", "Lighthouse", "Buoy"]:
		if _placements.has(type):
			var thing := Flotsam.new()
			thing.call(type.to_lower())
			meshes[type] = thing.finish()
	if _placements.has("Gull"):
		meshes["Gull"] = Scenery.new(1).gull(GULL)
	for i in 2:
		meshes["Shale%d" % i] = Scenery.new(622 + i).rock(stone, 1)
		if _placements.has("Block%d" % i):
			meshes["Block%d" % i] = Scenery.new(731 + i).rock(stone, 1)
	# Keep the number of batches in check at continental scale.
	var finest := clampf(relief.region.length() * 0.106, 5.5, 10.5)
	for type: String in _placements:
		if type == "Gull":
			# They fly where the shader sends them, so the box has to hold their rounds.
			var flock := _batch(meshes[type], _placements[type])
			flock.custom_aabb = AABB(Vector3(0, -1, 0), Vector3(relief.region.x, 4, relief.region.y)).grow(4.0)
			_batches[type] = [flock]
			continue
		if type == "Station" or type == "Buoy":
			# Each scene draws its own, so this only keeps what they need.
			var posts := MultiMesh.new()
			posts.mesh = meshes[type]
			posts.set_meta("places", _placements[type])
			_batches[type] = [posts]
			continue
		var spread: float = SPREAD.get(type.rstrip("0123456789"), 0.0)
		# Godot culls MultiMeshes as a unit. Regional groups avoid drawing the
		# whole forest in the closer tactical view. What grows thinly or has few
		# triangles comes in larger tiles, because there the call costs the most.
		var thin: float = _triangles(meshes[type]) * _placements[type].size() * finest * finest / (relief.region.x * relief.region.y)
		var size := finest * clampf(sqrt(_worth / maxf(thin, 1.0)), 1.0, 5.0)
		var tiles := {}
		for item in _placements[type]:
			var p: Vector3 = item[0].origin
			var tile := Vector2i((Vector2(p.x, p.z) / size + Vector2.ONE * 0.5).floor())
			if not tiles.has(tile):
				tiles[tile] = []
			tiles[tile].append(item)
		_batches[type] = []
		for group: Array in tiles.values():
			var batch := _batch(meshes[type], group)
			# Store compact CPU-side footprints to avoid reading back every
			# instance from the renderer when a new mission starts.
			if spread > 0.0:
				var roots := PackedVector3Array()
				for item: Array in group:
					var pose: Transform3D = item[0]
					roots.append(Vector3(pose.origin.x, pose.origin.z, spread * pose.basis.x.length()))
				batch.set_meta("roots", roots)
			_batches[type].append(batch)
	_placements.clear()


## One of everything that stands on the current map, in a small heap at the origin. The
## ground, the water and the gulls are in every picture from the first one on, but the
## graphics chip meets a wreck, a lighthouse or a rock only when somebody looks there.
## rehearsal.gd can show this once behind its curtain. The caller frees the nodes.
static func samples() -> Array[MultiMeshInstance3D]:
	var heap: Array[MultiMeshInstance3D] = []
	for type: String in _batches:
		if type == "Gull":
			continue
		var batch: MultiMesh = _batches[type][0]
		var piece := MultiMeshInstance3D.new()
		piece.name = type
		piece.multimesh = _batch(batch.mesh, [[Transform3D.IDENTITY, Color.WHITE]], type == "Station")
		if type.rstrip("0123456789") in LITTLE:
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		heap.append(piece)
	return heap


static func _triangles(mesh: ArrayMesh) -> int:
	var count := 0
	for i in mesh.get_surface_count():
		count += (mesh.surface_get_array_index_len(i) if mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_INDEX else mesh.surface_get_array_len(i)) / 3
	return count


## Every place is a pose and a tint. Lookouts also keep who holds them.
static func _batch(mesh: Mesh, places: Array, held := false) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = held
	batch.mesh = mesh
	batch.instance_count = places.size()
	for i in places.size():
		batch.set_instance_transform(i, places[i][0])
		batch.set_instance_color(i, places[i][1])
		if held:
			batch.set_instance_custom_data(i, Color(0, 0, 0, 0))
	return batch


func _add(type: String, point: Vector2, size: Vector3, tint := Color.WHITE, y := 0.0, angle := INF) -> void:
	if _grove_ground and absf(_grove_ground.elevation(point)) > 0.035:
		return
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
		# These woods can be driven through. Leave sight lines between the
		# taller crowns, with lower saplings and brush at the edge.
		var count := clampi(roundi(radius * radius * 10.5 * (SHARE if Land.coastal else 1.0)), 2, 38)
		var phase := _rng.randf() * TAU
		for i in count:
			var r := sqrt((i + 0.3) / count) * radius * 0.90
			var point := center + Vector2.from_angle(phase + i * 2.4 + _rng.randf_range(-0.2, 0.2)) * r
			var h := _rng.randf_range(0.68, 1.22) * (1.05 - 0.43 * r / radius)
			_tree(point, h)
		for i in ceili(radius * 4):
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
		for i in ceili(radius * 17):
			var edge := center + Vector2.from_angle(_rng.randf() * TAU) * radius * _rng.randf_range(0.8, 1.16)
			_add("Sward" if i % 3 == 0 else "Grass", edge, Vector3.ONE * _rng.randf_range(0.9, 1.7))


func _minerals() -> void:
	for p in Land.ROCKS:
		var at := Vector2(p.x, p.y) * Land.GROUND / 100.0
		var radius: float = p.z / 100.0
		if Land.water(Vector2(p.x, p.y)):
			_reef(at, radius)
			continue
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
	# Allocate samples by physical area, capping total work on custom maps.
	var samples := PackedFloat32Array()
	var total := 0.0
	for i in Land.EDGES.size():
		var edge: Vector4 = Land.EDGES[i]
		var r := Vector2(edge.z, edge.w) * Land.GROUND / 100.0
		var count := (r.x + r.y) * 12.0 if i in Land.LAKES else (r.x + r.y) * 3.4 + r.x * r.y * 4.6
		samples.append(count)
		total += count
	var density := minf(1.0, 5600.0 * (SHARE if Land.coastal else 1.0) / maxf(total, 1.0))
	for i in Land.EDGES.size():
		var count := ceili(samples[i] * density)
		var e: Vector4 = Land.EDGES[i]
		var at := Vector2(e.x, e.y) * Land.GROUND / 100.0
		var radius := Vector2(e.z, e.w) * Land.GROUND / 100.0
		if i in Land.LAKES:
			_shoreline(relief, at, radius, count)
			continue
		for j in count:
			var point := at + Vector2.from_angle(_rng.randf() * TAU) * radius * sqrt(_rng.randf_range(0.03, 0.95))
			_highland(relief, point)
	# Sample the offshore strip directly, even on very wide islands.
	var perimeter := relief.region.x + relief.region.y
	for j in ceili(perimeter * 2.6):
		var along := _rng.randf() * perimeter
		var offset := _rng.randf_range(0.02, 2.6)
		var p := Vector2(along, -offset) if along < relief.region.x else Vector2(-offset, along - relief.region.x)
		_highland(relief, p if j % 2 else relief.region - p)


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


func _shoreline(relief: Relief, at: Vector2, radius: Vector2, count: int) -> void:
	for j in count:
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
	var patches := mini(3600, roundi(relief.region.x * relief.region.y * 1.25))
	for i in (patches >> 1 if Detail.light else patches):
		var at := Vector2(_rng.randf(), _rng.randf()) * relief.region
		if absf(relief.elevation(at)) > 0.01 or relief.worn(at) > 0.35:
			continue
		for j in _rng.randi_range(2, 6):
			var tint := Color.WHITE.lerp(Color(1.35, 1.15, 0.9), _rng.randf() * 0.6)
			_add("Sward" if i % 5 == 0 else "Grass", _scatter(at, 0.24), Vector3.ONE * _rng.randf_range(0.6, 1.3), tint)


# The coast --------------------------------------------------------------------

## Dune grass where the sand ends, driftwood and shells on it, and reeds wherever the
## water is too quiet to keep them out.
func _beaches(relief: Relief) -> void:
	for piece: Array in relief.coast.shore:
		var soft: float = minf(piece[2], piece[3])
		if soft < 0.6:
			continue
		var a: Vector2 = piece[0]
		var b: Vector2 = piece[1]
		var inland: Vector2 = -piece[4]
		var length := a.distance_to(b)
		var still := relief.coast.exposure(a + piece[4] * 0.5) < 0.40
		for i in ceili(length * 7.0):
			var p: Vector2 = a.lerp(b, _rng.randf()) + inland * _rng.randf_range(1.35, 2.35)
			if relief.elevation(p) == 0.0:
				_add("Sward" if i % 3 else "Grass", p, Vector3.ONE * _rng.randf_range(0.8, 1.7), Color(1.55, 1.40, 1.0))
		for i in ceili(length * 1.6):
			var p: Vector2 = a.lerp(b, _rng.randf()) + inland * _rng.randf_range(0.25, 1.3)
			var w := _rng.randf_range(0.02, 0.06)
			_stone("Shale", 2, p, Vector3(w, w * 0.5, w), 0.0, Color(1.5, 1.42, 1.28))
		if _rng.randf() < 0.16:
			_add("Deadfall", a.lerp(b, _rng.randf()) + inland * _rng.randf_range(0.5, 1.0), Vector3.ONE * _rng.randf_range(0.35, 0.62), Color(1.9, 1.75, 1.55))
		if still and sin(a.x * 1.3 + a.y * 0.9) > 0.1:
			for i in ceili(length * 16.0):
				var p: Vector2 = a.lerp(b, _rng.randf()) - inland * _rng.randf_range(-0.10, 0.34)
				_add("Sedge", p, Vector3.ONE * _rng.randf_range(0.9, 1.7), Color.WHITE, minf(relief.elevation(p), -0.06))


## Blocks that have come off the cliffs lie in the surf, black with water.
func _cliffs(relief: Relief) -> void:
	for piece: Array in relief.coast.shore:
		if maxf(piece[2], piece[3]) > 0.35:
			continue
		var a: Vector2 = piece[0]
		var b: Vector2 = piece[1]
		var group := sin(a.x * 1.1 + a.y * 0.7) + sin(a.y * 1.7 - a.x * 0.4)
		for i in ceili(a.distance_to(b) * (2.6 if group > 0.2 else 0.9)):
			var w := _rng.randf_range(0.10, 0.34) * (1.25 if group > 0.9 else 1.0)
			var p: Vector2 = a.lerp(b, _rng.randf()) + piece[4] * _rng.randf_range(-0.02, 0.10 + w * 0.9)
			_stone("Block", 2, p, Vector3(w, w * _rng.randf_range(0.55, 0.95), w * 0.85), -0.085 - w * 0.22, Color(0.50, 0.49, 0.47))


func _reef(at: Vector2, radius: float) -> void:
	for i in 6:
		var width := radius * (1.25 if i == 0 else _rng.randf_range(0.42, 0.85))
		var point := at + Vector2.from_angle(i * 2.4 + at.x) * radius * sqrt(i / 6.0) * 0.85
		_stone("Granite" if i == 0 else "Boulder", 3, point, Vector3(width, width * (1.15 - i * 0.10), width * _rng.randf_range(0.74, 0.98)), -0.11, Color(0.62, 0.61, 0.59))


## One wreck on the busiest reef, one lighthouse on the most exposed rock, a buoy over
## every deposit, and gulls where the sand meets the cliffs.
func _landmarks(relief: Relief) -> void:
	for point: Vector2 in Land.DEPOSITS:
		_add("Buoy", point * Land.GROUND / 100.0, Vector3.ONE, Color.WHITE, -0.085)
	var reefs := []
	for rock: Vector3 in Land.ROCKS:
		if Land.water(Vector2(rock.x, rock.y)):
			reefs.append(Vector2(rock.x, rock.y) * Land.GROUND / 100.0)
	var crowd := []
	for at: Vector2 in reefs:
		var group := reefs.filter(func(other: Vector2) -> bool: return other.distance_to(at) < 2.4)
		if group.size() > crowd.size():
			crowd = group
	if crowd.size() > 1:
		var middle := Vector2.ZERO
		for at: Vector2 in crowd:
			middle += at / crowd.size()
		_add("Wreck", middle, Vector3.ONE, Color.WHITE, 0.0, -(crowd[0] - crowd[1]).angle())
	var best := -INF
	var head := Vector2.ZERO
	var flocks := []
	var pieces := relief.coast.shore
	for i in pieces.size():
		var piece: Array = pieces[i]
		var p: Vector2 = piece[0] - piece[4] * 0.95
		if maxf(piece[2], piece[3]) < 0.05 and Land.blocked(p * 100.0 / Land.GROUND, 0.0):
			var score := relief.coast.exposure(p) + relief.elevation(p) * 0.06
			if score > best and relief.elevation(p) > 0.25:
				best = score
				head = p
		elif piece[2] > 0.3 and piece[2] < 0.7 and flocks.all(func(other: Vector2) -> bool: return other.distance_to(piece[0]) > 6.0):
			flocks.append(piece[0])
	if best > -INF:
		for type: String in _placements:
			if type.begins_with("Pine") or type.begins_with("Shrub"):
				_placements[type] = _placements[type].filter(func(item: Array) -> bool:
					return Vector2(item[0].origin.x - head.x, item[0].origin.z - head.y).length() > 0.75)
		_add("Lighthouse", head, Vector3.ONE * 1.15, Color.WHITE, relief.elevation(head), -0.3)
	for home: Vector2 in flocks.slice(0, 12):
		var when := _rng.randf()
		for i in 7:
			# The tint tells the shader when, how wide and how high this one flies.
			_add("Gull", _scatter(home, 0.8), Vector3.ONE, Color(when + i * 0.006, _rng.randf(), _rng.randf(), _rng.randf()), 0.0, 0.0)
