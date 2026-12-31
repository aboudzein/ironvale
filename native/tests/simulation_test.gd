extends SceneTree

const Mission = preload("res://game/mission.gd")
const Terrain = preload("res://game/terrain.gd")
const Routes = preload("res://game/navigation.gd")

const WEST := Vector2(1750, 1170)
const NORTH := Vector2(1910, 1120)
const EAST := Vector2(2140, 1270)
const SOUTH := Vector2(1950, 1420)
const MINE := Vector2(2400, 1240)
const FORWARD := Vector2(1010.25, 1240.5)
const INDUSTRIAL := [
	["refinery", MINE], ["missile", WEST], 4, 3, ["tesla", EAST], ["cannon", SOUTH],
	5, 6, 7, 8, 3, ["missile", NORTH], ["power", Vector2(1700, 1530)], 6, 7, 8,
	9, 9, 10, ["tesla", Vector2(1630, 1420)], 2, 11, 11, 0, 10,
	["missile", Vector2(1900, 1020)],
]

var _passed := 0
var _failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	_preparation_and_strikes()
	_power_and_sales()
	_terrain_and_orders()
	_reconnaissance()
	_deployment()
	_construction_reroutes()
	_no_sealed_base()
	_extensions()
	_defeat()
	var first := _campaign(120.0)
	var replay := _campaign(0.25)
	_check(first == replay, "Different update batches must produce identical state and events")
	print("Ironvale simulation: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _preparation_and_strikes() -> void:
	var g := Mission.new()
	_check(g.enemies.size() == 3 and g.remaining == 9, "First convoy staged")
	_check(g.fronts() == [Terrain.FRONTS[0]], "First front starts in the west")
	_check(g.catalog.size() == 11 and g.buildings.size() == 5, "Core has no extension dependency")
	_check(g.buildings[0].kind == "hq" and g.buildings[0].pos == Terrain.START[0], "HQ at correct position")
	_check(g.strike(Vector2.ZERO) != "", "No strike during preparation")
	g.update(300.0)
	_check(g.wave == 1 and g.phase == "prep" and g.credits == 850, "Waiting creates no credits")
	_check(g.start_wave() == "" and g.start_wave() != "", "Manual start only once")
	_check(g.strike(Vector2(-1, 20)) != "" and g.strike_ready, "Invalid strike does not spend a charge")
	var center: Vector2 = g.enemies[1].pos
	_check(g.strike(center) == "", "Strike on staged scouts")
	_check(g.kills == 3 and g.remaining == 6 and not g.strike_ready, "Three scouts destroyed")
	_check(g.strike(center) != "", "One charge per wave")
	g.update(120.0)
	_check(g.wave == 2 and g.phase == "prep" and g.hp == 20, "Wave clear stops before next wave")
	_check(g.credits == 850 + 9 * 9 + g.income(), "Bounties and passive payout applied once")
	_check(g.start_wave() == "" and g.strike_ready, "New wave restores strike charge")


func _power_and_sales() -> void:
	var g := Mission.new()
	_check(g.used() == 50 and g.capacity() == 100 and g.income() == 150, "Opening resources")
	_check(g.sell(0) != "" and g.upgrade(-1) != "" and g.sell(99) != "", "Protect HQ and reject missing sites")
	_check(g.build("tesla", WEST) == "" and g.build("missile", EAST) == "", "Fill power capacity")
	var before := g.credits
	_check(g.build("cannon", SOUTH) != "" and g.upgrade(1) != "", "Overloaded purchases rejected")
	_check(g.sell(3) != "" and g.credits == before, "Required power plant cannot be sold")
	_check(g.upgrade(3) == "" and g.capacity() == 145, "Generator upgrade supplies extra power")
	_check(g.build("cannon", SOUTH) != "", "Insufficient credits rejected")
	var value := g.refund(5)
	before = g.credits
	_check(g.sell(5) == "" and g.credits == before + value, "Refund on sale")
	_check(g.buildings.size() == 6 and g.buildings[5].kind == "missile", "Sale compacts remaining structures")
	g = Mission.new()
	_check(g.build("refinery", MINE) == "", "Build by ore")
	_check(g.ore_bonus(MINE) == 55 and g.income() == 295, "Ore augments income")
	_check(g.upgrade(5) == "" and g.income() == 360, "Ore bonus stays flat through upgrades")
	_check(g.upgrade(5) == "" and g.upgrade(5) != "", "Maximum building level enforced")
	_check(g.refund(5) == floori(750.0 * 0.75), "All investment counted for refunds")


func _terrain_and_orders() -> void:
	var g := Mission.new()
	for pos in [Terrain.ORE[0], Terrain.SUPPLIES[0], g.tank.pos, Terrain.START[0], Vector2(-1, 10)]:
		_check(g.can_build("cannon", pos) != "", "Reject blocked location " + str(pos))
	for front in Terrain.FRONTS:
		_check(g.can_build("cannon", front) != "", "Keep staging area open")
	_check(g.can_build("unknown", MINE) != "" and g.can_build("hq", MINE) != "", "No invalid builds")
	_check(g.order(Terrain.START[0]) != "", "Cannot order tank onto HQ")
	for p in Terrain.SUPPLIES:
		_check(g.order(p) == "", "Order to supplies " + str(p))
		g.update(30.0)
		_check(g.tank.pos == p and not g.tank.moving and g.destination == Mission.IDLE, "Tank arrives")
	g.order(Terrain.SUPPLIES[0])
	g.update(30.0)
	_check(g.claimed.size() == 6 and g.credits == 1450, "Each cache pays once per mission")
	g = Mission.new()
	var destination := Vector2(1171.25, 1324.75)
	var obstacle := Vector2(1520, 1320)
	_check(g.order(destination) == "" and g.build("cannon", obstacle) == "", "Build on active order path")
	var clear := true
	for i in 600:
		if not g.tank.moving:
			break
		g.update(Mission.TICK)
		if Terrain.distance(obstacle, g.tank.pos) < Routes.TANK_RADIUS + 58:
			clear = false
	_check(clear and g.tank.pos == destination, "Tank detours and arrives at exact destination")
	_check(g.order(Terrain.TANK_START) == "" and g.build("cannon", Terrain.TANK_START) == "", "Block target")
	_check(g.destination == Mission.IDLE and not g.tank.moving, "Occupied target cancels order")
	g = Mission.new()
	g.start_wave()
	g.order(Terrain.SUPPLIES[0])
	g.update(2.0)
	_check(g.credits == 950 and g.claimed == [0], "Can collect supplies during combat")
	g.update(12.0)
	_check(g.events.any(func(e): return e.type == "shot" and e.kind == "tank"), "Tank fires autonomously")


func _construction_reroutes() -> void:
	var g := Mission.new()
	g.start_wave()
	g.update(0.5)
	var point := Vector2(1500, 1300)
	var leader: Dictionary = g.enemies[0]
	var initial: Vector2 = leader.pos
	var distance_left: float = leader.distance
	_check(g.build("cannon", point) == "", "Construction during combat")
	_check(leader.pos == initial and leader.distance > distance_left, "Reroute without teleporting")
	var clear := true
	for i in 2400:
		if g.phase != "combat":
			break
		g.update(Mission.TICK)
		for e: Dictionary in g.enemies:
			if Terrain.distance(point, e.pos) < 58 + Routes.UNIT_RADIUS:
				clear = false
	_check(clear and g.wave == 2, "Column flows around obstruction without stalling")


func _no_sealed_base() -> void:
	var g := Mission.new()
	g.order(Terrain.SUPPLIES[0])
	g.update(10.0)
	for site in [4, 2, 1, 1]:
		_check(g.sell(site) == "", "Clear space around HQ")
	g.credits = 10000  # Isolate reachability from the cost of eight plants.
	for i in 8:
		var offset := Vector2.from_angle(i * PI * 0.25) * Vector2(222.0, 222.0 * Terrain.ASPECT)
		var before := g.credits
		var result := g.build("power", Terrain.START[0] + offset)
		if i < 7:
			_check(result == "", "Allow an incomplete ring of structures")
		else:
			_check(result.contains("route") and g.credits == before, "Reject sealing last path without charging")
	g.start_wave()
	g.update(120.0)
	_check(g.phase == "prep" and g.wave == 2, "Attackers can still breach through the last opening")


func _extensions() -> void:
	var id := "test.barrage"
	var spec := {
		"name": "Barrage", "description": "Test rocket launcher", "sprite": "missile",
		"color": "ffcc22", "radius": 59, "damage": 40, "range": 500,
		"power": 15, "income": 0, "cost": 200, "interval": 1.5,
	}
	var g := Mission.new({id: spec})
	spec.damage = 800
	_check(g.catalog.keys().back() == id and g.catalog[id].damage == 40, "Independent, ordered extension catalog")
	_check(g.build(id, FORWARD) == "", "Place extension tower")
	_check(g.buildings[5].pos == FORWARD and g.used() == 65, "Free placement and custom power")
	_check(g.credits == 650 and g.upgrade_cost(5) == 160, "Custom cost progression")
	_check(g.upgrade(5) == "" and g.buildings[5].kind == id, "Upgrading retains extension identity")
	_check(g.stats(id, 2).damage == 68 and g.catalog[id].color == "ffcc22", "Custom damage and tint")
	g.start_wave()
	g.update(0.15)
	var shot: Dictionary = g.events.back()
	_check(shot.type == "shot" and shot.kind == "missile" and shot.structure_kind == id, "Sprite weapon behavior")
	_check(shot.from == FORWARD and shot.to is Vector2, "Shot world positions")
	_check(g.enemies[0].hp == 80, "Rocket travel takes time")
	g.sell(5)
	g.update(0.25)
	_check(g.enemies[0].hp == 12 and g.enemies[1].hp == 32, "Direct and splash damage survive sale")
	_check(not Mission.new().catalog.has(id), "Add-ons cannot mutate core defaults")


func _defeat() -> void:
	var g := Mission.new()
	for i in Mission.WAVE_COUNT:
		if g.phase != "prep":
			break
		g.start_wave()
		g.update(120.0)
	_check(g.phase == "lost" and g.hp == 0, "Neglected base falls before wave 12")
	var before := g.credits
	_check(g.build("cannon", WEST) != "" and g.sell(1) != "" and g.upgrade(0) != "", "Defeat freezes economy")
	g.update(300.0)
	_check(g.start_wave() != "" and g.order(MINE) != "" and g.credits == before, "Defeat freezes orders")


# Use real credits and no extension structures. A bare number is an upgrade.
func _campaign(batch: float) -> Array:
	var g := Mission.new()
	var index := 0
	var trace := []
	var entrances := {}
	for wave in Mission.WAVE_COUNT:
		if g.phase != "prep" or g.wave != wave + 1:
			_check(false, "A core industrial strategy reaches wave %d" % (wave + 1))
			return trace
		for entrance in g.fronts():
			entrances[entrance] = true
		while index < INDUSTRIAL.size():
			var item = INDUSTRIAL[index]
			var result: String = g.build(item[0], item[1]) if item is Array else g.upgrade(item)
			if result == "Insufficient credits":
				break
			_check(result == "", "Purchase %s: %s" % [item, result])
			if result != "":
				return trace
			index += 1
		_check(g.used() <= g.capacity() and g.credits >= 0, "No overspending")
		_check(g.start_wave() == "", "Start wave %d" % g.wave)
		var elapsed := 0.0
		while g.phase == "combat" and elapsed < 120.0:
			g.update(batch)
			elapsed += batch
		trace.append([g.wave, g.phase, g.hp, g.credits, g.kills, g.events.duplicate()])
		g.events.clear()
	_check(entrances.size() == Terrain.FRONTS.size(), "All attack directions used")
	_check(g.phase == "won" and g.hp > 0 and g.remaining == 0, "Core-only strategy wins the mission")
	return trace


func _reconnaissance() -> void:
	var g := Mission.new()
	# This route stays outside lookout capture range even when trees are passable.
	var remote := Vector2(1310,730)
	_check(g.intel.visible(Terrain.START[0]), "HQ should be visible")
	_check(not g.intel.known(remote) and not g.intel.known(Vector2(-1,0)), "Outer terrain starts uncharted")
	_check(g.build("cannon", remote).contains("Scout") and g.credits == 850, "Blind construction cost money")
	_check(g.order(remote) == "", "Scouts can enter an unknown sector")
	g.update(30)
	_check(g.intel.visible(remote), "The scout did not reveal its destination")
	g.order(Terrain.TANK_START)
	g.update(30)
	_check(g.intel.known(remote) and not g.intel.visible(remote), "Explored sites should be remembered outside live sight")
	_check(g.build("cannon", remote).is_empty() and g.intel.visible(remote), "Forward construction must restore vision")
	g.sell(g.buildings.size()-1)
	_check(not g.intel.visible(remote) and g.intel.known(remote), "Selling removed exploration history or left live vision")
	g = Mission.new()
	for i in Terrain.CAMPS.size():
		var point: Vector2 = Terrain.CAMPS[i]
		_check(g.order(point).is_empty(), "Order directly onto a lookout")
		g.update(30)
		_check(i in g.outposts and Terrain.distance(g.tank.pos, point) <= Mission.CAPTURE_RANGE, "Lookout did not change hands")
	g.order(Terrain.CAMPS[0])
	g.update(30)
	g.order(Terrain.TANK_START)
	g.update(30)
	_check(g.outposts.size() == Terrain.CAMPS.size(), "Outposts should only register once")
	_check(g.events.filter(func(e): return e.type == "capture").size() == 5, "Duplicate capture notifications")
	_check(g.intel.visible(Terrain.CAMPS[2]), "Remote lookout lost sight after the tank left")
	_check(not Mission.new().intel.known(Terrain.CAMPS[2]), "A new skirmish inherited exploration")


func _deployment() -> void:
	for bad in [Terrain.FRONTS[0], Terrain.ORE[0], Terrain.SUPPLIES[0], Vector2(-40,500)]:
		_check(not Mission.new({}, bad).deployment_error.is_empty(), "Invalid HQ site accepted")
	for point in [Vector2(2200,1250), Vector2(1720,1100), Vector2(2400,700)]:
		var g := Mission.new({}, point)
		_check(g.deployment_error.is_empty() and g.buildings.size() == 1, "Custom outpost did not initialize")
		if not g.deployment_error.is_empty():
			continue
		_check(g.buildings[0].pos == point and g.credits == 1800 and g.used() == 0, "Incorrect deployment finances or location")
		_check(g.intel.visible(point) and g.intel.visible(g.tank.pos), "New base and escort start hidden")
		_check(not Terrain.blocked(g.tank.pos, Routes.TANK_RADIUS), "Escort overlaps terrain")
		for unit in g.enemies:
			_check(unit.path.back() == point, "Attack formation kept the original destination")
		g.start_wave()
		g.update(120)
		_check(g.phase == "prep" and g.wave == 2, "New HQ broke combat progress")
