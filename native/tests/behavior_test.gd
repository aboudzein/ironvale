extends SceneTree
## Exercise orders independently of rendering, then replay a live siege checkpoint.
const Behavior = preload("res://game/behavior.gd")
const City = preload("res://game/city.gd")
const Mission = preload("res://game/mission.gd")
const Routes = preload("res://game/navigation.gd")
const Terrain = preload("res://game/terrain.gd")
const Waves = preload("res://game/waves.gd")
const HQ := Vector2(1920, 1280)
const GUN := HQ + Vector2(-440, 80)
var passed := 0
var failed := 0


class Trial:
	var buildings := [{"sprite": "hq", "pos": HQ}, {"sprite": "cannon", "pos": GUN}]
	var enemies := []
	var hits := []

	func incoming(unit: Dictionary, target: Vector2, amount: int) -> void:
		hits.append([unit.id, target, amount])
		for b: Dictionary in buildings:
			if amount == 0 and b.pos == target:
				b.jammed = 2.0


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	_column()
	_suppression()
	_bombardment()
	_replay()
	print("Unit orders: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _unit(symbol: String, id: int, distance: float) -> Dictionary:
	var u: Dictionary = Waves.UNITS[symbol].duplicate()
	u.merge({"id": id, "hp": 100, "pos": HQ - Vector2(distance, 0), "distance": distance,
		"angle": 0.0, "slow": 0.0, "path": [HQ]})
	Behavior.spawn(u)
	return u


func _ticks(g: Trial, n: int) -> void:
	for i in n:
		Behavior.step(g, Mission.TICK)
		Routes.march(g.enemies, Mission.TICK)


func _column() -> void:
	var g := Trial.new()
	var scout := _unit("S", 1, 450)
	var tank := _unit("T", 2, 550)
	var follower := _unit("T", 3, 640)
	scout.erase("action")
	tank.slow = 0.3
	g.enemies = [scout, tank, follower]
	_ticks(g, 30)
	_check(scout.action == "advance" and scout.distance < 400, "Scout stopped to attack a gun")
	_check(tank.action == "aim" and tank.target == GUN and tank.angle == 0, "Aim must leave hull aligned with road")
	_check(tank.distance == 550 and tank.slow == 0 and tank.path == [HQ], "Aiming changed route or froze slow")
	_check(follower.action == "advance" and is_equal_approx(follower.pos.distance_to(tank.pos), 73.0),
		"Follower lost spacing or joined a reserved attack")
	_check(g.hits.is_empty() and Behavior.progress(tank) > 0.3, "Suppression needs a visible warning")
	_ticks(g, 140)
	_check(g.hits == [[2, GUN, 0]], "Column should suppress the gun once")
	_check(tank.distance < 500 and follower.distance < 600, "Column never resumed its approach")
	g.buildings[1].jammed = 0.0
	g.enemies = [tank]
	_ticks(g, 130)
	_check(g.hits.size() == 1 and tank.distance < 300, "Spent tank stopped again after a gun came back online")


func _suppression() -> void:
	var g := Trial.new()
	var tank := _unit("T", 1, 500)
	g.enemies = [tank]
	var radar: Vector2 = tank.pos + Vector2(87, 0)
	g.buildings.append_array([{"sprite": "factory", "pos": tank.pos},
		{"sprite": "shield", "pos": tank.pos + Vector2(30, 0), "charge": 0},
		{"sprite": "tesla", "pos": tank.pos + Vector2(40, 0), "jammed": 1.0},
		{"sprite": "radar", "pos": radar}])
	_ticks(g, 1)
	_check(tank.target == radar, "Tank should aim at the closest active defense")
	g.buildings.pop_back()
	var order := Behavior.capture(tank)
	_check(not Behavior.restore(tank, order.merged({"target": HQ + Vector2(-900, 0)}, true), HQ),
		"Out-of-range suppression order restored")
	Behavior.spawn(tank)
	_check(Behavior.restore(tank, order, HQ), "Sold target should not invalidate an in-progress checkpoint")
	_ticks(g, 66)
	_check(g.hits.is_empty() and tank.action == "advance", "Fired at a sold or unrelated building")
	_ticks(g, 1)
	_check(tank.target == GUN, "Tank did not reacquire an available gun")
	tank.hp = 0
	_ticks(g, 100)
	_check(g.hits.is_empty(), "Destroyed tank fired after its windup")


func _bombardment() -> void:
	var g := Trial.new()
	var siege := _unit("H", 1, 390)
	g.enemies = [siege]
	_ticks(g, 30)
	var stopped: Vector2 = siege.pos
	_check(siege.action == "deploy" and siege.target == HQ and siege.distance > 300, "Siege must deploy at range")
	_ticks(g, 110)
	_check(siege.action == "aim" and siege.pos == stopped and g.hits.is_empty(), "Siege skipped deployment or aim")
	var order := Behavior.capture(siege)
	for edit in [{"action": "repair"}, {"action": "fire"}, {"target": HQ + Vector2(0, 1)},
			{"shots": 2}, {"shots": -1}, {"left": NAN}, {"left": 4.0}, {"left": 0.0}]:
		_check(not Behavior.restore(siege, order.merged(edit, true), HQ), "Invalid siege order accepted %s" % edit)
	_ticks(g, 80)
	_check(g.hits == [[1, HQ, 1]] and siege.action == "fire", "First shell did not land exactly once")
	_ticks(g, 25)
	_check(siege.action == "recover" and siege.shots == 1, "Siege should reload between shells")
	_ticks(g, 360)
	_check(g.hits == [[1, HQ, 1], [1, HQ, 1]] and siege.action == "advance" and siege.pos != stopped,
		"Siege failed to resume after two rounds")


func _replay() -> void:
	var g := Mission.new({}, Vector2(2200, 1250), true)
	g.wave = 4
	g._stage()
	g.start_wave()
	for i in 2400:
		g.update(Mission.TICK)
		if g.enemies.any(func(e): return e.kind == "siege" and e.action == "fire"):
			break
	_check(g.enemies.any(func(e): return e.kind == "siege" and e.action == "fire"), "No live checkpoint during impact")
	var data: Dictionary = bytes_to_var(var_to_bytes(City.capture(g)))
	var copy := City.restore(data, {})
	_check(copy != null and copy.enemies == g.enemies, "Checkpoint lost an action or timer")
	if not copy:
		return
	g.events.clear()
	g.update(4.0)
	copy.update(4.0)
	_check(copy.events == g.events and City.capture(g) == City.capture(copy), "Resuming repeated an impact or changed timing")
	data.battle.enemies[0].order.left = INF
	_check(City.restore(data, {}) == null, "Corrupt action timer entered a live wave")
	for row: Dictionary in data.battle.enemies:
		row.erase("order")
	var legacy := City.restore(data, {})
	_check(legacy != null and legacy.enemies.all(func(e): return e.action == "advance"), "Legacy waves need marching orders")
