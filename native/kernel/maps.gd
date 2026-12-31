extends RefCounted
## A catalog of local, data-only battlefield definitions. Discovery validates
## files without changing the active mission, even when a map is rejected.
const MapDefinition = preload("res://contracts/map_definition.gd")
const DEFAULT := preload(MapDefinition.DEFAULT_PATH)
const API := MapDefinition.API
const DEFAULT_ID := MapDefinition.DEFAULT_ID
const MAX_BYTES := MapDefinition.MAX_BYTES
const LIMITS := MapDefinition.LIMITS
const OUTPOST_RADII := MapDefinition.OUTPOST_RADII
var items: Array[Dictionary] = []
var errors: Array[String] = []
var installed_id := ""
var _bundled_root: String
var _user_root: String


func _init(bundled_root := "res://maps", user_root := "user://maps") -> void:
	_bundled_root = bundled_root
	_user_root = user_root


static func default_map() -> Dictionary:
	var data := MapDefinition.decode(DEFAULT.data)
	data.origin = "Bundled"
	return data


func folder() -> String:
	var absolute := ProjectSettings.globalize_path(_user_root)
	if DirAccess.make_dir_recursive_absolute(absolute) != OK:
		errors.append("Unable to create the maps folder")
		return ""
	return absolute


func find(id: String) -> Dictionary:
	for item in items:
		if item.id == id:
			return item
	return {}


func discover() -> void:
	items.clear()
	errors.clear()
	_scan(_bundled_root, "Bundled")
	if not folder().is_empty():
		_scan(_user_root, "Local")


func _scan(root: String, origin: String) -> void:
	if not DirAccess.dir_exists_absolute(root):
		return
	var dir := DirAccess.open(root)
	if not dir:
		errors.append("Unable to open %s maps" % origin)
		return
	var files := dir.get_files()
	files.sort()
	for filename in files:
		if filename.get_extension().to_lower() != "json":
			continue
		var item := _read(root.path_join(filename))
		var label := "%s / %s" % [origin, filename]
		if item.has("error"):
			errors.append(label + " — " + item.error)
		elif not find(item.id).is_empty():
			errors.append(label + " — duplicate map id '%s'" % item.id)
		else:
			item.origin = origin
			if item.id == DEFAULT_ID:
				items.push_front(item)
			else:
				items.append(item)


static func _read(path: String, keep_source := false) -> Dictionary:
	if path.get_extension().to_lower() != "json":
		return {"error": "Choose a .json map file"}
	var parent := DirAccess.open(path.get_base_dir())
	if not parent or parent.is_link(path.get_file()):
		return {"error": "Inaccessible or linked map file"}
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return {"error": "Unable to open map file"}
	if file.get_length() > MAX_BYTES:
		return {"error": "Map exceeds 128 KiB"}
	var text := file.get_as_text()
	var data := parse(text)
	if keep_source and not data.has("error"):
		data.source = text
	return data


func install(path: String) -> String:
	installed_id = ""
	var data := _read(path, true)
	if data.has("error"):
		return data.error
	discover()
	if not find(data.id).is_empty():
		return "Map id '%s' already installed" % data.id
	var dir := DirAccess.open(_user_root)
	if not dir:
		return "Unable to open the maps folder"
	var name: String = data.id + ".json"
	var temp := name + ".new"
	for entry in [name, temp]:
		if dir.file_exists(entry) or dir.dir_exists(entry) or dir.is_link(entry):
			return "Map filename already in use"
	var pending := _user_root.path_join(temp)
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if not file:
		return "Unable to create the map"
	var wrote := file.store_string(data.source)
	file.close()
	if not wrote or dir.file_exists(name) or dir.is_link(name) or dir.rename(temp, name) != OK:
		dir.remove(temp)
		return "Unable to install the map"
	discover()
	if find(data.id).is_empty():
		return "The map could not be read after installation"
	installed_id = data.id
	return ""


static func parse(text: String) -> Dictionary:
	return MapDefinition.parse(text)
