extends SceneTree
const Schema = preload("res://contracts/building_schema.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const Projects = preload("res://game/catalogs/projects.gd")
const Damage = preload("res://game/skirmish/damage.gd")
const Rules = preload("res://game/rules.gd")
var passed := 0
var failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(message)


func _initialize() -> void:
	_rules()
	_manifests()
	print("Pack buildings: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _rules() -> void:
	_check(Schema.GROUPS == Rules.CUTS, "Power groups drifted")
	for model in Schema.MODELS:
		_check(not Buildings.spec(model).is_empty(), "Unknown model " + model)
	for unit in Schema.LAND + Schema.AIR + Schema.SEA:
		var layer := "air" if unit in Schema.AIR else ("sea" if unit in Schema.SEA else "ground")
		_check(Units.spec(unit).layer == layer, "Wrong production menu for " + unit)
	for i in 3:
		for project in Schema.PROJECTS[i]:
			_check(Projects.spec(project).level == i + 1, "Wrong project tier")
	for look in Schema.LOOKS:
		_check(Schema.LOOKS[look] in Damage.TABLE, "Unknown damage type")
	for kind in Buildings.ids():
		var rule := Buildings.spec(kind)
		_check(Schema.error(rule) == "", kind + " fails validation " + Schema.error(rule))
		for key in ["price", "power", "radius", "sight", "order"]:
			var bad := rule.duplicate(true)
			bad[key] = 1000000
			_check(not Buildings.valid(bad), kind + " accepted excessive " + key)


const Manifest = preload("res://kernel/manifest.gd")
const Extensions = preload("res://kernel/extensions.gd")
const Catalog = preload("res://game/catalog.gd")


func _entry(kind: String) -> Dictionary:
	var entry := Buildings.spec(kind).duplicate(true)
	entry.merge({"id": kind, "model": kind, "color": "c0ffee"})
	return entry


func _data(entries: Array) -> Dictionary:
	return {"api": 2, "id": "test", "version": "1.0.0", "name": "New Works",
		"description": "A test district.", "buildings": entries}


func _parse(entries: Array) -> Dictionary:
	return Manifest.parse(JSON.stringify(_data(entries)))


func _manifests() -> void:
	for kind in Schema.MODELS:
		var pack := _parse([_entry(kind)])
		_check(not pack.has("error"), kind + " " + pack.get("error", ""))
		if pack.has("error"):
			continue
		var id: String = "test." + kind
		var rule: Dictionary = pack.structures[id]
		_check(rule.name == Buildings.spec(kind).name and rule.pack == "New Works", "Missing display names")
		_check(rule.price is int and rule.radius is float and JSON.parse_string(JSON.stringify(rule.jobs)) == JSON.parse_string(JSON.stringify(Buildings.spec(kind).jobs)), "Changed stats for " + id)
		_check(not Catalog.create(pack.structures, true).has(id), "Leaked into No Rush " + id)
	for kind in ["hq", "wall", "gate"]:
		var entry := _entry(kind)
		entry.model = "barracks"
		_check(_parse([entry]).has("error"), "Accepted " + kind)
	var first := _entry("yard")
	_check(_parse([first, first]).has("error"), "Duplicated building id")
	_check(_parse([first, {"script": "res://game/rules.gd"}]).has("error"), "Invalid entry admitted a partial pack")
