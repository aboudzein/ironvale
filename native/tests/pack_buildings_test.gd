extends "res://tests/every_building_test.gd"
const Schema = preload("res://contracts/building_schema.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const Projects = preload("res://game/catalogs/projects.gd")
const Damage = preload("res://game/skirmish/damage.gd")
const Rules = preload("res://game/rules.gd")
const Manifest = preload("res://kernel/manifest.gd")
const Extensions = preload("res://kernel/extensions.gd")
const Catalog = preload("res://game/catalog.gd")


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
	_saves(extras)
	_transients()
	Buildings.use_packs(previous)
	check(not Buildings.spec("test.yard"), "A disabled building survived a new match")


func _saves(extras: Dictionary) -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	var g := Game.new({"commander": false})
	var s := g.player
	var fresh := Save.capture(g)
	check(not fresh.has("packs") and s.orders.levels.has("test.yard"), "Unused pack became a dependency")
	Buildings.use_packs({})
	check(Save.restore(fresh) != null, "Unused packs prevent restore")
	Buildings.use_packs(extras)
	var kind := "test.district"
	var point: Vector2 = g.find(s.hq).pos + Vector2(380, 0)
	check(not s.orders.plan(kind, point), "Plan test housing")
	var planned := Save.capture(g)
	check(planned.get("packs") == {kind: {"name": "New Works", "version": "1.0.0"}}, "Remember planned housing only")
	s.orders.plans.clear()
	g.structure(s, "test.reactor", CENTER)
	var station := g.structure(s, "test.satellite", CENTER + Vector2(260, 0))
	var silo := g.structure(s, "test.silo", CENTER - Vector2(260, 0))
	var dome := g.structure(s, "test.bastion", CENTER + Vector2(0, 260))
	var battery := g.structure(s, "test.interceptor", CENTER - Vector2(0, 260))
	g.refresh(s, true)
	s.declare_war()
	g.update(Game.TICK)
	silo.clock = 0
	check(not s.scan(station.id, CENTER) and not s.protect(dome.id, CENTER) and not s.ration(battery.id, false), "Pack scan, dome and interception")
	check(not s.fire_silo(silo.id, g.find(g.rival.hq).pos) and not s.sell(silo.id), "Sell silo in flight")
	var data := Save.capture(g)
	check(data.packs.size() == 5 and data.packs.has("test.silo"), "Missing launcher in flight")
	var raw := var_to_bytes(data)
	var copy := Save.restore(bytes_to_var(raw))
	check(copy != null and Save.capture(copy) == data, "Restore all strategic pack jobs")
	check(Extensions.missing_pack(data, extras).is_empty(), "Current pack rejected")
	Buildings.use_packs({})
	check(Extensions.missing_pack(data, {}).contains("New Works") and Save.restore(data) == null, "Restore without required rules")
	check(raw == var_to_bytes(data), "Missing pack changed the save")
	Buildings.use_packs(extras)
	var wrong := data.duplicate(true)
	wrong.packs["test.silo"].version = "1.1.0"
	check(Save.restore(wrong) == null, "Unexpected version installed")


func _transients() -> void:
	var sky := _entry("skyguard")
	sky.jobs.weapon.damage = 217
	var rig := _entry("offshore")
	rig.jobs.rig.burn = 53
	var previous := Buildings.use_packs(_parse([sky, rig]).structures)
	var g := Game.new({"commander": false})
	var gun := g.structure(g.player, "test.skyguard", CENTER)
	var pad := g.structure(g.rival, "airfield", CENTER + Vector2(350, 0))
	var jet := g.spawn(g.rival, "jet", pad.pos)
	Game.Pads.bind(jet, pad, 0)
	for side in g.sides:
		g.refresh(side, true)
	g.player.declare_war()
	g.update(Game.TICK)
	check(g.shots.size() == 1 and g.shots[0].damage == 217, "Custom homing shot")
	check(not g.player.sell(gun.id), "Sell missile battery")
	var data := Save.capture(g)
	check(data.packs.has("test.skyguard") and Save.restore(data) != null, "Restore homing shot without its battery")
	if data.shots:
		data.shots[0].damage = 180
		check(Save.restore(data) == null, "Reject damage from a different battery")
	Terrain.use_map(Terrain.decode(preload("res://tests/fixtures/bay.json").data))
	g = Game.new({"commander": false})
	var site := g.structure(g.player, "test.offshore", Terrain.DEPOSITS[2])
	Weapon.hit(g, site, site.hp, g.rival.hq)
	Weapon.resolve(g)
	data = Save.capture(g)
	check(data.packs.has("test.offshore") and Save.restore(data) != null, "Restore a burning pack rig")
	data.ruins[0].burn += 1
	check(Save.restore(data) == null, "Reject an impossibly long fire")
	Buildings.use_packs(previous)
