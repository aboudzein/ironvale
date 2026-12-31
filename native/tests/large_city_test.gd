extends SceneTree
## Synthetic save and replay stress case, bypassing construction time. The
## actual save reader must still validate power, crew, paths and placement.
const Army = preload("res://game/army.gd")
const Catalog = preload("res://game/catalog.gd")
const City = preload("res://game/city.gd")
const Mission = preload("res://game/mission.gd")
const Terrain = preload("res://game/terrain.gd")
const Maps = preload("res://kernel/maps.gd")
const Store = preload("res://app/city_store.gd")
const HIGHLAND = preload("res://maps/highland-reach.json")
const VEHICLES := 1000
var passed := 0
var failed := 0


func _check(ok: bool, reason: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(reason)
	return ok


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(HIGHLAND.data))
	var game := Mission.new({}, Mission.IDLE, true)
	if _stage(game):
		_replay(game)
	print("Large city: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _stage(game: Mission) -> bool:
	# Leave the approaches clear. The western districts support the army
	# in the east and the last factory has a paid tank in progress.
	var sites := []
	for i in 16:
		sites.append("power")
	for i in 135:
		sites.append("district")
	for i in 3:
		sites.append("factory")
	var placed := 0
	for y in range(480, 7200, 220):
		for x in range(540, 5400, 284):
			if placed == sites.size():
				break
			var pos := Vector2(x, y)
			if Terrain.blocked(pos, 100) or Terrain.distance(game.tank.pos, pos) < 900:
				continue
			if Terrain.FRONTS.any(func(front): return Terrain.distance(front, pos) < 550):
				continue
			var kind: String = sites[placed]
			var building := Catalog.structure(game.catalog[kind], kind, pos)
			building.level = 3
			building.stats = game.stats(kind, 3)
			game.buildings.append(building)
			placed += 1
		if placed == sites.size():
			break
	for y in range(360, 7400, 92):
		for x in range(6150, 11200, 128):
			var pos := Vector2(x, y)
			if not Army._clear(pos, game.buildings) or Terrain.distance(game.tank.pos, pos) < 110:
				continue
			var i := game.army.units.size()
			game.army.units.append(Army._make(["scout", "tank", "siege"][i % 3], i, pos, 0.0, 1 + i % 3))
			if game.army.units.size() == VEHICLES:
				break
		if game.army.units.size() == VEHICLES:
			break
	if not _check(placed == sites.size() and game.army.units.size() == VEHICLES, "Incomplete city fixture"):
		return false
	if not _check(game._reroute(game.buildings), "City must leave every entrance connected"):
		return false
	game.intel.rebuild(game.buildings, game.outposts, game.tank.pos, game.army.units)
	game.wave = 12
	game._stage()
	game.credits = 50000
	if not _check(game.train(game.buildings.size() - 1, "tank").is_empty(), "Factory refused paid job"):
		return false
	if not _check(game.start_wave().is_empty(), "Wave did not start"):
		return false
	var order := game.command([-2, -3, -4, -5, -6, -7, -8, -9], Vector2(7200, 4800))
	if not _check(order.is_empty(), "Formation rejected " + order):
		return false
	game.update(0.2)
	return true


func _replay(game: Mission) -> void:
	var scratch := DirAccess.create_temp("ironvale_large_city")
	if not _check(scratch != null, "Missing test directory"):
		return
	var path := scratch.get_current_dir()
	var store := Store.new(path.path_join("battle.iv"))
	if not _check(store.save(game), "Failed large save " + store.message):
		return
	var resumed := store.resume({}, Maps.new("res://maps", path.path_join("maps")))
	if not _check(resumed != null, "Failed large load " + store.message):
		return
	var works: Vector2 = game.buildings.back().pos
	var progress := game.industry.progress(works)
	for i in 20:
		game.events.clear()
		resumed.events.clear()
		game.update(0.1)
		resumed.update(0.1)
		if not _check(game.events == resumed.events and game.intel.coverage == resumed.intel.coverage
				and City.capture(game) == City.capture(resumed), "Large city diverged at interval %d" % i):
			return
	_check(game.industry.progress(works) > progress, "A busy wave stalled the factory")
