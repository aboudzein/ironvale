extends "res://tests/every_building_test.gd"
const Schema = preload("res://contracts/building_schema.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const Projects = preload("res://game/catalogs/projects.gd")
const Damage = preload("res://game/skirmish/damage.gd")
const Rules = preload("res://game/rules.gd")
func _initialize() -> void:
	_rules()
	_manifests()
	_play()
	print("Pack buildings: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _rules() -> void:
	check(Schema.GROUPS == Rules.CUTS, "Power groups drifted")
	for model in Schema.MODELS:
		check(not Buildings.spec(model).is_empty(), "Unknown model " + model)
	for unit in Schema.LAND + Schema.AIR + Schema.SEA:
		var layer := "air" if unit in Schema.AIR else ("sea" if unit in Schema.SEA else "ground")
		check(Units.spec(unit).layer == layer, "Wrong production menu for " + unit)
	for i in 3:
		for project in Schema.PROJECTS[i]:
			check(Projects.spec(project).level == i + 1, "Wrong project tier")
	for look in Schema.LOOKS:
		check(Schema.LOOKS[look] in Damage.TABLE, "Unknown damage type")
	for kind in Buildings.ids():
		var rule := Buildings.spec(kind)
		check(Schema.error(rule) == "", kind + " fails validation " + Schema.error(rule))
		for key in ["price", "power", "radius", "sight", "order"]:
			var bad := rule.duplicate(true)
			bad[key] = 1000000
			check(not Buildings.valid(bad), kind + " accepted excessive " + key)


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
		check(not pack.has("error"), kind + " " + pack.get("error", ""))
		if pack.has("error"):
			continue
		var id: String = "test." + kind
		var rule: Dictionary = pack.structures[id]
		check(rule.name == Buildings.spec(kind).name and rule.pack == "New Works", "Missing display names")
		check(rule.price is int and rule.radius is float and JSON.parse_string(JSON.stringify(rule.jobs)) == JSON.parse_string(JSON.stringify(Buildings.spec(kind).jobs)), "Changed stats for " + id)
		check(not Catalog.create(pack.structures, true).has(id), "Leaked into No Rush " + id)
	for kind in ["hq", "wall", "gate"]:
		var entry := _entry(kind)
		entry.model = "barracks"
		check(_parse([entry]).has("error"), "Accepted " + kind)
	var first := _entry("yard")
	check(_parse([first, first]).has("error"), "Duplicated building id")
	check(_parse([first, {"script": "res://game/rules.gd"}]).has("error"), "Invalid entry admitted a partial pack")


func _play() -> void:
	var extras := {}
	for kind in Schema.MODELS:
		var pack := _parse([_entry(kind)])
		extras.merge(pack.structures)
	for file in ["res://extensions/longbow/extension.json", ProjectSettings.globalize_path("res://").path_join("../examples/harbor/extension.json")]:
		if FileAccess.file_exists(file):
			var pack := Manifest.parse(FileAccess.get_file_as_string(file))
			check(not pack.has("error"), file)
			extras.merge(pack.structures)
	var previous := Buildings.use_packs(extras)
	Terrain.use_map(Terrain.decode(preload("res://tests/fixtures/bay.json").data))
	var g := Game.new({"commander": false})
	for kind in extras:
		var spec := Buildings.spec(kind)
		check(spec.get("pack") == extras[kind].pack and spec.get("color") == extras[kind].color, "Lost pack mark " + kind)
		check(g.rival.problem(kind, Vector2.ZERO).contains("player"), "Union can build " + kind)
		check(g.rival.orders.plan(kind, Vector2.ZERO).contains("player"), "Union can plan " + kind)
		if extras[kind].has("model"):
			check(spec.sprite == extras[kind].model, "Missing model " + kind)
			for i in [1, 2, 3]:
				var actual := Buildings.stats(kind, i)
				var expected := Buildings.stats(spec.model, i)
				for key in expected:
					check(actual.get(key) == expected[key], "%s level %d, %s" % [kind, i, key])
		else:
			var legacy := Catalog.create(extras, true)
			for i in [1, 2, 3]:
				var gun := Buildings.stats(kind, i)
				var wave := Catalog.stats(legacy[kind], i)
				check(gun.damage == wave.damage and gun.range == wave.range and gun.interval == wave.interval, "API 1 gun changed " + kind)
	# Run the catalog's full lifetime checks on each model as a pack as well.
	_catalog("player")
	Buildings.use_packs(previous)
	check(not Buildings.spec("test.yard"), "A disabled building survived a new match")
