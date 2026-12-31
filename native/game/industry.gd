extends RefCounted
## No-rush economy. The mission owns credits, while each factory reserves its
## alloy and crew when an order is placed. A blocked exit keeps the order paid.

const Terrain = preload("res://game/terrain.gd")
const ORE_ALLOY := 2
const CYCLE_SECONDS := 10
const MAX_QUEUE := 5
const TICKS_PER_SECOND := 60
const CYCLE_TICKS := CYCLE_SECONDS * TICKS_PER_SECOND
const RETRY_TICKS := 15
# A work unit is a quarter of a normal factory tick. Upgrades change the
# rate of new work without resetting an order or altering work already done.
const WORK_PER_TICK := [4, 5, 6]
const STRUCTURES := {
	"district": {
		"name": "Housing", "sprite": "district", "cost": 180, "power": 5,
		"damage": 0, "range": 0, "interval": 0.0, "income": 30, "radius": 78,
		"color": "ffffff", "description": "House 6 crew and earn taxes. Upgrade for more homes and income.",
	},
	"factory": {
		"name": "Vehicle Works", "sprite": "factory", "cost": 400, "power": 20,
		"damage": 0, "range": 0, "interval": 0.0, "income": 0, "radius": 94,
		"color": "ffffff", "description": "Produce scouts. Upgrade to unlock tanks and siege vehicles.",
	},
}
const UNITS := {
	"scout": {"name": "Scout", "cost": 90, "alloy": 3, "crew": 1, "seconds": 5, "level": 1},
	"tank": {"name": "Tank", "cost": 180, "alloy": 6, "crew": 2, "seconds": 9, "level": 2},
	"siege": {"name": "Siege", "cost": 320, "alloy": 10, "crew": 3, "seconds": 14, "level": 3},
}

var alloy := 12
var _cycle := 0
var _fraction := 0.0
# Positions stay stable when another building is sold and indices shift.
var _lines: Dictionary[Vector2, Dictionary] = {}


static func tune(stats: Dictionary, spec: Dictionary, level: int) -> Dictionary:
	var tier := clampi(level - 1, 0, 2)
	if spec.sprite == "district":
		stats.income = [30, 60, 100][tier]
	if spec.sprite in ["district", "factory"]:
		stats.power = spec.power + 5 * tier
	return stats


static func credits_for(building: Dictionary) -> int:
	var bonus := Terrain.ore_bonus(building.pos) if building.sprite == "refinery" else 0
	return building.stats.income + bonus


static func alloy_for(building: Dictionary) -> int:
	if building.sprite != "refinery":
		return 0
	var bonus := ORE_ALLOY if Terrain.ore_bonus(building.pos) > 0 else 0
	return [3, 5, 8][building.level - 1] + bonus


static func crew_for(building: Dictionary) -> int:
	match building.sprite:
		"hq": return [4, 6, 8][building.level - 1]
		"district": return [6, 10, 15][building.level - 1]
	return 0


static func speed(level: int) -> float:
	return float(WORK_PER_TICK[level - 1]) / WORK_PER_TICK[0]


static func duration(kind: String, level: int) -> float:
	return UNITS[kind].seconds / speed(level)


static func _required(kind: String) -> int:
	return UNITS[kind].seconds * TICKS_PER_SECOND * WORK_PER_TICK[0]


func income(buildings: Array) -> int:
	var value := 0
	for building: Dictionary in buildings:
		value += credits_for(building)
	return value


func output(buildings: Array) -> int:
	var value := 0
	for building: Dictionary in buildings:
		value += alloy_for(building)
	return value


func capacity(buildings: Array) -> int:
	var total := 0
	for building: Dictionary in buildings:
		total += crew_for(building)
	return total


func used(army) -> int:
	var crew := 0
	for unit: Dictionary in army.units:
		crew += UNITS[unit.kind].crew
	for line: Dictionary in _lines.values():
		for kind: String in line.queue:
			crew += UNITS[kind].crew
	return crew


func cycle_progress() -> float:
	return float(_cycle) / CYCLE_TICKS


func queue_for(pos: Vector2) -> Array:
	return _lines[pos].queue.duplicate() if _lines.has(pos) else []


func progress(pos: Vector2) -> float:
	if not _lines.has(pos):
		return 0.0
	var line := _lines[pos]
	return float(line.work) / _required(line.queue[0])


func seconds_left(building: Dictionary) -> float:
	if not _lines.has(building.pos):
		return 0.0
	var line := _lines[building.pos]
	var work: int = _required(line.queue[0]) - line.work
	return float(work) / (TICKS_PER_SECOND * WORK_PER_TICK[building.level - 1])


func blocked(pos: Vector2) -> bool:
	return _lines.has(pos) and _lines[pos].retry > 0


func can_sell(site: int, buildings: Array, army) -> String:
	if site < 0 or site >= buildings.size():
		return "No structure"
	var b: Dictionary = buildings[site]
	if b.sprite == "hq":
		return "Command center required"
	if _lines.has(b.pos):
		return "Cancel queued vehicles before selling"
	if crew_for(b) > 0 and capacity(buildings) - crew_for(b) < used(army):
		return "Build housing for the displaced crew first"
	return ""


