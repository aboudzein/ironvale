extends RefCounted
## Job parameters are exposed as flat, level-specific stats. Unit lists
## describe a whole production menu, even when there are exactly three.
const Catalog = preload("res://game/catalog.gd")
const Weapons = preload("res://contracts/weapon_schema.gd")
const Registry = preload("registry.gd")
const Rules = preload("res://game/rules.gd")
const Schema = preload("res://contracts/building_schema.gd")
const HEALTH := {"city": 1600, "military": 4000, "defense": 2000}
const LISTS := Schema.LISTS
static var _scripts := {}
static var _packs := {}


class PackBuilding:
	var SPEC: Dictionary


## Only the app's validated snapshot can supply rules. API 2 carries jobs
## directly. Only API 1 inherits behavior and upgrade costs from a sprite.
static func use_packs(extras: Dictionary) -> Dictionary:
	_load()
	var previous := _packs
	for id in previous:
		if _scripts.get(id) is PackBuilding:
			_scripts.erase(id)
	_packs = extras
	if extras.is_empty():
		return previous
	var catalog := Catalog.create(extras, true)
	for id in extras:
		if _scripts.has(id) or not extras[id] is Dictionary:
			continue
		var rule := PackBuilding.new()
		if extras[id].get("model") in Schema.MODELS:
			rule.SPEC = extras[id].duplicate(true)
			rule.SPEC.sprite = rule.SPEC.model
			_scripts[id] = rule
			continue
		if not catalog.has(id) or catalog[id].sprite not in Weapons.SPRITES:
			continue
		var source: Dictionary = catalog[id]
		var entry := spec(source.sprite).duplicate(true)
		entry.erase("short")
		entry.legacy_weapon = true
		if source.has("pack"):
			entry.pack = source.pack
			entry.pack_version = source.pack_version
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
	return Schema.error(s).is_empty()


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
