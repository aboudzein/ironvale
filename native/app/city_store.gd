extends RefCounted
## Single manual save slot. Write and read back a sibling file before replacing it.
const City = preload("res://game/city.gd")
const Mission = preload("res://game/mission.gd")
const Terrain = preload("res://game/terrain.gd")
const Maps = preload("res://kernel/maps.gd")
var path: String
var message := ""


func _init(file := "user://city.iv") -> void:
	path = file


func exists() -> bool:
	return FileAccess.file_exists(path)


func save(game) -> bool:
	var data := City.capture(game)
	if data.is_empty():
		return false
	var temp := path + ".new"
	var out := FileAccess.open(temp, FileAccess.WRITE)
	if not out:
		return false
	out.store_var(data, false)
	out.flush()
	var ok := out.get_error() == OK
	out.close()
	if ok and _read(temp) == data:
		return DirAccess.rename_absolute(temp, path) == OK
	DirAccess.remove_absolute(temp)
	return false


func _read(file: String) -> Dictionary:
	if not FileAccess.file_exists(file):
		return {}
	var input := FileAccess.open(file, FileAccess.READ)
	if not input or input.get_length() < 8 or input.get_length() > 8 * 1024 * 1024:
		return {}
	var value: Variant = input.get_var(false)
	return value if value is Dictionary else {}


func resume(extras: Dictionary, catalog := Maps.new()) -> Mission:
	message = "Could not load this city. Check enabled extensions and save version."
	var data := _read(path)
	if data.is_empty() or not data.get("map_id", "twin-lakes") is String:
		return null
	catalog.discover()
	var item := catalog.find(data.get("map_id", "twin-lakes"))
	if item.is_empty() or data.get("map_digest", item.digest) != item.digest:
		message = "City needs its original map. Import it in New Skirmish first."
		return null
	var before := Terrain.current
	Terrain.use_map(item)
	var restored := City.restore(data, extras)
	if not restored:
		Terrain.use_map(before)
	else:
		message = ""
	return restored
