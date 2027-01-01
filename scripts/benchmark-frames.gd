extends SceneTree
## Frame time of a whole Skirmish on this computer: rules, battlefield and
## sidebar together, in a real window. Two sides with sixty buildings and a
## hundred and fifty units each, first at peace, then at war with fires burning.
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
const Camera = preload("res://client/input/camera.gd")
const Commands = preload("res://client/skirmish/commands.gd")
const Field = preload("res://client/skirmish/field.gd")
const Hud = preload("res://client/ui/hud.gd")
const Stage = preload("res://tests/support/stage.gd")
const WARM := 90
const VIEWS := {"normal": 0.97, "close": 2.2, "far": 0.3}
var _frames := 600
var _offscreen := false


class Packs extends RefCounted:
	var packs := []
	var errors := []
	func structures() -> Dictionary: return {}
	func tips() -> Array: return []


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("frames="):
			_frames = maxi(1, argument.trim_prefix("frames=").to_int())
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
	quit()


func _measure(label: String, war: bool, zoom: float, sidebar: bool) -> void:
	var stage := Stage.new("highland-reach", Vector2(2140, 1450))
	stage.battlefield()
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
	var frames := PackedFloat64Array()
	var script := PackedFloat64Array()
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
		game.update(step)
		var events: Array = game.events.duplicate()
		game.events.clear()
		hud.console.hear(events)
		field.present(orders.view, events, step)
		hud.fog_texture = field.shroud.texture
		hud.queue_redraw()
		if i >= warm:
			frames.append(passed)
			script.append((Time.get_ticks_usec() - now) / 1000.0)
	frames.sort()
	script.sort()
	var middle := frames[frames.size() / 2]
	print("%-22s %8.2f %8.2f %8.2f %8.2f %8d" % [label, middle, frames[int(frames.size() * 0.95)], frames[-1], script[script.size() / 2], roundi(1000.0 / middle)])
	hud.free()
	field.free()
	await process_frame
