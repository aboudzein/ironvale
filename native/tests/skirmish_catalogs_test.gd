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
	_check(Buildings.ids().size() == 34 and Units.ids().size() == 16, "Rules missing")
	_signals()
	_check(Buildings.stats("shipyard").units == Units.ids("shipyard"), "Shipyard production menu")
	_check(Buildings.stats("coastal", 3).barrels == 2 and Buildings.stats("coastal", 2).sonar == 600, "Battery upgrades")
	_check(Buildings.spec("offshore").hull == "ship" and Buildings.stats("offshore", 3).income == 660, "Rig hull and income")
	_check(Units.spec("lander").hold == 4 and Units.spec("boat").sonar == 350, "Transport and sonar")
	_check(Units.stats("submarine").aims == ["hull"] and Damage.amount("torpedo", "ship", 160) == 160, "Torpedoes")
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
	var siege := Units.stats("siege")
	_check(Damage.amount(siege.weapon, "building", siege.damage) == 230, "Siege Vehicles break buildings")
	_check(Buildings.stats("mortar").weapon == "siege" and Units.stats("frigate").weapon == "siege",
			"Mortars and Frigates retain the standard siege weapon")
	_check(siege.speed == 150 and Damage.amount(siege.weapon, "heavy", 100) == 30,
			"Siege Vehicles move at 150 and deal 30 percent against heavy armor")
	for armor in Damage.ARMOR:
		if armor not in ["building", "heavy"]:
			_check(Damage.amount(siege.weapon, armor, 100) == Damage.amount("siege", armor, 100),
					"Siege Vehicle damage against " + armor)
	_check(Damage.amount("rocket", "air", 45) == 45 and Damage.amount("bomb", "soldier", 100) == 80, "Air")
	_check(Units.stats("rocket").aims == ["air", "ground"] and Units.stats("tank").aims == ["ground"], "Layer priority")
	_check(Buildings.stats("gatling").aims == ["ground", "air"] and Buildings.stats("flak").aims == ["air"], "Anti-air guns")
	for level in [1, 2, 3]:
		var field := Buildings.stats("airfield", level)
		_check(field.pads == level * 2 and field.spots.size() == 6 and field.units == Units.ids("airfield"), "Pad geometry")
		_check(Buildings.stats("skyguard", level).rounds == 2 + 2 * level, "Missile capacity")
	print("Skirmish catalogs: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _signals() -> void:
	const Operations = preload("res://game/catalogs/operations.gd")
	const Projects = preload("res://game/catalogs/projects.gd")
	_check(Operations.ids().size() == 7 and Projects.ids().size() == 6, "Operation and project cards")
	for op in Operations.ids():
		var info := Operations.spec(op)
		_check(info.peace == (op in ["defend", "investigate"]) and (info.trace > 0 or op == "defend"), op)
	for level in [1, 2, 3]:
		_check(Buildings.stats("bureau", level).seats == level + 1, "Bureau seats")
		for id in Buildings.stats("lab", level).projects:
			_check(Projects.spec(id).level == level and Projects.seconds(id) == (level + 1) * 500 / 30.0, id)
	_check(Buildings.stats("veil", 3).cover == 650 and Buildings.stats("freight", 3).buy == 140, "Specialty jobs")
	_check(Units.spec("operator").hack_reach == 700 and Units.spec("operator").members == 2, "Field team")
