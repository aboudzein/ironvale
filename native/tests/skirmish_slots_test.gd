extends SceneTree
const Store = preload("res://app/city_store.gd")
const Save = preload("res://game/skirmish/save.gd")
const Game = preload("res://game/skirmish/skirmish.gd")
const Mission = preload("res://game/mission.gd")
const Terrain = preload("res://game/terrain.gd")
const Maps = preload("res://kernel/maps.gd")
var passed := 0
var failed := 0


class Commander:
	var start := 0

	func prepare(g, s) -> void:
		start = g.find(s.hq).level

	func tick(_g, _s) -> void:
		pass

	func snapshot() -> Dictionary:
		return {"start": start}

	func restore(data: Dictionary) -> bool:
		start = data.start
		return true


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _commander(_g, _side) -> Commander:
	return Commander.new()


func _initialize() -> void:
	var scratch := DirAccess.create_temp("ironvale_mixed")
	var folder := scratch.get_current_dir()
	var maps := Maps.new("res://maps", folder.path_join("maps"))
	var store := Store.new(folder.path_join("city.iv"))
	maps.discover()
	check(store.save(Mission.new(), 0) and store.save(Mission.new({}, Mission.IDLE, true), 1), "Wave slots")
	var fixture := "res://tests/fixtures/skirmish-010/war.iv"
	check(DirAccess.copy_absolute(fixture, store._file(2)) == OK, "Import released save")
	var old_hash := FileAccess.get_sha256(store._file(2))
	var converted := store.resume_match({}, maps, 2, _commander)
	check(converted is Game and converted.phase == "combat" and converted.rival.commander.start == 3, "Prepare existing Union base")
	check(FileAccess.get_sha256(store._file(2)) == old_hash, "Conversion leaves the original alone")
	check(store.save(converted, 3), "Save converted match separately")
	check(store.resume_match({}, maps, 3) == null, "Cannot silently discard a commander")
	var copy := store.resume_match({}, maps, 3, _commander)
	check(copy != null and Save.capture(copy) == Save.capture(converted), "Commander restored")
	Terrain.use_map(maps.find("highland-reach"))
	var g := Game.new({"commander": false})
	g.structure(g.player, "wall", Terrain.START[0] + Vector2(0, 350))
	g.structure(g.player, "gate", Terrain.START[0] + Vector2(240, 350))
	g.update(2.125)
	check(store.save(g, 4), "New Skirmish")
	var slots := store.list_slots()
	check(slots.size() == 5 and slots.all(func(row): return row.valid), "Five valid saves")
	check(slots[0].mode == "Classic" and slots[1].mode == "No Rush", "Wave summaries")
	check(slots[2].mode == "Skirmish" and slots[2].phase == "combat" and slots[3].buildings == 6, "Both Skirmish formats")
	check(slots[4].time == g.time and slots[4].map == "Highland Reach" and slots[4].credits == g.player.credits
			and slots[4].buildings == g.player.size and slots[4].phase == "prep", "Time, map and player totals")
	check(store.resume_match({}, maps, 0) is Mission and store.resume_match({}, maps, 1) is Mission, "Wave loader intact")
	check(store.resume({}, maps, 4) is Game and Terrain.current.id == "highland-reach", "Version two selects saved map")
	var previous := FileAccess.get_file_as_bytes(store._file(4))
	var broken := Game.new({"style": "shadow", "rival_size": "medium"})
	var state: Dictionary = broken.rival.commander.state
	for i in state.limit:
		state.plan.pending.append("district")
	check(not store.save(broken, 4) and store.message.contains("Nothing was overwritten"), "Say that the old save is still there")
	check(FileAccess.get_file_as_bytes(store._file(4)) == previous and not FileAccess.file_exists(store._file(4) + ".new"),
			"A rejected plan leaves the original save intact and no temporary file")
	check(store.resume({}, maps, 4) is Game, "The previous save still opens")
	var live := Save.capture(g)
	var raw := store._read(store._file(3))
	raw.player.credits = -1
	_write(store, raw, true)
	check(not store.list_slots()[3].valid and store.resume_match({}, maps, 3, _commander) == null, "Edited header")
	raw.player.credits = 10
	raw.units[0].hp = 0
	_write(store, raw, true)
	check(store.resume_match({}, maps, 3, _commander) == null and Terrain.current.id == "highland-reach", "Rejected body restores terrain")
	check(Save.capture(g) == live, "Live match unchanged")
	_write(store, live, false)
	check(not store.list_slots()[3].valid and store.resume_match({}, maps, 3) == null, "Version two requires checksum")
	_requirements(store, maps, live)
	_pack(store, maps)
	print("Mixed save slots: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _write(store, data: Dictionary, checksum: bool) -> void:
	var out := FileAccess.open(store._file(3), FileAccess.WRITE)
	var bytes := var_to_bytes(data)
	out.store_32(bytes.size())
	out.store_buffer(bytes)
	if checksum:
		out.store_buffer(Store._checksum(bytes))
	out.close()


func _requirements(store, maps, live: Dictionary) -> void:
	var saved := live.duplicate(true)
	saved.packs = {"meteor.heavy": {"name": "Meteor", "version": "2.0.1"}}
	_write(store, saved, true)
	var before := FileAccess.get_sha256(store._file(3))
	var revision := Terrain.revision
	for test in [
		[[], "Install Meteor v2.0.1"],
		[[{"id": "meteor", "enabled": false, "version": "2.0.1"}], "Enable Meteor v2.0.1"],
		[[{"id": "meteor", "enabled": true, "version": "1.0.0"}], "You have v1.0.0"],
	]:
		var row: Dictionary = store.list_slots({}, test[0])[3]
		check(row.valid and row.pack_issue.contains(test[1]), "Explain the requirement in the correct row")
		check(store.resume_match({}, maps, 3, Callable(), test[0]) == null and store.message == row.pack_issue,
				"Opening a slot gives the same advice as the list")
		check(Terrain.revision == revision and FileAccess.get_sha256(store._file(3)) == before,
				"Missing packs must leave both map and slot untouched")
	check(store.list_slots({"meteor.heavy": {"pack_version": "2.0.1"}})[3].pack_issue == "",
			"Matching enabled version clears the message")
	saved.packs = []
	_write(store, saved, true)
	check(store.resume_match({}, maps, 3) == null and store.message.contains("damaged") and Terrain.revision == revision,
			"Damaged pack information cannot enter the map")


func _pack(store, maps) -> void:
	Terrain.use_map(maps.find("twin-lakes"))
	var extras := {"test.launcher": {"sprite": "missile", "damage": 5, "range": 750, "interval": 1.5}}
	# Add an extension site to a released checkpoint. A load must use the
	# installed weapon, even when reading the pre-conversion save format.
	var old: Dictionary = store._read("res://tests/fixtures/skirmish-010/ceasefire.iv")
	old.layout.append(["test.launcher", Vector2(1010.25, 1240.5), 1])
	old.battle.cooldowns.append(0.0)
	_write(store, old, false)
	check(store.resume_match({}, maps, 3) == null, "Missing pack")
	var g = store.resume_match(extras, maps, 3)
	check(g != null and g.player.buildings.back().kind == "test.launcher" and
			g.player.buildings.back().stats.damage == 5, "Convert extension weapon")
	if not g:
		return
	check(store.save(g) and store.resume_match({}, maps) == null, "Never take weapon stats from a file")
	check(g.player.orders.report().sites["test.launcher"].count == 1, "Rejected load retained enabled pack")
	var copy = store.resume_match(extras, maps)
	check(copy != null and Save.capture(copy) == Save.capture(g), "Resume with an enabled pack")
