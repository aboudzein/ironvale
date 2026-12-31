extends SceneTree
## Standalone rival simulation. Optional command-line arguments are map files.
const Rival = preload("res://game/factions/rival.gd")
const Catalog = preload("res://game/catalog.gd")
const Industry = preload("res://game/industry.gd")
const Routes = preload("res://game/navigation.gd")
const Deployment = preload("res://game/deployment.gd")
const Terrain = preload("res://game/terrain.gd")
const HIGHLAND = preload("res://maps/highland-reach.json")
var passed := 0
var failed := 0


func _initialize() -> void:
	_sites(Terrain.decode(Terrain.DEFAULT.data))
	_production()
	_interruptions()
	_repair_budget()
	_restore()
	_sites(Terrain.decode(HIGHLAND.data))
	for file in OS.get_cmdline_user_args():
		var data := Terrain.parse(FileAccess.get_file_as_string(file))
		if _check(not data.has("error"), "Invalid test map " + file):
			_sites(data)
	print("Rival: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _check(ok: bool, reason: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(reason)
	return ok


func _outpost() -> Array:
	var buildings := []
	for i in Catalog.STARTING.size():
		var kind: String = Catalog.STARTING[i]
		buildings.append(Catalog.structure(Catalog.CORE[kind], kind, Terrain.START[i]))
	return buildings


func _sites(map: Dictionary) -> void:
	Terrain.use_map(map)
	var homes := [_outpost()]
	for p: Vector2 in Terrain.current.starts:
		homes.append([Catalog.structure(Catalog.CORE.hq, "hq", p)])
	if map.id == Terrain.DEFAULT_ID:
		# A valid manual drop between the lakes where the coarse grid has
		# no reachable footprint for all three sites and the apron.
		var drop := Terrain.WORLD * Vector2(0.5, 0.4)
		_check(Deployment.problem(drop).is_empty(), "Manual deployment fixture must remain playable")
		homes.append([Catalog.structure(Catalog.CORE.hq, "hq", drop)])
		var lakeside := Terrain.FRONTS[0].move_toward(Terrain.WORLD / 2.0, 234)
		_check(Deployment.problem(lakeside, true) == "" and Deployment.problem(lakeside) != "",
				"A wave entrance should only exclude wave headquarters")
		homes.append([Catalog.structure(Catalog.CORE.hq, "hq", lakeside)])
	for buildings: Array in homes:
		var base := Rival.new()
		var player: Vector2 = buildings[0].pos
		var label := "%s at %s" % [map.id, player]
		if not _check(base.setup(buildings), "No playable base on " + label):
			continue
		_check(base.sites.size() == 3 and not Terrain.blocked(base.launch, Routes.TANK_RADIUS), "Blocked apron on " + label)
		for i in base.sites.size():
			var b := base.sites[i]
			_check(b.id == ["hq", "factory", "refinery"][i] and b.owner == "rival" and b.hp == b.max_hp,
					"Wrong owner or identity on " + label)
			_check(not Terrain.blocked(b.pos, b.radius) and Terrain.distance(b.pos, player) >= 900, "Bad site on " + label)
			_check(Terrain.distance(base.launch, b.pos) >= b.radius + Routes.TANK_RADIUS, "Apron inside base on " + label)
			for other in buildings + base.sites.slice(0, i):
				_check(Terrain.distance(b.pos, other.pos) >= b.radius + other.radius + 8, "Sites overlap on " + label)
		var column := Routes.new(buildings.slice(1) + base.sites, Routes.UNIT_RADIUS)
		var route := column.route(base.launch, player)
		_check(not route.is_empty() and column.valid_path(base.launch, route), "No way out of " + label)
		var escort := base.escort
		var armor := Routes.new(buildings + base.sites, Routes.TANK_RADIUS)
		_check(not armor.route(escort, base.launch).is_empty(), "Vanguard cannot reach " + label)
		var restored := Rival.new()
		_check(restored.setup(buildings.slice(0, 1)) and restored.sites == base.sites and restored.launch == base.launch,
				"Player layout changed rival geometry on " + label)
	var rival := Rival.new()
	if _check(rival.setup(_outpost()), "Missing outpost"):
		var home := _outpost()
		home.append(Catalog.structure(Catalog.CORE.power, "power", rival.launch))
		_check(not Rival.new().setup(home), "Overlapping a saved launch point must fail without relocating the rival")
		home.back().pos = rival.sites[1].pos
		_check(not Rival.new().setup(home), "Overlapping a saved factory must fail without relocating the rival")


func _run(base: Rival, ticks: int) -> void:
	for i in ticks:
		base.step()


func _production() -> void:
	var base := Rival.new()
	if not _check(base.setup(_outpost()), "No production site"):
		return
	var credits := base.credits
	var alloy := base.alloy
	base.step()
	_check(base.producing == "scout" and base.credits == credits - Industry.UNITS.scout.cost
			and base.alloy == alloy - Industry.UNITS.scout.alloy, "The first scout must be fully funded")
	var ticks := ceili(Industry.duration("scout", base.sites[1].level) * Industry.TICKS_PER_SECOND)
	_run(base, ticks - 2)
	_check(base.stock.is_empty() and is_equal_approx(base.progress(), float(ticks - 1) / ticks), "Premature dispatch")
	base.step()
	_check(base.stock == ["scout"] and base.produced == 1 and base.progress() == 0, "First hull failed to roll out")
	_run(base, Industry.CYCLE_TICKS - ticks - 1)
	var balance := base.credits
	var metal := base.alloy
	base.step()
	_check(base.credits == balance + Industry.credits_for(base.sites[2])
			and base.alloy == metal + Industry.alloy_for(base.sites[2]), "Wrong first refinery payout")
	_run(base, Industry.CYCLE_TICKS * 20)
	_check(base.produced == Rival.MAX_STOCK and base.stock.size() == Rival.MAX_STOCK
			and "siege" in base.stock and "tank" in base.stock and base.producing.is_empty(), "Peace must cap the garrison")
	_check(base.kind_for_id(0).is_empty(), "Invalid hull ID")
	for i in base.stock.size():
		_check(base.kind_for_id(i + 1) == base.stock[i], "Hull ID diverged from the build queue")
	_check(base.credits == Rival.CREDIT_LIMIT and base.alloy == Rival.ALLOY_LIMIT, "Bank grew without bound")
	base.stock.pop_front()
	_run(base, Industry.CYCLE_TICKS)
	_check(base.produced == Rival.MAX_STOCK + 1, "Launching a unit did not free factory capacity")


func _interruptions() -> void:
	var base := Rival.new()
	if not _check(base.setup(_outpost()), "No target for sabotage"):
		return
	base.damage("refinery", 10000)
	_run(base, 10 * Industry.CYCLE_TICKS)
	_check(base.sites[2].hp == 0 and base.stock == ["scout", "tank", "scout"]
			and base.credits == 180 and base.alloy == 6, "Without a refinery, only existing funds should pay for production")
	if not _check(base.setup(_outpost()), "Failed clean restart"):
		return
	_run(base, 300)
	var balance := base.credits
	var metal := base.alloy
	base.damage("factory", base.sites[1].hp)
	_check(base.stock == ["scout"] and base.producing.is_empty() and base.progress() == 0
			and base.credits == balance and base.alloy == metal, "Destroyed factory refunded work or scrapped a parked scout")
	_run(base, 2 * Industry.CYCLE_TICKS)
	_check(base.stock == ["scout"] and base.credits > balance and base.alloy > metal, "Factory loss should only halt production")
	base.damage("hq", 9999)
	var frozen := base.snapshot()
	_run(base, 2 * Industry.CYCLE_TICKS)
	_check(base.snapshot() == frozen, "Defeated base kept working")


func _repair_budget() -> void:
	var base := Rival.new()
	if not _check(base.setup(_outpost()), "No base for repair test"):
		return
	# Sustained chip damage used to consume each payout before the rival
	# could afford its first siege vehicle. Production must keep advancing.
	base.damage("hq", 500)
	for tick in 90 * Industry.TICKS_PER_SECOND:
		base.step()
		if tick % Industry.TICKS_PER_SECOND == 0:
			base.repair()
		if not base.stock.is_empty():
			base.stock.pop_front()
	_check(base.produced > 4, "Repairs starved the next order")
	_check(base.sites[0].hp > base.sites[0].max_hp - 500, "Repairs never drew on surplus stores")
	base.damage("factory", 1000)
	base.damage("hq", 200)
	var before := base.snapshot()
	base.repair()
	_check(before == base.snapshot(), "A ruined factory still repaired HQ")


func _restore() -> void:
	var live := Rival.new()
	var loaded := Rival.new()
	if not _check(live.setup(_outpost()) and loaded.setup(_outpost()), "Missing save fixture"):
		return
	_run(live, 357)
	live.damage("factory", 25)
	var point := live.snapshot()
	_check(loaded.restore(point) and loaded.snapshot() == point, "Paid job or damage was lost on load")
	point.hp.hq = 1
	point.stock.clear()
	_check(loaded.snapshot() == live.snapshot(), "Restored state still shares the save's containers")
	_run(live, 2100)
	_run(loaded, 2100)
	_check(live.snapshot() == loaded.snapshot(), "Restored economy diverged after a payout")
	loaded.damage("factory", 9999)
	var parked := loaded.snapshot()
	_check(live.restore(parked) and live.snapshot() == parked, "Inventory vanished with a destroyed factory")
	for field in parked:
		var missing := parked.duplicate(true)
		missing.erase(field)
		_check(not live.restore(missing) and live.snapshot() == parked, "Accepted missing " + field)
	for patch in [
		{"credits": -1}, {"alloy": Rival.ALLOY_LIMIT + 1}, {"cycle": Industry.CYCLE_TICKS},
		{"stock": ["tank", "spy"]}, {"stock": ["scout", "scout"]}, {"produced": 0},
		{"work": 1}, {"producing": "tank", "work": 6}, {"hp": {"hq": 1600, "factory": 0, "refinery": 651}},
	]:
		var invalid := parked.duplicate(true)
		invalid.merge(patch, true)
		_check(not live.restore(invalid) and live.snapshot() == parked, "Accepted invalid rival state " + str(patch))
