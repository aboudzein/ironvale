extends SceneTree
## What is drawn together must still look and move like separate things: the parts
## of a building, the flags and shades of a base, and the soldiers of an army.
const Coat = preload("res://client/models/coat.gd")
const Company = preload("res://client/models/company.gd")
const Details = preload("res://client/world/details.gd")
const Portraits = preload("res://client/ui/portraits.gd")
const Library = preload("res://client/models/library.gd")
const Twin = preload("res://client/models/twin.gd")
const Whole = preload("res://client/models/whole.gd")
const KINDS := ["hq", "power", "refinery", "district", "factory", "radar", "cannon", "gatling", "missile", "tesla", "barrage",
	"mortar", "shield", "yard", "barracks", "depot", "bunker", "bureau", "lab", "veil", "freight",
	"airfield", "flak", "skyguard", "shipyard", "coastal", "offshore", "silo", "reactor", "bastion", "satellite", "interceptor"]
const STATES := [{"working": true}, {"working": false}, {"working": true, "busy": "tank", "progress": 0.55, "garrison": 3, "shot_age": 0.1, "aim": 1.0},
	{"working": true, "hackers": 2, "project": "mining", "progress": 0.3},
	{"working": true, "pads": ["ready", "arming", "away", "", "arming", "ready"], "armed": [1.0, 0.4, 0.0, 0.0, 0.8, 1.0], "door": 0.5, "rounds": 0, "reload": 0.6},
	{"working": true, "busy": "frigate", "progress": 0.6, "open": 0.8},
	{"working": true, "progress": 0.98, "doors": 0.8, "rise": 0.6},
	{"working": true, "load": 0.7, "ready": 0.6, "open": 0.5},
	{"working": true, "ready": 0.4, "rounds": 2, "reload": 0.5}]
var _passed := 0
var _failed := 0


