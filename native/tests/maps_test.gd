extends SceneTree
## Exercise map files and map swaps without touching the player's maps folder.
const City = preload("res://game/city.gd")
const Maps = preload("res://kernel/maps.gd")
const Terrain = preload("res://game/terrain.gd")
const Mission = preload("res://game/mission.gd")
const Deployment = preload("res://game/deployment.gd")
var passed := 0
var failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(message)


func _initialize() -> void:
	var scratch := DirAccess.create_temp("ironvale_maps")
	var root_dir := scratch.get_current_dir()
	var maps := Maps.new("res://maps", root_dir.path_join("installed"))
	maps.discover()
	_check(maps.errors.is_empty() and maps.items.size() >= 2, "Shipped maps must pass discovery")
	_check(maps.items[0].id == Maps.DEFAULT_ID and Terrain.current.id == Maps.DEFAULT_ID, "Twin Lakes must remain first and active")
	_check(Terrain.current.digest == maps.items[0].digest and Maps.default_map().digest == Terrain.current.digest, "Preloaded map differs from the on-disk version")
	_check(Terrain.WORLD == Vector2(3840, 2560) and Terrain.START[0] == Vector2(1920, 1280), "Original layout changed")
	_check(Terrain.ROADS.size() == 6 and Terrain.LAKES.size() == 7, "Lost authored features")
	_groves()
	_switch(maps)
	_validation()
	for path in OS.get_cmdline_user_args():
		_example(maps, path)
	_install(maps, root_dir)
	print("Maps: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _groves() -> void:
	var grove := Vector2(Terrain.GROVES[2].x, Terrain.GROVES[2].y)
	var game := Mission.new({}, Mission.IDLE, true)
	_check(not Terrain.blocked(grove, 58.0) and game.order(grove) == "", "Trees should allow orders")
	game.update(10)
	_check(game.tank.pos == grove, "Vanguard could not reach the grove")
	_check(game.order(Terrain.TANK_START) == "", "Vanguard could not leave the grove")
	game.update(10)
	_check(game.build("cannon", grove) == "", "Trees should clear for buildings")
	_check(Terrain.blocked(Vector2(Terrain.ROCKS[0].x, Terrain.ROCKS[0].y), 5), "Boulders remain solid")


func _switch(maps: Maps) -> void:
	var original := Terrain.current
	var version := Terrain.revision
	Terrain.use_map(maps.items[0])
	_check(Terrain.revision == version, "Reselecting the same map invalidated caches")
	var large := maps.find("highland-reach")
	_check(not large.is_empty() and large.world == Vector2(11520,7680), "Missing Highland Reach")
	if large.is_empty():
		return
	Terrain.use_map(large)
	_check(Terrain.revision == version + 1 and Terrain.WORLD == large.world, "Map bounds did not change")
	_check(Terrain.current.starts.size() == 4 and Terrain.current.digest != original.digest, "Missing spawn slots or identity")
	_check(Terrain.blocked(Terrain.WORLD, 0) and Terrain.blocked(Vector2(-1, 2000), 0), "Map border should remain solid")
	_check(Terrain.ore_bonus(Terrain.ORE.back()) == Terrain.ORE_BONUS, "Missing ore on the large battlefield")
	for p in large.starts:
		_check(Deployment.problem(p).is_empty(), "Proposed HQ start is invalid at %s" % p)
		var fresh := Mission.new({}, p, true)
		_check(fresh.deployment_error.is_empty() and fresh.buildings[0].pos == p, "Enemy approaches cannot reach %s" % p)
	var outpost := Mission.new({}, Mission.IDLE, true)
	_check(outpost.deployment_error.is_empty() and outpost.tank.pos == large.tank_start, "Large outpost needs all routes open")
	_check(outpost.order(large.starts[2]) == "", "Vanguard cannot explore beyond the old map bounds")
	outpost.update(45)
	_check(outpost.intel.visible(large.starts[2]), "Could not scout the far side of Highland Reach")
	Terrain.use_map(original)
	_check(Terrain.revision == version + 2 and Terrain.START[0] == Vector2(1920,1280), "Restoring Twin Lakes left a stale map")
	_check(not Terrain.inside(large.starts[2]) and Mission.new().deployment_error == "", "Stale route or collision cache after restoring Twin Lakes")


func _validation() -> void:
	var raw: Dictionary = Terrain.DEFAULT.data.duplicate(true)
	var same := Maps.parse(JSON.stringify(raw, "   ", true))
	_check(same.digest == Terrain.current.digest, "Whitespace or key order changed the digest")
	raw.ore[0][0] += 10
	_check(Maps.parse(JSON.stringify(raw)).digest != same.digest, "Landmark edits must change the map identity")
	for patch in [{"api": 2}, {"id": "../mod"}, {"name": "[b]"}, {"world": [1919, 1400]},
			{"world": [20000, 10000]}, {"world": [10000, 1300]}, {"start": []}, {"fronts": []},
			{"starts": [[900000, 1400]]}, {"starts": [raw.fronts[1]]}, {"tank_start": raw.start[0]},
			{"ore": [[100, "bad"]]}, {"groves": [[220,220,99999]]}, {"rocks": [[450,450,0]]},
			{"lakes": [1000]}, {"lakes": [0, 0]}, {"roads": [[]]}, {"roads": [[[55,55],[55,55]]]},
			{"edges": [[1920, 1280, 120, 100]]}, {"script": "res://code.gd"}]:
		var bad := raw.duplicate(true)
		bad.merge(patch, true)
		_check(Maps.parse(JSON.stringify(bad)).has("error"), "Invalid map accepted %s" % patch)
	_check(Maps.parse("[1,2]").has("error") and Maps.parse("{").has("error"), "Invalid JSON accepted")
	_check(Maps.parse(" ".repeat(Maps.MAX_BYTES + 1)).has("error"), "Oversized map accepted")


func _write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()


func _install(maps: Maps, root_dir: String) -> void:
	var source := root_dir.path_join("candidate.json")
	var file := maps.folder().path_join("local-basin.json")
	var raw: Dictionary = Terrain.DEFAULT.data.duplicate(true)
	raw.id = "local-basin"
	raw.name = "Local Basin"
	raw.world = [4721, 2903]
	var text := JSON.stringify(raw)
	_write(source, text)
	_check(maps.install(source) == "" and maps.installed_id == raw.id, "Valid local file could not be imported")
	_check(FileAccess.get_file_as_string(file) == text and maps.find(raw.id).world == Vector2(4721, 2903), "Failed to preserve an independently sized map")
	var original := Terrain.current
	Terrain.use_map(maps.find(raw.id))
	_check(not Terrain.blocked(Vector2(4600, 2800), 40), "Last partial bucket did not work")
	Terrain.use_map(original)
	raw.name = "Conflicting id"
	_write(source, JSON.stringify(raw))
	_check(maps.install(source) != "" and maps.installed_id.is_empty() and FileAccess.get_file_as_string(file) == text, "Conflicting import replaced the original")
	_write(source, "bad")
	_check(maps.install(source) != "", "Imported malformed data")
	raw.id = "reserved"
	var reserved := maps.folder().path_join("reserved.json")
	_write(reserved, "existing file")
	_write(source, JSON.stringify(raw))
	_check(maps.install(source) != "" and FileAccess.get_file_as_string(reserved) == "existing file", "Overwrote an unreadable map with the same filename")
	DirAccess.remove_absolute(reserved)
	var link := root_dir.path_join("linked.json")
	if DirAccess.open(root_dir).create_link(source, link) == OK:
		_check(maps.install(link) != "", "Imported a linked file")
		DirAccess.remove_absolute(link)
	_write(maps.folder().path_join("broken.json"), "bad")
	_write(maps.folder().path_join("duplicate.json"), JSON.stringify(Terrain.DEFAULT.data))
	_write(maps.folder().path_join("ignored.gd"), "This is never executed")
	maps.discover()
	_check(maps.errors.size() == 2 and maps.find("local-basin").origin == "Local", "Bad maps interfered with valid maps")
	_check(maps.find(Maps.DEFAULT_ID).origin == "Bundled" and Terrain.current.digest == original.digest, "Discovery overrode the active map")
	_check(maps.install("res://maps/twin-lakes.json") != "", "Bundled map id was overwritten")


func _example(maps: Maps, path: String) -> void:
	var error := maps.install(path)
	_check(error.is_empty(), "Cannot import %s. %s" % [path, error])
	if not error.is_empty():
		return
	var original := Terrain.current
	var example := maps.find(maps.installed_id)
	Terrain.use_map(example)
	var sites: Array = example.starts.duplicate()
	sites.append(Mission.IDLE)
	for point: Vector2 in sites:
		var game := Mission.new({}, point, true)
		_check(game.deployment_error.is_empty(), "Invalid example start at %s" % point)
		if not game.deployment_error.is_empty():
			continue
		_check(City.restore(City.capture(game), {}) != null, "Cannot restore %s at %s" % [example.name, point])
		_check(game.start_wave() == "", "Cannot start a wave on %s" % example.name)
		game.update(300)
		_check(game.phase == "prep" and game.wave == 2, "Enemy convoy failed to arrive on %s" % example.name)
	Terrain.use_map(original)
