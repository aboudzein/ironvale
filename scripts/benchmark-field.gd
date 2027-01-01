extends SceneTree
## Script cost of the Skirmish field over one base, with sixty buildings and a
## hundred and fifty units to a side. Needs no display. Prints the median and the
## worst milliseconds of each part over two seconds of play.
##
##   godot --headless --path native --script "$PWD/scripts/benchmark-field.gd" -- zoom=0.97
##
##   zoom    how close the camera is, 0.97 by default. 0.3 shows both bases
##   at      x,y of the view from the middle of the battle, in map units
##   frames  how many frames to measure
##
## On Linux the time this thread spent waiting for a processor is taken out, so
## the numbers mean the same on a busy machine. They leave out the graphics card.
const Camera = preload("res://client/input/camera.gd")
const Field = preload("res://client/skirmish/field.gd")
const Marks = preload("res://client/skirmish/marks.gd")
const Stage = preload("res://tests/support/stage.gd")
const TICK := 1.0 / 60.0
const WAITS := "/proc/thread-self/schedstat"
var _options := {"zoom": "0.97", "at": "-900,0", "frames": "120"}
var _spent := {}
var _frames: PackedFloat64Array = []


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.split("=", true, 1)
		if pair.size() == 2 and not pair[0].begins_with("--"):
			_options[pair[0]] = pair[1]
	_run.call_deferred()


## Microseconds on a processor.
static func _busy() -> int:
	var waited := 0
	var file := FileAccess.open(WAITS, FileAccess.READ)
	if file:
		waited = file.get_line().get_slice(" ", 1).to_int() / 1000
	return Time.get_ticks_usec() - waited


func _time(label: String, work: Callable) -> void:
	var start := _busy()
	work.call()
	var took := _busy() - start
	if not _spent.has(label):
		_spent[label] = []
	_spent[label].append(took)
	_frames[-1] += took


func _run() -> void:
	var offset: PackedStringArray = _options.at.split(",")
	for quiet: bool in [true, false]:
		_spent.clear()
		_frames.clear()
		var stage := Stage.new("highland-reach", Vector2(2140, 1450))
		stage.battlefield()
		stage.open(not quiet)
		var camera := Camera.new()
		camera.size = Vector2(1600, 900)
		camera.center = stage.middle + Vector2(offset[0].to_float(), offset[1].to_float())
		camera.zoom = _options.zoom.to_float()
		var field := Field.new()
		root.add_child(field)
		field.setup(stage.game, camera)
		var view := Marks.blank()
		for i in 30 + _options.frames.to_int():
			stage.game.update(TICK)
			var events: Array = stage.game.events.duplicate()
			stage.game.events.clear()
			if i < 30:
				field.present(view, events, TICK)
				continue
			var clock: float = stage.game.time
			field.clock = clock
			_frames.append(0.0)
			_time("buildings", field.estate.present.bind(events, clock, TICK))
			_time("units", field.ranks.present.bind(events, clock, clock - TICK, TICK))
			_time("fire", field.fire.present.bind(events, clock))
			_time("wear", field.estate.settle.bind(clock))
			_time("people", field.crowd.present.bind(field.estate, clock))
			_time("ground", field._land)
			_time("fog", field.shroud.present.bind(stage.game.intel, camera))
			_time("marks", field.marks.present.bind(view, events, clock))
		print("%s at zoom %s" % ["Ceasefire" if quiet else "War", _options.zoom])
		for label: String in _spent:
			_report(label, _spent[label])
		_report("frame", Array(_frames))
		field.free()
		await process_frame
	quit()


func _report(label: String, spent: Array) -> void:
	spent.sort()
	print("  %-10s %6.2f ms   worst %6.2f" % [label, spent[spent.size() / 2] / 1000.0, spent[-1] / 1000.0])
