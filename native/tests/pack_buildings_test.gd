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
