extends SceneTree

const Mission = preload("res://game/mission.gd")
const Terrain = preload("res://game/terrain.gd")
const Routes = preload("res://game/navigation.gd")
const Combat = preload("res://game/combat.gd")
const Camera = preload("res://client/input/camera.gd")
const Orders = preload("res://client/input/orders.gd")
const HIGHLAND = preload("res://maps/highland-reach.json")
var passed := 0
var failed := 0


func _initialize() -> void:
	_controls()
	_formation()
	Terrain.use_map(Terrain.decode(HIGHLAND.data))
	_formation()
	print("Ironvale assault: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _check(ok: bool, reason: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(reason)
	return ok


func _controls() -> void:
	var game := Mission.new({}, Mission.IDLE, true, true)
	var camera := Camera.new()
	var orders := Orders.new(game, camera)
	var errors := []
	orders.message.connect(func(text, bad): if bad: errors.append(text))
	var base = game.factions.rival
	var hq: Dictionary = base.sites[0]
	var factory: Dictionary = base.sites[1]
	orders.view.tank_selected = true
	orders.move(base.launch)
	_check(game.tank.moving and game.destination == base.launch, "Allow truce scouting near the rival")
	var route := game.tank_route()
	orders.move(hq.pos)
	_check(errors.size() == 1 and "Declare war" in errors[0] and game.tank_route() == route
			and game.factions.focus == "", "A truce attack must explain how to start war and preserve the scout order")
	game.update(Routes.length_from(game.tank.pos, route) / Mission.TANK_SPEED + 0.1)
	_check(game.intel.visible(factory.pos) and factory.hp == factory.max_hp, "Scouting during peace must not open fire")
	orders.primary()
	_check(game.phase == "combat" and game.strike_ready, "The primary action declares war")
	orders.primary()
	_check(orders.view.targeting, "The airstrike remains available during war")
	orders.move(hq.pos)
	_check(orders.view.targeting and not game.tank.moving and game.factions.focus == "",
			"An explicit targeting mode cannot dispatch units")
	orders.primary()
	orders.move(hq.pos)
	_check(not game.tank.moving and game.factions.focus == "", "An attack needs a mobile selection")
	orders.view.tank_selected = true
	orders.click(factory.pos, false)
	_check(not orders.busy() and game.factions.focus == "", "Left-click must never issue an attack")
	camera.yaw = 0.6
	camera.center = factory.pos
	orders.view.tank_selected = true
	var roof := camera.to_world(camera.to_screen(factory.pos, 1.47))
	orders.move(roof)
	_check(game.factions.focus == factory.id and game.destination == game.tank.pos, "Pick a roof at an angle and hold an in-range position")
	game.update(Mission.TICK)
	if not _check(not game.enemies.is_empty(), "The rival must deploy a competing mobile target"):
		return
	var enemy: Dictionary = game.enemies[0]
	_check(factory.hp < factory.max_hp and hq.hp == hq.max_hp and enemy.hp == enemy.max_hp,
			"Vanguard should hit the chosen site ahead of a nearby enemy vehicle")
	if not _check(game.army.spawn("siege", base.launch, game.buildings, game.tank.pos, []), "Deploy supporting artillery"):
		return
	var gun := game.army.get_unit(-2)
	var health: int = factory.hp
	orders.view.tank_selected = false
	orders.view.army = [gun.id]
	orders.move(roof)
	game.update(Mission.TICK)
	_check(factory.hp == health - gun.damage and enemy.hp == enemy.max_hp,
			"Trained vehicles obey priority and Vanguard cannot fire twice on the same cooldown")
	base.damage(factory.id, factory.hp - 100)
	orders.primary()
	orders.click(factory.pos, false)
	_check(not orders.view.targeting and not game.strike_ready and factory.hp == 0 and game.factions.focus == "",
			"An airstrike can destroy the priority target and clear the order")
	_check(game.attack([], true, factory.id) != "", "Reject demolished sites")


func _formation() -> void:
	var game := Mission.new({}, Mission.IDLE, true, true)
	var orders := Orders.new(game, Camera.new())
	var base = game.factions.rival
	var hq: Dictionary = base.sites[0]
	var factory: Dictionary = base.sites[1]
	for kind in ["scout", "tank", "siege", "scout"]:
		if not _check(game.army.spawn(kind, game.buildings[0].pos, game.buildings, game.tank.pos, []),
				"Could not deploy " + kind):
			return
	orders.primary()
	orders.view.army = [-4, -3, -2]
	orders.view.tank_selected = true
	_check(not game.intel.visible(factory.pos) and orders._rival_site(factory.pos) == ""
			and game.attack([-2], true, factory.id) != "", "An unseen production site is not a valid target")
	orders.move(hq.pos)
	if not _check(game.factions.focus == "hq" and game.tank.moving, "A mixed squad can attack the public HQ through fog"):
		return
	var planner := Routes.new(game.player_obstacles(), Routes.TANK_RADIUS)
	var slots: Array[Vector2] = [game.destination]
	_check(planner.valid_path(game.tank.pos, game.tank_route())
			and Terrain.distance(game.destination, hq.pos) <= Combat.TANK_RANGE, "Vanguard must reach firing range")
	for id in orders.view.army:
		var unit := game.army.get_unit(id)
		_check(unit.moving and planner.valid_path(unit.pos, unit.path)
				and Terrain.distance(unit.destination, hq.pos) <= unit.range, "Route to firing range for " + unit.kind)
		for point in slots:
			_check(Terrain.distance(point, unit.destination) >= 92.0, "Overlapping firing positions")
		slots.append(unit.destination)
	var observer := game.army.get_unit(-5)
	_check(not observer.moving, "Unselected units hold position")
	observer.pos = base.launch
	game.intel.scout(game.tank.pos, game.army.units)
	var snapshot := game.army.snapshot()
	var vanguard := game.tank_route()
	_check(game.attack([-2, -999], true, factory.id) != "", "Reject a stale selection")
	observer.refitting = true
	_check(game.attack([-2, -5], true, factory.id) != "", "Cannot order a vehicle that is refitting")
	observer.refitting = false
	_check(game.army.snapshot() == snapshot and game.tank_route() == vanguard and game.factions.focus == "hq",
			"A rejected selection cannot redirect the rest of the squad")
	# Pin the last vehicle so the initial routes can succeed but the whole
	# formation cannot. No successful prefix may begin moving to the factory.
	var block: Dictionary = game.buildings[0].duplicate()
	block.pos = game.army.get_unit(-4).pos
	game.buildings.append(block)
	_check(game.attack(orders.view.army, true, factory.id) != "" and game.factions.focus == "hq"
			and game.army.snapshot() == snapshot and game.tank_route() == vanguard, "A failed order must be atomic")
	game.buildings.pop_back()
	_check(game.attack([-2, -2, -3], false, factory.id) == "" and game.factions.focus == factory.id
			and game.tank_route() == vanguard, "Retarget trained vehicles without redirecting Vanguard")
	for id in [-2, -3]:
		var unit := game.army.get_unit(id)
		_check(Terrain.distance(unit.destination, observer.pos) >= 92.0
				and Terrain.distance(unit.destination, game.destination) >= 92.0, "Reserve stationary and incoming allies")
	observer.pos = Terrain.TANK_START
	game.intel.scout(game.tank.pos, game.army.units)
	_check(game.intel.known(factory.pos) and not game.intel.visible(factory.pos)
			and orders._rival_site(factory.pos) == "" and game.attack([-2], false, factory.id) != "",
			"Exploration memory must not reveal a target behind fog")
