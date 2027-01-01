extends SceneTree
## What the marks over the battlefield cost: selection, bars, signs, rings and
## labels. Counts their own 2D draw calls, so it needs a display, and Xvfb works.
##
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path native --resolution 1600x900 \
##     --script "$PWD/scripts/benchmark-marks.gd" -- --detail=high
##
## Two sides with sixty buildings and a hundred and fifty units each, in a ceasefire
## and at war. Then the busiest views of that war: with the whole army selected and
## on its way, and with a gun in hand, both with hackers in five buildings. Prints
## average and worst draw calls, the worst that brush.gd counted by itself, which is
## what the tests go by, and the script time of a frame with the time spent
## waiting for a processor left out on Linux.
##
##   frames   how many frames to measure in each scene, 120 by default
##   zoom     0.97 by default
const Camera = preload("res://client/input/camera.gd")
const Field = preload("res://client/skirmish/field.gd")
const Marks = preload("res://client/skirmish/marks.gd")
const Stage = preload("res://tests/support/stage.gd")
const TICK := 1.0 / 60.0
const WARM := 30
var _options := {"frames": "120", "zoom": "0.97"}


class Timed extends "res://client/skirmish/marks.gd":
	var spent := 0

	static func now() -> int:
		var waits := FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
		return Time.get_ticks_usec() - (int(waits.get_line().get_slice(" ", 1)) / 1000 if waits else 0)

	func present(view: Dictionary, events: Array, clock: float) -> void:
		var start := now()
		super(view, events, clock)
		spent = now() - start

	func _draw() -> void:
		var start := now()
		super()
		spent += now() - start


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.split("=", true, 1)
		if pair.size() == 2 and not pair[0].begins_with("--"):
			_options[pair[0]] = pair[1]
	_run.call_deferred()


func _run() -> void:
	# Only the flat part counts here.
	root.disable_3d = true
	print("%-12s %8s %8s %8s %12s %8s" % ["marks", "calls", "worst", "brush", "script ms", "worst"])
	for scene in ["ceasefire", "war", "army", "placing"]:
		await _measure(scene)
	quit()


func _measure(scene: String) -> void:
	var stage := Stage.new("highland-reach", Vector2(2140, 1450))
	stage.battlefield()
	var busy := scene in ["army", "placing"]
	if busy:
		_break_in(stage)
	stage.open(scene != "ceasefire")
	var camera := Camera.new()
	camera.size = Vector2(1600, 900)
	camera.center = stage.middle - Vector2(900 if not busy else 620, 0)
	camera.zoom = _options.zoom.to_float()
	var field := Field.new()
	field.marks.free()
	field.marks = Timed.new()
	root.add_child(field)
	field.setup(stage.game, camera)
	# Nothing else that is flat.
	field.shroud.visible = false
	field.wire.visible = false
	var view := Marks.blank()
	if scene == "army":
		view.selected = stage.game.player.units.map(func(u: Dictionary) -> int: return u.id)
		stage.game.player.move(view.selected, stage.middle + Vector2(-300, 0))
	elif scene == "placing":
		view.merge({"placing": "mortar", "pointer": stage.middle + Vector2(-420, 560), "valid": true}, true)
	var calls := []
	var counted := 0
	var spent := []
	for i in WARM + _options.frames.to_int():
		stage.game.update(TICK)
		var events: Array = stage.game.events.duplicate()
		stage.game.events.clear()
		field.present(view, events, TICK)
		await process_frame
		await RenderingServer.frame_post_draw
		if i >= WARM:
			counted = maxi(counted, field.marks._brush.calls)
			calls.append(RenderingServer.viewport_get_render_info(root.get_viewport_rid(),
				RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
			spent.append(field.marks.spent)
	var sum: int = calls.reduce(func(a: int, b: int) -> int: return a + b, 0)
	spent.sort()
	print("%-12s %8.1f %8d %8d %12.2f %8.2f" % [scene, float(sum) / calls.size(), calls.max(), counted, spent[spent.size() / 2] / 1000.0, spent[-1] / 1000.0])
	field.free()
	await process_frame


## Two hackers of ours in their base, and three of theirs in ours.
func _break_in(stage: Stage) -> void:
	for s in 2:
		var owner: String = ["player", "rival"][s]
		var way := -1 if s == 0 else 1
		for i in 8:
			stage.put(owner, "power", way * (900 + i * 150), 1100, 3)
		var desk := stage.put(owner, "bureau", way * 900, 900, 3)
		var theirs: Array = stage.side(["rival", "player"][s]).buildings.filter(func(b: Dictionary) -> bool:
			return b.kind in ["refinery", "factory", "cannon"] and absf(b.pos.x - stage.middle.x) < 1100)
		for b: Dictionary in theirs.slice(0, 2 + s):
			stage.game.Hack.Fog.remember(stage.side(owner), b)
			stage.hacker(desk, {"refinery": "siphon", "factory": "lock", "cannon": "takeover"}[b.kind], b, "connected", 1.0, 0.3)
