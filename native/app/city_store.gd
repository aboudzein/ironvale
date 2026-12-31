extends RefCounted
## Single manual save slot. Write and read back a sibling file before replacing it.
const City = preload("res://game/city.gd")
const Mission = preload("res://game/mission.gd")
var path: String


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


func resume(extras: Dictionary) -> Mission:
	return City.restore(_read(path), extras)
