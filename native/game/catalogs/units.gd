extends RefCounted
const Registry = preload("registry.gd")
const Rules = preload("res://game/rules.gd")
const Damage = preload("res://game/skirmish/damage.gd")
static var _scripts := {}


static func valid(s: Dictionary) -> bool:
	return Damage.valid_aims(s) and s.get("from") is String and s.get("level") in [1, 2, 3] and s.get("crew", -1) >= 0 \
			and s.get("alloy", -1) >= 0 and s.get("layer") in ["ground", "air", "sea"] \
			and s.get("armor") in Damage.ARMOR and s.get("health", 0) > 0 and s.get("speed", 0) > 0 \
			and s.get("range", -1) >= 0 and s.get("splash", -1) >= 0 and s.get("can") is Array \
			and ("hack" not in s.can or s.get("hack_reach", 0) > 0) \
			and s.get("members", 0) > 0 and s.get("interval", -1) >= 0 and s.get("damage", -1) >= 0 \
			and ((s.get("weapon") == "" and s.damage == 0) or (s.get("weapon") in Damage.TABLE and s.interval > 0))


static func _load() -> void:
	if _scripts.is_empty():
		_scripts = Registry.discover("res://game/units", valid)


static func ids(producer := "") -> Array:
	_load()
	return Registry.ordered(_scripts, "from", producer)


static func spec(id: String) -> Dictionary:
	_load()
	return _scripts[id].SPEC if _scripts.has(id) else {}


static func stats(id: String, level := 1) -> Dictionary:
	var result := spec(id).duplicate()
	if not result.is_empty():
		result.get_or_add("aims", ["ground"])
		if id == "vanguard":
			result.damage += 15 * (level - 1)
		else:
			result.damage = roundi(result.damage * (1.0 + 0.30 * (level - 1)))
			result.range *= 1.0 + 0.10 * (level - 1)
	return result


static func seconds(id: String) -> float:
	return spec(id).price / Rules.RATE
