extends SceneTree
## How long the computer takes to prepare the battlefield, step by step. Most of it is
## the graphics driver compiling shaders. Needs a real window, and a program that was
## just started, because what is compiled once stays.
##
##   godot --path native --resolution 1600x900 --script "$PWD/scripts/benchmark-warm.gd" -- --detail=high
##
## The first rows are the land and the outpost of a match, which the title has already
## drawn when the real program comes this far. EARLY is what the curtain waits for. The
## rest is done in menus and in quiet moments.
const Camera = preload("res://client/input/camera.gd")
const Field = preload("res://client/skirmish/field.gd")
const Marks = preload("res://client/skirmish/marks.gd")
const Rehearsal = preload("res://client/skirmish/rehearsal.gd")
const Skirmish = preload("res://game/skirmish/skirmish.gd")
const Terrain = preload("res://game/terrain.gd")
var _sums := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	print("%s, %s" % [RenderingServer.get_video_adapter_name(), OS.get_processor_name()])
	print("%-26s %8s %8s" % ["milliseconds", "script", "picture"])
	await process_frame
	await _drawn()
	Terrain.use_map(Terrain.decode(load("res://maps/highland-reach.json").data))
	var start := Time.get_ticks_usec()
	var game := Skirmish.new({"seed": 3})
	var camera := Camera.new()
	camera.size = root.get_visible_rect().size
	camera.center = game.find(game.player.hq).pos
	camera.zoom = 0.97
	var field := Field.new()
	root.add_child(field)
	field.setup(game, camera)
	field._reveal(false)
	await _row("match", "the rules and the land", start)
	for layer: Node in field._terrain.get_children() + [field.shroud]:
		layer.visible = false
	field._terrain.visible = true
	for part: String in ["Land", "Water", "trees, rocks and lookouts"]:
		start = Time.get_ticks_usec()
		for layer: Node in field._terrain.get_children():
			if not layer.visible and (String(layer.name) == part or part.begins_with("trees") and String(layer.name) not in ["Land", "Water"]):
				layer.visible = true
		await _row("land", part, start)
	for i in Rehearsal.EARLY.size() + Rehearsal.LATE.size():
		start = Time.get_ticks_usec()
		if i == 0:
			field._rehearsal = Rehearsal.new()
			field.add_child(field._rehearsal)
		var early := i < Rehearsal.EARLY.size()
		field._rehearsal.step()
		await _row("early" if early else "late", (Rehearsal.EARLY + Rehearsal.LATE)[i], start)
	start = Time.get_ticks_usec()
	field._rehearsal.free()
	field._rehearsal = null
	field._reveal(true)
	field.present(Marks.blank(), [], 1.0 / 60.0)
	await _row("match", "the first picture", start)
	for part: String in _sums:
		print("%-26s %8.0f %8.0f" % ["ALL " + part, _sums[part][0], _sums[part][1]])
	quit()


## Wait until the card has really finished.
func _drawn() -> void:
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().get_width() > 0)


func _row(part: String, label: String, start: int) -> void:
	var script := (Time.get_ticks_usec() - start) / 1000.0
	start = Time.get_ticks_usec()
	await _drawn()
	var picture := (Time.get_ticks_usec() - start) / 1000.0
	if not _sums.has(part):
		_sums[part] = [0.0, 0.0]
	_sums[part][0] += script
	_sums[part][1] += picture
	print("%-26s %8.0f %8.0f" % ["%s %s" % [part, label], script, picture])
	await process_frame
