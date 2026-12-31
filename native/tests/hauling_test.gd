extends SceneTree
## Exercise the economy and save boundary through live mission commands.
const Mission = preload("res://game/mission.gd")
const City = preload("res://game/city.gd")
const Terrain = preload("res://game/terrain.gd")
const Hauling = preload("res://game/hauling.gd")
const Planner = preload("res://game/haul_routes.gd")
const LARGE = preload("res://maps/highland-reach.json")
var passed := 0
var failed := 0


func _check(ok: bool, reason: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(reason)


func _initialize() -> void:
	var original := Terrain.current
	_starter()
	_fleet()
	_invalid_saves()
	Terrain.use_map(Terrain.decode(LARGE.data))
	_starter()
	_discovery()
	_distances()
	_detour()
	_sealed()
	Terrain.use_map(original)
	print("Hauling: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


# Use the same open terrain for the fixtures that vary the ore layout.
func _plain(ore: Array) -> Mission:
	var raw: Dictionary = Terrain.DEFAULT.data.duplicate(true)
	raw.ore = ore
	for key in ["edges", "rocks", "lakes", "camps", "supplies"]:
		raw[key] = []
	Terrain.use_map(Terrain.decode(raw))
	return Mission.new({}, Mission.IDLE, true)


func _until(g: Mission, truck: Dictionary, state: String) -> bool:
	for tick in 3600:
		if truck.state == state:
			return true
		g.update(Mission.TICK)
	_check(false, "Expected %s, truck stayed %s" % [state, truck.state])
	return false


func _deliveries(g: Mission) -> Array:
	return g.events.filter(func(event: Dictionary) -> bool: return event.type == "delivery")


func _resume(g: Mission) -> Mission:
	var before := City.capture(g)
	g.update(0.0)
	_check(City.capture(g) == before, "Pause changed a shipment")
	var saved := City.restore(bytes_to_var(var_to_bytes(before)), {})
	_check(saved != null, "Could not restore the current haul")
	if saved:
		_check(saved.hauling.trucks == g.hauling.trucks, "Restored route, load or steering changed")
		_check(City.capture(saved) == before, "Checkpoint changed city balances or timing")
	return saved


func _starter() -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	var home := Terrain.START[4]
	_check(g.hauling.trucks.size() == 1 and g.hauling.trucks.has(home), "One truck should leave the starting refinery")
	var truck: Dictionary = g.hauling.trucks[home]
	_check(truck.state == "outbound" and truck.pos == truck.dock and truck.ore == Terrain.ORE[0], "Starter should head for the local seam")
	g.update(0.5)
	_check(truck.pos != truck.dock and truck.cargo == 0.0, "Empty truck did not leave its berth")
	if not _until(g, truck, "loading"):
		return
	_check(truck.pos == truck.mine and truck.cargo == 0.0, "Must reach the mining face before loading")
	g.update(Hauling.LOAD * Mission.TICK * 0.5)
	_check(truck.cargo == 0.5 and truck.pos == truck.mine, "Loading should fill the stationary truck")
	var mining := _resume(g)
	if not _until(g, truck, "returning"):
		return
	_check(truck.cargo == 1.0 and truck.pos == truck.mine, "Only a full truck should leave the deposit")
	g.update(0.25)
	_check(truck.pos != truck.mine and truck.cargo == 1.0, "Returning truck lost its cargo")
	var loaded := _resume(g)
	if not _until(g, truck, "unloading"):
		return
	_check(truck.pos == truck.dock and truck.cargo == 1.0, "Truck did not return to its own refinery")
	g.update(Hauling.UNLOAD * Mission.TICK * 0.5)
	_check(truck.cargo > 0.0 and truck.cargo < 1.0, "Ore should drain into the receiving bay")
	var tipping := _resume(g)
	g.update((Hauling.UNLOAD * 0.5 - 1) * Mission.TICK)
	_check(_deliveries(g).is_empty() and g.hauling.totals.deliveries == 0, "An unfinished unload earned a delivery")
	var cycles := g.events.filter(func(event: Dictionary) -> bool: return event.type == "income").size()
	_check(g.credits == 850 + 150 * cycles and g.industry.alloy == 12 + 3 * cycles, "Unfinished ore reached the bank before unloading")
	g.update(Mission.TICK)
	_check(truck.state == "outbound" and truck.deliveries == 1 and truck.cargo == 0.0, "Truck failed to dispatch after unloading")
	_check(_deliveries(g) == [{"type": "delivery", "pos": truck.dock, "home": home, "amount": 55, "alloy": 2}], "Expected one delivery receipt at the berth")
	cycles = g.events.filter(func(event: Dictionary) -> bool: return event.type == "income").size()
	_check(g.credits == 850 + 150 * cycles + 55 and g.industry.alloy == 12 + 3 * cycles + 2, "Delivery failed to settle once alongside passive income")
	for copy in [mining, loaded, tipping]:
		if copy:
			var resumed: Dictionary = copy.hauling.trucks[home]
			if _until(copy, resumed, "outbound"):
				_check(City.capture(copy) == City.capture(g), "Partial, full and unloading saves must converge on the same payday")
	if not _until(g, truck, "unloading"):
		return
	_check(g.start_wave() == "", "Could not start a wave")
	g.update(2)
	_check(g.phase == "combat" and g.hauling.totals.deliveries == 2, "Harvesters stopped during a wave")


func _fleet() -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	var home := Terrain.START[4]
	var second := Vector2(2400, 1240)
	_check(g.build("refinery", second) == "" and g.hauling.trucks.size() == 2, "A second refinery needs its own truck")
	_check(g.income() == 240 and g.industry.output(g.buildings) == 6, "Proximity should not pay extra city income")
	var first: Dictionary = g.hauling.trucks[home]
	if not _until(g, first, "returning"):
		return
	var pos: Vector2 = first.pos
	_check(g.upgrade(4) == "" and first.level == 2 and first.pos == pos and first.cargo == 1.0, "Upgrading lost a load")
	if not _until(g, first, "outbound"):
		return
	_check(_deliveries(g).any(func(e): return e.home == home and e.amount == 75 and e.alloy == 3), "Level two delivery rate")
	_check(g.upgrade(4) == "" and first.level == 3, "Could not upgrade the leading refinery")
	if not _until(g, first, "unloading") or not _until(g, first, "outbound"):
		return
	_check(_deliveries(g).any(func(e): return e.home == home and e.amount == 100 and e.alloy == 4), "Level three delivery rate")
	var other: Dictionary = g.hauling.trucks[second]
	_check(other.level == 1 and other.deliveries > 0 and other.home == second, "Refineries must not share upgrade or delivery state")
	if not _until(g, first, "returning"):
		return
	var paid := g.hauling.totals.duplicate()
	_check(g.sell(4) == "" and not g.hauling.trucks.has(home) and g.hauling.totals == paid, "Selling should discard undelivered cargo and keep past receipts")
	var count: int = other.deliveries
	g.events.clear()
	g.update(30)
	var deliveries := _deliveries(g)
	_check(other.deliveries > count and deliveries.size() == other.deliveries - count, "Sale disrupted the neighboring truck")
	_check(deliveries.all(func(e): return e.home == second and e.amount == 55 and e.alloy == 2), "Sold truck kept delivering")
	_resume(g)
	var classic := Mission.new()
	_check(classic.build("refinery", second) == "" and classic.hauling.trucks.is_empty() and classic.income() == 295, "Classic keeps its wave bonus")


func _invalid_saves() -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	var home := Terrain.START[4]
	g.update(0.625)
	for item in [["state", "unloading"], ["pos", home], ["work", Hauling.LOAD + Hauling.UNLOAD],
			["progress", NAN], ["leg", [home]], ["deliveries", 2]]:
		var data := City.capture(g)
		data.hauling.trucks[home][item[0]] = item[1]
		_check(City.restore(data, {}) == null, "Accepted corrupt harvester " + item[0])
	var old := City.capture(g)
	old.erase("hauling")
	var migrated := City.restore(old, {})
	_check(migrated != null and migrated.hauling.trucks.size() == 1 and migrated.credits == g.credits, "Old cities need an unpaid starter truck")


func _discovery() -> void:
	var g := _plain([])
	g.update(30)
	_check(g.hauling.trucks[Terrain.START[4]].state == "idle" and g.credits == 1300 and g.industry.alloy == 21, "Ore-free maps should only earn city income")
	_resume(g)
	g = _plain([[3330, 1370]])
	var truck: Dictionary = g.hauling.trucks[Terrain.START[4]]
	_check(truck.state == "idle" and not g.intel.known(Terrain.ORE[0]), "An undiscovered deposit attracted a truck")
	_check(g.order(Vector2(3050, 1250)) == "", "Vanguard could not scout east")
	g.update(9)
	_check(g.intel.known(Terrain.ORE[0]) and truck.ore == Terrain.ORE[0] and truck.state == "outbound", "Scouting did not dispatch a waiting truck")
	g.update(45)
	_check(truck.deliveries > 0, "Newly scouted deposit never delivered")
	g = _plain([[2660, 1280]])
	_check(not g.intel.known(Terrain.ORE[0]) and g.upgrade(0) == "" and g.intel.known(Terrain.ORE[0]), "HQ upgrade should reveal the seam")
	_resume(g)


func _distances() -> void:
	var near := _plain([[2400, 1370]])
	near.update(90)
	var short: int = near.hauling.totals.deliveries
	_check(near.credits == 850 + 9 * 150 + 55 * short and near.industry.alloy == 12 + 9 * 3 + 2 * short, "Adjacent ore was paid twice")
	var far := _plain([[1450, 1470]])
	far.update(90)
	_check(far.hauling.totals.deliveries > 0 and far.hauling.totals.deliveries < short, "Travel time should change the number of paid deliveries")


func _detour() -> void:
	var g := _plain([[2210, 1700]])
	var truck: Dictionary = g.hauling.trucks[Terrain.START[4]]
	if not _until(g, truck, "returning"):
		return
	for tick in 1200:
		if truck.progress >= 0.5:
			break
		g.update(Mission.TICK)
	var site: Vector2 = truck.pos
	var path: Array = truck.path.duplicate()
	var issue := g.build("cannon", site)
	_check(issue == "", "An active truck should yield to construction. " + issue)
	if issue != "":
		return
	var planner := Planner.new(g.buildings)
	_check(truck.pos != site and truck.cargo == 1.0 and truck.path != path, "New construction did not move and reroute a loaded truck")
	_check(planner.valid_path(truck.pos, truck.leg) and not planner.open(site), "Truck still driving through a new structure")
	var copy := _resume(g)
	g.events.clear()
	g.update(38.35)
	_check(truck.deliveries > 0, "Rerouted truck never delivered")
	if copy:
		copy.update(38.35)
		_check(City.capture(copy) == City.capture(g) and copy.events == g.events, "Saved detour changed movement, cargo or payout timing")
	_check(g.sell(5) == "" and truck.path == path, "Removing the obstruction should restore the shorter route")


func _sealed() -> void:
	var g := _plain([[2210, 1700]])
	var truck: Dictionary = g.hauling.trucks[Terrain.START[4]]
	g.update(10)
	for i in 6:
		var site := Terrain.ORE[0] + Vector2.from_angle(i * TAU / 6 - PI / 2) * 153 / Terrain.GROUND
		var error := g.build("power" if i == 0 else "cannon", site)
		_check(error == "", "Could not enclose the seam. " + error)
		if error != "":
			return
	_check(truck.state == "blocked", "An enclosed deposit must stop production")
	var paid := g.hauling.totals.duplicate()
	g.update(30)
	_check(g.hauling.totals == paid, "Blocked truck earned a delivery")
	_resume(g)
	_check(g.sell(5) == "" and truck.state in ["outbound", "returning"], "Reopening the route did not resume the truck")
	g.update(40)
	_check(g.hauling.totals.deliveries > paid.deliveries, "Reopened route never delivered")
