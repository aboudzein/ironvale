extends SceneTree

const Industry = preload("res://game/industry.gd")
const Catalog = preload("res://game/catalog.gd")
const Terrain = preload("res://game/terrain.gd")
const WORKS := Vector2(1750, 1170)
const SECOND := Vector2(2140, 1270)
const TICK := 1.0 / 60.0

class TestArmy:
	var units: Array[Dictionary] = []
	var exit_closed := false
	var attempts := 0

	func spawn(kind: String, pos: Vector2, _buildings: Array, _tank: Vector2, events: Array) -> bool:
		attempts += 1
		if exit_closed:
			return false
		units.append({"kind": kind, "site": pos})
		events.append({"type": "trained", "kind": kind, "site": pos})
		return true

var _catalog := Catalog.create({}, true)
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_rates()
	_orders()
	_production()
	_blocked_exit()
	_save()
	_check(_batches(1) == _batches(8) and _batches(8) == _batches(60), "Time slicing changed the economy")
	print("Industry: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _building(kind: String, pos: Vector2, level := 1) -> Dictionary:
	var b := Catalog.structure(_catalog[kind], kind, pos)
	b.level = level
	b.stats = Catalog.stats(_catalog[kind], level)
	return b


func _city() -> Array:
	return [_building("hq", Terrain.START[0]), _building("factory", WORKS),
		_building("district", Terrain.START[1]), _building("refinery", Terrain.START[4])]


func _rates() -> void:
	var city := _city()
	var industry := Industry.new()
	var army := TestArmy.new()
	var events := []
	_check(industry.capacity(city) == 10, "Housing and HQ should both supply crew")
	_check(industry.income(city) == 180 and industry.output(city) == 3, "Base factory town rates")
	_check(industry.step(10 - TICK, city, army, Vector2.ZERO, events) == 0, "Income arrived early")
	_check(industry.cycle_progress() > 0.99 and industry.alloy == 12 and events.is_empty(), "Partial income cycle")
	_check(industry.step(TICK, city, army, Vector2.ZERO, events) == 180, "10 second payout missing")
	_check(industry.cycle_progress() == 0 and industry.alloy == 15, "First alloy shipment")
	_check(events == [{"type": "income", "amount": 180, "alloy": 3}], "Income event amounts")
	city[0] = _building("hq", Terrain.START[0], 2)
	city[2] = _building("district", Terrain.START[1], 3)
	city[3] = _building("refinery", Vector2(2400, 1240), 3)
	_check(industry.capacity(city) == 21 and city[2].stats.power == 15, "Housing upgrade")
	_check(industry.income(city) == 400 and industry.output(city) == 8, "Only trucks can earn extra ore income")
	_check(industry.step(20, city, army, Vector2.ZERO, events) == 800 and industry.alloy == 31, "Two cycles")
	for dt in [0, -1, INF, NAN]:
		_check(industry.step(dt, city, army, Vector2.ZERO, events) == 0 and events.size() == 3, "Invalid dt")


func _orders() -> void:
	var city := _city()
	var army := TestArmy.new()
	var industry := Industry.new()
	for item in [[-1, "scout", 90], [8, "scout", 90], [0, "scout", 90], [1, "ghost", 90],
		[1, "scout", 89], [1, "tank", 180], [1, "siege", 320]]:
		_check(industry.enqueue(item[0], item[1], item[2], city, army) != "", "Accepted invalid job %s" % [item])
	_check(industry.alloy == 12 and industry.used(army) == 0, "Invalid orders spent alloy or crew")
	industry.alloy = 2
	_check(industry.enqueue(1, "scout", 90, city, army) != "", "Ordered without alloy")
	industry.alloy = 30
	for i in Industry.MAX_QUEUE:
		_check(industry.enqueue(1, "scout", 90, city, army) == "", "Valid scout order")
	_check(industry.enqueue(1, "scout", 90, city, army) != "", "Queue limit")
	_check(industry.queue_for(WORKS).size() == 5 and industry.used(army) == 5, "Crew reservations")
	_check(industry.can_sell(2, city, army) != "", "Sold housing for reserved crews")
	_check(industry.can_sell(1, city, army) != "", "Sold an active works")
	_check(industry.cancel(WORKS) == 90 and industry.alloy == 18 and industry.used(army) == 4, "Scout refund")
	_check(industry.can_sell(2, city, army) == "", "Enough housing after cancellation")
	city.remove_at(2)
	_check(industry.enqueue(1, "scout", 90, city, army) != "", "Crew overbooked")
	for i in 4:
		industry.cancel(WORKS)
	_check(industry.cancel(WORKS) == 0 and industry.alloy == 30, "Duplicate refund")
	_check(industry.can_sell(1, city, army) == "" and industry.progress(WORKS) == 0, "Stale production line")


func _production() -> void:
	var city := _city()
	var army := TestArmy.new()
	var industry := Industry.new()
	var events := []
	industry.alloy = 50
	industry.enqueue(1, "scout", 90, city, army)
	industry.step(2.5, city, army, Vector2.ZERO, events)
	_check(industry.progress(WORKS) == 0.5 and industry.seconds_left(city[1]) == 2.5, "Half-built scout")
	city[1] = _building("factory", WORKS, 2)
	_check(industry.progress(WORKS) == 0.5 and industry.seconds_left(city[1]) == 2, "Upgrade erased work")
	_check(industry.enqueue(1, "tank", 180, city, army) == "", "Tank unlock")
	_check(industry.enqueue(1, "siege", 320, city, army) != "", "Siege unlocked early")
	_check(industry.cancel(WORKS) == 180 and industry.progress(WORKS) == 0.5, "Cancel reordered queue")
	industry.enqueue(1, "tank", 180, city, army)
	industry.step(2, city, army, Vector2.ZERO, events)
	_check(army.units == [{"kind": "scout", "site": WORKS}] and industry.queue_for(WORKS) == ["tank"], "FIFO")
	_check(industry.used(army) == 3, "Crew counted twice on deployment")
	industry.step(7.2, city, army, Vector2.ZERO, events)
	_check(army.units.size() == 2 and army.units[1].kind == "tank", "Upgraded factory speed")
	_check(industry.queue_for(WORKS).is_empty() and industry.seconds_left(city[1]) == 0, "Idle factory")


func _blocked_exit() -> void:
	var city := _city()
	var army := TestArmy.new()
	var industry := Industry.new()
	var events := []
	army.exit_closed = true
	industry.enqueue(1, "scout", 90, city, army)
	industry.step(5.5, city, army, Vector2.ZERO, events)
	_check(industry.blocked(WORKS) and industry.progress(WORKS) == 1.0, "Blocked exit lost work")
	_check(army.attempts == 3 and events.size() == 1 and events[0].type == "blocked", "Blocked retry spam")
	var copy := Industry.new()
	_check(copy.restore(industry.snapshot(), city, army) and copy.blocked(WORKS), "Lost blocked order on load")
	army.exit_closed = false
	copy.step(0.25, city, army, Vector2.ZERO, events)
	_check(army.units.size() == 1 and copy.alloy == 9 and not copy.blocked(WORKS), "Blocked delivery duplicated")
	_check(industry.cancel(WORKS) == 90 and not industry.blocked(WORKS), "Cancel blocked job")


func _save() -> void:
	var city := _city()
	city[1] = _building("factory", WORKS, 3)
	var army := TestArmy.new()
	var industry := Industry.new()
	industry.alloy = 30
	industry.enqueue(1, "siege", 320, city, army)
	industry.enqueue(1, "tank", 180, city, army)
	industry.step(2.5 + TICK / 2, city, army, Vector2.ZERO, [])
	var saved: Dictionary = bytes_to_var(var_to_bytes(industry.snapshot()))
	var copy := Industry.new()
	_check(copy.restore(saved, city, army) and copy.snapshot() == saved, "Round trip lost factory progress")
	var original := copy.snapshot()
	saved.lines[WORKS].queue.clear()
	copy.queue_for(WORKS).clear()
	_check(copy.snapshot() == original, "Save or UI modified active orders")
	for pair in [["alloy", -1], ["alloy", 6.5], ["cycle", 600], ["fraction", NAN], ["lines", []],
		["lines", {Vector2.ZERO: original.lines[WORKS]}]]:
		var broken := original.duplicate(true)
		broken[pair[0]] = pair[1]
		_check(not copy.restore(broken, city, army), "Accepted invalid save field %s" % pair[0])
	for pair in [["queue", []], ["queue", [5]], ["queue", ["invalid"]], ["work", -1],
		["queue", ["scout", "scout", "scout", "scout", "scout", "scout"]], ["retry", 1], ["work", 100000]]:
		var broken := original.duplicate(true)
		broken.lines[WORKS][pair[0]] = pair[1]
		_check(not copy.restore(broken, city, army), "Accepted invalid production field %s" % pair[0])
	_check(not copy.restore(original, city.slice(0, 2), army), "Loaded more reserved crews than housing")
	_check(not copy.restore(original, _city(), army), "Unknown factory tier in saved queue")
	_check(copy.snapshot() == original, "Failed load partially mutated the economy")


func _batches(frequency: int) -> Array:
	var city := _city()
	city.append(_building("factory", SECOND, 3))
	var army := TestArmy.new()
	var industry := Industry.new()
	var events := []
	industry.alloy = 50
	industry.enqueue(1, "scout", 90, city, army)
	industry.enqueue(4, "siege", 320, city, army)
	industry.enqueue(4, "tank", 180, city, army)
	city.remove_at(3)
	var earned := 0
	for i in 21 * frequency:
		earned += industry.step(1.0 / frequency, city, army, Vector2.ZERO, events)
	_check(army.units.size() == 3 and army.units[1].site == SECOND, "Selling another building moved a queue")
	return [industry.snapshot(), army.units, events, earned]
