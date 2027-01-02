extends "res://tests/every_building_test.gd"
const Industry = preload("res://game/skirmish/commander/industry.gd")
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
	_hostile()
	_messages()
	_play()
	_barrels()
	_relief()
	_guide()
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
	_special_jobs()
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


# Exercise each different field, including optional ones, through the public
# parser. Change one thing in an otherwise playable manifest each time.
func _mutate(data: Dictionary, fields: Dictionary, key: String, required: bool, title: String) -> void:
	var old: Variant = fields[key]
	if required:
		fields.erase(key)
		check(Manifest.parse(JSON.stringify(data)).has("error"), "Missing " + title)
	for value in [null, {}, [], false, -1e25, 1e25, "X".repeat(200), ["res://evil.gd"], [[[]]]]:
		if value is bool and (old is bool or (old is Array and old and old[0] is bool)):
			continue
		if value is Array and value.is_empty() and key in ["needs", "facts", "tips"]:
			continue
		if key == "tips" and value is Array and value and value[0] is String:
			continue  # A path in a tip is just a line of text.
		fields[key] = value
		check(Manifest.parse(JSON.stringify(data)).has("error"), "Accepted %s in %s" % [str(value).left(20), title])
	fields[key] = old


func _hostile() -> void:
	var data := _data([_entry("yard")])
	data.tips = ["Hello"]
	for key in data.keys():
		_mutate(data, data, key, key != "tips", "manifest." + key)
	var seen := {}
	for kind in Schema.MODELS:
		var entry := _entry(kind)
		if kind == "yard":
			entry.health = 1500
			entry.prices = [1000, 800, 1100]
		data = _data([entry])
		for key in entry.keys():
			if not seen.has(key):
				_mutate(data, entry, key, key not in ["short", "health", "prices", "group", "site"], "building." + key)
				seen[key] = true
		for job in entry.jobs.keys():
			var params: Dictionary = entry.jobs[job]
			for key in params.keys():
				var title: String = job + "." + key
				if not seen.has(title):
					_mutate(data, params, key, Schema.LIMITS[job].has(key), title)
					seen[title] = true
			params.script = "user://evil.gd"
			check(_parse([entry]).has("error"), "Script in " + job)
			params.erase("script")
			entry.jobs[job] = []
			check(_parse([entry]).has("error"), "Array in place of " + job)
			entry.jobs[job] = params
	var valid := JSON.stringify(_data([_entry("yard")]))
	for depth in [100, 10000]:
		var deep := "[".repeat(depth) + "0" + "]".repeat(depth)
		check(Manifest.parse(valid.replace("1000", deep)).get("error", "").contains("nesting"), "Deep array")
	for bad in ["1e309", "-1e309", "1.5", "0", "-1", "null", "true", '"res://evil.gd"']:
		check(Manifest.parse(valid.replace("1000", bad)).has("error"), "Invalid price " + bad)
	for field in ["model", "id", "sprite", "script", "pack", "pack_version", "file", "scene", "path", "resource"]:
		var entry := _entry("depot")
		entry[field] = "../outside.gd"
		check(_parse([entry]).has("error"), "Accepted path in " + field)
	check(Manifest.parse(valid + " ".repeat(65536)).has("error"), "Oversized text")
	check(Manifest.parse("é".repeat(33000)).get("error", "").contains("64 KiB"), "Byte limit ignored")
	check(not Manifest.parse(valid.replace("New Works", 'Works {{"'.json_escape() + "{".repeat(12))).has("error"), "Counted braces in a string")
	for patch in [{"needs": ["../../outside"]}, {"needs": ["power", "power"]}, {"jobs": {"script": {}}},
			{"jobs": {"building": {}}}, {"facts": [["SPEED", "script"]]}, {"prices": [[], 10, 30]},
			{"facts": [["HACK", "units"]]}, {"jobs": {"recover": {"replace": "vanguard", "delay": 60}}}]:
		var entry := _entry("yard")
		entry.merge(patch, true)
		check(_parse([entry]).has("error"), "Invalid field " + str(patch))
	for patch in [{"units": ["vanguard"]}, {"units": ["jet"]}, {"units": ["boat"]}, {"units": ["res://evil.gd"]},
			{"lines": [2, 1, 2]}, {"lines": [1, 2]}, {"lines": [1, [2], 3]}, {"lines": [1, 2, 1e25]}]:
		var entry := _entry("factory")
		entry.jobs.produce.merge(patch, true)
		check(_parse([entry]).has("error"), "Invalid production menu " + str(patch))
	var pad := _entry("airfield")
	pad.radius = 80
	check(_parse([pad]).has("error"), "Aircraft can taxi beyond the footprint")
	pad.jobs.pads.spots = [[-20, 20], [-20, -20], [0, 20], [0, -20], [20, 20], [20, -20]]
	pad.radius = 52
	check(_parse([pad]).has("error"), "Hangar door outside the footprint")
	pad.radius = 53
	check(not _parse([pad]).has("error"), "Small airfield fits its door and all six pads")
	for patch in [{"weapon": "torpedo"}, {"look": "res://evil.gd"}, {"look": "flak"}, {"aims": ["hull", "air"]},
			{"minimum": 300}, {"range": [400, -1, 800]}, {"interval": [0.3, 0, 0.2]}, {"rounds": 2}, {"salvo": 2}]:
		var entry := _entry("cannon")
		entry.jobs.weapon.merge(patch, true)
		check(_parse([entry]).has("error"), "Invalid weapon " + str(patch))
	for pair in [["weapon", "radar"], ["weapon", "intercept"], ["silo", "mend"], ["trade", "truck"],
			["scan", "bastion"], ["pads", "intercept"]]:
		var entry := _entry({"weapon": "cannon", "scan": "satellite", "silo": "silo", "trade": "freight", "pads": "airfield"}[pair[0]])
		entry.jobs.merge(_entry({"radar": "radar", "intercept": "interceptor", "mend": "depot", "truck": "refinery", "bastion": "bastion"}[pair[1]]).jobs)
		check(_parse([entry]).has("error"), "Conflicting jobs " + str(pair))


