extends SceneTree
## Photograph models in the game's own light, camera angle and ground colour.
## Headless Godot draws nothing, so this needs a display. Xvfb works.
##
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --fixed-fps 20 --path native \
##     --resolution 1600x900 --script "$PWD/scripts/gallery.gd" -- \
##     --detail=high out=/tmp/yard.png show=yard,barracks
##
## Options, all name=value:
##   show    ids, separated by commas      type    structure (default), unit, fort, truck, air or sea
##   levels  1,2,3                         styles  vale,cinder
##   zoom    1.0 is the normal game view   yaw     camera turns of 45 degrees
##   time    animation clock in seconds    frames  also save later frames, 0.25 s apart
##   state   key:value pairs for the pose, for example working:1,progress:0.6,busy:tank
##           finished:mining+ghost lists the projects of a Lab
##           pads:ready+arming+away,armed:1+0.5+0 says what stands on an Airfield
##   gap     metres between models         labels  0 hides the captions
##   losses  soldiers hit after the first frame
##   turn    heading of units in radians
##   loads   what the freight trucks carry, one column each, as amount:goods
##   sea     shore lays a beach under every building, its water toward the model's +X,
##           and open puts it in deep water. turn then turns buildings as well. Use a
##           gap of 3.4 or more, or the beaches overlap
##   ground  turf colour. 30351e renders as dark as the game's own grass
##
## A fort is a walled yard with a gate, corners, a joint and a slanted spur. It
## ignores show. A squad that walks also moves, so its feet can be checked
## against the ground: type=unit state=doing:walk,speed:0.95 frames=6
##
## type=truck shows the freight truck of each side under every load, above the ore
## truck it must not be taken for.
##
## type=air shows one unit eight times in every row, each turned by 45 degrees more.
## Each pair of rows, one a side, lies over another ground: grass, sand, concrete and
## water. Its pose comes from state: speed, height, turn, arms, health.
##
## type=sea does the same for a ship, on dark and on pale water. Its state knows speed,
## turn, aim, open, kick, risen, health, sunk, swell, built, and carry:rifle+tank.
const Library = preload("res://client/models/library.gd")
const Camera = preload("res://client/input/camera.gd")
const Battlefield = preload("res://client/world/battlefield.gd")
const Forge = preload("res://client/models/forge.gd")
const Freighter = preload("res://client/models/freighter.gd")
const Harvester = preload("res://client/models/harvester.gd")
const Details = preload("res://client/world/details.gd")
const PITCH := 0.52
## Flat tones that render about as the game's own grounds do.
const WATERS := ["0c1c22", "3d6a66"]
const GROUNDS := ["30351e", "75623f", "5b5b55", "16303a"]
var _options := {
	"show": "hq,power,refinery", "type": "structure", "levels": "1,2,3", "styles": "vale",
	"zoom": "1.0", "yaw": "0", "time": "2.0", "frames": "1", "state": "working:1", "gap": "2.9",
	"labels": "1", "losses": "0", "turn": "0", "ground": "6c7a48",
	"sea": "", "loads": "1:alloy,0.5:alloy,1:credits,0:credits", "out": "user://gallery.png",
}


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.split("=", true, 1)
		if pair.size() == 2 and not pair[0].begins_with("--"):
			_options[pair[0]] = pair[1]
	_shoot.call_deferred()


func _state() -> Dictionary:
	var state := {"working": true, "work": 1.0, "shot_age": 100.0, "alive": 5, "doing": "stand"}
	for pair in _options.state.split(",", false):
		var parts: PackedStringArray = pair.split(":")
		var value := parts[1]
		state[parts[0]] = value.to_float() if value.is_valid_float() else value
		if parts[0] in ["finished", "pads", "carry"]:
			state[parts[0]] = Array(value.split("+"))
		elif parts[0] == "armed":
			state.armed = Array(value.split("+")).map(func(part: String) -> float: return part.to_float())
	state.working = bool(state.working)
	return state


func _stage() -> Node3D:
	# The battlefield lights itself. Borrow that instead of copying the numbers.
	var stage := Battlefield.new()
	root.add_child(stage)
	stage._lighting()
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160, 160)
	var turf := StandardMaterial3D.new()
	turf.albedo_color = Color(_options.ground)
	turf.roughness = 1.0
	plane.material = turf
	floor.mesh = plane
	if _options.sea:
		floor.position.y = -1.0
	stage.add_child(floor)
	return stage


