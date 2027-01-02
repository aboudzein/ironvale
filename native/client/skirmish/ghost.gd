extends Node3D
## The building under the pointer before it is paid for: one model, or a whole
## line of buildings or wall sections. marks.gd adds the range, the way out, the
## price and the reason a spot is refused.
const Arsenal = preload("res://client/models/arsenal.gd")
const Camera = preload("res://client/input/camera.gd")
const Library = preload("res://client/models/library.gd")
const Structures = preload("res://game/catalogs/structures.gd")
const Terrain = preload("res://game/terrain.gd")
const Whole = preload("res://client/models/whole.gd")
const PAINT = preload("ghost.gdshader")
const FORTS := ["wall", "gate"]
var _game
var _grounds
var _models: Array[Node3D] = []
var _kind := ""
var _paints: Array[ShaderMaterial] = []


func setup(game, grounds) -> void:
	_game = game
	_grounds = grounds
	for pair: Array in [[Color("ff5a48"), Color("4a100c")], [Color("4dffb6"), Color("0b4a46")]]:
		# Follows a barrel that was turned after the model was made.
		var paint := Whole.follower(PAINT)
		paint.set_shader_parameter("tint", pair[0])
		paint.set_shader_parameter("dusk", pair[1])
		_paints.append(paint)


## A joined building and one in parts, for rehearsal.gd.
func sample() -> void:
	for kind: String in ["power", "gatling"]:
		var model := Library.structure(kind)
		add_child(model)
		_models.append(model)
		_paint(model, true)


## Where everything in hand would stand: a line, the sections of a dragged wall, or one.
static func line(game, view: Dictionary) -> Array:
	if not view.get("row", []).is_empty():
		return view.row
	if not view.get("wall", []).is_empty():
		return view.wall
	var from: Vector2 = view.get("from", Vector2(-1, -1))
	if view.placing == "wall" and Terrain.inside(from) and Terrain.inside(view.pointer):
		return game.player.wall_line(from, view.pointer)
	return [view.pointer] if Terrain.inside(view.pointer) else []


func present(view: Dictionary) -> void:
	var spots := line(_game, view) if view.placing != "" else []
	spots = spots.filter(func(pos: Vector2) -> bool: return _game.intel.known(pos))
	_stand(view.placing, spots, view.get("angle", 0.0), view.valid, view.get("blocked", []))
	if spots.is_empty() or view.placing in FORTS:
		_grounds.preview()
	else:
		_grounds.preview(spots[0], Structures.spec(view.placing).radius, spots[-1])


func survey(pos: Vector2, valid: bool, cover, angle := 0.0) -> void:
	var spots := [pos] if Terrain.inside(pos) else []
	_stand("hq", spots, angle, valid)
	if spots.is_empty():
		cover.preview()
	else:
		cover.preview(pos, Structures.spec("hq").radius)


## `blocked` are those of a line that will be left out.
func _stand(kind: String, spots: Array, angle: float, valid: bool, blocked := []) -> void:
	while _models.size() > (spots.size() if kind == _kind else 0):
		_models.pop_back().free()
	_kind = kind
	while _models.size() < spots.size():
		var model := Library.structure(kind)
		# The tank in a Repair Depot has a turret too, and the Depot turns that itself.
		if Structures.spec(kind)["class"] == "defense" and model.has_node("Turret"):
			model.get_node("Turret").rotation.y = Arsenal.REST
			Library.animate(model, 0.0, {}) # Barrels of their own come along.
		_models.append(model)
		add_child(model)
	for i in spots.size():
		var model := _models[i]
		model.position = Camera.ground(spots[i], 0.04)
		if kind in FORTS:
			_join(model, spots, i, angle)
		else:
			model.rotation.y = Library.stance(model, kind, angle)
		var fits: bool = valid and spots[i] not in blocked
		if not model.has_meta("valid") or model.get_meta("valid") != fits:
			model.set_meta("valid", fits)
			_paint(model, fits)


func _paint(model: Node3D, valid: bool) -> void:
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.material_override = _paints[int(valid)]


func _join(model: Node3D, spots: Array, i: int, angle: float) -> void:
	var links := []
	if spots.size() > 1:
		angle = ((spots[-1] - spots[0]) * Terrain.GROUND as Vector2).angle()
	for k: int in [i - 1, i + 1]:
		if k >= 0 and k < spots.size():
			links.append(((spots[k] - spots[i]) * Terrain.GROUND / Camera.UNITS as Vector2).rotated(-angle))
	model.rotation.y = -angle
	Library.animate(model, 0.0, {"links": links, "open": 0.0})
