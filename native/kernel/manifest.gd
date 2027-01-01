extends RefCounted
## Validate one versioned, data-only manifest before exposing any of its content.

const API := 1
const MAX_BYTES := 65536
const PACK_FIELDS := ["api", "id", "version", "name", "description", "structures", "tips"]
const WEAPON_FIELDS := ["id", "name", "description", "sprite", "cost", "power", "damage", "range", "interval", "color"]
const Weapons = preload("res://contracts/weapon_schema.gd")
const BOUNDS := {"cost": [1, 9999], "power": [1, 100], "damage": [1, 1000], "range": [50, 900]}


static func _identifier(value: Variant) -> bool:
	if typeof(value) != TYPE_STRING or value.length() < 1 or value.length() > 32:
		return false
	const LETTERS := "abcdefghijklmnopqrstuvwxyz"
	if value[0] not in LETTERS:
		return false
	for character in value:
		if character not in LETTERS + "0123456789_-":
			return false
	return true


static func _label(value: Variant, limit: int) -> bool:
	if typeof(value) != TYPE_STRING or value.is_empty() or value.length() > limit:
		return false
	if value != value.strip_edges():
		return false
	for character in value:
		if character.unicode_at(0) < 32 or character in "[]":
			return false
	return true


static func _version(value: Variant) -> bool:
	if not _label(value, 24):
		return false
	var parts: PackedStringArray = value.split(".")
	if parts.size() != 3:
		return false
	for part in parts:
		if part.is_empty() or not part.is_valid_int() or part.begins_with("+") or part.begins_with("-"):
			return false
	return true


static func valid_requirement(kind: Variant, need: Variant) -> bool:
	return kind is String and kind.count(".") == 1 and _identifier(kind.get_slice(".", 0)) \
			and _identifier(kind.get_slice(".", 1)) and need is Dictionary \
			and _label(need.get("name"), 40) and _version(need.get("version"))


static func _number(value: Variant, low: float, high: float, whole := true) -> bool:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value):
		return false
	return value >= low and value <= high and (not whole or floor(value) == value)


static func _weapon_error(data: Dictionary) -> String:
	for key in data:
		if key not in WEAPON_FIELDS:
			return "unknown weapon field '%s'" % key
	if not _identifier(data.get("id")):
		return "invalid weapon id"
	if not _label(data.get("name"), 20) or not _label(data.get("description"), 160):
		return "invalid weapon name or description"
	if typeof(data.get("sprite")) != TYPE_STRING or not Weapons.SPRITES.has(data.sprite):
		return "sprite must be one of " + ", ".join(Weapons.SPRITES)
	for key in BOUNDS:
		var bounds: Array = BOUNDS[key]
		if not _number(data.get(key), bounds[0], bounds[1]):
			return "%s must be a whole number from %d to %d" % [key, bounds[0], bounds[1]]
	if data.sprite == "mortar" and data.range <= Weapons.MORTAR_MINIMUM:
		return "mortar range must exceed %d" % Weapons.MORTAR_MINIMUM
	if not _number(data.get("interval"), 0.1, 10.0, false):
		return "interval must be 0.1 to 10 seconds"
	if typeof(data.get("color")) != TYPE_STRING or data.color.length() != 6 or not Color.html_is_valid(data.color):
		return "color must be six hexadecimal digits"
	return ""


static func parse(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON on line %d" % json.get_error_line()}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "expected a JSON object"}
	var data: Dictionary = json.data
	for key in data:
		if key not in PACK_FIELDS:
			return {"error": "unknown manifest field '%s'" % key}
	if not _number(data.get("api"), API, API):
		return {"error": "unsupported extension API, expected %d" % API}
	if not _identifier(data.get("id")):
		return {"error": "invalid pack id"}
	if not _version(data.get("version")):
		return {"error": "version must have three numeric parts"}
	if not _label(data.get("name"), 40) or not _label(data.get("description"), 160):
		return {"error": "invalid pack name or description"}
	var weapons: Variant = data.get("structures", [])
	var hints: Variant = data.get("tips", [])
	if typeof(weapons) != TYPE_ARRAY or weapons.size() > 16:
		return {"error": "structures must be an array of up to 16 weapons"}
	if typeof(hints) != TYPE_ARRAY or hints.size() > 8:
		return {"error": "tips must be an array of up to 8 messages"}
	if weapons.is_empty() and hints.is_empty():
		return {"error": "provide at least one weapon or tip"}
	for hint in hints:
		if not _label(hint, 160):
			return {"error": "invalid field tip"}
	var catalog := {}
	for index in weapons.size():
		var entry: Variant = weapons[index]
		if typeof(entry) != TYPE_DICTIONARY:
			return {"error": "structure %d must be an object" % (index + 1)}
		var problem := _weapon_error(entry)
		if not problem.is_empty():
			return {"error": "structure %d, %s" % [index + 1, problem]}
		var key: String = data.id + "." + entry.id
		if catalog.has(key):
			return {"error": "duplicate weapon id '%s'" % entry.id}
		catalog[key] = {
			"name": entry.name, "description": entry.description, "sprite": entry.sprite,
			"color": entry.color, "pack": data.name, "pack_version": data.version,
			"cost": int(entry.cost), "power": int(entry.power), "damage": int(entry.damage),
			"range": int(entry.range), "interval": float(entry.interval),
		}
	return {
		"id": data.id, "version": data.version, "name": data.name,
		"description": data.description, "structures": catalog, "tips": hints,
	}