func _relief() -> void:
	const Veil = preload("res://game/skirmish/jobs/veil.gd")
	var scratch := DirAccess.create_temp("ironvale_relief")
	var local := scratch.get_current_dir()
	var folder := local.path_join("relief")
	DirAccess.make_dir_recursive_absolute(folder)
	var path := ProjectSettings.globalize_path("res://").path_join("../examples/relief/extension.json")
	check(DirAccess.copy_absolute(path, folder.path_join("extension.json")) == OK, "Install Frontline Relief")
	var registry := Extensions.new(local.path_join("empty"), local, local.path_join("prefs.json"))
	registry.discover()
	check(not registry.errors and registry.packs.size() == 1, "Discover the sample " + str(registry.errors))
	var kind := "relief.hospital"
	var previous := Buildings.use_packs(registry.structures())
	if not Buildings.spec(kind):
		check(false, "Missing Field Hospital")
		Buildings.use_packs(previous)
		return
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	var g := Game.new({"commander": false})
	var s := g.player
	# Follow the guide on Highland Reach, with the real outpost and budget.
	var home: Vector2 = g.find(s.hq).pos
	var site := home + Vector2(0, 288)
	check(s.credits == 850 and not s.place("barracks", home + Vector2(400, 0)), "Start with Outpost and place Barracks")
	g.update(25)
	check(s.credits >= 650 and not s.problem(kind, site), "The first deliveries pay for the hospital")
	var crew := s.crew_total
	var demand := s.demand
	check(not s.orders.plan(kind, site) and not s.orders.change("auto/reserve/0")
			and not s.orders.change("auto/enabled/on"), "Mark hospital with no cash reserve")
	g.update(1)
	var b: Dictionary = s.buildings.back()
	check(b.kind == kind and b.raising == 1, "Build hospital using standing orders")
	g.update(22)
	check(b.working and s.crew_total == crew + 2 and s.demand == demand + 15, "Ledger totals after construction")
	check(s.orders.report().sites[kind] == {"ready": 1, "count": 1}, "Ledger counts the hospital once")
	var squad := g.spawn(s, "rifle", site - Vector2(220, 0))
	g.refresh(s, true)
	s.credits = 0
	squad.hp -= 15
	Game.Mend.step(g, s)
	check(squad.hp == squad.max_hp - 10 and Veil.covers(s, squad.pos), "Heal and hide away from the Barracks")
	check(not s.switch(b.id) and not b.working and s.crew_total == 4 and not Veil.covers(s, squad.pos), "Switch Off drops cover and crew")
	check(not s.switch(b.id) and b.working and s.crew_total == 6, "Restart the hospital")
	registry.set_enabled("relief", false)
	registry.discover()
	var data := Save.capture(g)
	check(Extensions.missing_pack(data, registry.structures(), registry.packs).contains("Enable Frontline Relief"), "Disabled sample not identified")
	check(b.working and Buildings.spec(kind).name == "Field Hospital", "Rescan changed the running game")
	Buildings.use_packs(registry.structures())
	check(Save.restore(data) == null, "Missing sample loaded")
	registry.set_enabled("relief", true)
	Buildings.use_packs(registry.structures())
	check(Save.restore(data) != null, "Restoring the sample failed")
	var edited := registry.structures()
	edited[kind].merge({"name": "Aid Post", "short": "Aid Post", "price": 450, "color": "f3a154"}, true)
	Buildings.use_packs(edited)
	check(not Extensions.missing_pack(data, edited) and Save.restore(data) != null
			and Buildings.price(kind) == 450, "An unchanged pack version lets old saves use the edited rules")
	edited[kind].pack_version = "1.1.0"
	Buildings.use_packs(edited)
	check(Extensions.missing_pack(data, edited).contains("Install v1.0.0") and Save.restore(data) == null, "Request the published version")
	var sample: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	sample.buildings[0].jobs.mend = {"bays": 1, "reach": [260, 360, 460]}
	check(Manifest.parse(JSON.stringify(sample)).get("error", "").contains("both set reach"), "Two jobs cannot share reach")
	Buildings.use_packs(previous)


