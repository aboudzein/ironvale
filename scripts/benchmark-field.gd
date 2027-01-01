extends SceneTree
## Script cost of the Skirmish field with sixty buildings and a hundred and fifty
## units to a side, at war and all in view. Needs no display. Prints the median
## milliseconds of each part over two seconds of play.
##
##   godot --headless --path native --script "$PWD/scripts/benchmark-field.gd"
const Camera = preload("res://client/input/camera.gd")
const Field = preload("res://client/skirmish/field.gd")
const Marks = preload("res://client/skirmish/marks.gd")
const Stage = preload("res://tests/support/stage.gd")
const TICK := 1.0 / 60.0
var _spent := {}


func _initialize() -> void:
	_run.call_deferred()


func _time(label: String, work: Callable) -> void:
	var start := Time.get_ticks_usec()
	work.call()
	if not _spent.has(label):
		_spent[label] = []
	_spent[label].append(Time.get_ticks_usec() - start)


func _run() -> void:
	for quiet: bool in [true, false]:
		_spent.clear()
		var stage := Stage.new("highland-reach", Vector2(2140, 1450))
		stage.battlefield()
		stage.open(not quiet)
		var camera := Camera.new()
		camera.size = Vector2(1600, 900)
		camera.center = stage.middle
		camera.zoom = 0.3
		var field := Field.new()
		root.add_child(field)
		field.setup(stage.game, camera)
		var view := Marks.blank()
		for i in 150:
			stage.game.update(TICK)
			var events: Array = stage.game.events.duplicate()
			stage.game.events.clear()
			if i < 30:
				field.present(view, events, TICK)
				continue
			var clock: float = stage.game.time
			field.clock = clock
			_time("buildings", field.estate.present.bind(events, clock, TICK))
			_time("units", field.ranks.present.bind(events, clock, clock - TICK, TICK))
			_time("fire", field.fire.present.bind(events, clock))
			_time("wear", field.estate.settle.bind(clock))
			_time("people", field.crowd.present.bind(field.estate, clock))
			_time("ground", field._land)
			_time("fog", field.shroud.present.bind(stage.game.intel, camera))
			_time("marks", field.marks.present.bind(view, events, clock))
		var total := 0.0
		print("Ceasefire" if quiet else "War")
		for label: String in _spent:
			_spent[label].sort()
			var middle: float = _spent[label][_spent[label].size() / 2] / 1000.0
			total += middle
			print("  %-10s %6.2f ms   worst %6.2f" % [label, middle, _spent[label][-1] / 1000.0])
		print("  %-10s %6.2f ms" % ["total", total])
		field.free()
		await process_frame
	quit()
