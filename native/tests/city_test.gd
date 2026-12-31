extends SceneTree
## Exercise the whole no-rush loop through public mission commands and a real save slot.
const Mission = preload("res://game/mission.gd")
const City = preload("res://game/city.gd")
const Store = preload("res://app/city_store.gd")
const Terrain = preload("res://game/terrain.gd")
const WORKS := Vector2(1550,1440)
const HOMES := Vector2(1910,1070)
var passed := 0
var failed := 0


func _check(ok: bool, reason: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(reason)


func _initialize() -> void:
	_crowded_city()
	var scratch := DirAccess.create_temp("ironvale_save")
	var store := Store.new(scratch.get_current_dir().path_join("city.iv"))
	var g := Mission.new({}, Mission.IDLE, true)
	_check(g.no_rush and g.enemies.is_empty() and g.credits == 850, "Unexpected city start")
	_check(not store.exists() and store.resume({}) == null, "Unexpected existing city")
	g.update(60)
	_check(g.phase == "prep" and g.wave == 1 and g.hp == 20 and g.enemies.is_empty(), "Enemies appeared during a peaceful minute")
	_check(g.credits == 1750 and g.industry.alloy == 30, "Wrong city yields")
	_check(g.build("factory",WORKS) == "" and g.build("district",HOMES) == "", "City placement failed")
	_check(g.income() == 180 and g.industry.capacity(g.buildings) == 10, "Housing has no benefits")
	var before := g.credits
	_check(g.train(5,"tank") != "" and g.credits == before and g.industry.alloy == 30, "Tier gate took resources")
	_check(g.train(5,"scout") == "" and g.credits == before-90, "Scout order not paid")
	_check(g.cancel_training(5) == "" and g.credits == before and g.industry.alloy == 30, "Order did not refund")
	_check(g.train(5,"scout") == "" and g.sell(5) != "", "Sold an active line")
	g.update(2)
	_check(g.upgrade(5) == "" and g.train(5,"tank") == "", "Upgrade or second order failed")
	_check(g.industry.progress(WORKS) > 0.39, "Factory upgrade restarted the line")
	g.update(3)
	_check(g.army.units.size() == 1 and g.industry.queue_for(WORKS) == ["tank"], "Broken production order")
	_check(g.upgrade(6) == "" and g.industry.capacity(g.buildings) == 14, "Housing upgrade")
	_check(g.command([-2], Vector2(2160,625)) == "", "Scout could not take an order")
	g.update(12)
	_check(g.intel.visible(g.army.units[0].pos) and g.intel.known(Vector2(2160,625)), "Army does not reveal terrain")
	_check(g.army.units.size() == 2 and g.train(5,"scout") == "", "Second vehicle or new order failed")
	_check(g.order(Terrain.CAMPS[4]) == "", "Vanguard cannot reach lookout")
	g.update(3.25)
	_check(store.save(g) and store.exists(), "City was not written")
	var saved := store.resume({})
	_check(saved != null, "Save did not load")
	if saved:
		_check(saved.no_rush and saved.credits == g.credits and saved.industry.alloy == g.industry.alloy, "Stockpiles changed after loading")
		_check(saved.industry.progress(WORKS) == g.industry.progress(WORKS) and saved.army.units.size() == 2, "Queue or army lost on load")
		_check(saved.refund(5) == g.refund(5) and saved.income() == g.income(), "Reconstructed city statistics changed")
		_check(saved.outposts == g.outposts and saved.intel.explored() == g.intel.explored(), "Scouting lost after load")
		saved.update(10)
		_check(saved.army.units.size() == 3, "Saved factory did not finish its order")
		_check(saved.start_wave() == "" and not saved.enemies.is_empty(), "Player could not start combat")
		_check(not store.save(saved) and store.resume({}) != null, "Combat replaced a manual city save")
		saved.update(120)
		_check(saved.phase == "prep" and saved.wave == 2 and saved.enemies.is_empty(), "No-rush intermission missing")
		_check(store.save(saved) and store.resume({}).wave == 2, "Overwriting a city did not preserve progress")
		saved.update(90)
		_check(saved.wave == 2 and saved.credits > g.credits, "Intermission did not keep producing")
	var bad := City.capture(g)
	bad.layout[1][0] = "absent.weapon"
	_check(City.restore(bad,{}) == null, "Restore accepted missing extension")
	bad = City.capture(g)
	bad.layout[1][1] = bad.layout[0][1]
	_check(City.restore(bad,{}) == null, "Overlapping city restored")
	var classic := Mission.new()
	_check(classic.train(0,"scout") != "" and not classic.catalog.has("district") and not store.save(classic), "Classic mode acquired city options")
	var custom := Mission.new({},Vector2(2200,1250),true)
	_check(custom.credits == 1800 and custom.industry.output(custom.buildings) == 0, "Custom deployment must start with headquarters only")
	_check(custom.build("refinery",Vector2(2410,1240)) == "" and custom.industry.output(custom.buildings) == 5, "Ore bonus failed")
	custom.update(10)
	_check(custom.credits == 1755 and custom.industry.alloy == 17, "Custom HQ income failed")
	print("City: %d passed, %d failed" % [passed,failed])
	quit(1 if failed else 0)


func _crowded_city() -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	var plan := [["factory", WORKS], ["district", HOMES], ["refinery", Vector2(2400,1240)],
		["power", Vector2(1760,1550)], ["factory", Vector2(2070,1510)]]
	for lot in plan:
		_check(g.build(lot[0], lot[1]) == "", "Could not build the industrial district")
		g.update(10)
	for site in [3,5,5,6,6,9,9]:
		g.update(20)
		_check(g.upgrade(site) == "", "Failed to upgrade an industrial site")
	for kind in ["tank","siege","scout","siege"]:
		for site in [5,9]:
			_check(g.train(site,kind) == "", "Could not reserve a vehicle on both lines")
		g.update(10)
	var ids := g.army.units.map(func(u): return u.id)
	_check(ids.size() >= 5 and g.command(ids,Vector2(1900,1130)) == "", "Vehicles emerged into enclosed ground and stranded the group")
	g.update(20)
	_check(g.army.units.size() == 8, "Paid orders did not resume when the factory exit cleared")
	_check(g.start_wave() == "", "Unable to start first city wave")
	g.update(120)
	var shots := g.events.filter(func(e): return e.type == "shot" and e.site < -1)
	_check(not shots.is_empty() and g.phase == "prep" and g.wave == 2, "The assembled army did not defend its city")
