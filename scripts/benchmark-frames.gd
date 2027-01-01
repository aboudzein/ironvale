extends SceneTree
## Frame time of a whole Skirmish on this computer: rules, battlefield and
## sidebar together, in a real window. Two sides with sixty buildings and a
## hundred and fifty units each, first at peace, then at war with fires burning.
## The last row puts sixty aircraft over that war, and twenty guns that shoot at them.
##
##   godot --path native --resolution 1600x900 --script "$PWD/scripts/benchmark-frames.gd" -- --detail=high
##
## Vertical sync is off, so a fast machine shows how much room is left. Keep the
## window visible. A covered window is slowed down by the system. Add frames=60
## for a quick try on a slow machine.
##
## With offscreen=1 it draws without needing a visible window, for a locked or
## sleeping screen. Every frame is then read back, which waits for the graphics
## card to finish and adds the time to copy a whole picture. A real frame costs less.
##
## The field prepares itself before the first row, as it does behind the loading picture
## of the app, and a line says how long that took.
##
## pictures=FOLDER saves the last frame of every row, to see what was measured.
## A frame that takes four times as long as the others gets a line of its own with
## what the game was doing.
const Camera = preload("res://client/input/camera.gd")
const Commands = preload("res://client/skirmish/commands.gd")
const Field = preload("res://client/skirmish/field.gd")
const Hud = preload("res://client/ui/hud.gd")
const Rehearsal = preload("res://client/skirmish/rehearsal.gd")
const Stage = preload("res://tests/support/stage.gd")
const WARM := 90
const VIEWS := {"normal": 0.97, "close": 2.2, "far": 0.3}
var _frames := 600
var _offscreen := false
var _pictures := ""


class Packs extends RefCounted:
	var packs := []
	var errors := []
	func structures() -> Dictionary: return {}
	func tips() -> Array: return []


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("frames="):
			_frames = maxi(1, argument.trim_prefix("frames=").to_int())
		if argument.begins_with("pictures="):
			_pictures = argument.trim_prefix("pictures=")
		_offscreen = _offscreen or argument == "offscreen=1"
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if _offscreen:
		RenderingServer.render_loop_enabled = false
	print("%s, %s, %d x %d%s" % [RenderingServer.get_video_adapter_name(), OS.get_processor_name(), root.size.x, root.size.y,
		", offscreen" if _offscreen else ""])
	print("%-22s %8s %8s %8s %8s %8s" % ["milliseconds a frame", "median", "95%", "worst", "script", "fps"])
	for war: bool in [false, true]:
		for label: String in VIEWS:
			await _measure("%s, %s" % ["war" if war else "peace", label], war, VIEWS[label], true)
	await _measure("war, no sidebar", true, VIEWS.normal, false)
	await _measure("war, 60 aircraft", true, VIEWS.normal, true, 60)
	quit()


## What the app does behind the loading picture, and then the steps that are left, which
## a player who spent a moment in the menus has behind them. So a slow frame in a row is
## a real one. Only the first row has to compile.
func _prepare(field: Node3D) -> void:
	var start := Time.get_ticks_usec()
	var first := Rehearsal.needed()
	var slowest := 0.0
	var count := 0
	var opened := 0.0
	while true:
		if opened == 0.0 and not field.warm():
			opened = (Time.get_ticks_usec() - start) / 1e6
			if not first:
				return
			count = Rehearsal.done
		if opened > 0.0 and (field._rehearsal == null or not field._rehearsal.step()):
			break
		var frame := Time.get_ticks_usec()
		await process_frame
		if _offscreen:
			RenderingServer.force_draw(false)
			assert(root.get_texture().get_image().get_width() > 0)
		slowest = maxf(slowest, (Time.get_ticks_usec() - frame) / 1000.0)
	print("The curtain takes %.1f s for %d of %d steps. All of them take %.1f s, the slowest picture %.0f ms" % [
		opened, count, Rehearsal.EARLY.size() + Rehearsal.LATE.size(), (Time.get_ticks_usec() - start) / 1e6, slowest])


func _measure(label: String, war: bool, zoom: float, sidebar: bool, aircraft := 0) -> void:
	var stage := Stage.new("highland-reach", Vector2(2140, 1450))
	stage.battlefield()
	if aircraft:
		stage.explore("player")
		stage.scramble(aircraft, Vector2(-900, 0))
	stage.open(war)
	var game := stage.game
	var camera := Camera.new()
	camera.size = root.get_visible_rect().size
	camera.center = stage.middle - Vector2(900, 0)
	camera.zoom = zoom
	var field := Field.new()
	root.add_child(field)
	field.setup(game, camera)
	var orders := Commands.new(game, camera)
	var hud := Hud.new()
	root.add_child(hud)
	hud.size = camera.size
	hud.setup(game, orders, camera, Packs.new())
	hud.visible = sidebar
	await _prepare(field)
	var frames := PackedFloat64Array()
	var script := PackedFloat64Array()
	var notes := []
	var said := []
	var work := 0.0
	var before := _resources()
	var last := Time.get_ticks_usec()
	var warm := mini(WARM, _frames)
	for i in warm + _frames:
		await process_frame
		if _offscreen:
			RenderingServer.force_draw(false)
			assert(root.get_texture().get_image().get_width() > 0)
		var now := Time.get_ticks_usec()
		var passed := (now - last) / 1000.0
		last = now
		# The game never simulates more than a twentieth of a second at once.
		var step := minf(passed / 1000.0, 0.05)
		var now_held := _resources()
		if i >= warm:
			notes.append([passed, i - warm, work, said, now_held[0] - before[0], (now_held[1] - before[1]) / 1048576.0])
		before = now_held
		game.update(step)
		var events: Array = game.events.duplicate()
		said = events.map(func(e): return e.type)
		game.events.clear()
		hud.console.hear(events)
		field.present(orders.view, events, step)
		hud.fog_texture = field.shroud.texture
		hud.queue_redraw()
		work = (Time.get_ticks_usec() - now) / 1000.0
		if i >= warm:
			frames.append(passed)
			script.append(work)
	if _pictures:
		if _offscreen:
			RenderingServer.force_draw(false)
		else:
			await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(_pictures)
		root.get_texture().get_image().save_png(_pictures.path_join(label.replace(",", "").replace(" ", "-") + ".png"))
	frames.sort()
	script.sort()
	var middle := frames[frames.size() / 2]
	print("%-22s %8.2f %8.2f %8.2f %8.2f %8d" % [label, middle, frames[int(frames.size() * 0.95)], frames[-1], script[script.size() / 2], roundi(1000.0 / middle)])
	for note: Array in notes:
		if note[0] > middle * 4.0:
			print("  frame %d took %.1f ms, %.1f of it script, after %s, %+d resources, %+.1f MB on the card" % [note[1], note[0], note[2], note[3], note[4], note[5]])
	hud.free()
	field.free()
	await process_frame


func _resources() -> Array:
	return [int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)]
