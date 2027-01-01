extends SceneTree
## Photograph buildings in every state of their life, in the game's own light and
## camera. gallery.gd shows sound models. This one shows what happens to them.
##
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --fixed-fps 20 --path native \
##     --resolution 1600x900 --script "$PWD/scripts/wear_gallery.gd" -- \
##     --detail=high out=/tmp/stages.png scene=build show=factory,cannon
##
## Options, all name=value:
##   scene   build, upgrade, damage, mend, collapse, power, wreck or town
##   show    ids, one row each             level   1 to 3, the level it stands at
##   at      the numbers across a row: work for build and upgrade, health for
##           damage and mend, seconds since the event for the others
##   styles  vale,cinder                   zoom    0.97 is the normal game view
##           town puts sound, rising, upgrading, hurt, burning, dark and gone
##           side by side, each row one place further along
##   labels  0 hides the captions          yaw     camera turns of 45 degrees
##   frames  also save later frames, 0.25 s apart
##   ground  turf colour. 30351e renders as dark as the game's own grass
const Library = preload("res://client/models/library.gd")
const Beach = preload("beach.gd")
const Camera = preload("res://client/input/camera.gd")
const Battlefield = preload("res://client/world/battlefield.gd")
const Details = preload("res://client/world/details.gd")
const Wear = preload("res://client/world/wear/wear.gd")
const Cinder = preload("res://client/models/cinder.gd")
const RADIUS := {"hq": 117, "power": 68, "refinery": 77, "district": 78, "factory": 94, "radar": 65, "cannon": 58,
	"gatling": 58, "missile": 59, "tesla": 53, "barrage": 65, "mortar": 66, "shield": 66, "yard": 92, "barracks": 82,
	"depot": 90, "bunker": 62, "wall": 30, "gate": 30, "bureau": 84, "lab": 96, "veil": 60, "freight": 92,
	"airfield": 135, "flak": 62, "skyguard": 66, "shipyard": 110, "coastal": 70, "offshore": 80,
	"silo": 100, "reactor": 100, "bastion": 86, "satellite": 90, "interceptor": 68}
const AT_SEA := ["shipyard", "offshore"]
const ACROSS := {
	"build": "0.02,0.12,0.3,0.45,0.65,0.84,0.93,1", "upgrade": "0,0.15,0.35,0.55,0.75,0.92,1",
	"damage": "1,0.8,0.6,0.42,0.3,0.2,0.08", "mend": "0.9,0.55,0.25", "collapse": "0.05,0.35,0.8,1.4,2.6,6,30,56",
	"power": "-1,0.12,2,2.55,4", "wreck": "0.05,0.25,0.6,1.5,6,11,13.5", "town": "1,2,3,4,5,6,7",
}
const TICK := 0.05
const LEAD := 4.0
var _options := {"scene": "build", "show": "factory,cannon", "level": "1", "at": "", "styles": "vale", "zoom": "0.97",
	"yaw": "0", "frames": "1", "labels": "1", "ground": "5c6a3c", "out": "user://wear.png"}
var _cells := []
var _camera := Camera.new()
var _stage: Node3D
var _wear: Wear


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.split("=", true, 1)
		if pair.size() == 2 and not pair[0].begins_with("--"):
			_options[pair[0]] = pair[1]
	_shoot.call_deferred()


func _ground() -> void:
	_stage = Battlefield.new()
	root.add_child(_stage)
	_stage._lighting()
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160, 160)
	var turf := StandardMaterial3D.new()
	turf.albedo_color = Color(_options.ground)
	turf.roughness = 1.0
	plane.material = turf
	floor.mesh = plane
	if Array(_options.show.split(",")).any(func(id: String) -> bool: return id in AT_SEA):
		floor.position.y = -1.0
	_stage.add_child(floor)


func _shoot() -> void:
	_ground()
	_wear = Wear.new()
	_stage.add_child(_wear)
	_camera.size = root.get_visible_rect().size
	_camera.center = Vector2(4000, 4000)
	_camera.zoom = _options.zoom.to_float()
	_camera.yaw = _options.yaw.to_float() * PI / 4.0
	var across: PackedFloat64Array = (_options.at if _options.at else ACROSS[_options.scene]).split_floats(",")
	var rows := []
	for id in _options.show.split(",", false):
		for style in _options.styles.split(",", false):
			rows.append([id, style])
	var captions := CanvasLayer.new()
	root.add_child(captions)
	for r in rows.size():
		for c in across.size():
			var spot := Vector2((c + 0.5) * _camera.size.x / across.size(), (r + 0.62) * _camera.size.y / rows.size())
			_cell(rows[r][0], rows[r][1], across[c], _camera.to_world(spot), r * 100 + c + 1)
			if _options.labels == "1":
				var caption := Label.new()
				caption.text = "%s %s  %s" % [rows[r][0], "" if rows[r][1] == "vale" else rows[r][1], _say(across[c])]
				caption.position = Vector2(spot.x - 60, (r + 1.0) * _camera.size.y / rows.size() - 26)
				captions.add_child(caption)
	var lens := Camera3D.new()
	lens.projection = Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect = Camera3D.KEEP_HEIGHT
	_stage.add_child(lens)
	_camera.apply_to(lens)
	lens.make_current()
	# Play a few seconds first, so welders, cranes and lights are mid-action.
	var clock := 20.0
	while clock < 20.0 + LEAD:
		_frame(clock)
		clock += TICK
	for shot in _options.frames.to_int():
		for settle in 5:
			_frame(clock)
			clock += TICK
			await process_frame
		await RenderingServer.frame_post_draw
		var path: String = _options.out
		if shot > 0:
			path = "%s-%d.%s" % [path.get_basename(), shot + 1, path.get_extension()]
		root.get_texture().get_image().save_png(path)
		print("Saved ", path, "  ", _wear.census())
	_stage.free()
	captions.free()
	await process_frame
	quit()


