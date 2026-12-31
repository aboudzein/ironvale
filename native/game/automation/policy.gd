extends RefCounted
## Serializable commander intent. Unit numbers are totals, never repeat rates.
## No preset may lower a cash or metal reserve the commander has already set.
const Dispatch = preload("res://game/dispatch.gd")
const Terrain = preload("res://game/terrain.gd")
const Industry = preload("res://game/industry.gd")
const MAX_CREDITS := 10000
const MAX_ALLOY := 500
const MAX_TARGET := 99
const CLASSES := ["scout", "tank", "siege"]
const DEPARTMENTS := ["refinery", "district", "power", "factory", "defense"]
const PRESETS := {
	"industry": {"priority": "city", "targets": [0, 0, 0], "levels": [3, 3, 2, 2, 1]},
	"army": {"priority": "army", "targets": [2, 3, 1], "levels": [2, 2, 2, 3, 1]},
	"defense": {"priority": "city", "targets": [0, 0, 0], "levels": [2, 1, 3, 1, 3]},
}

var dispatch := Dispatch.new()
var enabled := false
var reserve := 300
var alloy := 0
var priority := "city"
var targets := {"scout": 0, "tank": 0, "siege": 0}
var levels := {"refinery": 1, "district": 1, "power": 1, "factory": 1, "defense": 1}
var _ticks := 0


func change(command: String) -> String:
	var parts := command.split("/")
	if parts.size() < 2 or parts[0] != "auto":
		return "Unknown standing order"
	var field := parts[2] if parts.size() >= 3 else ""
	match parts[1]:
		"toggle" when parts.size() == 2:
			enabled = not enabled
		"undo" when parts.size() == 2:
			return dispatch.undo()
		"clear_rally" when parts.size() == 2:
			dispatch.rally = Dispatch.IDLE
		"priority" when parts.size() == 3 and field in ["army", "city"]:
			priority = field
		"preset" when parts.size() == 3 and PRESETS.has(field):
			var preset: Dictionary = PRESETS[field]
			enabled = true
			priority = preset.priority
			for i in CLASSES.size():
				targets[CLASSES[i]] = preset.targets[i]
			for i in DEPARTMENTS.size():
				levels[DEPARTMENTS[i]] = preset.levels[i]
		"tier" when parts.size() == 4 and levels.has(field) and parts[3] in ["1", "2", "3"]:
			levels[field] = int(parts[3])
		"more", "less" when parts.size() == 3:
			var delta := 1 if parts[1] == "more" else -1
			if targets.has(field):
				targets[field] = clampi(targets[field] + delta, 0, MAX_TARGET)
			elif field == "reserve":
				reserve = clampi(reserve + delta * 100, 0, MAX_CREDITS)
			elif field == "alloy":
				alloy = clampi(alloy + delta * 5, 0, MAX_ALLOY)
			else:
				return "Unknown production target"
		_:
			return "Unknown standing order"
	return ""


func plan(g, kind: String, point: Vector2) -> String:
	return dispatch.plan(g, kind, point)


func cancel_plan(g, pos: Vector2) -> String:
	for i in dispatch.plans.size():
		var site := dispatch.plans[i]
		if Terrain.distance(pos, site.pos) <= g.catalog[site.kind].radius:
			dispatch.plans.remove_at(i)
			return ""
	return "Click a planned site to cancel it"


func snapshot() -> Dictionary:
	return {
		"enabled": enabled, "reserve": reserve, "alloy": alloy, "priority": priority,
		"targets": targets.duplicate(), "levels": levels.duplicate(), "ticks": _ticks,
		"dispatch": dispatch.snapshot(),
	}


static func _integer(value: Variant, low: int, high: int) -> bool:
	return value is int and value >= low and value <= high


static func _fields(data: Variant, keys: Array, low: int, high: int) -> bool:
	if not data is Dictionary or data.size() != keys.size():
		return false
	for key in keys:
		if not _integer(data.get(key), low, high):
			return false
	return true


func restore(data: Variant, g) -> bool:
	if not data is Dictionary or data.size() != 8 or not data.get("enabled") is bool:
		return false
	if not _integer(data.get("reserve"), 0, MAX_CREDITS) or not _integer(data.get("alloy"), 0, MAX_ALLOY):
		return false
	if data.get("priority") not in ["city", "army"] or not _integer(data.get("ticks"), 0, Industry.TICKS_PER_SECOND - 1):
		return false
	if not _fields(data.get("levels"), DEPARTMENTS, 1, 3) or not _fields(data.get("targets"), CLASSES, 0, MAX_TARGET):
		return false
	if not data.get("dispatch") is Dictionary or not dispatch.restore(data.dispatch, g):
		return false
	enabled = data.enabled
	reserve = data.reserve
	alloy = data.alloy
	priority = data.priority
	targets = data.targets.duplicate()
	levels = data.levels.duplicate()
	_ticks = data.ticks
	return true
