extends SceneTree
## Every model file is checked the moment it is added to its folder.
const Library = preload("res://client/models/library.gd")
const Forge = preload("res://client/models/forge.gd")
const Portraits = preload("res://client/ui/portraits.gd")
const MAX_TRIANGLES := 12000
const MAX_PARTS := 24
const ORIGINAL := ["hq", "power", "refinery", "district", "factory", "radar", "cannon", "gatling", "missile", "tesla", "barrage", "mortar", "shield"]
const STATES := [{}, {"working": true}, {"working": false}, {"working": true, "busy": "tank", "progress": 0.5},
	{"working": true, "shot_age": 0.05, "garrison": 2, "open": 1.0, "links": [Vector2(0.52, 0), Vector2(-0.52, 0)]}]
var _passed := 0
var _failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	for id in ORIGINAL:
		for style in ["vale", "cinder"]:
			var model := Library.structure(id, 2, style)
			_check(model.get_child_count() > 0 and Library.height(id, 2) > 0.5, "No model for " + id)
			model.free()
	for id in _files("structures"):
		_structure(id)
	for id in _files("units"):
		_squad(id)
	_line()
	_borrowed()
	print("Ironvale model library: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _files(folder: String) -> Array:
	var ids := []
	var path := "res://client/models/" + folder
	if not DirAccess.dir_exists_absolute(path):
		return ids
	for file in ResourceLoader.list_directory(path):
		if file.ends_with(".gd"):
			ids.append(file.trim_suffix(".gd"))
	return ids


func _meshes(model: Node3D) -> Array:
	return model.find_children("*", "MeshInstance3D", true, false)


func _pose(model: Node3D) -> Array:
	return _meshes(model).map(func(part): return [part.name, part.transform, part.visible])


func _structure(id: String) -> void:
	var roof := 0.0
	for level in [1, 2, 3]:
		var model := Library.structure(id, level)
		var twin := Library.structure(id, level)
		var rival := Library.structure(id, level, "cinder")
		var triangles := 0
		var top := 0.0
		for part: MeshInstance3D in _meshes(model):
			_check(twin.get_node(model.get_path_to(part)).mesh == part.mesh, "%s does not share its meshes" % id)
			var faces := part.mesh.get_faces()
			triangles += faces.size() / 3
			var sound := not faces.is_empty()
			for i in range(0, faces.size(), 3):
				var normal := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i])
				if not normal.is_finite() or normal.length_squared() < 1e-16:
					sound = false
					break
			_check(sound, "%s level %d, %s has broken faces" % [id, level, part.name])
			if part.visible:
				top = maxf(top, (part.transform * part.mesh.get_aabb()).end.y)
		_check(triangles <= MAX_TRIANGLES, "%s level %d uses %d triangles" % [id, level, triangles])
		_check(_meshes(model).size() <= MAX_PARTS, "%s level %d has too many parts" % [id, level])
		var said := Library.height(id, level)
		_check(said >= roof and said > 0.05, "%s should not shrink at level %d" % [id, level])
		_check(top > said * 0.6, "%s level %d is much lower than its stated roof" % [id, level])
		roof = said
		_check(rival.get_child_count() >= model.get_child_count(), "%s has no Union version" % id)
		for state: Dictionary in STATES:
			Library.animate(model, 3.7, state)
			var pose := _pose(model)
			Library.animate(model, 9.1, state)
			Library.animate(model, 3.7, state)
			_check(_pose(model) == pose, "%s level %d moves while the clock stands still" % [id, level])
		model.free()
		twin.free()
		rival.free()


func _squad(id: String) -> void:
	for style in ["vale", "cinder"]:
		var squad := Library.unit(id, 1, style)
		_check(squad.get_child_count() > 0, "No model for " + id)
		for doing in ["stand", "walk", "fire", "mend", "enter"]:
			for alive in [5, 3, 1]:
				Library.animate_unit(squad, {"doing": doing, "alive": alive, "speed": 0.95 if doing == "walk" else 0.0, "walked": 1.4, "aim": 0.5, "shot_age": 0.1, "phase": 0.2}, 2.0, 0.05)
		squad.free()


func _line() -> void:
	for style in ["vale", "cinder"]:
		var hall := Library.structure("factory", 2, style)
		Library.animate(hall, 1.0, {"working": true, "busy": "tank", "progress": 0.4})
		_check(hall.has_node("Workpiece"), "The line shows no vehicle")
		Library.animate(hall, 2.0, {"working": true, "busy": "", "progress": 0.0})
		_check(not hall.has_node("Workpiece"), "A finished vehicle stayed on the line")
		hall.free()


# A pack's weapon takes a built-in look, on the field and on its card.
func _borrowed() -> void:
	var cards := Portraits.new()
	root.add_child(cards)
	_check(cards.building("harbor.watch") == null and not cards.is_processing(), "A card waited for a model nobody has")
	Library.sprites["harbor.watch"] = "cannon"
	cards.building("harbor.watch")
	cards._process(0.0)
	_check(cards.building("harbor.watch") != null, "A pack's card has no picture")
	for look in ["cannon", "missile"]:
		Library.sprites["harbor.watch"] = look
		Library.tints.clear()
		var plain := Library.structure("harbor.watch")
		Library.tints["harbor.watch"] = Color("79edcf")
		var painted := Library.structure("harbor.watch")
		_check(_meshes(plain)[0].mesh != _meshes(painted)[0].mesh, "A pack's %s ignored its paint" % look)
		plain.free()
		painted.free()
	Library.sprites.clear()
	Library.tints.clear()
	cards.free()
