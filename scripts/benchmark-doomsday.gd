extends SceneTree
## The worst moment of the game: a strategic missile comes down on a base of sixty
## buildings at the shore, with sixty aircraft over it and twenty ships in front of it.
## Rules, battlefield and sidebar together. It falls twice, because the first time shows
## what nobody has drawn before.
##
##   godot --path native --resolution 1600x900 --script "$PWD/scripts/benchmark-doomsday.gd" -- --detail=high
##
## Each row is one part of it: the war before, the last three seconds of the flight, the
## second after the hit, and the five seconds after that. Every frame over 50 ms gets a
## line of its own, with how much of it was script.
##
##   offscreen=1       needs no visible window. Every frame is then read back, which adds
##                     the time to copy a whole picture
##   zoom=0.6          how close the camera is
##   pictures=FOLDER   saves a picture of each part
const Camera = preload("res://client/input/camera.gd")
const Commands = preload("res://client/skirmish/commands.gd")
const Field = preload("res://client/skirmish/field.gd")
const Hud = preload("res://client/ui/hud.gd")
const Stage = preload("res://tests/support/stage.gd")
const Terrain = preload("res://game/terrain.gd")
const LIMIT := 50.0
const FALLS := 180
var _offscreen := false
var _pictures := ""
var _zoom := 0.6
var _last := 0


class Packs extends RefCounted:
	var packs := []
	var errors := []
	func structures() -> Dictionary: return {}
	func tips() -> Array: return []


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("zoom="):
			_zoom = argument.trim_prefix("zoom=").to_float()
		if argument.begins_with("pictures="):
			_pictures = argument.trim_prefix("pictures=")
		_offscreen = _offscreen or argument == "offscreen=1"
	_run.call_deferred()


func _frame() -> float:
	await process_frame
	if _offscreen:
		RenderingServer.force_draw(false)
		assert(root.get_texture().get_image().get_width() > 0)
	var now := Time.get_ticks_usec()
	var passed := (now - _last) / 1000.0
	_last = now
	return passed


## A shore of Kestrel Sound with a base behind it and a fleet before it.
func _arrange() -> Stage:
	var stage := Stage.new("kestrel-sound", Terrain.START[0])
	var coast := Terrain.shore(Terrain.START[0])
	stage.middle = coast.pos
	var out: Vector2 = coast.normal
	var along := out.orthogonal()
	var kinds := ["power", "district", "cannon", "factory", "barracks", "gatling", "depot", "radar", "missile", "yard", "flak", "power",
		"bunker", "shield", "barrage", "tesla", "reactor", "mortar", "interceptor", "cannon"]
	stage.put("rival", "hq", -3000, 3000)
	for i in 60:
		var at: Vector2 = (along * ((i % 10) - 4.5) * 205 - out * (190 + (i / 10) * 200)) / Terrain.GROUND
		# A reactor would go off with the rest. That is a moment of its own.
		var kind: String = "hq" if i == 24 else kinds[i % kinds.size()]
		var b := stage.put("player", "power" if kind == "reactor" else kind, at.x, at.y, 1 + i % 3)
		if b.has("rounds"):
			b.merge({"rounds": 0, "cooldown": 20.0}, true)
		if i % 5 == 0:
			stage.hurt(b, 0.28)
	for i in 60:
		var at: Vector2 = (along * ((i % 10) - 4.5) * 130 - out * (80 + (i / 10) * 130)) / Terrain.GROUND
		var u := stage.craft("player" if i % 2 else "rival", ["jet", "gunship", "jet", "drone"][i % 4], at.x, at.y)
		u.merge({"flight": "circling", "left": 3500, "post": u.pos, "retreating": true, "max_hp": 1000000, "hp": 1000000 - (i % 4) * 230000}, true)
	for i in 20:
		var at: Vector2 = (along * ((i % 7) - 3) * 190 + out * (230 + (i / 7) * 170)) / Terrain.GROUND
		var u := stage.unit("player" if i % 2 else "rival", ["boat", "lander", "frigate"][i % 3], at.x, at.y, {"max_hp": 1000000, "hp": 1000000 - (i % 4) * 230000})
		u.angle = (along / Terrain.GROUND as Vector2).angle()
	stage.explore("player")
	stage.open(true)
	return stage


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if _offscreen:
		RenderingServer.render_loop_enabled = false
	print("%s, %s, %d x %d%s" % [RenderingServer.get_video_adapter_name(), OS.get_processor_name(), root.size.x, root.size.y, ", offscreen" if _offscreen else ""])
	print("%-22s %8s %8s %8s %8s %8s" % ["milliseconds a frame", "median", "95%", "worst", "script", "fps"])
	for time_: String in ["first", "second"]:
		await _fall(time_)
	quit()


