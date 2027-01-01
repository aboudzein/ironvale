extends SceneTree

const Registry = preload("res://game/catalogs/registry.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const Damage = preload("res://game/skirmish/damage.gd")
var passed := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	_check(Buildings.ids().size() == 19 and Units.ids().size() == 7, "Rules missing")
	var yard := Buildings.spec("yard").duplicate()
	_check(yard.short != yard.name and Registry.valid(yard), "Compact card name")
	yard.short = 14
	_check(not Registry.valid(yard), "Malformed card name")
	for id in Buildings.ids():
		var s := Buildings.spec(id)
		_check(id in Buildings.ids(s.tab) and Buildings.valid(s), id)
		for level in [1, 2, 3]:
			var stats := Buildings.stats(id, level)
			_check(stats.health > 0 and Buildings.seconds(id, level) == Buildings.price(id, level) / 30.0, id)
	_check(Buildings.stats("wall", 3).health == 1300 and Buildings.stats("gate", 2).health == 1800, "Fort health")
	_check(Buildings.stats("hq").health == 10000 and Buildings.stats("factory", 3).health == 6000, "Base health")
	_check(Buildings.price("refinery", 2) == 800 and Buildings.price("refinery", 3) == 1200, "Upgrades")
	for id in Units.ids():
		var u := Units.spec(id)
		_check(Units.valid(u) and id in Units.ids(u.from), id)
		if id != "vanguard":
			_check(id in Buildings.stats(u.from, u.level).units, "Production menu for " + id)
	_check(Damage.amount("siege", "building", 92) == 138 and Damage.amount("shell", "building", 38) == 27, "Armor")
	_check(Damage.amount("rocket", "air", 45) == 0 and Damage.amount("rocket", "air", 45, true) == 45, "Air")
	print("Skirmish catalogs: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
