extends SceneTree
## End-to-end skirmishes with real economies, movement, weapons and victory rules.
const Mission = preload("res://game/mission.gd")
const Terrain = preload("res://game/terrain.gd")
const Roster = preload("res://game/factions/roster.gd")
const City = preload("res://game/city.gd")
var passed := 0
var failed := 0


func _check(ok: bool, reason: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(Terrain.current.id + " • " + reason)


func _initialize() -> void:
	_truce()
	_service()
	_raid()
	for map in [Terrain.DEFAULT, preload("res://maps/highland-reach.json")]:
		Terrain.use_map(Terrain.decode(map.data))
		_fight()
		_neglect()
	print("Factions: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _truce() -> void:
	var g := Mission.new({}, Mission.IDLE, true, true)
	_check(g.deployment_error == "" and g.no_rush and g.enemies.is_empty(), "No peaceful deployment")
	var rival := g.factions.rival
	_check(g.tank.owner == Roster.PLAYER and g.buildings.all(func(b): return b.owner == Roster.PLAYER), "Missing command ownership")
	_check(rival.sites.all(func(b): return b.owner == Roster.RIVAL), "Missing rival ownership")
	_check(g.hauling.trucks.size() == 1 and not g.hauling.trucks.has(rival.sites[2].pos), "Stole a rival harvester")
	_check(g.start_wave() != "" and g.strike(g.tank.pos) != "", "Bypassed truce")
	g.update(90.0)
	_check(g.credits > 850 and rival.stock.size() == rival.MAX_STOCK, "Neither side should idle during truce")
	_check(g.enemies.is_empty() and g.hp == g.MAX_HP and g.phase == "prep", "Truce expired")
	_check(g.declare_war() == "" and g.declare_war() != "" and g.strike_ready, "Declaration was not one-way")
	_check(g.strike(rival.sites[0].pos) != "" and g.strike_ready, "Fog strike spent a charge")
	g.update(g.TICK)
	_check(g.enemies.size() == 1 and g.enemies.front().owner == Roster.RIVAL, "Wrong deployment")
	_check(g.enemies.front().pos == rival.launch and g.enemies.front().kind == "scout", "First vehicle missed the apron")
	_check(rival.produced == rival.stock.size() + 1 and g.remaining == 1, "Duplicated stock")
	var reset := Mission.new({}, Mission.IDLE, true, true)
	_check(reset.factions.rival.stock.is_empty() and reset.credits == 850 and reset.phase == "prep", "Shared inventory across matches")
	for city in [true, false]:
		var legacy := Mission.new({}, Mission.IDLE, city)
		_check(legacy.factions == null and legacy.declare_war() != "" and legacy.start_wave() == "", "Legacy campaign changed")


func _service() -> void:
	var g := Mission.new({}, Mission.IDLE, true, true)
	g.declare_war()
	var rival := g.factions.rival
	rival.damage("factory", 9999)
	_check(g.build("shield", Vector2(1550,1440)) == "" and g.buildings.back().charge == 2, "Shield built in war was empty")
	g.buildings.back().charge = 0
	_check(g.strike(g.tank.pos) == "" and not g.strike_ready, "First wartime strike unavailable")
	g.update(29.98)
	_check(g.buildings.back().charge == 0 and not g.strike_ready, "Premature cooldown")
	g.update(0.02)
	_check(g.buildings.back().charge == 1 and not g.strike_ready, "Shield charge not restored")
	g.update(30.0)
	_check(g.strike_ready and g.buildings.back().charge == 2, "Service cycle incomplete")
	_check(g.phase == "combat" and g.remaining == 0 and g.wave == 1, "Quiet front advanced a wave")
	_check(City.restore(City.capture(g), {}) != null, "Could not resume quiet war")


func _raid() -> void:
	var g := Mission.new({}, Mission.IDLE, true, true)
	var rival := g.factions.rival
	_check(g.order(rival.launch) == "", "Could not scout rival")
	g.update(40)
	_check(not g.tank.moving and g.intel.visible(rival.sites[1].pos), "Factory remains concealed")
	_check(g.site_problem("power", rival.sites[1].pos) != "" and g.site_problem("power", rival.launch) != "", "Build overlapped rival")
	_check(g.directives.dispatch.rally_problem(g, rival.sites[2].pos) != "", "Rally inside refinery")
	_check(g.declare_war() == "" and g.attack([], true, "factory") == "", "Factory order failed")
	_check(g.strike(rival.sites[1].pos) == "" and rival.sites[1].hp < rival.sites[1].max_hp, "Strike missed visible factory")
	rival.damage("hq", 100)
	var before: int = rival.sites[0].hp
	g.update(1.0)
	_check(rival.sites[0].hp == before + 45, "Operational factory did not repair HQ")
	g.update(16.0)
	_check(rival.sites[1].hp == 0 and g.factions.focus == "" and rival.producing == "", "Factory survived or retained work")
	_check(g.events.any(func(e): return e.type == "rival_destroyed" and e.kind == "factory"), "No destruction event")
	_check(g.attack([], true, "factory") != "", "Re-targeted rubble")
	var produced := rival.produced
	g.update(8.0)
	_check(rival.produced == produced, "Destroyed factory produced a vehicle")


func _fight() -> void:
	var g := Mission.new({}, Mission.IDLE, true, true)
	var rival := g.factions.rival
	var works: Vector2 = g.buildings[0].pos + Vector2(121,210)
	_check(g.build("factory", works) == "" and g.upgrade(5) == "", "No tier-two factory")
	g.update(60.0)
	_check(g.train(5, "tank") == "" and g.train(5, "tank") == "", "Could not afford a pair of tanks")
	g.update(40.0)
	_check(g.army.units.size() == 2 and g.army.units[0].owner == Roster.PLAYER, "Unowned friendly armor")
	_check(g.declare_war() == "" and g.attack([-2, -3], true, "hq") == "", "Combined assault failed")
	g.update(90.0)
	_check(g.phase == "won" and g.hp > 0 and rival.sites[0].hp == 0, "Failed to destroy enemy HQ")
	_check(g.kills < rival.produced and not g.strike_ready, "Victory required clearing the field")
	_check(g.events.back().type == "victory" and not g.events.any(func(e): return e.type in ["wave", "clear"]), "Wrong objectives")
	var frozen := rival.snapshot()
	g.update(10)
	_check(frozen == rival.snapshot() and g.attack([], true, "refinery") != "", "Simulation continued after victory")


func _neglect() -> void:
	var g := Mission.new({}, Mission.IDLE, true, true)
	g.declare_war()
	g.update(1.0)
	_check(g.phase == "combat" and g.enemies.is_empty(), "Generated a free convoy")
	g.update(180.0)
	_check(g.phase == "lost" and g.hp == 0 and g.events.back().type == "defeat", "Rival cannot defeat an idle player")
	_check(g._next_id - 1 == g.factions.rival.produced - g.factions.rival.stock.size(), "Unpaid losses or deployments")