## A plain beach and a plain sea, at the heights the contract gives the real ones. The
## coast runs through the middle of the building, which looks out along its +X. Water is
## opaque, as the real one is, and darkens with the distance from the shore.
func _shore(model: Node3D, wide: float, open: bool) -> void:
	if open:
		_strip(model, -wide, wide, Vector2(-0.085, -0.085), wide, Color("16303a"))
		return
	_strip(model, -wide, -0.34, Vector2(0.004, 0.004), wide, Color(_options.ground))
	_strip(model, -0.34, 0.06, Vector2(0.004, -0.10), wide, Color("75623f"))
	var tones := [Color("3f6a66"), Color("2c5560"), Color("204450"), Color("193842"), Color("16303a")]
	for i in tones.size():
		_strip(model, i * 0.22, (i + 1) * 0.22 if i < tones.size() - 1 else wide, Vector2(-0.085, -0.085), wide, tones[i])


func _strip(model: Node3D, from: float, to: float, height: Vector2, wide: float, color: Color) -> void:
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := [Vector3(from, height.x, -wide), Vector3(to, height.y, -wide), Vector3(to, height.y, wide), Vector3(from, height.x, wide)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		strip.set_normal(Vector3.UP)
		strip.add_vertex(ring[k])
	_sheet(model, strip.commit(), color)


func _sheet(model: Node3D, mesh: Mesh, color: Color) -> void:
	var sheet := MeshInstance3D.new()
	sheet.mesh = mesh
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 1.0
	sheet.material_override = paint
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(sheet)


## Lay a ring of sections around a gate, then a partition and a slanted spur.
## Links follow the game's rule: neighbours within 0.62 m, and a gate is joined
## at the slot it ends in.
func _fort(stage: Node3D, at: Vector3, level: int, style: String) -> Array:
	var spots: Array[Vector2] = []
	for x in range(-3, 4):
		spots.append(Vector2(x, -2))
		if absi(x) > 1:
			spots.append(Vector2(x, 2))
	for y in range(-1, 2):
		spots.append_array([Vector2(-3, y), Vector2(3, y)])
	spots.append_array([Vector2(1, -1), Vector2(1, 0)])
	for i in 3:
		spots.append(Vector2(3, 2) + Vector2.from_angle(0.6) * (i + 1))
	var gate := Vector2(0, 2)
	var joints := spots.duplicate()
	joints.append_array([gate - Vector2(1, 0), gate + Vector2(1, 0)])
	var models := []
	for spot in spots + [gate]:
		var kind := "gate" if spot == gate else "wall"
		var model := Library.structure(kind, level, style)
		# Turn some sections, as a dragged line does, to prove the frame holds.
		var turn: float = 0.0 if kind == "gate" or spot.y > 2.0 else 0.35 * spot.x
		var links := []
		for other in joints:
			var offset: Vector2 = (other - spot) * PITCH
			if kind == "gate":
				if absf(other.x) == 2.0 and other.y == gate.y:
					links.append(offset)
			elif offset.length() > 0.01 and offset.length() < 0.62:
				links.append(offset.rotated(turn))
		model.position = at + Vector3(spot.x, 0, spot.y) * PITCH
		model.rotation.y = turn
		model.set_meta("links", links)
		stage.add_child(model)
		models.append(model)
	return models


## Trucks drive along +X at the distance and speed given in state.
func _trucks(stage: Node3D, at: Vector3, styles: PackedStringArray, gap: float, state: Dictionary) -> void:
	var loads: PackedStringArray = _options.loads.split(",", false)
	var clock: float = _options.time.to_float()
	for column in loads.size():
		var cargo: PackedStringArray = loads[column].split(":")
		for row in styles.size() + 1:
			var model: Node3D
			if row == styles.size():
				if column:
					continue
				model = Harvester.create()
				Harvester.animate(model, 0.0, 0.0, "returning", 0.5, 1.0, clock)
			else:
				model = Freighter.create(Forge.CRIMSON if styles[row] == "cinder" else Forge.BLUE, styles[row])
				Freighter.load(model, cargo[0].to_float(), cargo[1])
				Freighter.drive(model, state.get("walked", 0.3), state.get("speed", 1.2), clock)
			model.position = at + Vector3((column - (loads.size() - 1) * 0.5) * gap, 0, (row - styles.size() * 0.5) * gap * 0.62)
			model.rotation.y = _options.turn.to_float()
			stage.add_child(model)
			Details.ground(model, Freighter.CONTACT if row < styles.size() else 0.43, "vehicle")


## Every heading of one unit, for both sides, over every kind of ground.
func _headings(stage: Node3D, middle: Vector2, id: String, styles: PackedStringArray, gap: float, state: Dictionary) -> void:
	var clock: float = _options.time.to_float()
	var grounds: Array = WATERS if _options.type == "sea" else GROUNDS
	var rows := grounds.size() * styles.size()
	for row in rows:
		var high := (row - (rows - 1) * 0.5) * gap * 0.84
		if row % styles.size() == 0:
			var strip := MeshInstance3D.new()
			var plane := PlaneMesh.new()
			var paint := StandardMaterial3D.new()
			paint.albedo_color = Color(grounds[row / styles.size()])
			paint.roughness = 1.0
			plane.material = paint
			var deep := Camera.ground(Vector2(0, gap * 0.84 * styles.size()) * Camera.UNITS).z - Camera.ground(Vector2.ZERO).z
			plane.size = Vector2(60, deep)
			strip.mesh = plane
			strip.position = Camera.ground(middle + Vector2(0, high + gap * 0.84 * (styles.size() - 1) * 0.5) * Camera.UNITS) + Vector3.UP * 0.002
			stage.add_child(strip)
		for column in 8:
			var model := Library.unit(id, _options.levels.to_int(), styles[row % styles.size()])
			model.position = Camera.ground(middle + Vector2((column - 3.5) * gap, high) * Camera.UNITS, 0.002 if _options.type == "sea" else 0.5 * state.get("height", 1.0))
			model.rotation.y = column * PI * 0.25 + _options.turn.to_float()
			stage.add_child(model)
			Library.animate_unit(model, state, clock + column * 0.037, 0.05)


func _shoot() -> void:
	var stage := _stage()
	var ids: PackedStringArray = _options.show.split(",", false)
	var levels: PackedStringArray = _options.levels.split(",", false)
	var styles: PackedStringArray = _options.styles.split(",", false)
	var squads: bool = _options.type == "unit"
	var fort: bool = _options.type == "fort"
	if fort:
		ids = ["fort"]
	var gap: float = _options.gap.to_float()
	var state := _state()
	var models := []
	var captions := CanvasLayer.new()
	root.add_child(captions)
	var middle := Vector2(4000, 4000)
	var camera := Camera.new()
	camera.size = root.get_visible_rect().size
	camera.center = middle
	camera.zoom = _options.zoom.to_float()
	camera.yaw = _options.yaw.to_float() * PI / 4.0
	if _options.type == "truck":
		ids = []
		_trucks(stage, Camera.ground(middle), styles, gap, state)
	if _options.type in ["air", "sea"]:
		_headings(stage, middle, ids[0], styles, gap, state)
		ids = []
	for row in ids.size() * styles.size():
		var id := ids[row / styles.size()]
		var style := styles[row % styles.size()]
		for column in levels.size():
			var level := levels[column].to_int()
			if fort:
				var corner := Vector2(column - (levels.size() - 1) * 0.5, row - (styles.size() - 1) * 0.5) * gap
				models.append_array(_fort(stage, Camera.ground(middle + corner * Vector2(1.0, 0.72) * Camera.UNITS), level, style))
				continue
			var model := Library.unit(id, level, style) if squads else Library.structure(id, level, style)
			var offset := Vector2(column - (levels.size() - 1) * 0.5, row - (ids.size() * styles.size() - 1) * 0.5) * gap
			var at := middle + offset * Vector2(1.0, 0.72) * Camera.UNITS
			model.position = Camera.ground(at)
			if squads or _options.sea:
				model.rotation.y = _options.turn.to_float()
			stage.add_child(model)
			var file: GDScript = model.get_meta("file") if model.has_meta("file") else null
			var soil: float = file.get_script_constant_map().get("CONTACT", 0.85) if file else (0.40 if squads else 0.85)
			if _options.sea:
				_shore(model, gap * 0.5, _options.sea == "open")
			if soil > 0.0:
				Details.ground(model, soil, "vehicle" if squads else id)
			models.append(model)
			if _options.labels == "1":
				var caption := Label.new()
				caption.text = "%s %d %s" % [id, level, style if style != "vale" else ""]
				caption.position = camera.to_screen(at) + Vector2(-40, 62 * camera.zoom)
				captions.add_child(caption)
	var lens := Camera3D.new()
	lens.projection = Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect = Camera3D.KEEP_HEIGHT
	stage.add_child(lens)
	camera.apply_to(lens)
	lens.make_current()
	var clock: float = _options.time.to_float()
	for frame in _options.frames.to_int():
		for i in models.size():
			if squads:
				var pose := state.duplicate()
				pose.phase = i * 0.37
				pose.walked = pose.get("speed", 0.0) * clock
				if frame:
					models[i].position += models[i].basis.x * pose.get("speed", 0.0) * 0.25
				if frame:
					pose.alive = int(pose.alive) - _options.losses.to_int()
				Library.animate_unit(models[i], pose, clock, 0.25)
			else:
				var pose := state.duplicate()
				if models[i].has_meta("links"):
					pose.links = models[i].get_meta("links")
				Library.animate(models[i], clock, pose)
		for settle in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var path: String = _options.out
		if frame > 0:
			path = "%s-%d.%s" % [path.get_basename(), frame + 1, path.get_extension()]
		root.get_texture().get_image().save_png(path)
		print("Saved ", path)
		clock += 0.25
	stage.free()
	captions.free()
	await process_frame
	quit()
