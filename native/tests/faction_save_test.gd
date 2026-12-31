extends SceneTree
## Skirmish saves retain two economies and a continuous battle, even when no
## vehicles are deployed. Use real slots and the same binary codec as players.
const Store = preload("res://app/city_store.gd")
const Maps = preload("res://kernel/maps.gd")
const Mission = preload("res://game/mission.gd")
const City = preload("res://game/city.gd")
const Terrain = preload("res://game/terrain.gd")
const EXTRAS := {"test.launcher": {"sprite": "missile", "damage": 5, "range": 5000, "interval": 1.5}}
var passed := 0
var failed := 0


func _check(ok: bool, reason: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(reason)


func _initialize() -> void:
	var scratch := DirAccess.create_temp("ironvale_skirmish")
	var folder := scratch.get_current_dir()
	var maps := Maps.new("res://maps", folder.path_join("maps"))
	var store := Store.new(folder.path_join("city.iv"))
	_peace(store, maps)
	_battle(store, maps)
	_column(store, maps)
	_maps(store, maps)
	_legacy(store, maps)
	print("Faction saves: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _copy(g: Mission, store: Store, maps: Maps) -> Mission:
	_check(store.save(g), "Failed to save the skirmish")
	var entry := store.list_slots()[0]
	_check(entry.valid and entry.mode == "Skirmish" and entry.phase == g.phase, "Incorrect skirmish slot summary")
	var copy := store.resume(EXTRAS, maps)
	_check(copy != null and copy.factions != null, "Failed to resume a skirmish")
	if copy:
		_check(City.capture(copy) == City.capture(g), "The checkpoint changed on load")
		_check(copy.enemies == g.enemies and copy.remaining == g.remaining, "Vehicle ownership, stats or orders changed on load")
		_check(copy.factions.rival.sites == g.factions.rival.sites, "The rival base moved or changed health")
		_check(copy.intel.coverage == g.intel.coverage, "Loading changed visibility or revealed unexplored ground")
	return copy


func _replay(g: Mission, copy: Mission, steps: Array) -> void:
	if not copy:
		return
	g.events.clear()
	for dt in steps:
		g.update(dt)
		copy.update(dt)
		var live := City.capture(g)
		var saved := City.capture(copy)
		# A tick boundary is rounded to zero when writing the checkpoint.
		if live.has("battle") and saved.has("battle") and absf(live.battle.bank - saved.battle.bank) <= 1e-10:
			saved.battle.bank = live.battle.bank
		_check(live == saved and copy.events == g.events, "Simulation diverged after %s seconds" % dt)


func _peace(store: Store, maps: Maps) -> void:
	var rejected := Mission.new({}, Vector2.INF, true, true)
	_check(not store.save(rejected), "A failed deployment must not be saved as a wave mission")
	var g := Mission.new({}, Mission.IDLE, true, true)
	_check(g.deployment_error.is_empty(), "Could not set up the skirmish")
	_check(g.build("factory", Vector2(1550, 1440)) == "" and g.train(5, "scout") == "", "Start friendly production")
	g.update(3.051)
	_check(g.factions.rival.progress() > 0 and g.enemies.is_empty(), "Expected a paid order behind the ceasefire")
	_replay(g, _copy(g, store, maps), [0.323, 3.0, 9.0])
	_check(not g.factions.rival.stock.is_empty() and not g.army.units.is_empty(), "Both factories should complete their orders")
	_copy(g, store, maps)
	_check(g.order(g.factions.rival.launch) == "", "Order Vanguard across the map")
	_check(g.command([-2], Terrain.CAMPS[4]) == "", "Move the scout independently")
	g.update(0.205)
	_replay(g, _copy(g, store, maps), [0.05, 0.351])
	var raw := City.capture(g)
	_check(not raw.battle.has("deployed") and not raw.battle.has("spawn_delay"), "Skirmish still depends on a wave")
	for key in ["mode", "factions", "battle", "phase", "no_rush", "map_id", "samples"]:
		var bad := raw.duplicate(true)
		bad.erase(key)
		_check(City.restore(bad, {}) == null, "Accepted missing " + key)
	for patch in [{"mode": "unknown"}, {"mode": []}, {"wave": 2}, {"no_rush": false}, {"phase": "combat"},
			{"factions": []}, {"hp": 1}, {"kills": 1}, {"vanguard": g.factions.rival.sites[0].pos}]:
		var bad := raw.duplicate(true)
		bad.merge(patch, true)
		_check(City.restore(bad, {}) == null, "Accepted invalid ceasefire data %s" % patch)
	for key in ["service_ticks", "strike_ticks", "launch_ticks"]:
		var bad := raw.duplicate(true)
		bad.factions[key] = 1
		_check(City.restore(bad, {}) == null, "Accepted a pre-war " + key + " clock")
	for sample in [g.factions.rival.launch, Vector2.INF]:
		var bad := raw.duplicate(true)
		bad.samples[1] = sample
		_check(City.restore(bad, {}) == null, "Accepted a forged scout observation")
	var damaged := raw.duplicate(true)
	damaged.factions.rival.hp.factory -= 1
	_check(City.restore(damaged, {}) == null, "Accepted pre-war damage")
	var overlap := raw.duplicate(true)
	overlap.layout[1][1] = g.factions.rival.sites[0].pos
	_check(City.restore(overlap, {}) == null, "A saved building displaced the rival base")


func _battle(store: Store, maps: Maps) -> void:
	var g := Mission.new(EXTRAS, Mission.IDLE, true, true)
	_check(g.build("test.launcher", Vector2(1010.25, 1240.5)) == "", "Build the test missile battery")
	_check(g.declare_war() == "" and g.enemies.is_empty(), "Expected a quiet front before the first vehicle")
	_replay(g, _copy(g, store, maps), [0.1, 1.703])
	for tick in 600:
		if not g._combat._missiles.is_empty():
			break
		g.update(Mission.TICK)
	_check(not g.enemies.is_empty() and not g._combat._missiles.is_empty(), "No live attacker and missile")
	if g.enemies.is_empty() or g._combat._missiles.is_empty():
		return
	_check(g.strike(g.buildings[0].pos) == "", "Use a strike without destroying the test target")
	g.factions.rival.damage("refinery", 100)
	g.factions.rival.damage("factory", 10000)
	_reject_bad_combat(g)
	_replay(g, _copy(g, store, maps), [0.11, 0.26, 2.0, 16.0])
	_check(g.phase == "combat" and g.enemies.is_empty(), "War should continue after the last attacker")
	_copy(g, store, maps)


func _column(store: Store, maps: Maps) -> void:
	var g := Mission.new({}, Mission.IDLE, true, true)
	g.update(45.0)
	_check(g.declare_war() == "" and g.attack([], true, "hq") == "", "Dispatch Vanguard from a mature city")
	g.update(3.1)
	_check(g.enemies.size() >= 2 and g.factions.focus == "hq", "Expected a sustained attack with a standing order")
	if g.enemies.size() < 2:
		return
	var duplicate := City.capture(g)
	duplicate.battle.enemies[1] = duplicate.battle.enemies[0].duplicate(true)
	_check(City.restore(duplicate, {}) == null, "Accepted a second copy of the same hostile")
	_replay(g, _copy(g, store, maps), [0.07, 2.5, 4.0, 10.0])


func _reject_bad_combat(g: Mission) -> void:
	var raw := City.capture(g)
	for patch in [{"bank": NAN}, {"next_id": 1}, {"next_id": 99}, {"strike_ready": true}, {"cooldowns": []}]:
		var bad := raw.duplicate(true)
		bad.battle.merge(patch, true)
		_check(City.restore(bad, EXTRAS) == null, "Accepted invalid battle %s" % patch)
	for patch in [{"id": 0}, {"id": raw.battle.next_id}, {"owner": "player"}, {"kind": "unknown"},
			{"kind": 1}, {"kind": "tank"}, {"hp": 99999}, {"pos": g.factions.rival.sites[1].pos}, {"path": []}, {"order": null}]:
		var bad := raw.duplicate(true)
		bad.battle.enemies[0].merge(patch, true)
		_check(City.restore(bad, EXTRAS) == null, "Accepted invalid hostile vehicle %s" % patch)
	for patch in [{"target": raw.battle.next_id}, {"flight": -1.0}, {"damage": 999}]:
		var bad := raw.duplicate(true)
		bad.battle.missiles[0].merge(patch, true)
		_check(City.restore(bad, EXTRAS) == null, "Accepted invalid projectile %s" % patch)
	for patch in [{"produced": 0}, {"credits": -1}, {"work": 1}, {"stock": ["unknown"]}]:
		var bad := raw.duplicate(true)
		bad.factions.rival.merge(patch, true)
		_check(City.restore(bad, EXTRAS) == null, "Accepted inconsistent production %s" % patch)
	var destroyed := raw.duplicate(true)
	destroyed.factions.rival.hp.hq = 0
	_check(City.restore(destroyed, EXTRAS) == null, "Accepted a destroyed rival HQ")
	raw.battle.enemies[0].merge({"damage": 10000, "speed": 99999, "bounty": 500})
	var saved := City.restore(raw, EXTRAS)
	_check(saved != null and saved.enemies == g.enemies, "Vehicle stats came from the save")
	raw.battle.enemies[0].path.clear()
	_check(saved != null and saved.enemies == g.enemies, "Saved path aliases the restored vehicle")


func _maps(store: Store, maps: Maps) -> void:
	var custom := Mission.new({}, Vector2(2200, 1250), true, true)
	_check(custom.deployment_error.is_empty(), "Custom deployment failed")
	_copy(custom, store, maps)
	var twin := Terrain.current
	maps.discover()
	Terrain.use_map(maps.find("highland-reach"))
	var highland := Mission.new({}, Terrain.current.starts[0], true, true)
	_check(highland.deployment_error.is_empty(), "Highland deployment failed")
	_check(store.save(highland), "Could not save a second map")
	Terrain.use_map(twin)
	var loaded := store.resume({}, maps)
	_check(loaded != null and Terrain.current.id == "highland-reach" and City.capture(loaded) == City.capture(highland), "Loading lost the skirmish map")
	Terrain.use_map(twin)


func _legacy(store: Store, maps: Maps) -> void:
	for industrial in [false, true]:
		var g := Mission.new({}, Mission.IDLE, industrial)
		_check(g.start_wave() == "" and store.save(g), "Could not write a wave save")
		var mode := "No Rush" if industrial else "Classic"
		_check(store.list_slots()[0].mode == mode, "Wave mode mislabeled as Skirmish")
		var copy := store.resume({}, maps)
		_check(copy != null and copy.factions == null and City.capture(copy) == City.capture(g), "Legacy wave changed")