func _say(value: float) -> String:
	match _options.scene:
		"build", "upgrade": return "%d%% built" % roundi(value * 100)
		"damage", "mend": return "%d%% health" % roundi(value * 100)
		"power": return "lit" if value < 0 else ("%.1f s dark" % value if value < 2.5 else "%.1f s back" % (value - 2.5))
		"town": return ""
	return "%.2f s" % value


func _cell(kind: String, style: String, value: float, pos: Vector2, id: int) -> void:
	var level: int = _options.level.to_int()
	var radius: float = RADIUS.get(kind, 40)
	var s := {"id": id, "kind": kind, "level": level, "radius": radius, "hp": 1000.0, "max_hp": 1000.0, "ready": true, "work": 1.0,
		"raising": 0, "on": true, "powered": true, "mending": false, "style": style, "pos": pos, "angle": 0.0,
		"owner": "rival" if style == "cinder" else "player", "at": 0.0}
	var cell := {"s": s, "value": value, "model": null, "pose": {"working": true}}
	match _options.scene:
		"build":
			if value < 1.0:
				s.raising = level
				s.ready = false
		"upgrade":
			if value < 1.0:
				s.raising = level + 1
			else:
				s.level += 1
		"damage", "mend":
			s.hp = value * 1000.0
			s.mending = _options.scene == "mend"
		"town":
			cell.fate = (int(value) + id / 100 * 3) % 7
			match cell.fate:
				1:
					s.raising = 1
					s.ready = false
				2: s.raising = 2
				3: s.hp = 520.0
				4: s.hp = 180.0
				5: s.powered = false
	_cells.append(cell)
	if _options.scene == "wreck":
		return
	if kind == "wall":
		# Show a run of sections, which is how walls are seen.
		for step in [-1, 1]:
			var twin := cell.duplicate(true)
			twin.s.id += 1000 * (step + 2)
			twin.s.pos += Vector2(step * 52, 0)
			_cells.append(twin)
	for each in _cells.slice(-3 if kind == "wall" else -1):
		each.model = _stand(each.s)


func _stand(s: Dictionary) -> Node3D:
	var model := Library.structure(s.kind, s.level, s.style)
	model.position = Camera.ground(s.pos)
	if s.kind in ["wall", "gate"]:
		model.rotation.y = 0.0
	_stage.add_child(model)
	# What stands in the sea gets some. It stays when the building is gone.
	if Array(_options.show.split(",")).any(func(id: String) -> bool: return id in AT_SEA):
		var sea := Node3D.new()
		sea.transform = model.transform
		_stage.add_child(sea)
		if s.kind in AT_SEA:
			Beach.under(sea, 1.35, s.kind == "offshore", Color(_options.ground))
		else:
			Beach.land(sea, 1.35, Color(_options.ground))
	# The file says how wide its shadow on the ground is. Walls draw none.
	var file: GDScript = model.get_meta("file") if model.has_meta("file") else null
	var soil: float = file.get_script_constant_map().get("CONTACT", s.radius / 100.0) if file else s.radius / 100.0
	if soil > 0.0:
		Details.ground(model, soil, s.kind)
	return model


func _frame(clock: float) -> void:
	var target := 20.0 + LEAD + 0.2
	for cell: Dictionary in _cells:
		var s: Dictionary = cell.s
		match _options.scene:
			"build", "upgrade":
				if cell.value < 1.0:
					s.work = maxf(0.0, cell.value - maxf(0.0, target - clock) * 0.01)
			"power":
				# Each building loses power `value` seconds before the picture,
				# and gets it back after two and a half.
				var age: float = clock - (target - cell.value)
				s.powered = cell.value < 0 or age < 0.0 or age >= 2.5
			"town":
				if s.raising:
					s.work = 0.62 - maxf(0.0, target - clock) * 0.01
				if cell.fate == 6:
					s.at = target - 6.0
					_wear.ruin(s, clock, cell.model)
					cell.model = null
					continue
			"collapse":
				if clock >= target - cell.value or cell.value > LEAD:
					s.at = target - cell.value
					_wear.ruin(s, clock, cell.model)
					cell.model = null
					continue
			"wreck":
				if not cell.has("gone") and (clock >= target - cell.value or cell.value > LEAD):
					cell.gone = true
					var hulk := Library.wreck(s.kind, s.level, s.style)
					hulk.position = Camera.ground(s.pos)
					hulk.rotation.y = -0.6
					_wear.wreck(s.id, hulk, 42.0, target - cell.value, s.style)
				continue
		cell.pose.working = s.ready and s.on and s.powered
		var time := _wear.building(s, cell.model, clock, cell.pose)
		Library.animate(cell.model, time, cell.pose)
	Cinder.breathe(clock)
	_wear.present(clock)
