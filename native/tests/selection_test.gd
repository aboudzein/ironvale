extends SceneTree
## Run pointer and formation orders without a renderer or player preferences.

const Mission = preload("res://game/mission.gd")
const Terrain = preload("res://game/terrain.gd")
const Camera = preload("res://client/input/camera.gd")
const Controls = preload("res://client/input/controls.gd")
const Orders = preload("res://client/input/orders.gd")
const Ledger = preload("res://client/ui/ledger.gd")
var camera := Camera.new()
var controls := Controls.new()
var game: Mission
var orders: Orders
var hud := Console.new()
var _passed := 0
var _failed := 0


class Console:
	var pointer := Vector2.ZERO
	var menu := ""

	func hit(point: Vector2) -> String:
		return "" if point.x < 1284 else "block"


func _initialize() -> void:
	for no_rush in [false, true]:
		game = Mission.new({}, Mission.IDLE, no_rush)
		camera = Camera.new()
		orders = Orders.new(game, camera)
		_ground_clicks()
		_drag_selection()
		_pan()
	_upgrades()
	_harvester()
	_formation()
	_roof()
	print("Ironvale selection: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _check(ok: bool, reason: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(reason)


func action(key: String) -> void:
	if key == "upgrade":
		orders.alter(false)
	elif key == "refit":
		orders.refit()


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	controls.handle(event, self)


func _button(at: Vector2, down: bool, shift := false, key := MOUSE_BUTTON_LEFT, alt := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = key
	event.pressed = down
	event.shift_pressed = shift
	event.alt_pressed = alt
	controls.handle(event, self)


func _move(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.relative = at - hud.pointer
	controls.handle(event, self)


func _drag(a: Vector2, b: Vector2, shift := false) -> void:
	_button(a, true, shift)
	_button(b, false)


func _ground_clicks() -> void:
	var vanguard := camera.to_screen(game.tank.pos)
	var ground := camera.to_screen(Vector2(1760, 1550))
	_drag(vanguard, vanguard)
	_check(orders.view.tank_selected, "Select Vanguard with a left click")
	_drag(ground, ground)
	_check(not orders.busy() and not game.tank.moving, "Left-click on terrain ordered Vanguard to move")
	for point in [Terrain.SUPPLIES[0], Terrain.CAMPS[4]]:
		var screen := camera.to_screen(point)
		_drag(screen, screen)
		_check(not game.tank.moving and not orders.busy(), "Left-click on a landmark dispatched Vanguard")
	_drag(vanguard, vanguard)
	_button(ground, true, false, MOUSE_BUTTON_RIGHT)
	_button(ground, false, false, MOUSE_BUTTON_RIGHT)
	_check(game.tank.moving and game.destination.is_equal_approx(Vector2(1760, 1550)), "Right-click must move Vanguard")
	var destination := game.destination
	var cache := camera.to_screen(Terrain.SUPPLIES[0])
	_drag(cache, cache)
	_check(not orders.busy() and game.tank.moving and game.destination == destination, "Deselect changed the current route")


func _drag_selection() -> void:
	var plant := camera.to_screen(Terrain.START[3])
	var refinery := camera.to_screen(Terrain.START[4])
	var region := Rect2(plant, refinery - plant).abs().grow(8)
	var start := camera.center
	for corner in [region.position, region.end, Vector2(region.position.x, region.end.y), Vector2(region.end.x, region.position.y)]:
		_drag(corner, region.get_center() * 2 - corner)
		_check(orders.view.sites == [3, 4] and orders.view.selected == -1, "Release-only drag in every direction")
	_check(camera.center == start and orders.busy(), "Dragging a selection moved the camera")
	_drag(plant, plant, true)
	_check(orders.view.sites == [4] and orders.view.selected == 4, "Shift-click toggles one building")
	_drag(plant - Vector2(6,6), plant + Vector2(6,6), true)
	_check(orders.view.sites.size() == 2, "Shift-drag adds a building")
	_button(region.position, true)
	_move(region.position + Vector2(15, 15))
	_check(orders.view.marquee.has_area(), "Marquee visible before any vehicles are trained")
	_button(region.end, false)
	_check(orders.view.sites == [3,4] and not orders.view.marquee.has_area(), "Release includes the last mouse displacement")
	_button(region.end, true)
	_move(Vector2(1450, 7))
	_check(orders.view.marquee.end.x <= camera.field_rect().end.x, "Box crossed the sidebar")
	_check(controls.direction(Vector2(1599, 6), camera) == Vector2.ZERO, "Selection leaked edge scrolling")
	_press(KEY_ESCAPE)
	_button(region.end, false)
	_check(orders.view.sites == [3,4] and not orders.view.marquee.has_area(), "Cancelling a drag lost the previous selection")
	var vanguard := camera.to_screen(game.tank.pos)
	_drag(vanguard - Vector2(20,20), vanguard + Vector2(20,20))
	_check(orders.view.tank_selected and orders.view.sites.is_empty(), "Vanguard selectable before training")


func _pan() -> void:
	for button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
		var start := camera.center
		_button(Vector2(600,400), true, false, button, button == MOUSE_BUTTON_LEFT)
		_move(Vector2(620,425))
		_button(Vector2(620,425), false, false, button)
		_check(camera.center != start and orders.view.tank_selected, "Alt or middle panning changed selection")
	orders.choose("cannon")
	_button(Vector2(550,450), true)
	_move(Vector2(620,425))
	_button(Vector2(620,425), false)
	_check(orders.view.placing == "cannon" and game.buildings.size() == 5, "Placement drag selected or built something")
	orders.cancel()
	orders.primary()
	orders.primary()
	_drag(Vector2(565,420), Vector2(655,475))
	_check(orders.view.targeting and not orders.view.marquee.has_area() and game.strike_ready, "Targeting drag consumed an airstrike")


func _upgrades() -> void:
	game = Mission.new({"test.tower": {"sprite": "cannon", "power": 50}}, Mission.IDLE, true)
	orders = Orders.new(game, camera)
	_check(game.build("test.tower", Vector2(1550,1440)).is_empty(), "Fill the grid")
	for site in [1, 4]:
		var p := camera.to_screen(Terrain.START[site])
		_drag(p,p,true)
	var price := game.upgrade_cost(1) + game.upgrade_cost(4)
	_check(orders.upgrade_plan().credits == price, "Group price does not match the selected buildings")
	game.credits = 5000
	_press(KEY_U)
	_check(game.credits == 5000 and game.buildings[1].level == 1, "Insufficient power partially upgraded the group")
	var generator := camera.to_screen(Terrain.START[3])
	_drag(generator,generator,true)
	price += game.upgrade_cost(3)
	game.credits = price - 1
	_press(KEY_U)
	_check(game.credits == price - 1 and game.buildings[3].level == 1, "Insufficient funds partially upgraded the group")
	game.credits = price
	_press(KEY_U)
	_check(game.credits == 0 and game.buildings[1].level == 2 and game.buildings[3].level == 2 and game.buildings[4].level == 2, "Group upgrades should add capacity first")
	game.credits = 5000
	game.upgrade(1)
	price = game.upgrade_cost(3) + game.upgrade_cost(4)
	_check(orders.upgrade_plan().credits == price and orders.upgrade_plan().sites.size() == 2, "Maxed buildings must drop out of the quote")
	_press(KEY_U)
	_check(orders.upgrade_plan().sites.is_empty(), "Finished buildings must not be offered for upgrade")
	var count := game.buildings.size()
	orders.alter(true)
	_check(game.buildings.size() == count, "A multi-selection sold a building")


func _harvester() -> void:
	game = Mission.new({}, Mission.IDLE, true)
	camera = Camera.new()
	orders = Orders.new(game, camera)
	var truck: Dictionary = game.hauling.trucks[Terrain.START[4]]
	var start := camera.to_screen(truck.pos)
	_drag(start, start)
	_check(orders.view.harvester and orders.view.selected == 4 and orders.view.army.is_empty(), "Truck click should select its refinery")
	orders.inspect()
	for i in 84:
		camera.advance(Mission.TICK, camera.size, Vector2.ZERO)
		game.update(Mission.TICK)
		orders.track(Mission.IDLE)
	_check(camera.inspecting and camera.to_screen(truck.pos, 0.27).distance_to(camera.anchor()) < 2.0, "Inspection lost the moving harvester")
	orders.inspect()
	_check(not camera.inspecting, "Second inspect did not release the truck")
	orders.click(truck.home, false)
	_check(orders.view.selected == 4 and not orders.view.harvester, "Clicking the refinery should switch focus from truck to building")
	var early := Ledger.report(game)
	game.update(20)
	var report := Ledger.report(game)
	_check(early.ore.deliveries == 0 and report.ore.deliveries > 0 and report.ore == game.hauling.totals, "Ledger must count only completed deliveries")
	_check(report.refinery == early.refinery and report.refinery.alloy == 3, "Delivery totals leaked into the fixed refinery rate")
	orders.click(truck.pos, false)
	orders.alter(true)
	_check(not orders.view.harvester and not orders.busy() and Ledger.report(game).ore == report.ore, "Selling a refinery must release the truck and retain its receipts")


func _formation() -> void:
	game = Mission.new({}, Mission.IDLE, true)
	camera = Camera.new()
	orders = Orders.new(game, camera)
	var site := Vector2(1550,1440)
	for kind in ["scout", "tank"]:
		_check(game.army.spawn(kind,site,game.buildings,game.tank.pos,game.events), "Deploy a trained vehicle")
	var trained := camera.to_screen(game.army.units[1].pos)
	var ground := camera.to_screen(Vector2(1760, 1550))
	_drag(trained, trained)
	_check(orders.view.army == [-3], "Select the trained tank")
	_drag(ground, ground)
	_check(not orders.busy() and not game.army.units[1].moving, "A left-click moved the trained tank")
	_drag(trained, trained)
	_drag(trained, trained)
	_check(not orders.busy(), "Clicking the selected tank again should deselect it")
	_drag(Vector2(1200,850), Vector2(55,55))
	_drag(ground, ground)
	_check(not orders.busy() and not game.tank.moving and not game.army.units.any(func(u): return u.moving),
			"Left-click issued a mixed formation order")
	_drag(Vector2(1200,850), Vector2(55,55))
	_check(orders.view.army == [-2,-3] and orders.view.tank_selected and orders.view.sites.is_empty(), "Vehicles take precedence over sites")
	var vanguard := camera.to_screen(game.tank.pos)
	_drag(vanguard,vanguard,true)
	_check(orders.view.army.size() == 2 and not orders.view.tank_selected, "Shift-click removes Vanguard")
	_drag(vanguard,vanguard,true)
	var first := camera.to_screen(game.army.units[0].pos)
	_drag(first,first,true)
	_press(KEY_U)
	_check(orders.view.tank_selected and orders.view.army == [-3] and not game.army.units[1].refitting, "A mixed group acted like a single trained unit")
	_drag(first - Vector2(10,10), first + Vector2(10,10), true)
	_button(camera.to_screen(Vector2(1760,1550)), true, false, MOUSE_BUTTON_RIGHT)
	_check(game.tank.moving and orders.view.army.size() == 2, "Mixed group left Vanguard behind")
	for unit in game.army.units:
		_check(unit.moving and Terrain.distance(unit.destination,game.destination) >= 92, "Mixed formation reused a slot")
	var destination := game.destination
	_check(game.refit(-2).is_empty(), "Begin a refit inside a selected group")
	orders.move(Vector2(1500,1300))
	_check(game.destination == destination, "Vanguard accepted a move the rest of the group rejected")
	orders.select_army()
	_check(not orders.view.tank_selected and orders.view.army == [-2,-3], "G must select trained vehicles only")


func _roof() -> void:
	var model := Node3D.new()
	model.position = Camera.ground(Terrain.START[0])
	var roof := MeshInstance3D.new()
	roof.mesh = BoxMesh.new()
	roof.mesh.size = Vector3(0.7,0.1,0.7)
	roof.position.y = 2.6
	model.add_child(roof)
	orders.model_for_pick = func(key): return model if key is Vector2 and key == Terrain.START[0] else null
	camera.orbit(1)
	for i in 60:
		camera.advance(1.0/60, Vector2(1600,900), Vector2.ZERO)
	var center := camera.to_screen(Terrain.START[0], 2.6)
	_drag(center - Vector2(4,4), center + Vector2(4,4))
	_check(orders.view.sites == [0], "A small marquee inside a projected roof missed the building")
	model.free()
