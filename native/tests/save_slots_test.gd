extends SceneTree
## Exercise slot metadata and recovery using isolated files and map directories.
const Store = preload("res://app/city_store.gd")
const Maps = preload("res://kernel/maps.gd")
const Mission = preload("res://game/mission.gd")
const City = preload("res://game/city.gd")
const Terrain = preload("res://game/terrain.gd")
var passed := 0
var failed := 0


func _check(ok: bool, reason: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(reason)


func _legacy(file: String, data: Dictionary) -> void:
	var out := FileAccess.open(file, FileAccess.WRITE)
	out.store_var(data, false)
	out.close()


func _initialize() -> void:
	var scratch := DirAccess.create_temp("ironvale_slots")
	var folder := scratch.get_current_dir()
	var maps := Maps.new("res://maps", folder.path_join("maps"))
	var store := Store.new(folder.path_join("city.iv"))
	var game := Mission.new({}, Mission.IDLE, true)
	var slots := store.list_slots()
	_check(slots.size() == 5, "Expected five manual save slots")
	for i in slots.size():
		_check(slots[i].slot == i and not slots[i].occupied and not slots[i].valid, "Incorrect empty slot")
	_check(store.resume({}, maps) == null and store.message.contains("empty"), "Missing save needs an explanation")
	for slot in [-1, Store.SLOT_COUNT, 999999]:
		_check(not store.exists(slot) and not store.save(game, slot), "Invalid slot wrote a file")
		_check(store.resume({}, maps, slot) == null and not store.message.is_empty(), "Invalid slot loaded a game")
	_check(scratch.get_files().is_empty(), "Invalid slot created a file")

	# A pre-map, pre-mode city has no new metadata or checksum.
	var old := City.capture(game)
	for key in ["map_id", "map_digest", "map_name", "no_rush", "phase", "hauling", "battle", "tank_path"]:
		old.erase(key)
	_legacy(store.path, old)
	var legacy := store.list_slots()[0]
	_check(store.exists() and legacy.valid and legacy.map == "Twin Lakes", "Legacy city not recognized in slot one")
	_check(legacy.phase == "prep" and legacy.mode == "No Rush", "Legacy defaults changed")
	_check(legacy.saved_usec == legacy.saved_at * 1000000, "Old save lost its chronological position")
	_check(store.resume({}, maps) != null and store.message.is_empty(), "Could not restore an original city")
	var original := FileAccess.get_file_as_bytes(store.path)
	for i in range(1, Store.SLOT_COUNT):
		game.credits += 321
		_check(store.save(game, i) and store.exists(i), "Cannot create slot %d" % i)
	_check(FileAccess.get_file_as_bytes(store.path) == original, "A new slot overwrote the original")
	_check(scratch.get_files().size() == Store.SLOT_COUNT, "Incomplete write left a temporary file")
	slots = store.list_slots()
	for i in slots.size():
		var entry := slots[i]
		_check(entry.slot == i and entry.valid and entry.occupied and entry.saved_at > 0, "Missing slot metadata")
		_check(entry.wave == 1 and entry.buildings == 5 and entry.credits == 850 + i * 321, "Wrong summary totals")
		if i > 1:
			_check(entry.saved_usec > slots[i-1].saved_usec, "Quick successive saves lost their order")
		var loaded := store.resume({}, maps, i)
		_check(loaded != null and loaded.credits == entry.credits, "Slots are not independent")
	_check(store.save(game) and store.resume({}, maps).credits == game.credits, "Default slot did not update")
	var classic := Mission.new()
	_check(store.save(classic, 1), "Could not save a Classic game")
	var classic_entry := store.list_slots()[1]
	_check(classic_entry.mode == "Classic" and classic_entry.phase == "prep", "Incorrect Classic summary")
	var restored := store.resume({}, maps, 1)
	_check(restored != null and not restored.no_rush, "Wrong game mode after loading")
	_check(classic.start_wave().is_empty() and store.save(classic, 1), "Could not save during combat")
	_check(store.list_slots()[1].phase == "combat", "Missing combat status")
	var battle := store.resume({}, maps, 1)
	_check(battle != null and not battle.no_rush and battle.phase == "combat" and battle.enemies.size() == 3, "Classic assault did not resume")
	classic.phase = "lost"
	_check(not store.save(classic, 1) and store.list_slots()[1].phase == "combat", "Failed save replaced a game")

	# Listing must never rebind terrain, even with a different valid map.
	var twin := Terrain.current
	Terrain.use_map(maps.find("highland-reach"))
	var big := Mission.new({}, Mission.IDLE, true)
	_check(store.save(big, 3), "Could not save Highland Reach")
	Terrain.use_map(twin)
	var revision := Terrain.revision
	_check(store.list_slots()[3].map == "Highland Reach" and Terrain.revision == revision, "Listing applied a saved map")
	var empty := Maps.new(folder.path_join("absent"), folder.path_join("maps"))
	_check(store.resume({}, empty, 3) == null and store.message.contains("original map"), "Missing map not explained")
	_check(Terrain.revision == revision, "Missing map changed the active mission")
	_check(store.resume({}, maps, 3) != null and Terrain.current.id == "highland-reach", "Loading did not bind Highland Reach")
	Terrain.use_map(twin)

	# A bad layout can pass a fast metadata check. Restoring it must still
	# validate against the map and restore the live map binding on failure.
	var bad := City.capture(game)
	bad.layout[1][0] = "unknown.structure"
	_legacy(store.path, bad)
	Terrain.use_map(maps.find("highland-reach"))
	_check(store.resume({}, maps) == null and Terrain.current.id == "highland-reach", "Failed load lost live map")
	Terrain.use_map(twin)
	for key in ["map_id", "map_name", "credits", "phase", "no_rush", "layout", "wave", "saved_usec"]:
		bad = City.capture(game)
		bad[key] = Vector2.ZERO
		_legacy(store.path, bad)
		_check(not store.list_slots()[0].valid and store.resume({}, maps) == null, "Malformed %s accepted" % key)
	_corruption(store, maps, game, scratch)
	print("Save slots: %d passed, %d failed" % [passed,failed])
	quit(1 if failed else 0)


func _corruption(store: Store, maps: Maps, game: Mission, scratch: DirAccess) -> void:
	var isolated := Store.new(scratch.get_current_dir().path_join("damage.iv"))
	_check(isolated.save(game), "Could not prepare corruption test")
	var bytes := FileAccess.get_file_as_bytes(isolated.path)
	bytes[bytes.size() / 2] ^= 1
	var out := FileAccess.open(isolated.path, FileAccess.WRITE)
	out.store_buffer(bytes)
	out.close()
	var broken := isolated.list_slots()[0]
	_check(broken.occupied and not broken.valid, "A damaged file was offered as an empty or healthy slot")
	_check(isolated.resume({}, maps) == null and isolated.message.contains("damaged"), "Corrupt save was loaded")
	_check(isolated.save(game) and isolated.resume({}, maps) != null, "Could not recover an occupied slot")
	var backups := Array(scratch.get_files()).filter(func(name: String): return name.begins_with("damage.iv.damaged-"))
	_check(backups.size() == 1 and FileAccess.get_file_as_bytes(scratch.get_current_dir().path_join(backups[0])) == bytes, "Damaged bytes were lost")

	var before := FileAccess.get_file_as_bytes(isolated.path)
	scratch.make_dir("damage.iv.new")
	_check(not isolated.save(game) and not isolated.message.is_empty(), "A blocked temporary file was ignored")
	_check(FileAccess.get_file_as_bytes(isolated.path) == before, "Failed save destroyed an existing game")
	out = FileAccess.open(store.path, FileAccess.WRITE)
	out.store_32(0xffffffff)
	out.store_64(0)
	out.close()
	_check(not store.list_slots()[0].valid and store.resume({}, maps) == null, "Oversized length prefix was accepted")
