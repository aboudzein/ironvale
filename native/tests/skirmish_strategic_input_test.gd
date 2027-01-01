extends "res://tests/skirmish_input_test.gd"
## Use real input and the match's selection, with a record of every command
## sent across the boundary. A preview or an early click must spend nothing.
const Rules = preload("res://game/rules.gd")
const CENTER := Vector2(6260, 3440)
const MAP := Vector2(1420, 96)
const BUTTON := Vector2(1440, 400)
var recorder: Recorder
var warning := ""


class Desk extends Console:
	var map_rect := Rect2(1300, 0, 270, 174)
	var places := {}

	func place_of(key: String) -> Vector2:
		return places.get(key, Rules.IDLE)


class Recorder:
	var id := "player"
	var buildings := []
	var calls := []
	var issue := ""
	var busy := 0

	func scannable(_id, _pos):
		return issue

	func fireable(_id, _pos):
		return issue

	func protectable(site, _pos, _ids := []):
		return "Recharging" if site == busy else issue

	func scan(site, pos):
		calls.append(["scan", site, pos])
		return issue

	func protect(site, pos, ids := []):
		calls.append(["protect", site, pos, ids])
		return issue

	func fire_silo(site, pos):
		calls.append(["fire_silo", site, pos])
		return issue

	func ration(site, on):
		calls.append(["ration", site, on])
		return issue


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for point in [MAP, Vector2(384, 280)]:
		_aim("scan", "scan", point)
		_aim("protect", "bastion", point)
		_missile(point)
	_cancel()
	_group()
	_alerts()
	print("Skirmish strategic input: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func map_point(at: Vector2) -> Vector2:
	return (at - hud.map_rect.position) / hud.map_rect.size * Terrain.WORLD


func _field(job: String) -> Dictionary:
	game = Game.new({"commander": false})
	camera = Camera.new()
	camera.center = CENTER
	camera.yaw = PI / 4
	hud = Desk.new()
	hud.edge = camera.field_rect().end.x
	orders = Commands.new(game, camera)
	orders.message.connect(func(text, bad): warning = text if bad else "")
	recorder = Recorder.new()
	recorder.buildings = game.player.buildings
	orders.side = recorder
	var b := game.structure(game.player, "power", CENTER)
	b.jobs = {job: {}}
	_click(camera.anchor())
	return b


func _world(at: Vector2) -> Vector2:
	return map_point(at) if at.x >= hud.edge else camera.to_world(at)


func _aim(key: String, job: String, at: Vector2) -> void:
	var b := _field(job)
	var v := orders.view
	hud.card = key
	_click(BUTTON)
	var target := _world(at)
	orders.track(target, hud.map_rect.size if at == MAP else Vector2.ZERO)
	_check(v.aim == key and v.valid and v.pointer == target and orders.map_target(), "Aim " + key)
	recorder.issue = "Out of reach"
	orders.track(target)
	_click(at)
	_check(not v.valid and warning == recorder.issue and v.aim == key and not recorder.calls, "Reject " + key)
	recorder.issue = ""
	_click(at)
	_check(recorder.calls == [[key, b.id, target] + ([[]] if key == "protect" else [])], "Send " + key)
	_check(not orders.aiming() and camera._aim == Rules.IDLE and v.sites == [b.id], "Keep selection and camera")
	_press(KEY_KP_ENTER)
	_check(v.aim == key, "Keypad Enter starts " + key)
	_press(KEY_ESCAPE)
	_check(not orders.aiming() and v.sites == [b.id], "Cancel " + key)


func _missile(at: Vector2) -> void:
	var b := _field("silo")
	hud.card = "fire_silo"
	var v := orders.view
	var target := _world(at)
	_press(KEY_ENTER)
	_check(v.aim == "fire_silo" and v.zero == Rules.IDLE, "Enter starts aiming without designating")
	var before := Time.get_ticks_msec()
	_click(at)
	_check(v.zero == target and orders._confirm_after >= before + 600, "Pin the target for at least 600 ms")
	_click(at, MOUSE_BUTTON_LEFT, false, true)
	_click(at)
	_press(KEY_ENTER)
	_click(BUTTON)
	_button(at, true)
	orders._confirm_after = 0
	_button(at, false)
	_click(at, MOUSE_BUTTON_LEFT, false, true)
	_check(not recorder.calls and v.zero == target, "Reject doubles, early confirmations and held clicks")
	var moved := at + Vector2(17, 7)
	_click(moved)
	_press(KEY_ENTER)
	_check(v.zero == _world(moved) and orders.waiting_to_fire() and not recorder.calls, "Repin and restart the wait")
	orders._confirm_after = 0
	orders.track(target)
	_press(KEY_ENTER)
	_check(recorder.calls == [["fire_silo", b.id, _world(moved)]] and not orders.aiming() and v.zero == Rules.IDLE,
			"Enter fires exactly once at the pin even when the pointer moves")
	for confirm in [at, BUTTON]:
		_click(BUTTON)
		_click(at)
		orders._confirm_after = 0
		_click(confirm)
		_check(recorder.calls.back() == ["fire_silo", b.id, target] and not orders.aiming(), "Click to confirm the pinned point")
	_check(recorder.calls.size() == 3, "One missile per confirmation")


func _cancel() -> void:
	var b := _field("silo")
	for cancel in ["escape", "right", "lost", "power"]:
		_press(KEY_ENTER)
		_click(MAP)
		orders._confirm_after = 0
		match cancel:
			"escape": _press(KEY_ESCAPE)
			"right": _click(MAP, MOUSE_BUTTON_RIGHT)
			"lost":
				_button(MAP, true)
				b.owner = "rival"
				_button(MAP, false)
				b.owner = "player"
				orders._focus(b.id)
			"power":
				recorder.issue = "No power"
				_press(KEY_ENTER)
		_check(not orders.aiming() and orders.view.zero == Rules.IDLE and not recorder.calls, "Cancel missile on " + cancel)


func _group() -> void:
	var b := _field("intercept")
	b.ration = true
	_press(KEY_ENTER)
	_check(recorder.calls == [["ration", b.id, false]], "Enter toggles the selected battery")
	b.jobs = {"bastion": {}}
	recorder.busy = b.id
	var other := game.structure(game.player, "power", CENTER + Vector2(0, 300))
	other.jobs = b.jobs
	var a := game.spawn(game.player, "rifle", CENTER + Vector2(200, 0))
	var c := game.spawn(game.player, "rifle", CENTER + Vector2(300, 0))
	orders._selection(true, [a.id, c.id])
	_press(KEY_ENTER)
	orders.cancel()
	_check(recorder.calls.back() == ["protect", other.id, (a.pos + c.pos) / 2, [a.id, c.id]], "A ready projector follows a copy of the selection")


func _alerts() -> void:
	_field("scan")
	hud.places = {"alert": CENTER, "alert/silo": CENTER + Vector2(80, 40)}
	_press(KEY_BACKSPACE)
	_check(camera._aim == CENTER, "Jump to the announced impact")
	action("alert/silo")
	_check(camera._aim == hud.places["alert/silo"], "Jump to a scouted Silo")
	action("alert/unknown")
	_check(camera._aim == hud.places["alert/silo"], "An unscouted Silo cannot move the camera")
