extends SceneTree
## Exercise standing orders through the same purchases and saves as a player.
const Mission = preload("res://game/mission.gd")
const City = preload("res://game/city.gd")
const Store = preload("res://app/city_store.gd")
const Terrain = preload("res://game/terrain.gd")
const WORKS := Vector2(1550, 1440)
const SECOND := Vector2(2070, 1510)
const HOMES := Vector2(1910, 1070)
const RALLY := Vector2(2220, 1640)
var passed := 0
var failed := 0


func _initialize() -> void:
	_controls()
	_priority()
	_reserves()
	_parallel_lines()
	_blockers()
	_capacity()
	_replay()
	_campaign()
	print("Ironvale automation: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _check(ok: bool, reason: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(reason)


func _orders(g: Mission, commands: Array) -> void:
	for command: String in commands:
		_check(g.directives.change("auto/" + command) == "", "Rejected standing order " + command)


func _controls() -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	var d := g.directives
	_check(not d.enabled and d.reserve == 300 and d.alloy == 0, "New city should require authorization")
	_orders(g, ["more/tank", "more/tank", "less/tank", "tier/refinery/3", "more/reserve", "more/alloy"])
	_check(d.targets.tank == 1 and d.levels.refinery == 3 and d.reserve == 400 and d.alloy == 5, "Wrong policy increments")
	g.update(60)
	_check(g.buildings[4].level == 1 and g.credits == 1750 + g.hauling.totals.credits, "Editing a paused plan spent funds")
	for i in 102:
		d.change("auto/more/tank")
	_check(d.targets.tank == 99, "Vehicle target exceeded its upper limit")
	for i in 102:
		d.change("auto/less/tank")
	_check(d.targets.tank == 0, "Negative vehicle target")
	var before := d.snapshot()
	for key in ["auto/tier/power/4", "auto/tier/hq/2", "auto/more/missing", "auto/priority/none", "auto/preset/none"]:
		_check(d.change(key) != "" and d.snapshot() == before, "Bad order changed the plan " + key)
	for preset in ["industry", "army", "defense"]:
		var fresh := Mission.new({}, Mission.IDLE, true)
		_orders(fresh, ["more/reserve", "more/alloy", "preset/" + preset])
		_check(fresh.directives.enabled and fresh.credits == 850, "Preset should authorize future spending only")
		_check(fresh.directives.reserve == 400 and fresh.directives.alloy == 5, "Preset changed protected stock")
	var classic := Mission.new()
	_orders(classic, ["preset/industry"])
	classic.update(20)
	_check(classic.credits == 850 and classic.buildings[4].level == 1, "Classic defense spent city funds")


func _priority() -> void:
	# 250 spendable credits can buy the 180-credit district or the 90-credit scout.
	for priority in ["city", "army"]:
		var g := Mission.new({}, Mission.IDLE, true)
		_check(g.build("factory", WORKS) == "", "Priority test needs a factory")
		_check(g.directives.plan(g, "district", HOMES) == "", "Priority test needs a housing plan")
		_orders(g, ["less/reserve", "more/scout", "priority/" + priority, "toggle"])
		g.update(59 * Mission.TICK)
		_check(g.credits == 450 and g.buildings.size() == 6, "Automation fired before its first second")
		g.update(Mission.TICK)
		if priority == "city":
			_check(g.buildings.size() == 7 and g.credits == 270 and g.industry.queue_for(WORKS).is_empty(), "City lost its first purchase")
		else:
			_check(g.buildings.size() == 6 and g.credits == 360 and g.industry.queue_for(WORKS) == ["scout"], "Army lost its first purchase")
		g.update(14)
		_check(g.buildings.size() == 7 and g.industry.used(g.army) == 1, "Deferred work failed to resume on payday")
		# Only city-first builds the district in time to earn tax on payday.
		_check(g.credits == (360 if priority == "city" else 330) + g.hauling.totals.credits, "Unexpected charges after both purchases")


func _reserves() -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	_check(g.build("factory", WORKS) == "", "Reserve test needs a factory")
	_orders(g, ["more/scout", "more/scout", "more/reserve", "toggle"])
	g.update(1)
	_check(g.credits == 450 and g.industry.alloy == 12, "Credit floor was crossed")
	_orders(g, ["less/reserve", "more/alloy", "more/alloy"])
	g.update(1)
	_check(g.credits == 450 and g.industry.alloy == 12, "Alloy floor was crossed")
	g.update(9)
	_check(g.credits == 565 and g.industry.alloy == 14 and g.industry.queue_for(WORKS) == ["scout"], "Payout did not fund a scout")
	_orders(g, ["toggle"])
	g.update(25)
	_check(g.army.units.size() == 1 and g.industry.queue_for(WORKS).is_empty(), "Pausing should finish paid jobs and stop new spending")
	_orders(g, ["toggle"])
	g.update(1)
	_check(g.industry.queue_for(WORKS) == ["scout"], "Resuming did not pick up the remaining order")
	_orders(g, ["less/scout", "less/scout"])
	g.update(12)
	_check(g.army.units.size() == 2, "A reduced target scrapped paid or deployed units")
	var manual := Mission.new({}, Mission.IDLE, true)
	_check(manual.build("factory", WORKS) == "", "Manual override needs a factory")
	_orders(manual, ["more/reserve", "more/alloy", "more/alloy", "more/scout", "toggle"])
	_check(manual.train(5, "scout") == "" and manual.credits == 360 and manual.industry.alloy == 9, "Automation floors locked manual spending")
	manual.update(20)
	_check(manual.army.units.size() == 1 and manual.industry.used(manual.army) == 1, "Manual production did not satisfy the goal")


func _parallel_lines() -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	g.update(70)
	_check(g.build("factory", WORKS) == "" and g.build("factory", SECOND) == "", "Need two factories")
	_check(g.train(5, "scout") == "", "Manual order failed")
	_orders(g, ["more/scout", "more/scout", "more/scout", "toggle"])
	g.update(1)
	_check(g.industry.queue_for(WORKS) == ["scout"] and g.industry.queue_for(SECOND) == ["scout"], "Idle line was missed or a busy line was overbooked")
	g.update(5)
	var report := g.directives.report(g)
	_check(report.active.scout == 2 and report.queued.scout == 1, "Two factories double-booked the last scout")
	g.update(18)
	_check(g.army.units.size() == 3 and g.industry.used(g.army) == 3, "Deployed vehicles were ignored by production")
	_check(g.refit(-2) == "", "Could not start a refit at the target size")
	g.update(2)
	_check(g.industry.used(g.army) == 3, "Refitting triggered an extra replacement")


func _blockers() -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	_check(g.directives.plan(g, "cannon", g.tank.pos) == "", "A parked mobile should only delay construction")
	_check(g.directives.plan(g, "district", HOMES) == "", "Could not plan alternate construction")
	_orders(g, ["toggle"])
	g.update(1)
	_check(g.buildings.size() == 6 and g.buildings.back().pos == HOMES and g.credits == 670, "Parked vehicle stalled a clear site")
	_check(g.directives.report(g).plans == 1 and g.order(Vector2(1440, 1300)) == "", "Blocked blueprint lost or unable to move Vanguard")
	g.update(4)
	_check(g.buildings.size() == 7 and g.buildings.back().pos == Terrain.TANK_START and g.credits == 520, "Vacated footprint did not recover")
	_check(g.directives.report(g).plans == 0, "Completed blueprints were not retired")
	var locked := Mission.new({}, Mission.IDLE, true)
	_check(locked.build("factory", WORKS) == "", "Tier test needs a factory")
	_orders(locked, ["more/tank", "toggle"])
	locked.update(30)
	_check(locked.buildings[5].level == 1 and locked.industry.used(locked.army) == 0, "A tank target authorized an unrequested upgrade")
	_check(not locked.directives.report(locked).reason.is_empty(), "No explanation for locked production")
	_orders(locked, ["tier/factory/2"])
	locked.update(25)
	_check(locked.buildings[5].level == 2 and locked.army.units.size() == 1, "Production did not resume after the approved tier change")


func _capacity() -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	g.update(100)
	for lot in [["factory", WORKS], ["factory", SECOND], ["refinery", Vector2(2400, 1240)]]:
		_check(g.build(lot[0], lot[1]) == "", "Could not fill the power grid")
	_check(g.used() == g.capacity() and g.directives.dispatch.set_rally(g, RALLY) == "", "Need a full grid and room to deploy")
	_orders(g, ["more/scout", "more/scout", "more/scout", "more/scout", "more/scout", "toggle"])
	g.update(40)
	_check(g.army.units.size() == 4 and g.industry.used(g.army) == 4, "Parallel lines exceeded available crew")
	_check(g.directives.plan(g, "district", HOMES) == "", "A full grid should not block planning")
	g.update(1)
	_check(g.directives.report(g).plans == 1 and g.used() == g.capacity(), "Housing bypassed power limits")
	_check(g.directives.plan(g, "power", Vector2(1760, 1550)) == "", "Could not plan additional power")
	g.update(1)
	_check(g.buildings.back().kind == "power" and g.directives.report(g).plans == 1, "Blocked housing stalled its own power supply")
	g.update(12)
	_check(g.directives.report(g).plans == 0 and g.army.units.size() == 5, "Power and housing did not unblock recruitment")


func _replay() -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	g.update(70)
	_check(g.directives.plan(g, "factory", WORKS) == "" and g.directives.plan(g, "district", HOMES) == "", "Could not mark two sites")
	_check(g.directives.dispatch.set_rally(g, RALLY) == "", "Could not set rally")
	_orders(g, ["more/reserve", "more/alloy", "more/scout", "tier/factory/2", "priority/army", "toggle"])
	g.update(1.75)
	_check(g.buildings.size() == 6 and g.buildings[5].level == 1 and g.directives.report(g).plans == 1, "Expected one building action per second")
	var scratch := DirAccess.create_temp("ironvale_automation")
	var store := Store.new(scratch.get_current_dir().path_join("city.iv"))
	_check(store.save(g), "Could not write a partial cycle")
	var loaded := store.resume({})
	_check(loaded != null, "Could not read a partial cycle")
	if not loaded:
		return
	_check(loaded.directives.snapshot() == g.directives.snapshot(), "Save lost policy, timing or deployment settings")
	g.update(0.25)
	loaded.update(0.25)
	_check(loaded.buildings.size() == 7 and loaded.credits == g.credits, "Save reset the one-second decision boundary")
	g.update(40)
	for batch in 160:
		loaded.update(0.25)
	_check(City.capture(g) == City.capture(loaded), "Save or frame batching changed the completed city")
	var data := City.capture(g)
	data.erase("directives")
	var legacy := City.restore(data, {})
	_check(legacy != null and not legacy.directives.enabled, "Older cities should have spending disabled")
	for invalid in [null, false, {}, "enabled"]:
		data.directives = invalid
		_check(City.restore(data, {}) == null, "Invalid automation state was accepted")
	for patch in [{"ticks": 60}, {"reserve": -1}, {"alloy": 501}, {"priority": "other"}, {"enabled": 1}]:
		data = City.capture(g)
		data.directives.merge(patch, true)
		_check(City.restore(data, {}) == null, "Invalid automation settings accepted %s" % patch)
	data = City.capture(g)
	data.directives.targets.scout = 100
	_check(g.directives.targets.scout == 1 and City.restore(data, {}) == null, "Snapshot leaked or accepted an oversized target")
	data = City.capture(g)
	data.directives.levels.defense = 4
	_check(g.directives.levels.defense == 1 and City.restore(data, {}) == null, "Snapshot leaked or accepted an invalid tier")


func _campaign() -> void:
	# The commander picks sites and a force mix once. The city funds the rest.
	var g := Mission.new({}, Mission.IDLE, true)
	_check(g.directives.plan(g, "factory", WORKS) == "" and g.directives.plan(g, "district", HOMES) == "", "Cannot mark the industrial district")
	_check(g.directives.plan(g, "power", Vector2(1760, 1550)) == "", "Cannot mark a second power plant")
	_check(g.directives.dispatch.set_rally(g, RALLY) == "", "Cannot designate a meeting point")
	_orders(g, ["more/scout", "more/scout", "more/tank", "more/siege", "tier/factory/3", "tier/refinery/3", "tier/district/2", "toggle"])
	g.update(240)
	var summary := g.directives.report(g)
	_check(g.phase == "prep" and g.wave == 1 and g.enemies.is_empty(), "Standing orders started a wave")
	_check(summary.plans == 0 and g.buildings.size() == 8, "The industrial district was never completed")
	_check(summary.active == {"scout": 2, "tank": 1, "siege": 1} and g.industry.used(g.army) == 7, "Mixed force missed its target or kept growing")
	_check(g.buildings[4].level == 3 and g.industry.capacity(g.buildings) == 14, "Refinery or housing did not expand")
	_check(g.buildings[0].level == 1 and g.buildings[3].level == 1 and g.buildings[1].level == 1, "Automation upgraded unassigned sites")
	for unit in g.army.units:
		_check(not unit.moving and Terrain.distance(unit.pos, RALLY) <= 400, "A new vehicle did not assemble at the rally point")
	var credits := g.credits - int(g.hauling.totals.credits)
	g.update(30)
	_check(g.credits == credits + 3 * g.income() + g.hauling.totals.credits and g.army.units.size() == 4, "Completed goals should leave the economy accumulating")
	_check(g.start_wave() == "", "Player could not launch combat")
	_orders(g, ["tier/defense/2"])
	g.update(3)
	_check(g.buildings[1].level == 2 and g.buildings[2].level == 2, "Defense orders stopped working in combat")
	g.update(100)
	_check(g.phase == "prep" and g.wave == 2, "Wave two did not wait for the commander")
