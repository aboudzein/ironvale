extends RefCounted
## Bounds for mutable data in the 0.10 roster.
const Rival = preload("rival.gd")
const Hostiles = preload("res://game/hostiles.gd")
const RIVAL := "rival"
const MAX_ACTIVE := 24
const STRIKE_DELAY := 60 * 60
const SERVICE_PERIOD := 30 * 60
const LAUNCH_DELAY := 84
var rival := Rival.new()
var outpost_start := false
var focus := ""
var strike_ticks := 0
var launch_ticks := 0
var service_ticks := 0


static func enemy_spec(kind: String) -> Dictionary:
	for spec: Dictionary in Hostiles.UNITS.values():
		if spec.kind == kind:
			return spec.duplicate()
	return {}


static func enemy_health(kind: String) -> int:
	return roundi(150.0 * enemy_spec(kind).get("armor", 0.0))


func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("focus") is String or not data.get("outpost_start") is bool:
		return false
	for pair in [["strike_ticks", STRIKE_DELAY], ["launch_ticks", LAUNCH_DELAY], ["service_ticks", SERVICE_PERIOD - 1]]:
		var ticks: Variant = data.get(pair[0])
		if not ticks is int or ticks < 0 or ticks > pair[1]:
			return false
	if not rival.restore(data.get("rival")):
		return false
	if not data.focus.is_empty():
		var found := false
		for site in rival.sites:
			if site.id == data.focus and site.hp > 0:
				found = true
		if not found:
			return false
	outpost_start = data.outpost_start
	focus = data.focus
	strike_ticks = data.strike_ticks
	launch_ticks = data.launch_ticks
	service_ticks = data.service_ticks
	return true
