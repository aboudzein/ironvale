extends SceneTree

const Army = preload("res://game/army.gd")
const Terrain = preload("res://game/terrain.gd")
const Routes = preload("res://game/navigation.gd")
const SITE := Vector2(1920, 1280)
const WORKS := [{"pos": SITE, "radius": 94.0}]
const TICK := 1.0 / 60.0
var _passed := 0
var _failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	_factory()
	_formation()
	_detour()
	_combat()
	_refits()
	_saves()
	print("Ironvale army: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _factory() -> void:
	var army := Army.new()
	var events := []
	_check(not army.spawn("unknown", SITE, WORKS, Terrain.TANK_START, events), "Reject an unknown unit")
	_check(army.spawn("scout", SITE, WORKS, Terrain.TANK_START, events), "A clear factory completes a vehicle")
	var first := army.get_unit(-2)
	_check(first.kind == "scout" and army.get_unit(-1).is_empty(), "IDs are separate from Vanguard")
	_check(events == [{"type": "trained", "kind": "scout", "id": -2, "pos": first.pos, "site": SITE}], "Training event includes factory and vehicle")
	_check(army.obstructs(first.pos, 50) and not army.obstructs(SITE, 94), "Build footprints keep vehicles clear")
	var other := Army.new()
	_check(other.spawn("tank", SITE, WORKS, first.pos, []), "Try other doors when Vanguard is on the apron")
	_check(Terrain.distance(first.pos, other.units[0].pos) >= 80.0, "Keep clear of Vanguard")
	for i in 20:
		if not army.spawn("tank", SITE, WORKS, Terrain.TANK_START, events):
			break
	_check(army.units.size() >= 5 and army.units.size() < 20, "Units can eventually fill the factory apron")
	var count := army.units.size()
	_check(not army.spawn("siege", SITE, WORKS, Terrain.TANK_START, events), "Wait for a blocked exit")
	_check(count == army.units.size() and events.size() == count, "Blocked training emits no event or ID")
	var clear := true
	for i in count:
		var pos: Vector2 = army.units[i].pos
		if Terrain.blocked(pos, Routes.TANK_RADIUS) or Terrain.distance(SITE, pos) < 134:
			clear = false
		for j in i:
			if Terrain.distance(pos, army.units[j].pos) < 80:
				clear = false
	_check(clear, "Park on clear ground with room between vehicles")
	_check(army.order([-2], Vector2(1500, 1300), WORKS) == "", "Clear a factory exit")
	for i in 600:
		army.step(TICK, false, [], events)
	_check(army.spawn("siege", SITE, WORKS, Terrain.TANK_START, events), "The next order can roll out")
	var ids := army.units.map(func(unit): return unit.id)
	_check(army.order(ids, Vector2(2110, 1150), WORKS) == "", "A full factory apron can rally as a group")
	for i in 900:
		army.step(TICK, false, [], events)
	var arrived := true
	for i in army.units.size():
		var unit := army.units[i]
		if unit.moving or Terrain.blocked(unit.pos, Routes.TANK_RADIUS):
			arrived = false
		for j in i:
			if Terrain.distance(army.units[j].pos, unit.pos) < 99.0:
				arrived = false
	_check(arrived, "A group spreads around the obstacles at its destination")


func _formation() -> void:
	var army := Army.new()
	for kind in ["scout", "tank", "siege", "scout", "tank"]:
		army.spawn(kind, SITE, WORKS, Terrain.TANK_START, [])
	var point := Vector2(1470, 1290)
	_check(army.order([], point, WORKS) != "", "No implicit selection")
	_check(army.order([-2, -3, -4, -5, -3], point, WORKS) == "", "Repeated ids count once")
	_check(army.get_unit(-2).destination == point and not army.get_unit(-6).moving, "Lead unit uses target, unselected unit holds")
	var expected := army.snapshot()
	_check(army.order([-3], Vector2(-1, 0), WORKS) != "" and army.snapshot() == expected, "An invalid order preserves the old route")
	var clear := true
	for i in 900:
		army.step(TICK, false, [], [])
		for unit in army.units:
			if Terrain.blocked(unit.pos, Routes.TANK_RADIUS) or Terrain.distance(unit.pos, SITE) < 134.0:
				clear = false
	_check(clear, "All routes stay clear of terrain and buildings")
	for i in 4:
		var unit := army.units[i]
		_check(not unit.moving and unit.pos == expected[i].destination, "A formation slot was missed")
		for j in i:
			_check(Terrain.distance(unit.pos, army.units[j].pos) >= 99, "Avoid overlap on arrival")
	var occupied: Vector2 = army.units[0].pos
	_check(army.order([-6], occupied, WORKS) == "" and Terrain.distance(army.units[4].destination, occupied) >= 92, "Unselected units retain their ground")
	_check(army.units[0].speed > army.units[1].speed and army.units[1].speed > army.units[2].speed, "Scouts lead the column")
	_check(army.units[0].sight > army.units[2].sight and army.units[2].range > army.units[1].range, "Recon and siege have distinct roles")


func _detour() -> void:
	var army := Army.new()
	army.spawn("tank", SITE, WORKS, Terrain.TANK_START, [])
	var unit := army.units[0]
	var target := Vector2(1400, 1325)
	_check(army.order([-2], target, WORKS) == "", "Start cross-base move")
	var obstacle := Vector2(1620, 1350)
	var layout := WORKS + [{"pos": obstacle, "radius": 58.0}]
	var before: Vector2 = unit.pos
	army.reroute(layout)
	_check(before == unit.pos and unit.moving and unit.path.size() > 1, "A new tower causes a detour without teleporting")
	var clear := true
	for i in 600:
		army.step(TICK, false, [], [])
		if Terrain.distance(unit.pos, obstacle) < 98:
			clear = false
	_check(clear and unit.pos == target, "Replanned route clears the tower and arrives")
	army.order([-2], before, WORKS)
	army.reroute(WORKS + [{"pos": before, "radius": 50.0}])
	_check(not unit.moving and unit.destination == Army.IDLE and unit.path.is_empty(), "A blocked destination cancels movement")


func _combat() -> void:
	for kind in Army.TYPES:
		var army := Army.new()
		army.spawn(kind, SITE, WORKS, Terrain.TANK_START, [])
		var unit := army.units[0]
		var point: Vector2 = unit.pos + Vector2(unit.range - 5.0, 0)
		var enemies := [
			{"hp": 0, "pos": unit.pos},
			{"hp": 300, "pos": unit.pos - Vector2(unit.range + 50, 0)},
			{"hp": 300, "pos": point},
			{"hp": 300, "pos": point + Vector2(30, 0)},
		]
		var events := []
		army.step(TICK, false, enemies, events)
		_check(events.is_empty() and enemies[2].hp == 300, "Preparation is peaceful")
		army.step(TICK, true, enemies, events)
		_check(enemies[2].hp == 300 - unit.damage and enemies[1].hp == 300, "Fire on the first living contact in range")
		var collateral: int = 46 if kind == "siege" else 0
		_check(enemies[3].hp == 300 - collateral, "Splash is exclusive to siege")
		_check(events == [{"type": "shot", "site": -2, "kind": "tank", "from": unit.pos, "to": point}], "Shot identifies the firing turret")
		for i in roundi(unit.interval * 60) - 1:
			army.step(TICK, true, enemies, events)
		_check(events.size() == 1, "Respect reload time")
		army.step(TICK, true, enemies, events)
		_check(events.size() == 2, "Ready at the first tick after reload")


func _refits() -> void:
	for kind in Army.TYPES:
		var army := Army.new()
		army.spawn(kind, SITE, WORKS, Terrain.TANK_START, [])
		var unit := army.units[0]
		var start: Vector2 = unit.pos
		var events := []
		_check(unit.level == 1 and not unit.refitting and unit.refit_progress == 0, "New vehicles must begin at Mk 1")
		_check(army.order([-2], Vector2(1400, 1325), WORKS) == "", "A refit can stop a moving vehicle")
		for target in [2, 3]:
			var previous := Army.stats(kind, target - 1)
			var preview := Army.stats(kind, target)
			var enemies := [{"hp": 300, "pos": start + Vector2(previous.range + 1.0, 0)}]
			events.clear()
			army.begin_refit(unit, events)
			_check(events == [{"type": "refit", "id": -2, "kind": kind, "pos": start, "level": target}], "Start event must identify new equipment")
			_check(unit.refitting and not unit.moving and unit.path.is_empty() and unit.destination == Army.IDLE, "Stop immediately to refit")
			_check(army.order([-2], Vector2(1400, 1325), WORKS) != "", "Immobilize the unit until work completes")
			var ticks := 240 if target == 2 else 360
			for i in ticks - 1:
				army.step(TICK, true, [{"hp": 100, "pos": start}], events)
			_check(unit.pos == start and unit.refitting and unit.level == target - 1 and unit.damage == previous.damage and events.size() == 1, "Refitting units cannot move, fire or gain stats early")
			army.step(TICK, true, enemies, events)
			_check(not unit.refitting and unit.level == target and unit.refit_progress == 0.0, "Refit completes on its last tick")
			_check(events.size() == 2 and events.back() == {"type": "refitted", "id": -2, "kind": kind, "pos": start, "level": target}, "Refit finishes exactly once")
			_check(unit.damage == preview.damage and unit.range == preview.range and unit.range > previous.range and unit.damage > previous.damage, "Stats must match the preview")
			army.step(TICK, true, enemies, events)
			_check(enemies[0].hp == 300 - unit.damage and events.back().type == "shot", "Fire at the new range after the refit")
		_check(army.order([-2], Vector2(1400,1325), WORKS) == "", "Orders resume at Mk 3")
	_check(Army.stats("tank", 3).damage == 61 and Army.stats("tank", 3).range == 372.0, "Scale from the base, without compounding")
	_check(Army.stats("unknown", 1).is_empty() and Army.stats("scout", 4).is_empty(), "Invalid previews return no stats")


func _saves() -> void:
	var army := Army.new()
	army.spawn("scout", SITE, WORKS, Terrain.TANK_START, [])
	army.spawn("tank", SITE, WORKS, Terrain.TANK_START, [])
	army.order([-2], Vector2(1400, 1325), WORKS)
	army.step(TICK, true, [{"hp": 300, "pos": army.units[1].pos}], [])
	var data: Array = bytes_to_var(var_to_bytes(army.snapshot()))
	var saved := Army.new()
	_check(saved.restore(data, WORKS) and saved.snapshot() == data, "Save preserves kinds, coordinates, destinations and reloads")
	_check(saved.units[0].moving and not saved.units[1].moving, "Restore resumes a move")
	for patch in [{"kind": "invalid"}, {"pos": Vector2.INF}, {"pos": SITE}, {"cooldown": -1.0}, {"angle": NAN}, {"destination": Vector2(1e9, 1e9)}]:
		var invalid := data.duplicate(true)
		invalid[1].merge(patch, true)
		_check(not saved.restore(invalid, WORKS) and saved.snapshot() == data, "A bad record must reject the whole army")
	for patch in [{"level": 0}, {"level": 4}, {"level": 1.0}, {"refit_progress": "0.4"},
			{"refit_progress": -0.1}, {"refit_progress": NAN}, {"refit_progress": 1.0},
			{"level": 3, "refit_progress": 0.0}, {"destination": Vector2(1400, 1325), "refit_progress": 0.1}]:
		var invalid := data.duplicate(true)
		invalid[1].merge(patch, true)
		_check(not saved.restore(invalid, WORKS) and saved.snapshot() == data, "Invalid refits must not change the army")
	var legacy := data.duplicate(true)
	for unit: Dictionary in legacy:
		unit.erase("level")
	_check(saved.restore(legacy, WORKS) and saved.snapshot() == data, "Load a 0.4 army as Mk 1 without losing orders")
	_check(saved.spawn("siege", SITE, WORKS, Terrain.TANK_START, []) and saved.get_unit(-4).kind == "siege", "Resume the next production ID")
