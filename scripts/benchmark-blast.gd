extends SceneTree
## What the two big explosions cost, in a full base of sixty damaged buildings with sixty
## aircraft over it. Each row says how long a quiet frame takes, the one with the hit, and
## the slowest in the two seconds after it.
##
##   godot --fixed-fps 30 --path native --resolution 1600x900 --script "$PWD/scripts/benchmark-blast.gd" -- --detail=high
##
## On Linux it counts the computing time of the main thread, which hardly depends on what
## else the machine is doing. Elsewhere it takes the clock on the wall. Without a display
## it measures the rules and the scripts alone.
##
## The field first builds every model it may need later and does all its rehearsing. In a
## match that is over long before the first missile, and it would hide everything else.
## only=missile measures a single row.
const Camera = preload("res://client/input/camera.gd")
const Commands = preload("res://client/skirmish/commands.gd")
const Field = preload("res://client/skirmish/field.gd")
const Hud = preload("res://client/ui/hud.gd")
const Stage = preload("res://tests/support/stage.gd")
const KINDS := ["power", "district", "factory", "cannon", "barracks", "depot", "satellite", "radar", "bastion", "reactor"]
const STEP := 1.0 / 30.0
const THREAD := "/proc/thread-self/schedstat"
var _only := ""
var _drawn := DisplayServer.get_name() != "headless"


class Packs extends RefCounted:
	var packs := []
	var errors := []
	func structures() -> Dictionary: return {}
	func tips() -> Array: return []


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("only="):
			_only = argument.trim_prefix("only=")
	_run.call_deferred()


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	print("%s, %s, %s" % [RenderingServer.get_video_adapter_name() if _drawn else "no display", OS.get_processor_name(),
		"computing time of the main thread" if FileAccess.file_exists(THREAD) else "wall clock"])
	print("%-30s %8s %8s %8s %8s" % ["milliseconds", "quiet", "the hit", "worst", "fallen"])
	for row: Array in [["nothing", "", false, 0], ["ten scars", "", false, 10], ["missile", "missile", false, 0], ["reactor", "reactor", false, 0],
			["everything falls", "missile", true, 0]]:
		if _only == "" or _only == row[0]:
			await _measure(row[0], row[1], row[2], row[3])
	quit()


func _spent() -> float:
	var file := FileAccess.open(THREAD, FileAccess.READ)
	return float(file.get_line().get_slice(" ", 0)) / 1e6 if file else Time.get_ticks_usec() / 1e3


func _measure(label: String, kind: String, all: bool, scars: int) -> void:
	var stage := Stage.new("kestrel-sound", Vector2(3500, 2250))
	var game := stage.game
	stage.put("rival", "hq", 2300, 3700)
	for i in 60:
		var b := stage.put("player", "hq" if i == 0 else KINDS[i % 10], (i % 10 - 4.5) * 172, (i / 10 - 2.5) * 156)
		if i:
			stage.hurt(b, 0.35)
	for i in 60:
		var u := stage.craft("player", ["jet", "drone", "gunship"][i % 3], (i % 10 - 4.5) * 128, (i / 10 - 2.5) * 124)
		u.merge({"flight": "circling", "left": 3500, "post": u.pos, "retreating": true, "max_hp": 1000000, "hp": 1000000}, true)
	stage.open(true)
	for i in scars:
		game.strategic.scars.append({"id": 9000 + i, "kind": ["missile", "reactor"][i % 2], "pos": stage.middle + Vector2((i % 5 - 2) * 380, (i / 5) * 500 - 250),
			"reach": 350.0, "at": game.time - 300.0, "domes": [], "seen": ["player", "rival"]})
	var camera := Camera.new()
	camera.size = Vector2(1600, 900)
	camera.center = stage.middle + Vector2(0, 260)
	camera.zoom = 0.48
	var field := Field.new()
	root.add_child(field)
	field.setup(game, camera)
	while field.warm():
		await process_frame
		_draw()
	var orders := Commands.new(game, camera)
	var hud := Hud.new()
	hud.size = camera.size
	root.add_child(hud)
	hud.setup(game, orders, camera, Packs.new())
	while field._shelf or field._rehearsal:
		if field._rehearsal and not field._rehearsal.step():
			field._rehearsal.free()
			field._rehearsal = null
		await _frame(game, field, hud, orders)
	var quiet := []
	for i in 60:
		var spent: float = await _frame(game, field, hud, orders)
		if i >= 30:
			quiet.append(spent)
	quiet.sort()
	var before := _spent()
	if kind:
		_hit(game, stage.middle, kind, all)
	var first: float = _spent() - before
	first += await _frame(game, field, hud, orders)
	var worst := 0.0
	for i in 60:
		worst = maxf(worst, await _frame(game, field, hud, orders))
	print("%-30s %8.1f %8.1f %8.1f %8d" % [label, quiet[15], first, worst, game.ruins.size()])
	hud.free()
	field.free()
	await process_frame


func _hit(game, at: Vector2, kind: String, all: bool) -> void:
	if kind == "missile":
		game.strategic._blast(game, 99999, "rival", "missile", at, 350.0, 3000.0, 600.0)
	for b: Dictionary in game.player.buildings:
		if b.hp > 0 and b.kind != "hq" and (all or (kind == "reactor" and b.kind == "reactor" and game.dead.is_empty())):
			b.hp = 0
			game.dead.append(b)
	game.Weapon.resolve(game)


func _draw() -> void:
	if _drawn:
		RenderingServer.force_draw(false, STEP)


func _frame(game, field: Field, hud: Hud, orders: Commands) -> float:
	var before := _spent()
	game.update(STEP)
	var events: Array = game.events.duplicate()
	game.events.clear()
	hud.console.hear(events)
	field.present(orders.view, events, STEP)
	hud.fog_texture = field.shroud.texture
	hud.queue_redraw()
	await process_frame
	_draw()
	return _spent() - before