func _guide() -> void:
	var guide := FileAccess.get_file_as_string("res://EXTENSIONS.md")
	var example := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../examples/relief/extension.json"))
	check(not example.is_empty() and guide.get_slice("```json\n", 1).get_slice("```", 0) == example, "Guide must paste the tested pack")
	check(guide.contains("building `radius` %d–%d" % Schema.PAD_RADIUS), "Airfield radius limits")
	for model in Schema.MODELS:
		check(guide.contains("| `%s` | %s |" % [model, Buildings.spec(model).name]), "Guide name for " + model)
	var cannon: Variant = JSON.parse_string(guide.get_slice("```json\n", 2).get_slice("```", 0))
	check(cannon == JSON.parse_string(JSON.stringify(Buildings.spec("cannon").jobs)), "Guide gun matches the Cannon")
	var table := guide.get_slice("### Jobs and numeric limits", 1)
	for job in Schema.LIMITS:
		if job in ["wall", "gate"]:
			continue
		if job != "building":
			_job_examples(guide, job)
		var row := table.get_slice("| `%s` | " % job, 1).get_slice("\n", 0)
		for parameter in Schema.LIMITS[job]:
			var bounds: Variant = Schema.LIMITS[job][parameter]
			if not bounds is Array or parameter == "delay?":
				continue
			var key: String = "reach" if job == "recover" else parameter
			var pair := "%s–%s" % bounds
			check(row.contains("`%s` %s" % [key, pair.replace("-", "−")]), "Guide limit for %s.%s %s" % [job, key, pair])


func _job_examples(guide: String, job: String) -> void:
	var section := guide.get_slice("#### `%s` " % job, 1).get_slice("\n#", 0)
	var examples := 0
	for line in section.split("\n"):
		if not line.begins_with("- **"):
			continue
		var title := line.get_slice("**", 1)
		var params: Variant = JSON.parse_string(line.get_slice("`", 1))
		var rule := {}
		for model in Schema.MODELS:
			var spec := Buildings.spec(model)
			if spec.name == title:
				rule = spec.jobs.get(job, {})
				break
		check(not rule.is_empty() and params == JSON.parse_string(JSON.stringify(rule)), "Guide values for " + title + " " + job)
		examples += 1
	check(examples > 0, "Missing example for " + job)
	for field: String in Schema.LIMITS[job]:
		if field not in ["replace?", "delay?"]:
			check(section.contains("`%s`" % field.trim_suffix("?")), "Explain " + job + "." + field)


