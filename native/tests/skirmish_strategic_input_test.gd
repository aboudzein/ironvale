extends "res://tests/skirmish_input_test.gd"
## Real commands from control events, with a small desk for the map rectangle
## and alert places. No wait in the suite depends on the machine's speed.
const Rules = preload("res://game/rules.gd")
const CENTER := Vector2(6260, 3440)
const BUTTON := Vector2(1440, 400)
var warning := ""


class Desk extends Console:
	var map_rect := Rect2(1300, 0, 270, 174)
	var places := {}

	func place_of(key: String) -> Vector2:
		return places.get(key, Rules.IDLE)


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for on_map in [true, false]:
		_aim("scan", "satellite", on_map)
		_aim("protect", "bastion", on_map)
		_missile(on_map)
	_drag()
	_cancel()
	_group()
	_alerts()
	print("Skirmish strategic input: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func map_point(at: Vector2) -> Vector2:
	return (at - hud.map_rect.position) / hud.map_rect.size * Terrain.WORLD


func _mini(pos: Vector2) -> Vector2:
	return hud.map_rect.position + pos / Terrain.WORLD * hud.map_rect.size


func _field(kind: String) -> Dictionary:
	game = Game.new({"commander": false})
	camera = Camera.new()
	camera.center = CENTER
	camera.yaw = PI / 4
	hud = Desk.new()
	hud.edge = camera.field_rect().end.x
	orders = Commands.new(game, camera)
	orders.message.connect(func(text, bad): warning = text if bad else "")
	var s := game.player
	game.structure(s, "reactor", CENTER + Vector2(0, 320))
	var b := game.structure(s, kind, CENTER)
	game.refresh(s, true)
	_click(camera.anchor())
	_check(orders.view.sites == [b.id], "Pick " + kind)
	return b


func _world(at: Vector2) -> Vector2:
	return map_point(at) if at.x >= hud.edge else camera.to_world(at)


func _aim(key: String, kind: String, on_map: bool) -> void:
	var b := _field(kind)
	var s := game.player
	var v := orders.view
	hud.card = key
	_click(BUTTON)
	var at := _mini(CENTER + Vector2(50, 45)) if on_map else Vector2(490, 340)
	var target := _world(at)
	orders.track(target, hud.map_rect.size if on_map else Vector2.ZERO)
	_check(v.aim == key and v.valid and v.pointer == target and orders.map_target(), "Aim " + key)
	if key == "protect":
		var far := _mini(game.find(game.rival.hq).pos)
		orders.track(map_point(far), hud.map_rect.size)
		_click(far)
		_check(not v.valid and warning == s.protectable(b.id, map_point(far)) and v.aim == key and not s.domes(), "Reject distant shield")
	_click(at)
	var records := s.scans() if key == "scan" else s.domes()
	_check(records.size() == 1 and records[0].pos == target and b.ready_in > 0, "Send " + key)
	_check(not orders.aiming() and camera._aim == Rules.IDLE and v.sites == [b.id], "Keep selection and camera")
	_press(KEY_KP_ENTER)
	_check(not orders.aiming() and warning.contains("Recharging"), "Report recharge from keypad Enter")
	b.ready_in = 0
	_press(KEY_KP_ENTER)
	_check(v.aim == key, "Keypad Enter starts " + key)
	_press(KEY_ESCAPE)
	_check(not orders.aiming() and v.sites == [b.id], "Cancel " + key)


func _ready_silo() -> Dictionary:
	var b := _field("silo")
	hud.card = "fire_silo"
	_press(KEY_ENTER)
	_check(not orders.aiming() and warning == game.player.fireable(b.id, CENTER), "No peacetime launch")
	game.player.declare_war()
	b.clock = 1
	game.update(Game.TICK)
	return b


func _missile(on_map: bool) -> void:
	var b := _ready_silo()
	var s := game.player
	var v := orders.view
	var at := _mini(game.find(game.rival.hq).pos) if on_map else Vector2(384, 280)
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
	_check(not s.missiles() and v.zero == target, "Reject doubles, early confirmations and held clicks")
	var moved := at + Vector2(2, 1)
	_click(moved)
	_press(KEY_ENTER)
	_check(v.zero == _world(moved) and orders.waiting_to_fire() and not s.missiles(), "Repin and restart the wait")
	orders._confirm_after = 0
	orders.track(target)
	_press(KEY_ENTER)
	_check(s.missiles().size() == 1 and s.missiles()[0].to == _world(moved) and not orders.aiming() and v.zero == Rules.IDLE,
			"Enter fires exactly once at the pin even when the pointer moves")
	for confirm in [at, BUTTON]:
		b.clock = 0
		_click(BUTTON)
		_click(at)
		orders._confirm_after = 0
		_click(confirm)
		_check(s.missiles().back().to == target and not orders.aiming(), "Click to confirm the pinned point")
	_check(s.missiles().size() == 3, "One missile per confirmation")


func _drag() -> void:
	for key in ["minimap", "fire_silo", "shelter/7"]:
		for motion in [true, false]:
			_ready_silo()
			_press(KEY_ENTER)
			var pin := _mini(CENTER)
			_click(pin)
			orders._confirm_after = 0
			last = ""
			hud.card = key
			var end := pin if key == "minimap" else BUTTON
			var away := end + Vector2(16, 0)
			_button(end if motion else away, true)
			if motion:
				var move := InputEventMouseMotion.new()
				move.position = away
				controls.handle(move, self)
			_button(end, false)
			_check(not game.player.missiles() and orders.view.zero == map_point(pin) and last != key,
					"A drag ending on %s cannot launch or spend a shield (motion %s)" % [key, motion])
	# A different missile can take the first one's place between the two clicks.
	hud.card = "shelter/7"
	_click(BUTTON)
	_check(last == hud.card, "One click protects the impact point")
	hud.card = "shelter/8"
	_click(BUTTON, MOUSE_BUTTON_LEFT, false, true)
	_check(last == "shelter/7", "The second half of a double click cannot protect a different missile")


func _cancel() -> void:
	var b := _ready_silo()
	var at := _mini(CENTER)
	for cancel in ["escape", "right", "power", "lost"]:
		_press(KEY_ENTER)
		_click(at)
		_check(orders.view.zero == map_point(at), "Pin target before " + cancel)
		orders._confirm_after = 0
		match cancel:
			"escape": _press(KEY_ESCAPE)
			"right": _click(at, MOUSE_BUTTON_RIGHT)
			"lost":
				_button(at, true)
				game.remove(b)
				_button(at, false)
			"power":
				game.player.switch(b.id)
				_press(KEY_ENTER)
				game.player.switch(b.id)
		_check(not orders.aiming() and orders.view.zero == Rules.IDLE and not game.player.missiles(), "Cancel missile on " + cancel)


func _group() -> void:
	var battery := _field("interceptor")
	var previous: bool = battery.ration
	_press(KEY_ENTER)
	_check(battery.ration != previous, "Enter toggles the selected battery")
	var s := game.player
	var first := game.structure(s, "bastion", CENTER + Vector2(-300, 0))
	var other := game.structure(s, "bastion", CENTER + Vector2(0, -300))
	first.ready_in = 100
	var a := game.spawn(s, "rifle", CENTER + Vector2(200, 0))
	var c := game.spawn(s, "rifle", CENTER + Vector2(300, 0))
	game.refresh(s, true)
	_click(camera.to_screen(a.pos))
	_click(camera.to_screen(c.pos), MOUSE_BUTTON_LEFT, true)
	_press(KEY_ENTER)
	_check(s.domes().size() == 1 and s.domes()[0].id == other.id and s.domes()[0].pos == (a.pos + c.pos) / 2,
			"A ready projector shields the selection")
	orders.cancel()
	s.move([a.id, c.id], CENTER + Vector2(520, 0))
	game.update(1)
	_check(s.domes().size() == 1 and s.domes()[0].pos.distance_to((a.pos + c.pos) / 2) < 5, "Shield follows after deselection")


func _alerts() -> void:
	_field("satellite")
	hud.places = {"alert": CENTER, "alert/silo": CENTER + Vector2(80, 40)}
	_press(KEY_BACKSPACE)
	_check(camera._aim == CENTER, "Jump to the announced impact")
	action("alert/silo")
	_check(camera._aim == hud.places["alert/silo"], "Jump to a scouted Silo")
	action("alert/unknown")
	_check(camera._aim == hud.places["alert/silo"], "An unscouted Silo cannot move the camera")
	hud.places["silo/31"] = CENTER + Vector2(500, 80)
	hud.places["missile/72"] = CENTER - Vector2(200, 90)
	for key in ["silo/31", "missile/72"]:
		hud.card = key
		_click(BUTTON)
		_check(camera._aim == hud.places[key], "Follow the clock for " + key)
	hud.card = "silo/99"
	_click(BUTTON)
	_check(camera._aim == hud.places["missile/72"], "A clock without a location cannot move the camera")
