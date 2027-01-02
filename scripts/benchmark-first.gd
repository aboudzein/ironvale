extends SceneTree
## The first forty seconds of the first match, as a player gets them: the real app opens
## New Game, starts an outpost Skirmish on Highland Reach and lets it stand there, while
## the field still makes whatever this match may need later on.
##
##   godot --path native --resolution 1600x900 --script "$PWD/scripts/benchmark-first.gd" -- --detail=high
##
## The app keeps its own pace, so 60 pictures a second are the most there can be. Counting
## starts with the first picture after the curtain. The five worst frames say what was made
## in them: building models, steps of the rehearsal, or nothing of either.
##
##   offscreen=1     needs no visible window. Every frame is then read back, which adds the
##                   time to copy a whole picture
##   menu=20         rests so many seconds in New Game first, where a part is made already
##   seconds=40      how long to measure
##   cpu=1           counts the processor's time of this thread instead of the clock, for a
##                   busy machine. Linux only. The field then also decides by it. With
##                   cpu=0.25 everything counts as if this computer were four times as quick
##   csv=FILE        every frame in a file: second, milliseconds, what is left, what was made
##
## It also runs when it is copied into 0.14.1, to compare.
const Main = preload("res://app/main.tscn")
const Maps = preload("res://kernel/maps.gd")
const Store = preload("res://app/city_store.gd")
const Extensions = preload("res://kernel/extensions.gd")
const Rehearsal = preload("res://client/skirmish/rehearsal.gd")
const Terrain = preload("res://game/terrain.gd")
const SCHED := "/proc/thread-self/schedstat"
const SHELF := "res://client/skirmish/shelf.gd"
var _options := {"offscreen": "0", "menu": "0", "seconds": "40", "cpu": "0", "csv": ""}
var _app
var _last := 0
var _share := 0.0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.split("=", true, 1)
		if pair.size() == 2 and _options.has(pair[0]):
			_options[pair[0]] = pair[1]
	_share = _options.cpu.to_float()
	_run.call_deferred()


## Microseconds this thread has worked.
func _worked() -> int:
	return int(FileAccess.open(SCHED, FileAccess.READ).get_line().get_slice(" ", 0).to_int() / 1000.0 * _share)


func _now() -> int:
	return _worked() if _share > 0.0 else Time.get_ticks_usec()


func _frame() -> float:
	await process_frame
	if _options.offscreen == "1":
		RenderingServer.force_draw(false)
		assert(root.get_texture().get_image().get_width() > 0)
	var now := _now()
	var passed := (now - _last) / 1000.0
	_last = now
	return passed


## The building models that are still to be made, in either version.
func _queue() -> Array:
	var shelf: Variant = _app.world.estate._shelf
	return (shelf if shelf is Array else shelf._jobs).duplicate()


static func _name(job: Array) -> String:
	return "%s %d %s%s" % [job[0], job[1], job[2], ["", " (fires)"][job[3]] if job.size() > 3 else ""]


func _run() -> void:
	if _options.offscreen == "1":
		RenderingServer.render_loop_enabled = false
	if _share > 0.0 and ResourceLoader.exists(SHELF) and load(SHELF).source_code.contains("static var ticks"):
		load(SHELF).ticks = _worked
	print("%s, %s, %d x %d%s%s" % [RenderingServer.get_video_adapter_name(), OS.get_processor_name(), root.size.x, root.size.y,
		", offscreen" if _options.offscreen == "1" else "", ", processor time" + (" x %s" % _options.cpu if _share != 1.0 else "") if _share > 0.0 else ""])
	# Nobody's games, packs or settings are read or written.
	var scratch := DirAccess.create_temp("ironvale_first")
	var path := scratch.get_current_dir()
	_app = Main.instantiate()
	_app.maps = Maps.new("res://maps", path.path_join("maps"))
	_app.cities = Store.new(path.path_join("slots.iv"))
	_app.extensions = Extensions.new(path.path_join("empty"), path.path_join("packs"), path.path_join("prefs.json"))
	if "display_path" in _app:
		_app.display_path = path.path_join("display.json")
	root.add_child(_app)
	for i in 10:
		await _frame()
	_app.action("survey")
	for i in 10:
		await _frame()
	var until := Time.get_ticks_msec() + int(_options.menu.to_float() * 1000.0)
	while Time.get_ticks_msec() < until:
		await _frame()
	assert(Terrain.current.id == "highland-reach" and _app.hud.survey.skirmish)
	_app.hud.survey.seed = 3
	_app.action("outpost")
	var start := Time.get_ticks_usec()
	# Without a screen the app has no curtain, and the field is asked directly.
	if not _app._warming:
		while _app.world.warm():
			await _frame()
	while _app._warming:
		await _frame()
	print("curtain: %.1f s, %d steps and %d building models left" % [(Time.get_ticks_usec() - start) / 1e6, Rehearsal.EARLY.size() + Rehearsal.LATE.size() - Rehearsal.done, _queue().size()])
	_last = _now()
	await _measure()
	_app.free()
	quit()


func _measure() -> void:
	var rows := []
	var start := Time.get_ticks_usec()
	var queue := _queue()
	var steps: int = Rehearsal.done
	var empty := 0.0 if queue.is_empty() else -1.0
	while Time.get_ticks_usec() - start < _options.seconds.to_float() * 1e6:
		var passed: float = await _frame()
		var second := (Time.get_ticks_usec() - start) / 1e6
		var left := _queue()
		var made := []
		if left.size() != queue.size():
			made = queue.filter(func(job: Array) -> bool: return job not in left).map(_name)
		while steps < Rehearsal.done:
			made.append("step " + (Rehearsal.EARLY + Rehearsal.LATE)[steps])
			steps += 1
		if left.is_empty() and empty < 0.0:
			empty = second
		queue = left
		rows.append([passed, second, left.size(), made])
	if _options.csv != "":
		var file := FileAccess.open(_options.csv, FileAccess.WRITE)
		for row: Array in rows:
			file.store_line("%.3f,%.2f,%d,%s" % [row[1], row[0], row[2], " + ".join(row[3])])
	var times := rows.map(func(row: Array) -> float: return row[0])
	times.sort()
	print("%-24s %8s %8s %8s %8s %8s %8s %8s" % ["milliseconds a frame", "frames", "median", "95%", "99%", "worst", "over 33", "over 50"])
	print("%-24s %8d %8.2f %8.2f %8.2f %8.2f %8d %8d" % ["the first %s seconds" % _options.seconds, times.size(), times[times.size() / 2], times[int(times.size() * 0.95)], times[int(times.size() * 0.99)], times[-1],
		times.filter(func(time_: float) -> bool: return time_ > 33.4).size(), times.filter(func(time_: float) -> bool: return time_ > 50.0).size()])
	print("queue empty after %.1f s" % empty if empty >= 0.0 else "%d building models left" % queue.size())
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for row: Array in rows.slice(0, 5):
		print("  %.1f ms at %.2f s: %s" % [row[0], row[1], ", ".join(row[3]) if row[3] else "nothing made"])
