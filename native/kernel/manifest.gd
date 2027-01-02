extends RefCounted
## Validate one versioned, data-only manifest before exposing any of its content.

const API := 2
const Schema = preload("res://contracts/building_schema.gd")
const MAX_BYTES := 65536
const PACK_FIELDS := ["api", "id", "version", "name", "description", "tips"]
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


static func _version(value: Variant) -> bool:
	if not Schema.label(value, 24):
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
			and Schema.label(need.get("name"), 40) and _version(need.get("version"))


static func _weapon_error(data: Dictionary) -> String:
	for key in data:
		if key not in WEAPON_FIELDS:
			return "unknown weapon field '%s'" % key.left(40)
	if not _identifier(data.get("id")):
		return "invalid weapon id"
	if not Schema.label(data.get("name"), 20) or not Schema.label(data.get("description"), 160):
		return "invalid weapon name or description"
	if typeof(data.get("sprite")) != TYPE_STRING or not Weapons.SPRITES.has(data.sprite):
		return "sprite must be one of " + ", ".join(Weapons.SPRITES)
	for key in BOUNDS:
		var bounds: Array = BOUNDS[key]
		if not Schema.number(data.get(key), bounds):
			return "%s must be a whole number from %d to %d" % [key, bounds[0], bounds[1]]
	if data.sprite == "mortar" and data.range <= Weapons.MORTAR_MINIMUM:
		return "mortar range must exceed %d" % Weapons.MORTAR_MINIMUM
	if not Schema.number(data.get("interval"), [0.1, 10.0]):
		return "interval must be 0.1 to 10 seconds"
	if typeof(data.get("color")) != TYPE_STRING or data.color.length() != 6 or not Color.html_is_valid(data.color):
		return "color must be six hexadecimal digits"
	return ""


# JSON stores all numbers as doubles. Convert only checked fields, so a
# fraction in an integer position cannot be silently rounded into range.
static func _typed(value: Variant, key := "") -> Variant:
	if value is Dictionary:
		for field in value:
			value[field] = _typed(value[field], field)
	elif value is Array:
		for i in value.size():
			value[i] = _typed(value[i], key)
	elif value is float and key not in ["interval", "flight", "rate", "radius", "sight"]:
		return int(value)
	return value


static func _building_error(entry: Dictionary) -> String:
	if not _identifier(entry.get("id")):
		return "building id needs 1–32 characters. Start with a–z, then use a–z, 0–9, _ or -"
	if entry.get("model") not in Schema.MODELS:
		return Schema.choice_error("model", entry.get("model"), Schema.MODELS)
	if not entry.get("color") is String or entry.color.length() != 6 or not Color.html_is_valid(entry.color):
		return "color must be six hexadecimal digits"
	var rule := entry.duplicate()
	for field in ["id", "model", "color"]:
		rule.erase(field)
	return Schema.error(rule, true)


# Reject excessive nesting before handing data to the recursive JSON parser.
# Brackets inside quoted text (including escaped quotes) are just characters.
static func _too_deep(text: String) -> bool:
	var depth := 0
	var quoted := false
	var escaped := false
	for c in text:
		if escaped:
			escaped = false
		elif quoted and c == "\\":
			escaped = true
		elif c == '"':
			quoted = not quoted
		elif not quoted and c in "[{":
			depth += 1
			if depth > 8:
				return true
		elif not quoted and c in "]}":
			depth -= 1
			if depth < 0:
				return true
	return false


static func parse(text: String) -> Dictionary:
	if text.length() > MAX_BYTES or text.to_utf8_buffer().size() > MAX_BYTES:
		return {"error": "manifest exceeds 64 KiB"}
	if _too_deep(text):
		return {"error": "invalid JSON nesting (maximum eight levels)"}
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON near line %d" % maxi(1, json.get_error_line())}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "expected a JSON object"}
	var data: Dictionary = json.data
	if not Schema.number(data.get("api"), [1, API]):
		return {"error": "unsupported extension API, expected 1 or 2"}
	var field := "buildings" if data.api == 2 else "structures"
	for key in data:
		if key not in PACK_FIELDS and key != field:
			return {"error": "unknown manifest field '%s'" % key.left(40)}
	if not _identifier(data.get("id")):
		return {"error": "invalid pack id"}
	if not _version(data.get("version")):
		return {"error": "version must have three numeric parts"}
	if not Schema.label(data.get("name"), 40) or not Schema.label(data.get("description"), 160):
		return {"error": "invalid pack name or description"}
	var entries: Variant = data.get(field, [])
	var hints: Variant = data.get("tips", [])
	if not entries is Array or entries.size() > 16:
		return {"error": "%s must be an array of up to 16 entries" % field}
	if typeof(hints) != TYPE_ARRAY or hints.size() > 8:
		return {"error": "tips must be an array of up to 8 messages"}
	if entries.is_empty() and data.api == 2:
		return {"error": "provide at least one building"}
	if entries.is_empty() and hints.is_empty():
		return {"error": "provide at least one weapon or tip"}
	for hint in hints:
		if not Schema.label(hint, 160):
			return {"error": "invalid field tip"}
	var catalog := {}
	for index in entries.size():
		var entry: Variant = entries[index]
		if typeof(entry) != TYPE_DICTIONARY:
			return {"error": "%s entry %d must be an object" % [field, index + 1]}
		var problem := _weapon_error(entry) if data.api == 1 else _building_error(entry)
		if not problem.is_empty():
			return {"error": "%s entry %d, %s" % [field, index + 1, problem]}
		var key: String = data.id + "." + entry.id
		if catalog.has(key):
			return {"error": "duplicate building id '%s'" % entry.id}
		if data.api == 2:
			entry.erase("id")
			entry.pack = data.name
			entry.pack_version = data.version
			catalog[key] = _typed(entry)
			continue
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
