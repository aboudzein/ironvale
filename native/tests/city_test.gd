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
	_campaign()
	var scratch := DirAccess.create_temp("ironvale_save")
	var store := Store.new(scratch.get_current_dir().path_join("city.iv"))
	_field_refits(Store.new(scratch.get_current_dir().path_join("refit.iv")))
	var g := Mission.new({}, Mission.IDLE, true)
	var legacy := City.capture(g)
	legacy.erase("map_id")
	legacy.erase("map_digest")
	_check(City.restore(legacy, {}) != null, "Pre-map Twin Lakes city no longer loads")
	legacy.map_id = "twin-lakes"
	_check(City.restore(legacy, {}) == null, "Partial map identity accepted")
	_check(g.no_rush and g.enemies.is_empty() and g.credits == 850, "Unexpected city start")
	_check(not store.exists() and store.resume({}) == null, "Unexpected existing city")
	g.update(60)
	_check(g.phase == "prep" and g.wave == 1 and g.hp == 20 and g.enemies.is_empty(), "Enemies appeared during a peaceful minute")
	_check(g.credits == 1750 + g.hauling.totals.credits and g.industry.alloy == 30 + g.hauling.totals.alloy, "Wrong city yields")
	_check(g.build("factory",WORKS) == "" and g.build("district",HOMES) == "", "City placement failed")
	_check(g.income() == 180 and g.industry.capacity(g.buildings) == 10, "Housing has no benefits")
	var before := g.credits
	_check(g.train(5,"tank") != "" and g.credits == before and g.industry.alloy == 30 + g.hauling.totals.alloy, "Tier gate took resources")
	_check(g.train(5,"scout") == "" and g.credits == before-90, "Scout order not paid")
	_check(g.cancel_training(5) == "" and g.credits == before and g.industry.alloy == 30 + g.hauling.totals.alloy, "Order did not refund")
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
		_check(store.save(saved) and store.resume({}).phase == "combat", "Combat save did not restore the active wave")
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
	_check(classic.train(0,"scout") != "" and not classic.catalog.has("district") and store.save(classic) and not store.resume({}).no_rush, "Classic save changed the game mode")
	var custom := Mission.new({},Vector2(2200,1250),true)
	_check(custom.credits == 1800 and custom.industry.output(custom.buildings) == 0, "Custom deployment must start with headquarters only")
	_check(custom.build("refinery",Vector2(2410,1240)) == "" and custom.industry.output(custom.buildings) == 3, "Ore paid without a truck")
	custom.update(10)
	_check(custom.credits == 1755 and custom.industry.alloy == 17, "Custom HQ income failed")
	print("City: %d passed, %d failed" % [passed,failed])
	quit(1 if failed else 0)


