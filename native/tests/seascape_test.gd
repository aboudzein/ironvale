extends SceneTree
## The picture of a coast has to tell the truth: sand where somebody can step ashore,
## rock where nobody can, and level ground wherever a unit stands or a ship sails.
const Terrain = preload("res://game/terrain.gd")
const Definition = preload("res://contracts/map_definition.gd")
const Coastline = preload("res://client/terrain/coastline.gd")
const Relief = preload("res://client/terrain/relief.gd")
const Valley = preload("res://client/terrain/valley.gd")
const Looks = preload("res://tests/support/looks.gd")
const MAPS := ["res://maps/kestrel-sound.json", "res://tests/fixtures/bay.json"]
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
	var old := Relief.new()
	_check(old.coast == null and old._bulk.is_empty(), "A map without a sea pays for one")
	for path: String in MAPS:
		var map := Definition.parse(FileAccess.get_file_as_string(path))
		_check(not map.has("error"), "%s: %s" % [path, map.get("error", "")])
		Terrain.use_map(map)
		_shores(Relief.new(), map.id)
		_scene(map.id)
	_sound()
	print("Seascape: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _shores(relief: Relief, id: String) -> void:
	var lies := 0
	var flat := 0
	var wet := 0
	var coast := relief.coast
	for i in range(1, coast.shore.size() - 1):
		var piece: Array = coast.shore[i]
		var middle: Vector2 = (piece[0] + piece[1]) * 0.5
		var out: Vector2 = piece[4]
		var beach := Coastline.landable(middle * 100.0 / Terrain.GROUND, out)
		if not Terrain.inside((middle + out * 0.1) * 100.0 / Terrain.GROUND):
			continue
		_check(Terrain.water((middle + out * 0.1) * 100.0 / Terrain.GROUND), "%s: a shore faces inland" % id)
		# One kind turns into the other over a few steps, so ask only in the middle.
		if beach and minf(piece[2], piece[3]) < 0.2:
			lies += 1
		if not beach and maxf(piece[2], piece[3]) > 0.8:
			lies += 1
		if maxf(piece[2], piece[3]) < 0.01 and relief.elevation(middle - out * 0.45) < 0.2:
			flat += 1
	_check(lies == 0, "%s: %d pieces of shore look like what they aren't" % [id, lies])
	_check(flat <= coast.shore.size() * 0.06, "%s: %d pieces of cliff are no higher than a beach" % [id, flat])
	var lifted := 0
	for y in range(40, int(Terrain.WORLD.y), 57):
		for x in range(40, int(Terrain.WORLD.x), 61):
			var p := Vector2(x, y)
			var height := relief.elevation(p * Terrain.GROUND / 100.0)
			if Terrain.water(p):
				wet += int(Terrain.afloat(p, 40.0) and height > -0.085)
			elif not Terrain.blocked(p, 36.0) and absf(height) > 0.001:
				lifted += 1
	_check(wet == 0, "%s: land sticks out of the water in %d places where ships sail" % [id, wet])
	_check(lifted == 0, "%s: the ground isn't level in %d places where units stand" % [id, lifted])


## The sea and everything that floats in it take few draw calls and block nobody.
func _scene(id: String) -> void:
	var valley := Valley.new()
	root.add_child(valley)
	var extra := 1
	for type in ["Wreck", "Lighthouse", "Buoy", "Gull"]:
		for batch in Valley._batches.get(type, []):
			extra += 1 if type == "Gull" else 2
	_check(extra <= 10, "%s: the sea and its scenery take %d draw calls" % [id, extra])
	_check(valley.get_node("Water").mesh.material.shader == Valley.SEA, "%s: old water on a coast" % id)
	_check(valley._buoys.instance_count == Terrain.DEPOSITS.size(), "%s: a deposit has no buoy" % id)
	# Whoever rehearses the samples has rehearsed the map.
	var heap := Node3D.new()
	for piece in Valley.samples():
		heap.add_child(piece)
	var known := Looks.of(heap)
	heap.free()
	for type: String in Valley._batches:
		if type != "Gull":
			for node in valley.find_children(type + "*", "MultiMeshInstance3D", false, false):
				_check(known.has_all(Looks.of(node).keys()), "%s: nobody can rehearse %s" % [id, type])
	var other := Valley.new()
	root.add_child(other)
	valley.set_drilled(1)
	valley.set_drilled(99)
	_check(valley._buoys != other._buoys, "Drilling in one scene shows in another")
	valley.set_drilled(1, false)
	other.free()
	for batch in Valley._batches.get("Lighthouse", []):
		var at: Vector3 = batch.get_instance_transform(0).origin
		_check(Terrain.blocked(Vector2(at.x, at.z) * 100.0 / Terrain.GROUND, 0.0), "%s: the lighthouse stands in the way" % id)
	valley.free()


## What makes Kestrel Sound what it is.
func _sound() -> void:
	Terrain.use_map(Definition.parse(FileAccess.get_file_as_string(MAPS[0])))
	var wet := 0
	var cells := 0
	for y in range(20, int(Terrain.WORLD.y), 40):
		for x in range(20, int(Terrain.WORLD.x), 40):
			cells += 1
			wet += int(Terrain.water(Vector2(x, y)))
	var share := float(wet) / cells
	_check(share > 0.29 and share < 0.36, "The sea covers %.0f%% of the map" % (share * 100))
	var starts: Array = Terrain.current.starts
	for i in 2:
		_check(Terrain.shore(starts[i]).distance < 900, "Main start %d is too far from the water" % (i + 1))
		_check(Terrain.shore(starts[i + 2]).distance > 1000, "Inland start %d lies at the coast" % (i + 3))
	_check(Terrain.DEPOSITS.size() >= 4, "Too few offshore deposits")
	var valley := Valley.new()
	root.add_child(valley)
	_check(Valley._batches.has("Wreck") and Valley._batches.has("Lighthouse"), "The sound lost a landmark")
	# Nobody meets the wreck. Its hull reaches about a metre each way from the middle.
	for batch in Valley._batches.get("Wreck", []):
		var pose: Transform3D = batch.get_instance_transform(0)
		for reach in [-0.85, -0.4, 0.0, 0.4, 0.85]:
			var p: Vector3 = pose * Vector3(reach, 0, 0)
			_check(not Terrain.afloat(Vector2(p.x, p.z) * 100.0 / Terrain.GROUND, 36.0), "Ships sail through the wreck at %.2f" % reach)
	valley.free()
