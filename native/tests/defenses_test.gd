extends SceneTree
## Isolate shot timing with stationary targets, then exercise support and
## checkpoint behavior against a real column on Twin Lakes.
const Catalog = preload("res://game/catalog.gd")
const City = preload("res://game/city.gd")
const Combat = preload("res://game/combat.gd")
const Defenses = preload("res://game/defenses.gd")
const Mission = preload("res://game/mission.gd")
const FORWARD := Vector2(1010.25, 1240.5)
const STATION := Vector2(1500, 1300)
const ARRAY := Vector2(1910, 1100)
const ESCORT := {"pos": Vector2(3000, 2300), "moving": false}
var passed := 0
var failed := 0


func _check(ok: bool, reason: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(reason)


func _initialize() -> void:
	_catalog()
	_salvo()
	_rotary()
	_mortar()
	_coverage()
	_shields()
	for industrial in [false, true]:
		_checkpoint(industrial)
	print("Defenses: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _catalog() -> void:
	var extras := {"pack.barrage": {"sprite": "missile", "damage": 13}}
	for id in Defenses.STRUCTURES:
		extras[id] = {"sprite": "cannon", "damage": 999}
	for industrial in [false, true]:
		var catalog := Catalog.create(extras, industrial)
		_check(catalog["pack.barrage"].damage == 13 and catalog["pack.barrage"].sprite == "missile",
				"A namespaced extension lost its weapon")
		for id in ["gatling", "barrage", "mortar", "shield", "radar"]:
			_check(catalog[id] == Defenses.STRUCTURES[id], "Extension replaced " + id)
			var base := Catalog.stats(catalog[id], 1)
			var top := Catalog.stats(catalog[id], 3)
			_check(top.power > base.power and top.range > base.range, "Missing upgrade cost or range for " + id)
			if id in ["gatling", "barrage", "mortar"]:
				_check(top.damage > base.damage and top.minimum == base.minimum, "Wrong upgraded weapon stats for " + id)
		catalog.barrage.damage = 1
		_check(Catalog.create({}).barrage.damage != 1, "Catalog mutation spread between missions")


func _unit(id: int, kind: String, offset: int) -> Dictionary:
	return {"id": id, "kind": kind, "hp": 1000, "pos": FORWARD + Vector2(offset, 0), "distance": float(id)}


func _salvo() -> void:
	var gun := Catalog.structure(Defenses.STRUCTURES.barrage, "barrage", FORWARD)
	var combat := Combat.new()
	var events := []
	var units := [_unit(1, "scout", 130), _unit(2, "tank", 150), _unit(3, "siege", 230)]
	combat.step(Mission.TICK, ESCORT, [gun], units, events)
	_check(events.size() == 3 and combat._missiles.size() == 3, "Expected one three-rocket salvo")
	for i in events.size():
		_check(events[i].to == units[2].pos and is_equal_approx(events[i].flight,
				Combat.MISSILE_FLIGHT + i * Combat.SALVO_DELAY), "Salvo lost siege priority or spacing")
	combat.step(Combat.MISSILE_FLIGHT - 0.01, ESCORT, [gun], units, events)
	_check(units[2].hp == 1000, "Rocket applied damage before arrival")
	for n in range(1, 4):
		combat.step(0.02 if n == 1 else Combat.SALVO_DELAY, ESCORT, [gun], units, events)
		_check(units[2].hp == 1000 - n * gun.stats.damage and units[1].hp == 1000 - n * roundi(gun.stats.damage * 0.7)
				and units[0].hp == 1000, "Wrong direct damage or splash on rocket %d" % n)
	_check(events.size() == 3 and combat._missiles.is_empty() and gun.cooldown > 0, "Rack ignored reload")
	units[2].hp = 0
	combat.step(gun.cooldown, ESCORT, [gun], units, events)
	_check(events.size() == 6 and events.back().to == units[1].pos, "Reloaded rack did not prefer a live tank over a scout")


func _rotary() -> void:
	var gun := Catalog.structure(Defenses.STRUCTURES.gatling, "gatling", FORWARD)
	var combat := Combat.new()
	var events := []
	var units := [_unit(1, "tank", 100), _unit(2, "scout", 210)]
	gun.jammed = Defenses.JAM_TIME
	combat.step(Defenses.JAM_TIME, ESCORT, [gun], units, events)
	_check(events.is_empty() and gun.jammed == 0, "Gun fired while jammed or failed to recover")
	combat.step(Mission.TICK, ESCORT, [gun], units, events)
	_check(units[0].hp == 1000 and units[1].hp == 1000 - 2 * gun.stats.damage, "Lost scout priority or damage bonus")
	units[1].pos = FORWARD + Vector2(300, 0)
	combat.step(gun.stats.interval, ESCORT, [gun], units, events)
	_check(units[0].hp == 1000 - gun.stats.damage, "Out-of-range scout blocked ordinary damage against a tank")


func _mortar() -> void:
	var g := Mission.new()
	_check(g.build("mortar", FORWARD) == "", "Place a mortar overlooking the west approach")
	var gun: Dictionary = g.buildings.back()
	var combat := Combat.new()
	var events := []
	var units := [_unit(1, "tank", -219), _unit(2, "tank", -650), _unit(3, "scout", -790)]
	var contact: Vector2 = units[1].pos
	combat.step(Mission.TICK, ESCORT, [gun], units, events, g.detected)
	_check(g.detected(units[0].pos) and not g.detected(contact) and events.is_empty(), "Mortar ignored blind spot or fog")
	_check(g.build("radar", STATION) == "", "Place a radar station")
	_check(g.detected(contact) and not g.intel.visible(contact) and not g.intel.known(contact)
			and g.site_problem("cannon", contact).contains("Scout"), "Radar must spot targets without surveying a build site")
	combat.step(Mission.TICK, ESCORT, [gun], units, events, g.detected)
	_check(events.size() == 1 and events[0].to == contact, "Radar did not direct fire beyond local sight")
	_check(g.sell(6) == "" and not g.detected(contact), "Sold radar still detects contacts")
	combat.step(Combat.MORTAR_FLIGHT, ESCORT, [gun], units, events, g.detected)
	_check(units[0].hp == 1000 and units[1].hp == 1000 - gun.stats.damage
			and units[2].hp == 1000 - roundi(gun.stats.damage * 0.7), "In-flight shell lost its splash when sight was lost")
	units[0].pos = FORWARD - Vector2(gun.stats.minimum, 0)
	combat.step(gun.cooldown, ESCORT, [gun], units, events, g.detected)
	_check(events.size() == 2 and events.back().to == units[0].pos, "Minimum firing distance should be inclusive")


func _coverage() -> void:
	var g := Mission.new()
	g.credits = 5000
	var far := STATION + Vector2(2200, 0)
	_check(g.build("radar", STATION) == "" and not g.detected(far), "Base radar exceeded its range")
	_check(g.upgrade(5) == "" and g.detected(far) and not g.intel.known(far), "Radar upgrade failed to extend contact range")
	_check(g.build("shield", ARRAY) == "" and g.upgrade(6) == "", "Use remaining grid capacity")
	_check(g.upgrade(5) == "Insufficient power" and g.buildings[5].level == 2, "Radar upgrade bypassed the grid limit")

	var a := Catalog.structure(Defenses.STRUCTURES.shield, "shield", ARRAY)
	var b := Catalog.structure(Defenses.STRUCTURES.shield, "shield", ARRAY + Vector2(160, 0))
	var defenses := Defenses.new()
	defenses.index([a, b])
	var events := []
	var hq: Vector2 = g.buildings[0].pos
	_check(defenses.absorb(hq, 1, events) == 0 and a.charge + b.charge == 3 and events.size() == 1,
			"Overlapping arrays spent two charges on one hit")
	_check(defenses.absorb(far, 1, events) == 1 and events.size() == 1, "Shield intercepted a distant hit")
	a.jammed = Defenses.JAM_TIME
	b.jammed = Defenses.JAM_TIME
	_check(defenses.absorb(hq, 1, events) == 1 and events.size() == 1, "Jammed arrays consumed a charge")
	a.jammed = 0.0
	b.jammed = 0.0
	_check(defenses.absorb(hq, 4, events) == 1 and a.charge == 0 and b.charge == 0,
			"Shield overflow did not transfer to the next array")


func _shields() -> void:
	var g := Mission.new()
	g.credits = 5000
	_check(g.build("shield", ARRAY) == "" and g.upgrade(5) == "", "Place and upgrade a shield")
	var shield: Dictionary = g.buildings[5]
	var hq: Vector2 = g.buildings[0].pos
	var gun: Dictionary = g.buildings[1]
	_check(shield.charge == 3, "Preparation upgrade should fill the new capacity")
	var bad := City.capture(g)
	bad.defenses[ARRAY] = [0.0, 2]
	_check(City.restore(bad, {}) == null, "Accepted a depleted shield in preparation")
	g.start_wave()
	g.incoming(g.enemies[0], gun.pos, 0)
	_check(gun.jammed == 0 and shield.charge == 2, "Shield failed to prevent a jam")
	g.incoming(g.enemies[0], hq, 3)
	_check(shield.charge == 0 and g.hp == Mission.MAX_HP - 1, "Excess damage did not pass through a depleted shield")
	_check(g.upgrade(5) == "" and shield.charge == 0 and shield.stats.shield == 4, "Mid-wave upgrade gave free charges")
	g.incoming(g.enemies[0], gun.pos, 0)
	_check(gun.jammed == Defenses.JAM_TIME, "An empty shield stopped a jam")
	g.update(90.0)
	_check(g.wave == 2 and shield.charge == 4 and gun.jammed == 0, "Wave transition failed to restore defenses")
	g.start_wave()
	_check(g.sell(5) == "" and g.build("shield", ARRAY) == "" and g.buildings[5].charge == 0,
			"Selling and replacing an array in combat restored its charge")
	g.incoming(g.enemies[0], hq, 1)
	_check(g.hp == Mission.MAX_HP - 2, "A sold array still protected HQ")


func _checkpoint(industrial: bool) -> void:
	var g := Mission.new({}, Mission.IDLE, industrial)
	g.credits = 5000
	_check(g.upgrade(3) == "" and g.build("barrage", FORWARD) == "" and g.build("radar", STATION) == ""
			and g.build("shield", ARRAY) == "", "Prepare a combined defense")
	g.start_wave()
	# Save between fixed ticks so the checkpoint retains a nonzero time bank.
	g.update(0.153)
	g.incoming(g.enemies[0], g.buildings[0].pos, 1)
	g.incoming(g.enemies[0], STATION, 0)
	_check(g._combat._missiles.size() == 3 and g.buildings[5].cooldown > 0, "Expected rockets in flight")
	_check(g.sell(5) == "", "Sell a rack during flight")
	var contact := Vector2(320, 1240)
	_check(not g.detected(contact), "Jammed station still spots the west approach")
	var raw: Dictionary = bytes_to_var(var_to_bytes(City.capture(g)))
	var saved := City.restore(raw, {})
	_check(saved != null and City.capture(saved) == raw, "Mid-wave save changed charges, timers or rockets after sale")
	if saved == null:
		return
	_check(saved.buildings[6].charge == 1 and saved.buildings[5].jammed > 0 and not saved.detected(contact),
			"Loaded defenses forgot their active state")
	g.events.clear()
	for dt in [0.21, 0.12, 0.12, 1.65]:
		g.update(dt)
		saved.update(dt)
		_check(City.capture(saved) == City.capture(g) and saved.events == g.events, "Defense replay diverged after %s seconds" % dt)
	_check(saved._combat._missiles.is_empty() and saved.kills > 0 and saved.detected(contact), "Salvo or radar recovery lost after load")
	for patch in [{ARRAY: [0.0, -1]}, {ARRAY: [0.0, 3]}, {ARRAY: [NAN, 1]}, {STATION: [2.1, 0]},
			{STATION: [0.5, 1]}, {FORWARD: [1.0, 0]}, {g.buildings[3].pos: [1.0, 0]}]:
		var bad := raw.duplicate(true)
		bad.defenses.merge(patch, true)
		_check(City.restore(bad, {}) == null, "Accepted invalid defense state %s" % patch)
	var missing := raw.duplicate(true)
	missing.defenses.erase(ARRAY)
	_check(City.restore(missing, {}) == null, "Missing array state granted free charges")
	for patch in [{"kind": "radar"}, {"kind": "mortar"}, {"damage": 1}, {"flight": Combat.MORTAR_FLIGHT}]:
		var bad := raw.duplicate(true)
		bad.battle.missiles[0].merge(patch, true)
		_check(City.restore(bad, {}) == null, "Accepted invalid rocket %s" % patch)
