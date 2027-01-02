extends SceneTree
## What the two big explosions cost. First a battle without a scar and with ten, which
## should be the same. Then the worst moment there is: a missile comes down on a base of
## sixty buildings and all of them but the headquarters fall in that tick, and the same
## for a reactor. Each frame that takes longer than 25 ms is listed.
##
##   godot --path native --resolution 1600x900 --script "$PWD/scripts/benchmark-blast.gd" -- --detail=high
##
## With offscreen=1 it needs no visible window. Every frame is then read back, which adds
## the time to copy a whole picture. frames=60 makes it short. all=0 lets only those
## fall that are really within reach.
const Camera = preload("res://client/input/camera.gd")
const Field = preload("res://client/skirmish/field.gd")
const Stage = preload("res://tests/support/stage.gd")
const SLOW := 25.0
var _frames := 240
var _offscreen := false
var _all := true
var _last := 0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("frames="):
			_frames = maxi(1, argument.trim_prefix("frames=").to_int())
		_offscreen = _offscreen or argument == "offscreen=1"
		_all = _all and argument != "all=0"
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if _offscreen:
		RenderingServer.render_loop_enabled = false
	print("%s, %s, %d x %d%s" % [RenderingServer.get_video_adapter_name(), OS.get_processor_name(), root.size.x, root.size.y,
		", offscreen" if _offscreen else ""])
	print("%-22s %8s %8s %8s %8s" % ["milliseconds a frame", "median", "95%", "worst", "script"])
	for kind: String in ["no scar", "ten scars", "no scar", "ten scars", "missile", "reactor"]:
		await _measure(kind)
	quit()


func _frame() -> float:
	await process_frame
	if _offscreen:
		RenderingServer.force_draw(false)
		assert(root.get_texture().get_image().get_width() > 0)
	var now := Time.get_ticks_usec()
	var passed := (now - _last) / 1000.0
	_last = now
	return passed


func _measure(kind: String) -> void:
	var stage := Stage.new("highland-reach", Vector2(2140, 1450))
	stage.battlefield()
	stage.open(true)
	var game := stage.game
	var camera := Camera.new()
	camera.size = root.get_visible_rect().size
	camera.center = stage.middle - Vector2(900, 0)
	camera.zoom = 0.7
	var field := Field.new()
	root.add_child(field)
	field.setup(game, camera)
	while field.warm():
		await _frame()
	while field._rehearsal and field._rehearsal.step():
		await _frame()
	var craters := []
	if kind == "ten scars":
		for i in 10:
			craters.append({"id": i, "kind": ["missile", "reactor"][i % 2], "pos": camera.center + Vector2((i % 5 - 2) * 380, (i / 5) * 600 - 300), "reach": 350.0,
				"at": game.time - 300.0, "domes": []})
	var view := Field.Marks.blank()
	var times := PackedFloat64Array()
	var script := PackedFloat64Array()
	var slow := []
	var work := 0.0
	for i in 60 + _frames:
		var passed: float = await _frame()
		if i > 60:
			times.append(passed)
			script.append(work)
			if passed > SLOW and not craters.is_empty() and kind != "ten scars":
				slow.append("%d: %.1f (%.1f script)" % [i - 61, passed, work])
		var start := Time.get_ticks_usec()
		game.update(minf(passed / 1000.0, 0.05))
		if i == 60 and kind in ["missile", "reactor"]:
			_hit(game, craters, kind, camera.center)
		var events: Array = game.events.duplicate()
		game.events.clear()
		field.estate.wear.blasts(craters, field.clock)
		field._terrain.burn(craters, field.clock)
		field.present(view, events, minf(passed / 1000.0, 0.05))
		work = (Time.get_ticks_usec() - start) / 1000.0
	times.sort()
	script.sort()
	print("%-22s %8.2f %8.2f %8.2f %8.2f" % [kind, times[times.size() / 2], times[int(times.size() * 0.95)], times[-1], script[script.size() / 2]])
	if not slow.is_empty():
		print("  slow frames after the hit: ", ", ".join(slow.slice(0, 20)))
	field.free()
	await process_frame


func _hit(game, craters: Array, kind: String, at: Vector2) -> void:
	craters.append({"id": 1000, "kind": kind, "pos": at, "reach": 350.0 if kind == "missile" else 300.0, "at": game.time, "domes": []})
	var fell := 0
	for b: Dictionary in game.player.buildings:
		if b.kind != "hq" and (_all or Field.Terrain.distance(b.pos, at) <= craters[-1].reach):
			b.hp = 0
			game.dead.append(b)
			fell += 1
	game.Weapon.resolve(game)
	print("  %d buildings fall" % fell)
