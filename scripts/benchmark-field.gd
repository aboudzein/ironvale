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
##   hackers 12 puts that many connections over the two bases, a few of them into the
##           player's own, with four freight trucks and a veil. None by default
##   air     60 puts that many aircraft over the view, half of them hostile, with a third
##           as many guns that shoot at them without ever bringing one down
##   army    0 leaves out the bases and armies on the ground
##   ships   40 puts that many ships of both sides on the open sea, all of them sailing, and
##           nothing else. 0 is the same empty sea, to compare
##   chosen  200 selects that many units, and the same ones anew every second, so that they
##           all flash. None by default
##
## On Linux the time this thread spent waiting for a processor is taken out, so
## the numbers mean the same on a busy machine. They leave out the graphics card.
const Camera = preload("res://client/input/camera.gd")
const Field = preload("res://client/skirmish/field.gd")
const Marks = preload("res://client/skirmish/marks.gd")
const Stage = preload("res://tests/support/stage.gd")
const TICK := 1.0 / 60.0
const SEA := Vector2(9300, 3800)
const WAITS := "/proc/thread-self/schedstat"
var _options := {"zoom": "0.97", "at": "-900,0", "frames": "120", "hackers": "0", "air": "0", "army": "1", "ships": "", "chosen": "0"}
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
		var sea: bool = _options.ships != ""
		if sea:
			offset = ["0", "0"]
		var stage := Stage.new("kestrel-sound", SEA) if sea else Stage.new("highland-reach", Vector2(2140, 1450))
		var sail := Callable()
		if sea:
			stage.put("player", "hq", -5600, -2400)
			stage.put("rival", "hq", -5600, 2400)
			sail = stage.flotilla(_options.ships.to_int())
		elif _options.army != "0":
			stage.battlefield()
		stage.explore("player")
		if _options.hackers != "0":
			_invite(stage, _options.hackers.to_int())
		if _options.air != "0":
			stage.scramble(_options.air.to_int(), Vector2(offset[0].to_float(), offset[1].to_float()))
		stage.open(not quiet)
		if sea:
			sail.call()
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
			if _options.chosen != "0":
				view.selected = [] if i % 60 == 59 else stage.game.units.slice(0, _options.chosen.to_int()).map(func(u: Dictionary) -> int: return u.id)
			_frames.append(0.0)
			_time("signals", field.signals.read.bind(stage.game))
			_time("buildings", field.estate.present.bind(events, clock, TICK))
			_time("units", field.ranks.present.bind(events, clock, clock - TICK, TICK))
			_time("aircraft", field.wing.present.bind(events, clock, TICK))
			_time("ships", field.armada.present.bind(events, clock, TICK))
			_time("fire", field.fire.present.bind(events, clock))
			_time("wear", field.estate.settle.bind(clock))
			_time("grips", field.grip.present.bind(field.signals, field.estate, clock))
			_time("veils", field.veil.present.bind(stage.game.player.veils, clock))
			_time("flash", field.flash.present.bind(stage.game, view.selected, TICK))
			_time("people", field.crowd.present.bind(field.estate, clock))
			_time("ground", field._land)
			_time("fog", field.shroud.present.bind(stage.game.intel, camera))
			_time("lines", field.wire.present.bind(field.signals, field.estate, field.ranks, camera, clock))
			_time("marks", field.marks.present.bind(view, events, clock))
		print("%s at zoom %s" % ["Ceasefire" if quiet else "War", _options.zoom])
		if _options.hackers != "0":
			print("  %d lines, %d buildings in other hands" % [field.wire.count(), field.grip.count()])
		for label: String in _spent:
			_report(label, _spent[label])
		_report("frame", Array(_frames))
		field.free()
		await process_frame
	quit()


## Connections that last as long as the measurement, some of them into our own base.
func _invite(stage: Stage, count: int) -> void:
	var ops := {"power": "blackout", "factory": "lock", "refinery": "siphon", "cannon": "takeover"}
	var seats := [stage.put("player", "bureau", -900, 900, 3), stage.put("rival", "bureau", 900, 900, 3)]
	for side in ["player", "rival"]:
		for i in 8:
			stage.put(side, "power", (-1 if side == "player" else 1) * (900 + i * 150), 1100, 3)
	for s in 2:
		var left := count if s == 0 else 4
		var theirs: Array = stage.side(["rival", "player"][s]).buildings
		for b: Dictionary in theirs:
			if left > 0 and ops.has(b.kind):
				left -= 1
				stage.game.Hack.Fog.remember(stage.side(seats[s].owner), b)
				stage.hacker(seats[s], ops[b.kind], b, "connected", 1.0, 0.05)
	stage.put("player", "veil", -1100, 900, 2)
	for i in 2:
		stage.put("player", "freight", -600 + i * 200, 900, 2, {"trade": "sell"})
	stage.explore("player")


func _report(label: String, spent: Array) -> void:
	spent.sort()
	print("  %-10s %6.2f ms   best tenth %6.2f   worst %6.2f" % [label, spent[spent.size() / 2] / 1000.0, spent[spent.size() / 10] / 1000.0, spent[-1] / 1000.0])
