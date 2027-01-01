extends "res://tests/skirmish_input_test.gd"
## Drive the orders through the same controls as a match on River Bay.
const WEST := Vector2(1740, 1820)
var refusal := ""


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://tests/fixtures/bay.json").data))
	_placement()
	_submarines()
	_dispatch()
	_fleet()
	print("Skirmish sea input: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _field() -> void:
	game = Game.new({"commander": false})
	camera = Camera.new()
	camera.center = WEST
	hud.edge = camera.field_rect().end.x
	orders = Commands.new(game, camera)
	orders.message.connect(func(text, bad): refusal = text if bad else "")
	refusal = ""


func _placement() -> void:
	_field()
	var s := game.player
	s.credits = 50000
	game.structure(s, "factory", WEST + Vector2(-440, 600))
	game.structure(s, "radar", WEST - Vector2(300, 0))
	game.refresh(s, true)
	var v := orders.view
	orders.choose("shipyard")
	for point: Vector2 in [WEST - Vector2(120, 0), Vector2(3500, 1860), Vector2(1850, 1270), Vector2(2530, 1720)]:
		var edge := Terrain.shore(point)
		for turn in 8:
			camera.yaw = turn * PI / 4
			orders.track(camera.to_world(camera.to_screen(point)))
			_check(v.pointer.is_equal_approx(edge.pos), "Snap to either bank, the bend and the island")
			_check(Vector2.from_angle(v.angle).is_equal_approx(edge.normal), "Slip faces the sea at every camera turn")
	var far := WEST - Vector2(121, 0)
	orders.track(far)
	_check(not v.valid and v.pointer == far and v.angle == 0 and v.site_issue == "Build it on the shore", "Beyond 120")
	var before := s.credits
	orders.click(far, false)
	_check(refusal == v.site_issue and s.credits == before, "Do not pay for a refused site")
	orders.choose("coastal")
	orders.track(WEST - Vector2(221, 0))
	_check(not v.valid and v.issue == "Too far from the shore", "Battery needs a nearby shore")
	orders.track(far)
	_check(v.valid and v.pointer == far, "The battery stays where pointed")
	orders.choose("shipyard")
	_press(KEY_L)
	orders.track(WEST - Vector2(120, 0))
	_check(v.valid and s.orders.plans.is_empty(), "Hover does not mark a shore")
	orders.click(WEST - Vector2(120, 0), false)
	var plan: Dictionary = s.orders.plans.back()
	_check(plan.pos.is_equal_approx(WEST) and is_zero_approx(plan.angle), "Plan at the snap limit")
	_press(KEY_L)
	orders.choose("shipyard")
	_click(camera.to_screen(WEST + Vector2(110, 0)))
	var yard: Dictionary = s.buildings.back()
	_check(yard.kind == "shipyard" and yard.pos.is_equal_approx(plan.pos) and yard.angle == plan.angle, "Build the same site as the plan")
	game.update(Buildings.seconds("shipyard") + 0.1)
	orders.choose("offshore")
	var deposit := Terrain.DEPOSITS[0]
	orders.track(deposit + Vector2(120, 0))
	_check(v.valid and v.pointer == deposit and v.angle == 0, "Snap to a known free deposit at 120")
	orders.track(deposit + Vector2(0, 121) / Terrain.GROUND)
	_check(not v.valid and v.issue == "Build it on an offshore deposit", "Measure in ground units")
	orders.track(Terrain.DEPOSITS[1] + Vector2(20, 0))
	_check(not v.valid and v.pointer != Terrain.DEPOSITS[1], "Never offer a hidden deposit")
	orders.click(deposit + Vector2(30, 40), true)
	_check(s.buildings.back().kind == "offshore" and s.buildings.back().pos == deposit, "Place a rig at the center")
	_press(KEY_L)
	var count: int = s.orders.plans.size()
	orders.click(deposit + Vector2(10, 0), false)
	_check(not v.valid and s.orders.plans.size() == count, "Do not plan on an occupied deposit")
	_press(KEY_L)
	game.update(Buildings.seconds("offshore") + 0.1)
	orders.choose("coastal")
	var battery := WEST + Vector2(-150, 220)
	_click(camera.to_screen(battery))
	_check(s.buildings.back().kind == "coastal" and s.buildings.back().pos.is_equal_approx(battery),
		"Build on land without snapping the battery to the water")


func _submarines() -> void:
	_field()
	var s := game.player
	var point := WEST + Vector2(390, 0)
	var enemy := game.spawn(game.rival, "submarine", point)
	var own := game.spawn(s, "submarine", point - Vector2(195, 0))
	var peer := game.spawn(s, "submarine", point + Vector2(0, 140))
	for u in [own, peer, enemy]:
		u.hidden = true
	game.refresh(s, true)
	var v := orders.view
	camera.center = point
	_check(game.sees(point) and not game.shows(enemy) and game.shows(own), "Clear water can hold an invisible enemy")
	for turn in 8:
		camera.yaw = turn * PI / 4
		var at := camera.to_screen(point)
		orders.cancel()
		_click(camera.to_screen(own.pos), MOUSE_BUTTON_LEFT, false, true)
		_check(v.army == [own.id, peer.id], "Double click sees only friendly submarines")
		orders.track(point)
		_check(v.hover == 0 and v.intent == "move" and v.valid and not v.hint and not v.issue, "Hidden target is plain water")
		var empty := v.duplicate(true)
		enemy.pos += Vector2(300, 0)
		orders.track(point)
		_check(v == empty, "A hidden submarine cannot change the cursor")
		enemy.pos = point
		enemy.hidden = false
		orders.track(point)
		_check(v.hover == enemy.id and v.intent == "attack", "A detected target can be attacked")
		enemy.hidden = true
		_click(at)
		_press(KEY_I)
		_check(v.selected.is_empty() and not camera.inspecting, "Do not inspect a contact that submerged before the click")
		_button(at - Vector2(50, 50), true)
		_button(at + Vector2(50, 50), false)
		_check(v.selected.is_empty(), "Boxing only a hidden contact selects nothing")
		_click(camera.to_screen(peer.pos))
		_press(KEY_I)
		orders.track(point)
		_check(camera.inspecting and v.army == [peer.id], "Follow our own submerged ship")


# Observe orders at the command boundary. Reject one layer deliberately
# so the test can tell whether the other two kept their formations.
class Orders:
	var id := "player"
	var calls := []
	var blocked := 0

	func load(craft: int, ids: Array) -> String:
		calls.append(["board", craft, ids])
		return ""

	func unload(craft: int, pos: Vector2) -> String:
		calls.append(["unload", craft, pos])
		return ""

	func move(ids: Array, _pos: Vector2) -> String:
		calls.append(["move", ids])
		return "Ground route blocked" if blocked in ids else ""

	func attack(ids: Array, target: int) -> String:
		calls.append(["attack", ids, target])
		return ""

	func patrol(ids: Array, _start: Vector2, _end: Vector2) -> String:
		calls.append(["patrol", ids])
		return ""

	func repair(unit: int) -> String:
		calls.append(["repair", unit])
		return ""


func _dispatch() -> void:
	_field()
	var s := game.player
	var craft := game.spawn(s, "lander", WEST + Vector2(130, 0))
	var rifle := game.spawn(s, "rifle", WEST - Vector2(90, 0))
	var tank := game.spawn(s, "tank", WEST - Vector2(100, 150))
	var sub := game.spawn(s, "submarine", WEST + Vector2(300, 0))
	var dock := game.structure(s, "shipyard", WEST + Vector2(0, 260))
	var rig := game.structure(game.rival, "offshore", Terrain.DEPOSITS[0])
	var jet := game.spawn(s, "jet", WEST + Vector2(220, 170))
	game.refresh(s, true)
	var v := orders.view
	var spy := Orders.new()
	orders.side = spy
	var calls := spy.calls
	_click(camera.to_screen(tank.pos))
	_press(KEY_J)
	orders.track(craft.pos)
	_check(v.aim == "enter" and v.hint == "Board Landing Craft", "J can board a vehicle too")
	_click(camera.to_screen(craft.pos))
	_check(calls.pop_back() == ["board", craft.id, [tank.id]] and not orders.aiming(), "J and click to board")
	_click(camera.to_screen(rifle.pos), MOUSE_BUTTON_LEFT, true)
	_click(camera.to_screen(sub.pos), MOUSE_BUTTON_LEFT, true)
	_click(camera.to_screen(craft.pos), MOUSE_BUTTON_RIGHT)
	_check(calls.pop_back() == ["board", craft.id, [rifle.id, tank.id]], "Only the selected ground units can board")
	_click(camera.to_screen(craft.pos))
	orders.track(rifle.pos)
	_check(v.intent == "board", "Offer boarding in the other direction")
	_click(camera.to_screen(rifle.pos), MOUSE_BUTTON_RIGHT)
	_check(calls.pop_back() == ["board", craft.id, [rifle.id]], "Craft first, squad second")
	var beach := WEST + Vector2(-40, 100)
	orders.track(beach)
	_check(v.intent == "unload", "Offer a landing on the beach")
	_click(camera.to_screen(beach), MOUSE_BUTTON_RIGHT)
	var landing: Array = calls.pop_back()
	_check(landing[0] == "unload" and landing[1] == craft.id and landing[2].is_equal_approx(beach), "Land at the pointer")
	_press(KEY_J)
	_check(last == "unload" and calls.pop_back() == ["unload", craft.id, craft.pos], "J unloads here")
	action("unload")
	_check(calls.pop_back() == ["unload", craft.id, craft.pos], "Console unloads here")
	_click(camera.to_screen(WEST + Vector2(260, 80)), MOUSE_BUTTON_RIGHT)
	_check(calls.pop_back() == ["move", [craft.id]], "A click in open water is a move")
	craft.hp -= 1
	_click(camera.to_screen(dock.pos), MOUSE_BUTTON_RIGHT)
	_check(calls.pop_back() == ["repair", craft.id], "Repair at the dock")
	_press(KEY_I)
	_press(KEY_Z)
	var start := WEST + Vector2(220, 60)
	_click(camera.to_screen(start))
	var saved := orders.panel(hud)
	orders.cancel()
	orders.side = s
	orders.restore_panel(saved, hud)
	_check(v.army == [craft.id] and v.aim == "patrol" and v.patrol.is_equal_approx(start) and camera.inspecting,
		"Restore follow and a half-chosen patrol without moving the craft")
	orders.side = spy
	_click(camera.to_screen(WEST + Vector2(480, 60)))
	_check(calls.pop_back() == ["patrol", [craft.id]], "Finish a ship patrol")
	orders.cancel()
	for u in [tank, sub, craft, jet]:
		_click(orders._screen(u), MOUSE_BUTTON_LEFT, true)
	spy.blocked = tank.id
	_click(camera.to_screen(WEST - Vector2(120, 230)), MOUSE_BUTTON_RIGHT)
	_check(calls.size() == 3 and ["move", [tank.id]] in calls and ["move", [craft.id, sub.id]] in calls
		and ["move", [jet.id]] in calls and refusal == "Ground route blocked", "Report a blocked layer and move the others")
	calls.clear()
	_click(camera.to_screen(rig.pos), MOUSE_BUTTON_RIGHT)
	_check(calls.size() == 3 and ["attack", [sub.id], rig.id] in calls and ["attack", [tank.id], rig.id] in calls
		and ["attack", [jet.id], rig.id] in calls, "Attack a hull with shells, torpedoes and jets")
	_check(orders._eligible("attack", dock) == [tank.id, jet.id], "A building on shore is not a hull")
	_check(orders._eligible("patrol") == [craft.id, sub.id, jet.id], "Ships and aircraft can patrol together")


func _fleet() -> void:
	_field()
	var s := game.player
	var tank := game.spawn(s, "tank", WEST - Vector2(150, 0))
	var boat := game.spawn(s, "boat", WEST + Vector2(160, 0))
	var jet := game.spawn(s, "jet", WEST + Vector2(0, 240))
	var sub := game.spawn(game.rival, "submarine", WEST + Vector2(450, 0))
	game.refresh(s, true)
	game.refresh(game.rival, true)
	for unit in [tank, boat, jet]:
		_click(orders._screen(unit), MOUSE_BUTTON_LEFT, true)
	var point := WEST + Vector2(380, 160)
	_click(camera.to_screen(point), MOUSE_BUTTON_RIGHT)
	_check(boat.order.type == "move" and jet.order.type == "move" and tank.order.type == "hold"
		and refusal.contains("Landing Craft"), "Sail and fly while the tank explains why it stayed")
	_press(KEY_X)
	_press(KEY_Z)
	_click(camera.to_screen(point))
	_click(camera.to_screen(point + Vector2(-120, 120)))
	_check(boat.order.type == "patrol" and jet.order.type == "patrol" and tank.order.type == "hold",
		"Patrol on the water and in the air")
	_press(KEY_X)
	orders.track(sub.pos)
	_check(orders.view.intent == "move" and not orders.view.hover, "No contact before sonar")
	game.update(Game.TICK)
	orders.track(sub.pos)
	_check(sub.heard and orders.view.hover == sub.id and orders.view.intent == "attack", "Sonar reveals the target")
	s.declare_war()
	_click(camera.to_screen(sub.pos), MOUSE_BUTTON_RIGHT)
	_check(boat.order.target == sub.id and jet.order.target == sub.id, "Attack the detected submarine")
	orders.cancel()
	_click(camera.to_screen(boat.pos))
	_press(KEY_I)
	_check(camera.inspecting, "Follow a patrol boat")
	game.remove(boat)
	orders.track(sub.pos)
	_check(not camera.inspecting and orders.view.army.is_empty(), "Stop following after the boat sinks")
