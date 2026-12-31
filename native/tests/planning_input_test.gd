extends SceneTree
## Real input events, kept independent of the rendering and menu layout.
const Mission = preload("res://game/mission.gd")
const Camera = preload("res://client/input/camera.gd")
const Controls = preload("res://client/input/controls.gd")
const Orders = preload("res://client/input/orders.gd")
const WORKS := Vector2(1550,1440)
const HOMES := Vector2(1910,1070)
const EAST := Vector2(2400,1240)
var game: Mission
var camera := Camera.new()
var controls := Controls.new()
var orders: Orders
var hud := Console.new()
var _passed := 0
var _failed := 0


class Console:
	var pointer := Vector2.ZERO
	var menu := ""

	func hit(point: Vector2) -> String:
		return "" if point.x < 1284 else "block"

	func shortcut(index: int) -> String:
		return "build/" + ["power","refinery","district","factory"][index]


func _check(ok: bool, reason: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(reason)


func _initialize() -> void:
	game = Mission.new({}, Mission.IDLE, true)
	orders = Orders.new(game, camera)
	_blueprints()
	_rally()
	_modes()
	print("Ironvale planning input: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func action(key: String) -> void:
	match key:
		"directives": hud.menu = "directives"
		"back": hud.menu = ""
		"auto/plan": orders.plan_mode()
		"cancel": orders.cancel()
		"works": orders.factory()
		_:
			if key.begins_with("build/"):
				orders.choose(key.trim_prefix("build/"))


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	controls.handle(event, self)


func _mouse(from: Vector2, to: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	for down in [true, false]:
		event.position = camera.to_screen(from if down else to)
		event.pressed = down
		controls.handle(event, self)


func _blueprints() -> void:
	game.credits = 0
	var dispatch := game.directives.dispatch
	_press(KEY_4)
	_check(not orders.busy(), "Ordinary placement must still require credits")
	_press(KEY_L)
	_check(orders.busy() and orders.view.planning, "Plan mode should wait for a card")
	_press(KEY_B)
	orders.track(WORKS)
	_check(orders.view.placing == "factory" and orders.view.valid, "An unfunded blueprint should be valid")
	_mouse(WORKS, WORKS)
	_check(dispatch.plans.size() == 1 and orders.view.planning and orders.view.placing == "factory", "Keep the card armed after marking")
	orders.track(WORKS)
	_check(not orders.view.valid and orders.view.site_issue != "", "Overlapping sites should show an issue")
	_mouse(WORKS, WORKS)
	_check(dispatch.plans.size() == 1, "Duplicate plan accepted")
	_press(KEY_3)
	_mouse(HOMES, HOMES)
	_mouse(EAST, EAST)
	_check(dispatch.plans.size() == 3 and orders.view.placing == "district", "Repeated clicks should mark several sites without Shift")
	_check(game.credits == 0 and game.buildings.size() == 5 and not game.directives.enabled, "Planning spent funds or enabled spending")
	_press(KEY_3)
	_check(orders.view.planning and orders.view.placing == "", "Reselecting a card should allow individual removal")
	_mouse(HOMES, HOMES)
	_check(dispatch.plans.size() == 2 and dispatch.plans[0].kind == "factory" and dispatch.plans[1].pos.is_equal_approx(EAST), "Removing one blueprint disturbed another")
	var start := camera.center
	_mouse(WORKS, HOMES, MOUSE_BUTTON_MIDDLE)
	_check(camera.center != start and dispatch.plans.size() == 2 and orders.view.planning, "Pan disturbed a plan")
	_mouse(WORKS, WORKS, MOUSE_BUTTON_RIGHT)
	_check(not orders.busy() and not game.tank.moving, "Right-click should cancel unarmed plan mode")
	camera.center = start
	_press(KEY_L)
	_press(KEY_4)
	_press(KEY_ESCAPE)
	_check(not orders.busy() and dispatch.plans.size() == 2, "Escape should leave the plan intact")


func _rally() -> void:
	var dispatch := game.directives.dispatch
	orders.rally_mode()
	orders.track(WORKS)
	_check(orders.busy() and orders.view.rallying and not orders.view.valid, "Cannot rally on a marked site")
	_mouse(WORKS, WORKS)
	_check(orders.view.rallying and dispatch.rally == Mission.IDLE, "Bad rally must permit another click")
	orders.track(HOMES)
	_check(orders.view.valid and dispatch.rally == Mission.IDLE, "Rally preview changed the live orders")
	_mouse(HOMES, HOMES)
	_check(not orders.busy() and dispatch.rally.is_equal_approx(HOMES), "Rally point was not committed in one click")
	orders.rally_mode()
	orders.click(Mission.IDLE, false)
	_check(orders.view.rallying and dispatch.rally.is_equal_approx(HOMES), "Off-map click erased the rally point")
	_mouse(EAST, EAST, MOUSE_BUTTON_RIGHT)
	_check(not orders.busy() and dispatch.rally.is_equal_approx(HOMES), "Cancelling a rally change should retain the previous point")
	orders.rally_mode()
	_mouse(HOMES, WORKS, MOUSE_BUTTON_MIDDLE)
	_check(orders.view.rallying and dispatch.rally.is_equal_approx(HOMES), "Pan placed a rally point")
	_press(KEY_ESCAPE)
	_check(not orders.busy(), "Escape left rally targeting armed")


func _modes() -> void:
	_press(KEY_O)
	_check(hud.menu == "directives", "O must open standing orders")
	_press(KEY_L)
	_check(not orders.busy(), "Modal leaked planning shortcut")
	_press(KEY_O)
	_check(hud.menu.is_empty(), "O must close standing orders")
	game = Mission.new()
	orders = Orders.new(game, camera)
	_press(KEY_O)
	_press(KEY_L)
	orders.rally_mode()
	_check(hud.menu.is_empty() and not orders.busy(), "Classic must not accept city automation")
