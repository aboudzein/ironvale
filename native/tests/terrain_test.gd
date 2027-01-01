extends SceneTree
## Run headless for map and footprint tests, or with a renderer to also
## check that actual MultiMesh transforms disappear and return.
const Terrain = preload("res://game/terrain.gd")
const Valley = preload("res://client/terrain/valley.gd")
const Relief = preload("res://client/terrain/relief.gd")
const Streets = preload("res://client/terrain/streets.gd")
const Camera = preload("res://client/input/camera.gd")
const Cargo = preload("res://client/world/cargo.gd")
const HIGHLAND = preload("res://maps/highland-reach.json")
var _passed := 0
var _failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var twin := Terrain.current
	var first := _survey()
	_clearings(first)
	Terrain.use_map(Terrain.decode(HIGHLAND.data))
	var highland := _survey()
	_economy(highland)
	_check(_tiles(first) != _tiles(highland), "A new survey replaces cached relief")
	_level_ground(highland)
	_check(first.get_node("Water").position != highland.get_node("Water").position, "Existing scenes keep their own water")
	highland.free()
	_custom_map()
	Terrain.use_map(twin)
	var again := _survey()
	_check(again._posts.size() == first._posts.size(), "Returning to Twin Lakes restores its lookouts")
	again.free()
	first.free()
	print("Ironvale terrain: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _survey() -> Valley:
	var valley := Valley.new()
	root.add_child(valley)
	var water: MeshInstance3D = valley.get_node("Water")
	var end := Camera.ground(Terrain.WORLD)
	var bounds := AABB()
	var corners := 0
	for mesh: ArrayMesh in _tiles(valley):
		bounds = bounds.merge(mesh.get_aabb())
		corners += mesh.surface_get_array_len(0)
	_check(bounds.position.x < 0 and bounds.position.z < 0 and bounds.end.x > end.x and bounds.end.z > end.z,
		"Land extends past all four map edges")
	_check(corners < 200000, "Terrain grid fits its vertex budget")
	_check(water.position.is_equal_approx(Camera.ground(Terrain.WORLD * 0.5, -0.085))
		and water.mesh.size.x >= end.length() * 3, "Water covers a rotated overview")
	_check(valley._posts.size() == Terrain.CAMPS.size(), "One pennant per authored lookout")
	return valley


## What stands around on the map must not cost a draw call for every piece.
func _economy(valley: Valley) -> void:
	var nodes := valley.find_children("*", "GeometryInstance3D", true, false)
	_check(nodes.size() < 1000, "The land takes %d nodes" % nodes.size())
	var posts := nodes.filter(func(node: Node) -> bool: return node is MultiMeshInstance3D and node.multimesh == valley._outposts)
	_check(posts.size() == 1 and posts[0].multimesh.instance_count == Terrain.CAMPS.size() and posts[0].multimesh.mesh.get_surface_count() == 1,
		"All lookouts share a draw call")
	var other := Valley.new()
	root.add_child(other)
	valley.set_claimed(1)
	_check(valley._posts[1] and not valley._posts[0] and not other._posts[1] and valley._outposts != other._outposts, "One lookout changed hands in every scene")
	valley.set_claimed(1, false)
	_check(not valley._posts[1], "A lookout cannot be lost again")
	valley.set_claimed(Terrain.CAMPS.size())
	other.free()
	var crate := Cargo.create_box()
	var twin := Cargo.create_box()
	_check(crate is MeshInstance3D and crate.get_child_count() == 0 and crate.mesh == twin.mesh and crate.mesh.get_surface_count() == 1, "Supplies are one shared piece")
	crate.free()
	twin.free()


## The meshes of the land that can be seen, without those that only throw a shadow.
func _tiles(valley: Valley) -> Array:
	return valley.get_node("Land").get_children().filter(func(tile: MeshInstance3D) -> bool:
		return tile.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY).map(func(tile: MeshInstance3D) -> Mesh: return tile.mesh)


## Level ground takes few triangles and throws no shadow, and no tile ends in a seam.
func _level_ground(valley: Valley) -> void:
	var relief := Relief.new()
	var tiles := _tiles(valley)
	var full := relief._grid.x * relief._grid.y * 2
	var triangles := 0
	var largest := 0
	var joints := {}
	var flat := true
	var start := Vector2(INF, INF)
	var end := -start
	for mesh: ArrayMesh in tiles:
		var rows := mesh.surface_get_arrays(0)
		var points: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = rows[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = rows[Mesh.ARRAY_INDEX]
		triangles += indices.size() / 3
		largest = maxi(largest, indices.size() / 3)
		for i in points.size():
			flat = flat and absf(relief.elevation(Vector2(points[i].x, points[i].z)) - points[i].y) < 0.002
			start = start.min(Vector2(points[i].x, points[i].z))
			end = end.max(Vector2(points[i].x, points[i].z))
		for i in range(0, indices.size(), 3):
			for edge in 3:
				var a := points[indices[i + edge]]
				var b := points[indices[i + (edge + 1) % 3]]
				# The triangle on the other side takes this edge the other way around,
				# between the very same corners.
				if not joints.erase([b, a]):
					joints[[a, b]] = true
	_check(triangles < full * 0.4 and largest < triangles * 0.2, "The land takes %d triangles, up to %d in a tile" % [triangles, largest])
	_check(flat, "A tile leaves the lie of the land")
	var open := 0
	for edge: Array in joints:
		var on_rim := false
		for axis in [0, 2]:
			for side in [start, end]:
				var limit: float = side.x if axis == 0 else side.y
				on_rim = on_rim or (edge[0][axis] == limit and edge[1][axis] == limit)
		open += int(not on_rim)
	_check(open == 0, "%d edges inside the land have nothing on the other side" % open)
	# Level tiles throw no shadow, and a mixed one has a mesh of its own for that.
	var land := valley.get_node("Land").get_children()
	var quiet := land.filter(func(tile: MeshInstance3D) -> bool: return tile.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var shades := land.filter(func(tile: MeshInstance3D) -> bool: return tile.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	_check(quiet.size() > shades.size() and not shades.is_empty() and land.size() <= tiles.size() * 2, "%d tiles throw no shadow beside %d that only do" % [quiet.size(), shades.size()])


func _custom_map() -> void:
	var raw: Dictionary = Terrain.DEFAULT.data.duplicate(true)
	raw.world = [16384, 12288]
	raw.edges = [[13005, 10901, 400, 310], [3000, 9400, 530, 325]]
	raw.lakes = [0]
	raw.camps = []
	raw.roads = [[[4500, 3200], [14000, 3200]]]
	Terrain.use_map(Terrain.decode(raw))
	var relief := Relief.new()
	_check(relief.elevation(Vector2(13005, 10901) * Terrain.GROUND / 100) < -0.8, "Authored lake lies below the water")
	_check(relief.elevation(Vector2(3000, 9400) * Terrain.GROUND / 100) > 0.5, "Other edges form ridges")
	_check(relief.worn(Vector2(9000, 3200) * Terrain.GROUND / 100) > 0.5, "Survey roads use the active map")
	_check(relief.elevation(Vector2(9000, 3200) * Terrain.GROUND / 100) == 0.0, "Open ground stays on the orders plane")
	_survey().free()


func _clearings(valley: Valley) -> void:
	var streets := Streets.new()
	root.add_child(streets)
	streets.index_cover(valley.ground_cover)
	var center := Vector2(Terrain.GROVES[0].x, Terrain.GROVES[0].y)
	_check(not Terrain.blocked(center, 80), "A grove is buildable")
	streets.preview(center, 80)
	var clearing := streets._provisional.keys()
	_check(clearing.any(func(plant): return plant.reach > 0.12), "Preview clears trees as well as grass")
	_transforms(streets, clearing, true)
	streets.preview(center + Vector2(380, 0), 80)
	_transforms(streets, clearing, false)
	streets.preview()
	_check(streets._provisional.is_empty(), "Canceling a preview leaves no temporary clearing")
	streets.rebuild([{"sprite": "hq", "pos": center, "radius": 80}], false)
	_check(streets._trimmed.size() == clearing.size(), "Classic clears the same lot as the preview")
	streets.preview(center, 135)
	streets.preview()
	_transforms(streets, clearing, true)
	var fresh := Valley.new()
	root.add_child(fresh)
	if not clearing.is_empty():
		var slot := valley.ground_cover.find(clearing.front().cluster)
		_check(fresh.ground_cover[slot].multimesh == streets._sources[valley.ground_cover[slot]],
			"Fresh scenes receive the unmodified batch in the cleared area")
	_check(_tiles(fresh) == _tiles(valley), "Repeated surveys reuse static terrain")
	fresh.free()
	streets.rebuild([], false)
	_check(streets._trimmed.is_empty(), "Selling restores all vegetation")
	_transforms(streets, clearing, false)
	# Drive a service lane through a second grove, with both lots outside its center.
	var lots := [{"sprite": "hq", "pos": Vector2(2042, 1660), "radius": 63},
		{"sprite": "factory", "pos": Vector2(2298, 1660), "radius": 60}]
	streets.rebuild(lots, false)
	var bare := streets._trimmed.size()
	_check(streets._surface.mesh == null, "Classic has no automatic streets")
	streets.rebuild(lots, true)
	_check(streets._surface.mesh != null and streets._trimmed.size() > bare, "No Rush clears additional space along the road")
	_transforms(streets, streets._trimmed.keys(), true)
	streets.rebuild([], true)
	_check(streets._surface.mesh == null and streets._trimmed.is_empty(), "Demolition removes the pavement and restores the verge")
	streets.rebuild(lots, true)
	streets.index_cover(valley.ground_cover)
	_check(streets._surface.mesh == null and streets._trimmed.is_empty(), "A new survey starts with an empty layout")
	_transforms(streets, clearing, false)
	streets.free()


func _transforms(streets: Streets, plants: Array, hidden: bool) -> void:
	if not streets._render:
		return
	var matches := true
	for plant in plants:
		var pose: Transform3D = plant.cluster.multimesh.get_instance_transform(plant.slot)
		var original: Transform3D = streets._sources[plant.cluster].get_instance_transform(plant.slot)
		matches = matches and (pose.origin.y < -1.0 and original.origin.y > -1.0 if hidden else pose.is_equal_approx(original))
	_check(matches, "Only local plant transforms change and the original poses return")
