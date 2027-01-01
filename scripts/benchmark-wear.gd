extends SceneTree
## What the life of 120 buildings costs the frame. Script time works headless.
## With a display it also counts draw calls and times whole frames, on whatever
## renderer is there, so compare its rows with each other and not across machines.
##
##   godot --headless --path native --script "$PWD/scripts/benchmark-wear.gd"
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path native \
##     --resolution 1600x900 --script "$PWD/scripts/benchmark-wear.gd"
const Library = preload("res://client/models/library.gd")
const Camera = preload("res://client/input/camera.gd")
const Battlefield = preload("res://client/world/battlefield.gd")
const Wear = preload("res://client/world/wear/wear.gd")
const WallStandIn = preload("res://tests/wall_stand_in.gd")
const KINDS := {"factory": 94, "power": 68, "refinery": 77, "district": 78, "cannon": 58, "gatling": 58, "radar": 65, "tesla": 53}
const DT := 1.0 / 60.0
const FRAMES := 240
const TOWN := 120
var _stage: Node3D
var _wear: Wear
var _town := []
var _walls := []
var _ruins := []
var _clock := 100.0
var _next := 1


func _initialize() -> void:
	WallStandIn.lend(Library)
	_run.call_deferred()


func _structure(kind: String, radius: float, pos: Vector2, style := "vale") -> Dictionary:
	_next += 1
	return {"id": _next, "kind": kind, "level": 1, "radius": radius, "hp": 1000.0, "max_hp": 1000.0, "ready": true, "work": 1.0,
		"raising": 0, "on": true, "powered": true, "mending": false, "style": style, "owner": "player", "pos": pos, "angle": 0.0}


func _stand(s: Dictionary) -> Dictionary:
	var model := Library.structure(s.kind, s.level, s.style)
	model.position = Camera.ground(s.pos)
	_stage.add_child(model)
	return {"s": s, "model": model}


func _run() -> void:
	var drawn := DisplayServer.get_name() != "headless"
	_stage = Battlefield.new()
	root.add_child(_stage)
	_stage._lighting()
	_wear = Wear.new()
	_stage.add_child(_wear)
	var camera := Camera.new()
	camera.size = root.get_visible_rect().size
	camera.center = Vector2(4000, 4000)
	camera.zoom = 0.38
	var lens := Camera3D.new()
	lens.projection = Camera3D.PROJECTION_ORTHOGONAL
	_stage.add_child(lens)
	camera.apply_to(lens)
	lens.make_current()
	print("Godot ", Engine.get_version_info().string, " / ", OS.get_processor_name(), " / ", RenderingServer.get_video_adapter_name())
	for kind: String in KINDS:
		for style: String in ["vale", "cinder"]:
			var start := Time.get_ticks_usec()
			for level in 3:
				_wear.prepare(kind, level + 1, style, KINDS[kind])
			print("  prepare %-8s %-6s %5.1f ms for three levels" % [kind, style, (Time.get_ticks_usec() - start) / 1000.0])
	_wear.prepare("wall", 1, "vale", 30.0)
	for i in TOWN:
		var kind: String = KINDS.keys()[i % KINDS.size()]
		var at := Vector2(4000, 4000) + Vector2(i % 12 - 7.5, (i / 12 - 4.5) * 1.1) * 220.0
		_town.append(_stand(_structure(kind, KINDS[kind], at, "cinder" if i % 24 >= 12 else "vale")))
	print("%-34s %9s %9s %7s %7s %7s%s" % ["state", "median us", "p95 us", "worn", "nodes", "puffs", "    draws  frame ms" if drawn else ""])
	await _measure("120 healthy", drawn)
	for i in 12:
		_town[i * 7].s.hp = 80.0 + i * 12.0
	await _measure("12 burning", drawn)
	await _measure("12 burning, hit every frame", drawn, func(f: int) -> void:
		for i in 12:
			_town[i * 7].s.hp = 60.0 + fmod(f * 7.0 + i * 30.0, 250.0))
	for i in 10:
		_town[i * 7 + 3].s.powered = false
	await _measure("and 10 dark", drawn)
	for i in 4:
		_town[i * 9 + 5].s.merge({"ready": false, "raising": 1, "work": 0.3}, true)
		_town[i * 9 + 6].s.merge({"raising": 2, "work": 0.3}, true)
	await _measure("and 8 sites at work", drawn, func(_f: int) -> void:
		for i in 4:
			_town[i * 9 + 5].s.work = minf(0.98, _town[i * 9 + 5].s.work + DT / 20.0)
			_town[i * 9 + 6].s.work = _town[i * 9 + 5].s.work)
	for i in 100:
		var s := _structure("wall", 30.0, Vector2(2600 + i * 27, 2550))
		s.merge({"ready": false, "raising": 1, "work": 0.0 if i > 3 else 0.5}, true)
		_walls.append(_stand(s))
	await _measure("and 100 wall sections waiting", drawn)
	for i in 8:
		var cell: Dictionary = _town[i * 11 + 1]
		_ruins.append(cell.s.merged({"at": _clock}))
		cell.fallen = true
	await _measure("and 8 falling at once", drawn)
	_stage.free()
	await process_frame
	quit()


func _measure(label: String, drawn: bool, change := Callable()) -> void:
	var samples := []
	var frames := []
	var total := 24 if drawn else FRAMES
	var worst := 0
	for f in total:
		if change.is_valid():
			change.call(f)
		_clock += DT
		var start := Time.get_ticks_usec()
		for cell: Dictionary in _town + _walls:
			if not cell.has("fallen"):
				_wear.building(cell.s, cell.model, _clock)
		for i in _ruins.size():
			_wear.ruin(_ruins[i], _clock, _town[i * 11 + 1].model)
		_wear.present(_clock)
		var spent := Time.get_ticks_usec() - start
		samples.append(spent)
		if f == 0:
			worst = spent
		if drawn:
			var before := Time.get_ticks_usec()
			await process_frame
			frames.append(Time.get_ticks_usec() - before)
	samples.sort()
	frames.sort()
	var seen := _wear.census()
	print("%-34s %9d %9d %7d %7d %7d%s   first frame %.1f ms" % [label, samples[total / 2], samples[floori(total * 0.95)], seen.worn + seen.ruins,
		seen.nodes, seen.puffs, "  %7d  %7.1f" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), frames[total / 2] / 1000.0] if drawn else "", worst / 1000.0])
