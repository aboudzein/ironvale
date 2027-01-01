extends SceneTree
## What the Skirmish sidebar costs over a base of sixty buildings with a hundred
## and fifty units to a side, in a ceasefire and at war. Needs no display.
##
##   godot --headless --path native --script "$PWD/scripts/benchmark-console.gd"
##
## Every part is a canvas of its own and is only drawn when it has to be, so the
## table says how often that was, what one drawing costs and what that comes to
## for each frame. `plan` is the look at the base and the choice of parts. Linux
## tells how long a thread waited for a processor, and that time is left out. Other
## systems give plain elapsed time.
##
##   select=army    with every unit selected, or the kind of one building
##   tab=military   with another tab open
##   hackers=1      with hackers inside buildings of both sides and the Bureau open
const Camera = preload("res://client/input/camera.gd")
const Commands = preload("res://client/skirmish/commands.gd")
const Field = preload("res://client/skirmish/field.gd")
const Hud = preload("res://client/ui/hud.gd")
const Stage = preload("res://tests/support/stage.gd")
const THREATS := "res://modules/threats/module.gd"
const TICK := 1.0 / 60.0
const WARM := 60
const FRAMES := 240
var _options := {"select": "", "tab": "city", "hackers": "0"}


class Packs extends RefCounted:
	var packs := []
	var errors := []
	func structures() -> Dictionary: return {}
	func tips() -> Array: return []


class Clock:
	static var spent := {}
	static var frame := 0
	static var parts := {}
	# What reading the clock adds to each measurement.
	static var toll := 0

	static func now() -> int:
		var waits := FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
		return Time.get_ticks_usec() - (int(waits.get_line().get_slice(" ", 1)) / 1000 if waits else 0)

	static func note(part: String, start: int) -> void:
		var took := maxi(0, now() - start - toll)
		if not spent.has(part):
			spent[part] = []
		spent[part].append(took)
		frame += took
		parts[part] = took

	static func calibrate() -> void:
		var all := []
		for i in 200:
			var start := now()
			all.append(now() - start)
		all.sort()
		toll = all[100]


class Canvas extends "res://client/skirmish/console/sheet.gd":
	func _draw() -> void:
		var start := Clock.now()
		super()
		Clock.note(name, start)


class Timed extends "res://client/ui/hud.gd":
	func _init() -> void:
		canvas = Canvas

	func _draw() -> void:
		var start := Clock.now()
		super()
		Clock.note("plan", start)


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.split("=", true, 1)
		if pair.size() == 2:
			_options[pair[0]] = pair[1]
	_run.call_deferred()


func _run() -> void:
	# The arrows at the edge of the field belong to an optional module.
	var threats: Node = load(THREATS).new() if ResourceLoader.exists(THREATS) else null
	if threats:
		root.add_child(threats)
	Clock.calibrate()
	for war: bool in [false, true]:
		await _measure(war)
	if threats:
		threats.free()
	quit()


## Three desks of each side at work on the nearest buildings they can use.
func _break_in(game) -> void:
	for s in game.sides:
		var foe = game.enemy(s.id)
		for b in foe.buildings:
			s.scouted[b.id] = b.duplicate(true)
		var bureau: Dictionary = s.buildings.filter(func(b): return b.kind == "bureau")[0]
		for op in ["investigate", "siphon", "lock"]:
			# The crews of both armies are full, and nobody has to pay here.
			game.Hack.create(game, s, bureau.id, 0)
			for id in s.scouted:
				if s.hack(s.hackers.back().id, op, id) == "":
					break
		if s.hackers.all(func(each): return each.op == ""):
			push_error("Nobody breaks in")


func _measure(war: bool) -> void:
	var stage := Stage.new("highland-reach", Vector2(2140, 1450))
	stage.battlefield()
	if _options.hackers == "1":
		for i in 2:
			var owner: String = ["player", "rival"][i]
			var way: int = [-1, 1][i]
			stage.put(owner, "bureau", way * 700, 860, 3)
			# The base is short of power, and hackers are among the first to lose it.
			for j in 12:
				stage.put(owner, "power", way * (900 + j % 6 * 180), 860 + j / 6 * 180, 3)
	stage.open(war)
	var game := stage.game
	if _options.hackers == "1":
		_break_in(game)
	var camera := Camera.new()
	camera.size = Vector2(1600, 900)
	camera.center = stage.middle - Vector2(900, 0)
	camera.zoom = 0.97
	var field := Field.new()
	root.add_child(field)
	field.setup(game, camera)
	var orders := Commands.new(game, camera)
	var hud := Timed.new()
	root.add_child(hud)
	hud.size = camera.size
	hud.setup(game, orders, camera, Packs.new())
	hud.console.open(_options.tab)
	if _options.select == "army":
		orders.view.army = game.player.units.map(func(u): return u.id)
	elif _options.hackers == "1":
		orders.view.sites = [game.player.buildings.filter(func(b): return b.kind == "bureau")[0].id]
	elif _options.select != "":
		orders.view.sites = [game.player.buildings.filter(func(b): return b.kind == _options.select)[0].id]
	var frames := []
	var worst := {}
	for i in WARM + FRAMES:
		game.update(TICK)
		var events: Array = game.events.duplicate()
		game.events.clear()
		orders.track(Vector2(-1, -1))
		if i == WARM:
			Clock.spent.clear()
			frames.clear()
		Clock.frame = 0
		Clock.parts = {}
		var start := Clock.now()
		hud.console.hear(events)
		Clock.note("events", start)
		field.present(orders.view, events, TICK)
		hud.fog_texture = field.shroud.texture
		hud.queue_redraw()
		await process_frame
		if i >= WARM and (frames.is_empty() or Clock.frame > frames.max()):
			worst = Clock.parts
		frames.append(Clock.frame)
	print("War" if war else "Ceasefire")
	print("  %-8s %9s %10s %10s %10s" % ["part", "a second", "one, ms", "worst, ms", "a frame, ms"])
	for part: String in Clock.spent:
		var all: Array = Clock.spent[part]
		all.sort()
		var sum := 0.0
		for took in all:
			sum += took
		print("  %-8s %9.1f %10.2f %10.2f %10.3f" % [part, all.size() * 60.0 / FRAMES, all[all.size() / 2] / 1000.0, all[-1] / 1000.0, sum / FRAMES / 1000.0])
	var total := 0.0
	for took in frames:
		total += took
	frames.sort()
	print("  every frame: average %.2f ms, 95%% below %.2f, worst %.2f" % [total / frames.size() / 1000.0, frames[int(frames.size() * 0.95)] / 1000.0, frames[-1] / 1000.0])
	var names := worst.keys()
	names.sort_custom(func(a, b): return worst[a] > worst[b])
	print("  the worst: ", ", ".join(names.slice(0, 8).map(func(part): return "%s %.2f" % [part, worst[part] / 1000.0])))
	hud.free()
	field.free()
	await process_frame