func can_enqueue(site: int, kind: String, credits: int, buildings: Array, army) -> String:
	if site < 0 or site >= buildings.size() or buildings[site].sprite != "factory":
		return "Select a Vehicle Works"
	if not UNITS.has(kind):
		return "Unknown vehicle"
	var b: Dictionary = buildings[site]
	var unit: Dictionary = UNITS[kind]
	if b.level < unit.level:
		return "Upgrade Vehicle Works to level %d" % unit.level
	if _lines.has(b.pos) and _lines[b.pos].queue.size() >= MAX_QUEUE:
		return "Production queue full"
	if credits < unit.cost:
		return "Insufficient credits"
	if alloy < unit.alloy:
		return "Need more alloy from refineries"
	if used(army) + unit.crew > capacity(buildings):
		return "Build or upgrade housing for more crew"
	return ""


func enqueue(site: int, kind: String, credits: int, buildings: Array, army) -> String:
	var error := can_enqueue(site, kind, credits, buildings, army)
	if not error.is_empty():
		return error
	var pos: Vector2 = buildings[site].pos
	if not _lines.has(pos):
		_lines[pos] = {"queue": [], "work": 0, "retry": 0}
	_lines[pos].queue.append(kind)
	alloy -= UNITS[kind].alloy
	return ""


func cancel(pos: Vector2) -> int:
	if not _lines.has(pos):
		return 0
	var queue: Array = _lines[pos].queue
	var unit: Dictionary = UNITS[queue.pop_back()]
	alloy += unit.alloy
	if queue.is_empty():
		_lines.erase(pos)
	return unit.cost


func step(dt: float, buildings: Array, army, tank: Vector2, events: Array) -> int:
	if not is_finite(dt) or dt <= 0:
		return 0
	_fraction += dt * TICKS_PER_SECOND
	var ticks := floori(_fraction + 1e-9)
	_fraction = maxf(0.0, _fraction - ticks)
	var earned := 0
	for tick in ticks:
		_cycle += 1
		if _cycle == CYCLE_TICKS:
			_cycle = 0
			var credits := income(buildings)
			var metal := output(buildings)
			earned += credits
			alloy += metal
			events.append({"type": "income", "amount": credits, "alloy": metal})
		if not _lines.is_empty():
			for b: Dictionary in buildings:
				if b.sprite == "factory" and _lines.has(b.pos):
					_advance(b, _lines[b.pos], buildings, army, tank, events)
	return earned


func _advance(b: Dictionary, line: Dictionary, buildings: Array, army, tank: Vector2, events: Array) -> void:
	var kind: String = line.queue[0]
	var required := _required(kind)
	var waiting: bool = line.retry > 0
	if waiting:
		line.retry -= 1
		if line.retry > 0:
			return
	else:
		line.work = mini(required, line.work + WORK_PER_TICK[b.level - 1])
		if line.work < required:
			return
	if not army.spawn(kind, b.pos, buildings, tank, events):
		line.retry = RETRY_TICKS
		if not waiting:
			events.append({"type": "blocked", "pos": b.pos, "kind": kind})
		return
	line.queue.pop_front()
	line.work = 0
	if line.queue.is_empty():
		_lines.erase(b.pos)


func snapshot() -> Dictionary:
	return {"alloy": alloy, "cycle": _cycle, "fraction": _fraction, "lines": _lines.duplicate(true)}


# Validate against the restored city before replacing any live state. A queued
# order reserves crew even when the factory is waiting for an exit to clear.
func restore(data: Dictionary, buildings: Array, army) -> bool:
	if not data.get("alloy") is int or data.alloy < 0 or data.alloy > 2147483647:
		return false
	if not data.get("cycle") is int or data.cycle < 0 or data.cycle >= CYCLE_TICKS:
		return false
	if not data.get("fraction") is float or not is_finite(data.fraction) or data.fraction < 0 or data.fraction >= 1:
		return false
	if not data.get("lines") is Dictionary or data.lines.size() > buildings.size():
		return false
	var factories := {}
	for b: Dictionary in buildings:
		if b.sprite == "factory":
			factories[b.pos] = b.level
	var crew := 0
	for unit in army.units:
		if not unit is Dictionary or not UNITS.has(unit.get("kind")):
			return false
		crew += UNITS[unit.kind].crew
	var pending: Dictionary[Vector2, Dictionary] = {}
	for pos in data.lines:
		if not pos is Vector2 or not pos.is_finite() or not factories.has(pos):
			return false
		if not _valid_line(data.lines[pos], factories[pos]):
			return false
		var line: Dictionary = data.lines[pos]
		for kind: String in line.queue:
			crew += UNITS[kind].crew
		pending[pos] = {"queue": line.queue.duplicate(), "work": line.work, "retry": line.retry}
	if crew > capacity(buildings):
		return false
	alloy = data.alloy
	_cycle = data.cycle
	_fraction = data.fraction
	_lines = pending
	return true


static func _valid_line(line: Variant, level: int) -> bool:
	if not line is Dictionary or not line.get("queue") is Array:
		return false
	if line.queue.is_empty() or line.queue.size() > MAX_QUEUE:
		return false
	for kind in line.queue:
		if not kind is String or not UNITS.has(kind) or UNITS[kind].level > level:
			return false
	var needed := _required(line.queue[0])
	if not line.get("work") is int or line.work < 0 or line.work > needed:
		return false
	if not line.get("retry") is int or line.retry < 0 or line.retry > RETRY_TICKS:
		return false
	return (line.work == needed) == (line.retry > 0)
