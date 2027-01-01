extends RefCounted
## The registry owns discovery and preferences. Each mission gets an isolated snapshot.

const Manifest := preload("res://kernel/manifest.gd")
const FILE_NAME := "extension.json"

var packs: Array[Dictionary] = []
var errors: Array[String] = []
var _bundled_root: String
var _user_root: String
var _settings_path: String
var _preferences := {}


func _init(bundled_root := "res://extensions", user_root := "user://extensions",
		settings_path := "user://extensions.json") -> void:
	_bundled_root = bundled_root
	_user_root = user_root
	_settings_path = settings_path


func folder() -> String:
	var absolute := ProjectSettings.globalize_path(_user_root)
	if DirAccess.make_dir_recursive_absolute(absolute) != OK:
		errors.append("Unable to create the extensions folder")
		return ""
	return absolute


func discover() -> void:
	packs.clear()
	errors.clear()
	_preferences.clear()
	if FileAccess.file_exists(_settings_path):
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(_settings_path)) == OK and typeof(json.data) == TYPE_DICTIONARY:
			for key in json.data:
				if typeof(json.data[key]) == TYPE_BOOL:
					_preferences[key] = json.data[key]
		else:
			errors.append("Unreadable extension settings, using defaults")
	var seen := {}
	_scan(_bundled_root, "Bundled", seen)
	if not folder().is_empty():
		_scan(_user_root, "Local", seen)


func _scan(root: String, origin: String, seen: Dictionary) -> void:
	if not DirAccess.dir_exists_absolute(root):
		return
	var directory := DirAccess.open(root)
	if directory == null:
		errors.append("%s extensions folder is inaccessible" % origin)
		return
	# Enumerated direct children, fixed filenames and no links keep manifests inside the pack.
	var children := directory.get_directories()
	children.sort()
	for child in children:
		var label := "%s / %s" % [origin, child]
		if directory.is_link(child):
			errors.append(label + " — linked folders are unsupported")
			continue
		var path := root.path_join(child)
		var source := DirAccess.open(path)
		if source == null or source.is_link(FILE_NAME):
			errors.append(label + " — inaccessible or linked manifest")
			continue
		var file := FileAccess.open(path.path_join(FILE_NAME), FileAccess.READ)
		if file == null:
			errors.append(label + " — missing extension.json")
			continue
		if file.get_length() > Manifest.MAX_BYTES:
			errors.append(label + " — manifest exceeds 64 KiB")
			continue
		var pack := Manifest.parse(file.get_as_text())
		if pack.has("error"):
			errors.append(label + " — " + pack.error)
			continue
		if seen.has(pack.id):
			errors.append(label + " — duplicate pack id '%s'" % pack.id)
			continue
		seen[pack.id] = true
		pack.enabled = _preferences.get(pack.id, true)
		pack.origin = origin
		packs.append(pack)


func set_enabled(id: String, enabled: bool) -> void:
	for pack in packs:
		if pack.id != id:
			continue
		if pack.enabled == enabled:
			return
		var next := _preferences.duplicate()
		next[id] = enabled
		if not _save(next):
			errors.append("Cannot save extension settings")
			return
		_preferences = next
		pack.enabled = enabled
		return
	errors.append("Unknown extension '%s'" % id)


func _save(next: Dictionary) -> bool:
	# Replace only after a complete write so an interrupted save preserves earlier choices.
	var pending := _settings_path + ".new"
	var directory := DirAccess.open(pending.get_base_dir())
	if directory == null or directory.is_link(pending.get_file()):
		return false
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return false
	var wrote := file.store_string(JSON.stringify(next))
	file.close()
	if wrote and DirAccess.rename_absolute(pending, _settings_path) == OK:
		return true
	DirAccess.remove_absolute(pending)
	return false


func structures() -> Dictionary:
	var catalog := {}
	for pack in packs:
		if pack.enabled:
			catalog.merge(pack.structures.duplicate(true))
	return catalog


func tips() -> Array[String]:
	var messages: Array[String] = []
	for pack in packs:
		if pack.enabled:
			messages.append_array(pack.tips)
	return messages


## Called before changing maps or installing rules. Only the enabled snapshot
## can satisfy a requirement. The full list lets us explain a disabled pack.
static func missing_pack(data: Dictionary, extras: Dictionary, installed: Array = []) -> String:
	var required: Variant = data.get("packs", {})
	if not required is Dictionary:
		return "This save has damaged extension details."
	for kind in required:
		var need: Variant = required[kind]
		if not Manifest.valid_requirement(kind, need):
			return "This save has damaged extension details."
		var id: String = kind.get_slice(".", 0)
		var version: String = extras.get(kind, {}).get("pack_version", "")
		if version == need.version:
			continue
		var enabled := true
		for pack in installed:
			if pack.id == id:
				version = pack.version
				enabled = pack.enabled
				break
		var label := "%s v%s" % [need.name, need.version]
		if version.is_empty():
			return "Install %s and rescan Extensions to load this save." % label
		if version != need.version:
			return "This save needs %s. You have v%s." % [label, version]
		if not enabled:
			return "Enable %s in Extensions to load this save." % label
		return "Reinstall %s. It lacks %s." % [label, kind]
	return ""