func _fall(name_: String) -> void:
	var stage := _arrange()
	var game := stage.game
	var coast := Terrain.shore(Terrain.START[0])
	var target: Vector2 = coast.pos - coast.normal * 560.0 / Terrain.GROUND
	var camera := Camera.new()
	camera.size = root.get_visible_rect().size
	camera.center = coast.pos - coast.normal * 380.0 / Terrain.GROUND
	camera.zoom = _zoom
	var field := Field.new()
	root.add_child(field)
	field.setup(game, camera)
	var orders := Commands.new(game, camera)
	var hud := Hud.new()
	root.add_child(hud)
	hud.size = camera.size
	hud.setup(game, orders, camera, Packs.new())
	while field.warm():
		await _frame()
	while field._rehearsal and field._rehearsal.step():
		await _frame()
	for i in 60:
		await _step(game, orders, field, hud, await _frame())
	var standing: int = game.player.buildings.size()
	# As long as it takes at the pace of this machine, in the game's own time.
	for part: Array in [["before", 2.0], ["flight", FALLS / 60.0], ["hit", 1.0], ["after", 5.0]]:
		if part[0] == "flight":
			stage.launch("rival", Vector2.ZERO, target, false, FALLS)
		var until: float = game.time + part[1]
		var times := PackedFloat64Array()
		var script := PackedFloat64Array()
		var slow := []
		while game.time < until:
			var passed: float = await _frame()
			times.append(passed)
			var work: float = await _step(game, orders, field, hud, passed)
			script.append(work)
			if passed > LIMIT:
				slow.append("%.2f s: %.0f ms" % [game.time - until + part[1], passed])
			if work > LIMIT:
				slow.append("%.2f s: %.0f ms of script" % [game.time - until + part[1], work])
		if _pictures and name_ == "first":
			if not _offscreen:
				await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute(_pictures)
			root.get_texture().get_image().save_png(_pictures.path_join("doomsday-%s.png" % part[0]))
			# The next frame isn't to blame for that.
			_last = Time.get_ticks_usec()
		times.sort()
		script.sort()
		var middle := times[times.size() / 2]
		print("%-22s %8.2f %8.2f %8.2f %8.2f %8d" % ["%s, %s" % [name_, part[0]], middle, times[int(times.size() * 0.95)], times[-1], script[script.size() / 2], roundi(1000.0 / middle)])
		if slow:
			print("  over %d ms at " % LIMIT, ", ".join(slow.slice(0, 12)))
	print("  %d of %d buildings fell" % [standing - game.player.buildings.size(), standing])
	hud.free()
	field.free()
	await process_frame


func _step(game, orders, field, hud, passed: float) -> float:
	var start := Time.get_ticks_usec()
	var step := minf(passed / 1000.0, 0.05)
	game.update(step)
	var events: Array = game.events.duplicate()
	game.events.clear()
	hud.console.hear(events)
	field.present(orders.view, events, step)
	hud.fog_texture = field.shroud.texture
	hud.queue_redraw()
	return (Time.get_ticks_usec() - start) / 1000.0
