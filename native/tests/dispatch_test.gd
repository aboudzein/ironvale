extends SceneTree
## Planned construction reserves land only. A rally issues one normal move
## for each new arrival, leaving the player's other orders alone.
const Dispatch = preload("res://game/dispatch.gd")
const Mission = preload("res://game/mission.gd")
const Terrain = preload("res://game/terrain.gd")
const WORKS := Vector2(1550, 1440)
const HOMES := Vector2(1910, 1070)
const RALLY := Vector2(2400, 1240)
var _passed := 0
var _failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	_blueprints()
	_limit()
	_assembly()
	_saves()
	print("Ironvale dispatch: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _blueprints() -> void:
	var classic := Mission.new()
	var orders := Dispatch.new()
	_check(orders.plan(classic, "cannon", WORKS) != "" and orders.set_rally(classic, RALLY) != "", "Classic accepted a standing order")
	var g := Mission.new({}, Mission.IDLE, true)
	orders = g.directives.dispatch
	_check(orders.undo() != "", "Empty undo should leave the queue untouched")
	for kind in ["hq", "unknown"]:
		_check(orders.plan(g, kind, WORKS) != "", "Invalid blueprint type accepted")
	for point in [Terrain.START[0], Terrain.SUPPLIES[0], Vector2(1310,730), Vector2.INF, Vector2(1330,1160)]:
		_check(orders.plan(g, "cannon", point) != "", "Invalid blueprint location accepted at %s" % point)
	g.credits = 0
	_check(orders.plan(g, "factory", WORKS) == "", "Cannot plan before payment")
	var near := WORKS - Vector2(0, 158 * Terrain.ASPECT)
	_check(g.site_problem("cannon", near) == "" and orders.plan(g, "cannon", near) != "", "Missing separation between planned lots")
	_check(orders.set_rally(g, WORKS) != "", "Rally overlaps a planned lot")
	_check(orders.set_rally(g, RALLY) == "" and orders.plan(g, "power", RALLY) != "", "A plan would block the rally point")
	_check(g.credits == 0 and g.used() == 50 and g.buildings.size() == 5, "A planned site spent resources")
	g.credits = 850
	g.catalog.district.power = 1000
	_check(g.can_build("district", HOMES) == "Insufficient power" and orders.plan(g, "district", HOMES) == "", "Power limits should apply only at construction")
	_check(orders.undo() == "" and orders.plans.size() == 1 and orders.plans[0].pos == WORKS, "Undo did not remove the latest request")
	_check(g.order(WORKS) == "", "Test vehicle could not reach a future lot")
	g.update(8)
	_check(g.build("factory", WORKS) != "" and orders.plans.size() == 1, "Blocked construction removed its plan")
	_check(orders.undo() == "" and orders.plan(g, "factory", WORKS) == "", "Mobile unit prevented a blueprint")
	g.order(Terrain.TANK_START)
	g.update(8)
	_check(g.build("power", WORKS) == "" and orders.plans.is_empty(), "Manual placement left an overlapping blueprint")
	_check(g.build("refinery", RALLY) == "" and orders.rally == Dispatch.IDLE, "Manual placement left an obstructed rally")


func _limit() -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	var orders := Dispatch.new()
	for y in range(700, 1800, 100):
		for x in range(1200, 2700, 130):
			if orders.plans.size() == Dispatch.MAX_PLANS:
				break
			orders.plan(g, "cannon", Vector2(x,y))
	_check(orders.plans.size() == 24, "Could not queue 24 independent blueprints")
	var before := orders.snapshot()
	_check(orders.plan(g, "power", WORKS) != "" and before == orders.snapshot(), "Exceeded the blueprint limit")
	_check(Dispatch.new().restore(before, g), "Full blueprint queue could not be restored")


func _assembly() -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	var orders := Dispatch.new()
	_check(g.build("factory", WORKS) == "" and g.train(5, "scout") == "" and g.train(5, "scout") == "", "Could not start the test factory")
	g.update(10)
	if g.army.units.size() != 2:
		_check(false, "Expected two fresh scouts")
		return
	var first := g.army.get_unit(-2)
	var second := g.army.get_unit(-3)
	_check(orders.send(g, -2) == "" and not first.moving, "Vehicle moved without a rally point")
	_check(orders.set_rally(g, RALLY) == "", "Cannot set a clear rally point")
	for point in [Terrain.START[0], WORKS, Vector2(1330,1160), Vector2.INF, Vector2(1310,730)]:
		_check(orders.set_rally(g, point) != "" and orders.rally == RALLY, "Invalid rally replaced a valid order")
	_check(orders.send(g, -1) != "" and not g.tank.moving, "Rally took over Vanguard")
	_check(orders.send(g, -2) == "" and first.destination == RALLY and not second.moving, "Dispatch should order only the trained vehicle")
	_check(orders.send(g, -3) == "" and Terrain.distance(second.destination, RALLY) >= 92, "Two arrivals were given the same spot")
	var target: Vector2 = second.destination
	g.update(12)
	_check(not first.moving and not second.moving and first.pos == RALLY and second.pos == target, "Scouts failed to assemble at the marker")
	_check(g.command([-2], HOMES) == "", "Player could not redirect a scout")
	_check(orders.send(g, -2) == "" and first.destination == HOMES, "Duplicate dispatch replaced a player order")
	_check(orders.set_rally(g, Dispatch.IDLE) == "" and orders.rally == Dispatch.IDLE and first.moving, "Clearing the marker cancelled an existing move")


func _saves() -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	var source := Dispatch.new()
	source.plan(g, "factory", WORKS)
	source.plan(g, "district", HOMES)
	source.set_rally(g, RALLY)
	var data := source.snapshot()
	source.undo()
	_check(data.plans.size() == 2, "Save still shares the live queue")
	var dest := Dispatch.new()
	_check(dest.restore(data, g) and dest.snapshot() == data, "Could not restore planned sites and rally")
	data.plans[0].kind = "unused"
	_check(dest.plans[0].kind == "factory", "Live queue shares save data")
	var before := dest.snapshot()
	var copy: Dictionary = before.plans[0]
	var many := []
	many.resize(25)
	many.fill(copy)
	for malformed in [
		{}, {"plans": [], "rally": null}, {"plans": 0, "rally": RALLY},
		{"plans": [null], "rally": RALLY}, {"plans": [copy, copy], "rally": RALLY},
		{"plans": [copy, {"kind": "factory", "pos": null}], "rally": RALLY},
		{"plans": [copy], "rally": WORKS}, {"plans": many, "rally": RALLY},
		{"plans": [copy], "rally": Vector2(NAN,0)}, {"plans": [], "rally": Terrain.START[0]},
		data,
	]:
		_check(not dest.restore(malformed, g) and dest.snapshot() == before, "Invalid save replaced standing orders")
	_check(dest.restore(Dispatch.new().snapshot(), g) and dest.plans.is_empty() and dest.rally == Dispatch.IDLE, "Empty orders did not restore")
