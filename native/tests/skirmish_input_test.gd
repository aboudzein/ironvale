extends SceneTree
## Feed the same events as the app, including presses whose intermediate
## motion was coalesced before Godot received the release.
const Buildings = preload("res://game/catalogs/structures.gd")
const Game = preload("res://game/skirmish/skirmish.gd")
const Terrain = preload("res://game/terrain.gd")
const Camera = preload("res://client/input/camera.gd")
const Commands = preload("res://client/skirmish/commands.gd")
const Controls = preload("res://client/input/controls.gd")
var game: Game
var orders: Commands
var camera := Camera.new()
var controls := Controls.new()
var hud := Console.new()
var last := ""
var passed := 0
var failed := 0


class Console:
	var menu := ""
	var pointer := Vector2.ZERO
	var edge := 0.0
	var card := "block"

	func hit(point: Vector2) -> String:
		return "" if point.x < edge else ("minimap" if point.y < 180 else card)

	func shortcut(index: int) -> String:
		return "build/" + ["power", "barracks", "yard", "district", "cannon", "radar", "mortar", "gate", "wall"][index]

	func act(_key: String) -> bool:
		return false

	func producer(_kind: String) -> int:
		return 0

	func show_card(kind: String) -> void:
		card = "build/" + kind

	func place_of(_key: String) -> Vector2:
		return Terrain.START[0] + Vector2(800, 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func action(key: String) -> void:
	last = key
	if key == "back":
		hud.menu = ""
	elif key in ["pause", "help", "economy", "directives"]:
		hud.menu = key
	else:
		orders.action(key, hud)


func map_point(_point: Vector2) -> Vector2:
	return Terrain.START[0] + Vector2(345, 100)


func _press(key: Key, ctrl := false, alt := false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.ctrl_pressed = ctrl
	event.alt_pressed = alt
	event.pressed = true
	controls.handle(event, self)


func _button(at: Vector2, down: bool, button := MOUSE_BUTTON_LEFT, shift := false, double := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = button
	event.pressed = down
	event.shift_pressed = shift
	event.double_click = double
	controls.handle(event, self)


func _click(at: Vector2, button := MOUSE_BUTTON_LEFT, shift := false, double := false) -> void:
	_button(at, true, button, shift, double)
	_button(at, false, button)


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for size in [Vector2(1280, 900), Vector2(1600, 900), Vector2(1920, 1080)]:
		for turns in [0, 1, -2]:
			_play(size, turns)
	_cards()
	_pack_orders()
	print("Skirmish input: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _play(size: Vector2, turns: int) -> void:
	var h := Terrain.START[0]
	game = Game.new({}, h)
	camera = Camera.new()
	camera.center = h
	camera.orbit(turns)
	camera.advance(1.0, size, Vector2.ZERO)
	hud.edge = camera.field_rect().end.x
	orders = Commands.new(game, camera)
	var s := game.player
	var v := orders.view
	var a := game.spawn(s, "rifle", h + Vector2(-220, 0))
	var b := game.spawn(s, "rifle", h + Vector2(-340, 0))
	var e := game.spawn(s, "engineer", h + Vector2(-330, 100))
	game.refresh(s, true)
	_click(camera.to_screen(a.pos))
	_click(camera.to_screen(a.pos), MOUSE_BUTTON_LEFT, false, true)
	_check(v.army == [a.id, b.id], "Double-click selects the visible squads")
	_click(camera.to_screen(e.pos), MOUSE_BUTTON_LEFT, true)
	_check(v.army == [a.id, b.id, e.id], "Shift at press is retained")
	_press(KEY_9, true)
	_press(KEY_T)
	_press(KEY_9, false, true)
	_check(v.army == [a.id, b.id, e.id] and not orders.aiming(), "Group shortcuts don't choose cards")
	_check(not [KEY_W, KEY_A, KEY_S, KEY_D].any(func(key): return key in Controls.SKIRMISH_KEYS), "WASD always moves the camera")
	_press(KEY_V)
	_click(camera.to_screen(h + Vector2(-280, -200)))
	_check([a, b, e].all(func(u): return u.order.type == "guard"), "V then click orders a mixed formation")
	_press(KEY_X)
	_check(not e.moving and a.order.type == "hold", "X holds the selected force")
	for key in [KEY_J, KEY_K, KEY_Y, KEY_V]:
		_press(key)
		_check(v.aim == Controls.SKIRMISH_KEYS[key], "Special order key")
		_click(camera.anchor(), MOUSE_BUTTON_RIGHT)
		_check(not orders.aiming() and v.army.size() == 3, "Cancel targeting without losing units")
	_press(KEY_H)
	_press(KEY_X)
	_check(hud.menu == "help" and last == "help", "H opens help and blocks gameplay keys")
	_press(KEY_ESCAPE)
	_press(KEY_C)
	_press(KEY_C)
	_press(KEY_O)
	_press(KEY_O)
	_check(hud.menu == "", "Ledger and standing orders toggle")
	_press(KEY_T)
	var minimap := Vector2(hud.edge + 80, 80)
	_click(minimap, MOUSE_BUTTON_RIGHT)
	_check(game.find(s.vanguard).order.pos.is_equal_approx(map_point(minimap)), "Minimap order")
	_press(KEY_BACKSPACE)
	camera.advance(1.0, size, Vector2.ZERO)
	_check(camera.center.distance_to(hud.place_of("alert")) < 1, "Backspace jumps to an alert")
	camera.center = h
	_press(KEY_G)
	_check(v.army.size() == 4, "G selects all units")
	_press(KEY_ESCAPE)
	_button(camera.anchor() - Vector2(420, 300), true)
	_button(camera.anchor() + Vector2(420, 300), false)
	_check(a.id in v.army and v.sites.is_empty(), "Coalesced drag selects units over the HQ")
	s.place("power", h + Vector2(0, 420))
	game.update(10)
	s.place("barracks", h - Vector2(0, 410))
	game.update(14)
	_press(KEY_9)
	var start := camera.to_screen(h + Vector2(260, -260) / Terrain.GROUND)
	var end := camera.to_screen(h + Vector2(260, 260) / Terrain.GROUND)
	_button(start, true)
	var motion := InputEventMouseMotion.new()
	motion.position = end
	controls.handle(motion, self)
	_check(v.wall.size() == 11 and not v.marquee.has_area(), "Wall drag previews without panning")
	_press(KEY_ESCAPE)
	_button(end, false)
	_check(s.forts.is_empty() and v.wall.is_empty(), "Escape cancels a wall drag")
	_button(start, true)
	_button(Vector2(hud.edge + 50, 400), false)
	_check(s.forts.is_empty(), "Releasing over the sidebar cannot spend credits")
	_button(start, true)
	_button(end, false)
	_check(s.forts.size() == 11 and camera.center == h, "Release alone gives a complete wall")
	game.update(9)
	_press(KEY_8)
	_click(camera.to_screen(h + Vector2(255, 0)))
	_check(s.forts.size() == 9 and s.forts.back().kind == "gate", "Gate follows wall after a camera turn")


func _pack_orders() -> void:
	const Manifest = preload("res://kernel/manifest.gd")
	const Sky = preload("res://client/skirmish/sky.gd")
	var path := ProjectSettings.globalize_path("res://").path_join("../examples/relief/extension.json")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for kind in ["airfield", "depot", "bunker"]:
		var entry := Buildings.spec(kind).duplicate(true)
		entry.merge({"id": kind, "model": kind, "color": "63efbd"})
		data.buildings.append(entry)
	var pack := Manifest.parse(JSON.stringify(data))
	_check(not pack.has("error"), "Support buildings in Frontline Relief: " + pack.get("error", ""))
	if pack.has("error"):
		return
	var previous := Buildings.use_packs(pack.structures)
	var center := Vector2(8000, 3700)
	for test in [["airfield", "drone", "home"], ["depot", "tank", "repair"], ["bunker", "rifle", "enter"]]:
		game = Game.new({"commander": false})
		camera = Camera.new()
		camera.center = center
		hud = Console.new()
		hud.edge = camera.field_rect().end.x
		orders = Commands.new(game, camera)
		var s := game.player
		var site := game.structure(s, "relief." + test[0], center)
		var unit := game.spawn(s, test[1], center - Vector2(260, 0))
		var hospital := game.structure(s, "relief.hospital", center + Vector2(320, 0))
		game.structure(s, "power", center + Vector2(0, 320))
		game.refresh(s, true)
		if test[2] == "home":
			game.Pads.bind(unit, site, 0)
		if test[2] == "repair":
			unit.hp -= 70
		_click(Sky.to_screen(camera, unit) if test[2] == "home" else camera.to_screen(unit.pos))
		orders.track(hospital.pos)
		_check(orders.view.intent == "move", "The hospital's Depot model grants no vehicle repair job")
		orders.track(site.pos)
		_check(orders.view.intent == test[2], "Preview " + test[2] + " at " + site.kind)
		_click(camera.to_screen(site.pos), MOUSE_BUTTON_RIGHT)
		match test[2]:
			"home":
				_check(unit.order.type == "home", "Return aircraft to pack pads")
				s.declare_war()
				_press(KEY_SPACE)
				_check(orders.view.sites == [site.id], "Find pack pads when a strike lacks jets")
				_press(KEY_PERIOD)
				_check(orders.view.aim == "mark", "Mark targets from pack pads")
			"repair":
				_check(unit.retreating and unit.order.target == site.id, "Send a damaged tank to a pack repair bay")
			"enter":
				game.update(3)
				_check(unit.inside == site.id, "Garrison a pack building")
	Buildings.use_packs(previous)


func _cards() -> void:
	# Supply only the region key. Actual cost, prerequisites, footprint,
	# crew assignment and completion are all decided by the simulation.
	game = Game.new()
	camera = Camera.new()
	hud.edge = camera.field_rect().end.x
	orders = Commands.new(game, camera)
	var side := game.player
	side.credits = 20000
	var kinds := Buildings.ids().filter(func(k): return not Buildings.spec(k).has("site"))
	kinds.erase("hq")
	var cards := kinds.duplicate()
	var completed := {}
	while kinds:
		var index := kinds.find_custom(func(k): return side.missing(k).is_empty())
		if index < 0:
			_check(false, "Missing prerequisites for " + str(kinds))
			break
		var kind: String = kinds.pop_at(index)
		var at := _open_ground(kind)
		if at == Vector2.INF:
			_check(false, "No site for " + kind)
			break
		camera.center = at
		camera.orbit(1)
		camera.advance(1, camera.size, Vector2.ZERO)
		hud.card = "build/" + kind
		_click(Vector2(hud.edge + 100, 400))
		_check(orders.view.placing == kind, "Choose " + kind)
		var before := side.credits
		_click(camera.to_screen(at))
		var site: Dictionary = side.buildings.back()
		_check(site.kind == kind and not site.ready and site.pos.is_equal_approx(at)
				and side.credits == before - Buildings.price(kind), "Place " + kind + " in two clicks")
		game.update(Buildings.seconds(kind) + Game.TICK)
		_check(site.ready, "Finish " + kind)
		completed[site.kind] = site.ready
	_check(cards.all(func(kind): return completed.get(kind, false)), "Exercise every inland construction card")


func _open_ground(kind: String) -> Vector2:
	for ring in range(2, 9):
		for i in 32:
			var pos := Terrain.START[0] + Vector2.from_angle(i * TAU / 32) * ring * 120 / Terrain.GROUND
			if game.player.problem(kind, pos) == "":
				return pos
	return Vector2.INF
