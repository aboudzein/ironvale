extends RefCounted
## Job parameters are exposed as flat, level-specific stats. Unit lists
## describe a whole production menu, even when there are exactly three.
const Catalog = preload("res://game/catalog.gd")
const Weapons = preload("res://contracts/weapon_schema.gd")
const Registry = preload("registry.gd")
const Rules = preload("res://game/rules.gd")
const Units = preload("units.gd")
const Damage = preload("res://game/skirmish/damage.gd")
const HEALTH := {"city": 1600, "military": 4000, "defense": 2000}
const JOBS := ["power", "income", "crew", "truck", "produce", "builders", "mend",
	"garrison", "weapon", "shield", "radar", "recover", "wall", "gate", "hack", "research", "veil", "trade", "pads", "dock", "rig",
	"scan", "silo", "bastion", "intercept"]
const LISTS := ["units", "aims", "spots"]
static var _scripts := {}
static var _packs := {}


class PackWeapon:
	var SPEC: Dictionary


## The app supplies the enabled, validated API 1 manifests. Only the sprite's
## built-in job is inherited. Never install a blueprint from a saved game.
static func use_packs(extras: Dictionary) -> Dictionary:
	_load()
	var previous := _packs
	for id in previous:
		if _scripts.get(id) is PackWeapon:
			_scripts.erase(id)
	_packs = extras
	if extras.is_empty():
		return previous
	var catalog := Catalog.create(extras, true)
	for id in extras:
		if _scripts.has(id) or not catalog.has(id) or catalog[id].sprite not in Weapons.SPRITES:
			continue
		var source: Dictionary = catalog[id]
		var rule := PackWeapon.new()
		var entry := spec(source.sprite).duplicate(true)
		entry.erase("short")
		entry.merge({"name": source.name, "price": source.cost, "power": source.power,
			"text": source.description, "sprite": source.sprite, "color": source.color, "order": 100 + _scripts.size()}, true)
		var gun: Dictionary = entry.jobs.weapon
		gun.interval = source.interval
		for i in 3:
			var level := Catalog.stats(source, i + 1)
			gun.damage[i] = level.damage
			gun.range[i] = level.range
			entry.adds[i] = "%d damage at %d range" % [level.damage, level.range]
		rule.SPEC = entry
		_scripts[id] = rule
	return previous


static func valid(s: Dictionary) -> bool:
	if s.get("class") not in HEALTH or s.get("tab") not in HEALTH or not s.get("power") is int \
			or not s.get("needs") is Array or not s.get("adds") is Array or s.adds.size() != 3 \
			or not s.get("facts") is Array or not s.get("jobs") is Dictionary:
		return false
	for fact in s.facts:
		if not fact is Array or fact.size() != 2:
			return false
	for job in s.jobs:
		var params: Variant = s.jobs[job]
		if job not in JOBS or not params is Dictionary:
			return false
		for key in params:
			if key not in LISTS and params[key] is Array and params[key].size() != 3:
				return false
		if job == "hack" and (not params.get("seats") is Array or params.get("reach", 0) <= 0):
			return false
		if job == "research" and not params.get("projects") is Array:
			return false
		if job == "trade" and not params.has_all(["trucks", "buy", "sell", "lot"]):
			return false
		if job == "veil" and not params.has("cover"):
			return false
		if job == "pads" and (not params.get("spots") is Array or params.spots.size() != 6 or not params.has_all(["pads", "arm", "mend"])):
			return false
		if job == "weapon" and not Damage.valid_aims(params):
			return false
		if job == "produce":
			if not params.get("units") is Array or not params.has("lines"):
				return false
			for unit in params.units:
				if Units.spec(unit).is_empty():
					return false
		if job == "weapon" and (params.get("weapon") not in Damage.TABLE or not params.has("damage") \
				or not params.has("range") or not params.has("interval")):
			return false
	return true


static func _load() -> void:
	if not _scripts.is_empty():
		return
	_scripts = Registry.discover("res://game/structures", valid)
	for id in _scripts:
		var data := spec(id)
		for need in data.needs:
			if need == id or not _scripts.has(need):
				push_error("Invalid prerequisite for " + id)
		for fact in data.facts:
			if not stats(id, 1).has(fact[1]):
				push_error("Unknown card statistic for " + id)


static func ids(tab := "") -> Array:
	_load()
	return Registry.ordered(_scripts, "tab", tab)


static func spec(id: String) -> Dictionary:
	_load()
	return _scripts[id].SPEC if _scripts.has(id) else {}


static func price(id: String, level := 1) -> int:
	var s := spec(id)
	if s.is_empty() or level not in [1, 2, 3]:
		return 0
	if s.has("prices"):
		return s.prices[level - 1]
	return roundi(s.price * [1.0, 0.8, 1.2][level - 1])


static func seconds(id: String, level := 1) -> float:
	return price(id, level) / Rules.RATE


static func stats(id: String, level := 1) -> Dictionary:
	var s := spec(id)
	if s.is_empty() or level not in [1, 2, 3]:
		return {}
	var i := level - 1
	var result := {
		"health": roundi(s.get("health", HEALTH[s["class"]]) * (1.0 + 0.25 * i)),
		"power": s.power + (5 * i if s.power > 0 else 0), "sight": s.sight,
		"aims": ["ground"], "damage": 0, "range": 0, "interval": 0.0, "minimum": 0, "splash": 0.0, "shield": 0,
	}
	for job in s.jobs.values():
		for key in job:
			var value: Variant = job[key]
			result[key] = value[i] if value is Array and key not in LISTS else value
	if _scripts[id].has_method("stats"):
		result.merge(_scripts[id].stats(level), true)
	return result