func _check(ok: bool, why: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(why)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for style in ["vale", "cinder"]:
		for kind in KINDS:
			for level in [1, 3]:
				_building(kind, level, style)
				_far(kind, level, style)
	_turret()
	_cards()
	_strip()
	_lines()
	_base()
	_army()
	_check(Twin._sets.is_empty() and Company._armies.is_empty(), "Rows outlived whoever stood in them")
	print("Draws: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _parts(model: Node3D) -> Array:
	return model.find_children("*", "MeshInstance3D", true, false).filter(func(part): return part.name != "Whole")


func _place(model: Node3D, part: Node3D) -> Transform3D:
	return part.transform if part.get_parent() == model else part.get_parent().transform * part.transform


func _near(a: Transform3D, b: Transform3D) -> bool:
	return a.origin.distance_to(b.origin) < 0.001 and a.basis.x.distance_to(b.basis.x) < 0.001 \
		and a.basis.y.distance_to(b.basis.y) < 0.001 and a.basis.z.distance_to(b.basis.z) < 0.001


# Every painted part is in the one mesh, and the table puts it where it stands.
func _building(kind: String, level: int, style: String) -> void:
	var label := "%s %d %s" % [kind, level, style]
	var model := Library.structure(kind, level, style)
	var whole: Whole = model.get_node_or_null("Whole")
	var painted := _parts(model).filter(func(part): return part.mesh is ArrayMesh and not part.material_override and part.mesh.surface_get_material(0) == Coat.stock())
	_check(painted.size() == 1 or painted.all(func(part): return part.has_meta("joined") and part.layers == 0), label + " draws a painted part on its own")
	if whole == null:
		_check(painted.size() == 1, label + " was not joined")
		model.free()
		return
	var corners := 0
	for part in painted:
		corners += part.mesh.surface_get_array_len(0)
	_check(whole.mesh.surface_get_array_len(0) == corners, label + " lost some of its walls")
	for state: Dictionary in STATES:
		for time in [0.0, 3.3, 7.9]:
			Library.animate(model, time, state)
			for part: MeshInstance3D in painted:
				if part.name == "Body":
					continue
				var shown: bool = part.visible and (part.get_parent() == model or part.get_parent().visible)
				_check(whole.shows(part) == shown, "%s: %s should %s" % [label, part.name, "show" if shown else "hide"])
				if shown:
					_check(_near(whole.stands(part), _place(model, part)), "%s: %s is drawn in the wrong place" % [label, part.name])
	# Nothing that moves may leave the box the camera checks.
	var box := whole.transform * whole.custom_aabb
	for part: MeshInstance3D in painted:
		if part.visible:
			_check(box.grow(0.01).encloses(_place(model, part) * part.mesh.get_aabb()), "%s: %s can be cut off at the edge of the screen" % [label, part.name])
	model.free()


func _far(kind: String, level: int, style: String) -> void:
	var label := "%s %d %s from afar" % [kind, level, style]
	var model := Library.still(kind, level, style)
	var twin := Library.still(kind, level, style)
	var painted := _parts(model).filter(func(part): return part.mesh is ArrayMesh and not part.material_override and part.mesh.surface_get_material(0) == Coat.stock())
	_check(painted.size() == 1 and painted[0].name == "Body" and painted[0].mesh == twin.get_node("Body").mesh, label + " is not one shared mesh")
	_check(model.has_node("Flag") == (style == "cinder"), label + " flies the wrong flag")
	_check(not model.has_node("Whole") and Library.rests(model, {"working": true}), label + " still has to be moved")
	var full := Library.structure(kind, level, style)
	_check(absf(painted[0].mesh.get_aabb().end.y - _height(full)) < 0.25, label + " has another height")
	Library.animate(model, 4.0, {"working": false})
	var coat := Coat.new(model)
	coat.wear(0.4, 0.0, 1.0)
	_check(painted[0].get_instance_shader_parameter("hurt") == Vector4(0.4, 0.0, 1.0, 0.0), label + " cannot burn or go dark")
	coat.off()
	for each in [model, twin, full]:
		each.free()


func _height(model: Node3D) -> float:
	Library.animate(model, 1.0, {"working": true})
	return _parts(model).filter(func(part): return part.visible and part.mesh is ArrayMesh).reduce(func(top: float, part) -> float:
		return maxf(top, (_place(model, part) * part.mesh.get_aabb()).end.y), 0.0)


# The field turns guns itself, without posing the rest of the building.
func _turret() -> void:
	var model := Library.structure("cannon", 2)
	root.add_child(model)
	var turret: Node3D = model.get_node("Turret")
	turret.rotation.y = 1.2
	Whole._catch_up()
	_check(_near(model.get_meta("whole").stands(turret), turret.transform), "A gun turned and nobody saw it")
	model.free()


# A card is framed around the gun as it points, not around the pose it was joined in.
func _cards() -> void:
	for kind in ["cannon", "missile", "veil"]:
		var model := Library.structure(kind)
		if model.has_node("Turret"):
			model.get_node("Turret").rotation.y = PI
		Library.animate(model, 3.0, {"working": true})
		var seen := Portraits._silhouette(model, Basis.IDENTITY)
		model.get_node("Whole").free()
		model.remove_meta("whole")
		_check(seen.is_equal_approx(Portraits._silhouette(model, Basis.IDENTITY)), "The card of a %s is framed around something else" % kind)
		model.free()


func _strip() -> void:
	var model := Library.structure("barracks", 2, "cinder")
	var whole: Whole = model.get_meta("whole")
	var coat := Coat.new(model)
	coat.strip(true)
	Library.animate(model, 6.0, {"working": true})
	_check(not whole.shows(model.get_node("Squad")) and not whole.shows(model.get_node("Mast")) and whole.shows(model.get_node("Door0")),
		"Soldiers drill on a building site")
	_check(model.get_node("Flag")._bare, "A flag flies over a building site")
	coat.off()
	_check(whole.shows(model.get_node("Squad")) and not model.get_node("Flag")._bare, "The soldiers never came back")
	model.free()


func _lines() -> void:
	var before: int = Whole._table.used()
	var models := range(70).map(func(_i): return Library.structure("yard"))
	_check(Whole._table.used() == before + 70 and Whole._table.texture.get_height() == Whole._table.lines, "The table is too short for a large base")
	var lines := {}
	for model in models:
		lines[model.get_meta("whole")._line] = true
	_check(lines.size() == 70, "Two buildings share a line")
	for model in models:
		model.free()
	_check(Whole._table.used() == before, "A building that is gone keeps its line")


# Shades and flags of a base: one call for each look, wherever they stand.
func _base() -> void:
	var models := []
	for i in 40:
		var model := Library.structure("power", 1, "cinder")
		model.position = Vector3(i * 2.0, 0, 3.0)
		Details.ground(model, 0.7, "hq")
		root.add_child(model)
		models.append(model)
	_check(Twin._sets.size() == 2, "Forty flags and shades take %d calls" % Twin._sets.size())
	for i in range(0, 40, 2):
		models[i].get_node("Contact").visible = false
	models[3].position.z = 8.0
	models[3].force_update_transform()
	for set in Twin._sets.values():
		_check(set.twins.size() == (20 if set.twins[0].name == "Contact" else 40), "Hidden shades are still drawn")
		for row in set.twins.size():
			_check(set.twins[row]._row == row, "A row belongs to nobody")
			_check(_near(RenderingServer.multimesh_instance_get_transform(set.rows, row), set.twins[row].global_transform) or DisplayServer.get_name() == "headless",
				"A flag is drawn where its building was")
	for model in models:
		model.free()


func _army() -> void:
	var squads := []
	for i in 30:
		var squad := Library.unit("rifle", 1, "vale")
		squad.position = Vector3(i * 0.7, 0, 1.0)
		root.add_child(squad)
		Library.animate_unit(squad, {"doing": "walk", "alive": 5, "walked": i * 0.1, "speed": 0.9, "phase": i * 0.3}, 2.0, 0.05)
		squads.append(squad)
	_check(Company._armies.size() == 1, "Thirty squads take %d calls" % Company._armies.size())
	var army = Company._armies.values()[0]
	for i in [4, 11, 29]:
		squads[i].visible = false
	_check(army.squads.size() == 27, "Squads out of view are still drawn")
	squads[4].visible = true
	squads[7].free()
	squads.remove_at(7)
	for block in army.squads.size():
		var figures: Company = army.squads[block]
		_check(figures._block == block and figures.is_visible_in_tree(), "A squad lost its place in the ranks")
		var at: int = figures._line * Company.TEXELS
		_check(Company._table.cells[at + 3].x == figures.global_position.x and Company._table.cells[at + 4].x == figures.get_parent().get_meta("crew")._gait.x,
			"A squad walks in another one's boots")
	for squad in squads:
		squad.free()