func _field_refits(store: Store) -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	g.update(60)
	_check(g.build("factory", WORKS) == "" and g.upgrade(5) == "", "Build a tank factory for field refits")
	_check(g.train(5, "tank") == "" and g.train(5, "scout") == "", "Prepare two vehicles")
	g.update(12)
	_check(g.army.units.size() == 2, "Expected two units on the ground")
	for id in [-1, 0, -4]:
		_check(g.refit(id) != "" and g.refit_cost(id).credits == 0, "Invalid refit or Vanguard refit")
	_check(Mission.new().refit_problem(-2) != "", "Classic defense has no field refits")
	_check(g.refit_cost(-2) == {"credits": 90, "alloy": 3, "seconds": 4}, "Incorrect Mk 2 tank price")
	_check(g.refit_cost(-3) == {"credits": 45, "alloy": 2, "seconds": 4}, "Round up fractional alloy costs")
	var bank := g.credits
	var metal := g.industry.alloy
	var crew := g.industry.used(g.army)
	var before := g.army.snapshot()
	g.credits = 89
	_check(g.refit(-2) != "" and g.credits == 89 and g.industry.alloy == metal, "Refits cannot overspend credits")
	g.credits = bank
	g.industry.alloy = 2
	_check(g.refit(-2) != "" and g.credits == bank and g.industry.alloy == 2 and g.army.snapshot() == before, "Insufficient alloy changed resources or units")
	g.industry.alloy = metal
	g.events.clear()
	_check(g.refit(-2) == "" and g.refit(-2) != "" and g.events.size() == 1, "Start only one refit per vehicle")
	_check(g.credits == bank - 90 and g.industry.alloy == metal - 3 and g.industry.used(g.army) == crew, "Only charge once and reuse the existing crew")
	var freight: Dictionary = g.hauling.totals.duplicate()
	_check(store.save(g), "Save on the first tick before any work")
	g = store.resume({})
	_check(g != null and g.army.get_unit(-2).refitting and g.refit(-2) != "", "Reloading on the first tick must preserve a paid refit")
	g.update(1)
	_check(is_equal_approx(g.army.get_unit(-2).refit_progress, 0.25), "The refit must follow simulation time")
	_check(g.command([-3, -2], Vector2(1920,1100)) != "" and not g.army.get_unit(-3).moving, "A blocked formation should not move partially")
	_check(g.command([-3], Vector2(1920,1100)) == "", "Unrelated vehicles can still move")
	_check(store.save(g), "Save an active refit")
	g = store.resume({})
	g.update(3)
	_check(g.army.get_unit(-2).level == 2 and g.army.get_unit(-3).level == 1 and g.credits == bank - 90 + g.hauling.totals.credits - freight.credits and g.industry.alloy == metal - 3 + g.hauling.totals.alloy - freight.alloy, "Resume only the paid job and finish at the original deadline")
	_check(g.refit_cost(-2) == {"credits": 180, "alloy": 6, "seconds": 6} and g.refit(-2) == "", "Buy a Mk 3 refit")
	g.update(6)
	_check(store.save(g), "Save a completed refit")
	g = store.resume({})
	var vehicle := g.army.get_unit(-2)
	_check(vehicle.level == 3 and vehicle.damage == 61 and vehicle.range == 372.0 and not vehicle.refitting, "Reconstruct final equipment from the tier")
	bank = g.credits
	metal = g.industry.alloy
	_check(g.refit_cost(-2).seconds == 0 and g.refit(-2) != "" and g.credits == bank and g.industry.alloy == metal, "A max-tier unit must not spend more")
	g.phase = "won"
	_check(g.refit(-3) != "", "The mission has ended")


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


# Earn every purchase through actual cycles, with no injected funds.
func _campaign() -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	var layout := [
		["factory", WORKS], ["district", HOMES], ["refinery", Vector2(2400,1240)],
		["power", Vector2(1760,1550)], ["missile", Vector2(1750,1170)],
		["tesla", Vector2(2140,1270)], ["cannon", Vector2(1950,1420)],
	]
	for lot in layout:
		_earn(g, g.catalog[lot[0]].cost)
		_check(g.build(lot[0],lot[1]) == "", "Cannot afford planned building %s" % lot[0])
		g.update(10)
	for i in [3,8,5,5,6,6,0,0,1,2,1,2,9,10,11,9,10,11]:
		_earn(g,g.upgrade_cost(i))
		_check(g.upgrade(i) == "", "Upgrade failed in city campaign")
	for kind in ["scout","tank","siege","siege"]:
		g.update(12)
		_check(g.train(5,kind) == "", "Vehicle Works could not fill the order")
	g.update(12)
	var ids := g.army.units.map(func(unit): return unit.id)
	for unit in g.army.units:
		_check(Terrain.distance(unit.pos, Terrain.SUPPLIES[0]) >= 78.0, "A factory parked a vehicle on an unclaimed supply crate")
	_check(ids.size() == 4 and g.command(ids, Vector2(1920,1100)) == "", "Mixed group never assembled")
	g.update(20)
	var saved := City.capture(g)
	g = City.restore(saved,{})
	if not g:
		_check(false, "City was not playable after restoration")
		return
	for wave in 12:
		_check(g.phase == "prep" and g.start_wave() == "", "No Rush wave did not wait for commander")
		g.events.clear()
		for batch in 120:
			g.update(1)
			if g.phase != "combat":
				break
		if g.phase != "prep":
			break
	_check(g.phase == "won" and g.hp > 0, "No Rush build order lost the valley")
	var batched := Mission.new({}, Mission.IDLE, true)
	var fine := Mission.new({}, Mission.IDLE, true)
	batched.start_wave()
	fine.start_wave()
	batched.update(40.0)
	for i in 160:
		fine.update(0.25)
	_check(batched.credits == fine.credits and batched.industry.snapshot() == fine.industry.snapshot(), "Wave clear lost production time at different frame rates")


func _earn(g: Mission, price: int) -> void:
	for cycle in 20:
		if g.credits >= price:
			return
		g.update(10)