func _special_jobs() -> void:
	var g := Game.new({"commander": false})
	var s := g.player
	var gun := g.structure(s, "test.coastal", Vector2(1630, 2200))
	var boat := g.spawn(g.rival, "boat", Vector2(2020, 2200))
	var bunker := g.structure(s, "test.bunker", Vector2(1370, 2200))
	for side in g.sides:
		g.refresh(side, true)
	g.rival.intel.remember(g.rival, bunker)
	check(s.in_reach(gun.id) == boat.id, "Pack coastal guns see hulls in range")
	check(g.rival.hostile_guns().any(func(b): return b.id == bunker.id), "Known garrison missing from threats")
	check(Industry._exposed(g.rival, {"pos": bunker.pos + Vector2(300, 0)}), "Union avoids building next to a pack garrison")
	var flak := g.structure(s, "test.flak", Vector2(1130, 2200))
	flak.cooldown = flak.stats.interval
	flak.raising = 2
	g.finish_site(flak)
	g.refresh(s, true)
	check(flak.cooldown == 0.375 and Save.restore(Save.capture(g)) != null, "Upgrade during a longer reload")


func _barrels() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	var entry := _entry("cannon")
	entry.jobs.weapon.minimum = 270
	var extras: Dictionary = _parse([entry]).structures
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://extensions/longbow/extension.json"))
	old.structures[0].sprite = "mortar"
	extras.merge(Manifest.parse(JSON.stringify(old)).structures)
	var previous := Buildings.use_packs(extras)
	var g := Game.new({"commander": false})
	var s := g.player
	for side in g.sides:
		side.researched.append("barrels")
	var gun := g.structure(g.rival, "test.cannon", AT)
	var legacy := g.structure(s, "longbow.battery", AT + Vector2(800, 0))
	var engineer := g.spawn(s, "engineer", AT - Vector2(250, 0))
	for side in g.sides:
		g.refresh(side, true)
	var initial: int = gun.stats.range
	gun.hp = 1
	s.declare_war()
	s.capture([engineer.id], gun.id)
	g.update(2)
	var captured: int = gun.stats.range
	gun.raising = 2
	g.finish_site(gun)
	var upgraded: int = gun.stats.range
	s.researched.append("loaders")
	Game.Research.apply(g, s, "loaders")
	check(gun.owner == s.id and initial == 345 and captured == 345 and upgraded == 368
			and gun.stats.range == 368 and gun.applied == ["barrels", "loaders"]
			and legacy.stats.range == 540, "One Long Barrels bonus through capture, upgrade and another project, none on API 1")
	Buildings.use_packs(previous)


func _messages() -> void:
	for key in ["name", "short", "text", "id"]:
		var entry := _entry("cannon")
		entry[key] = "A".repeat(161)
		var message: String = _parse([entry]).get("error", "")
		var limit: int = {"name": 20, "short": 16, "text": 160, "id": 32}[key]
		check(message.contains("building " + key) and message.contains(str(limit)), "Name the field and limit for " + key)
	for key in ["model", "job", "weapon", "look"]:
		var entry := _entry("cannon")
		match key:
			"model": entry.model = "bogus"
			"job": entry.jobs.bogus = {}
			_: entry.jobs.weapon[key] = "bogus"
		var message: String = _parse([entry]).get("error", "")
		var option: String = {"model": "airfield", "job": "recover", "weapon": "shell", "look": "cannon"}[key]
		check(message.contains(key + " 'bogus'") and message.contains(option), "Suggest an allowed " + key)
	check(Manifest.parse('{“api”: 2}').error.contains("near line 1"), "Point to the vicinity of malformed JSON")
