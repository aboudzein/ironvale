extends RefCounted
## Local manual saves. Slot zero keeps the original city.iv location.
const City = preload("res://game/city.gd")
const Mission = preload("res://game/mission.gd")
const Terrain = preload("res://game/terrain.gd")
const Maps = preload("res://kernel/maps.gd")
const SLOT_COUNT := 5
const MAX_BYTES := 8 * 1024 * 1024
const CHECKSUM_BYTES := 32

var path: String
var message := ""


func _init(file := "user://city.iv") -> void:
	path = file


func _file(slot: int) -> String:
	if slot < 0 or slot >= SLOT_COUNT:
		return ""
	if slot == 0:
		return path
	return "%s-%d.%s" % [path.get_basename(), slot + 1, path.get_extension()]


func exists(slot: int = 0) -> bool:
	var file := _file(slot)
	return not file.is_empty() and FileAccess.file_exists(file)


func list_slots() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for slot in SLOT_COUNT:
		var entry := {
			"slot": slot, "occupied": exists(slot), "valid": false, "map": "",
			"mode": "", "phase": "prep", "wave": 0, "credits": 0, "buildings": 0,
			"saved_at": 0, "saved_usec": 0,
		}
		entries.append(entry)
		if not entry.occupied:
			continue
		var file := _file(slot)
		entry.saved_at = FileAccess.get_modified_time(file)
		var data := _read(file)
		if not _valid_header(data):
			continue
		entry.saved_usec = data.get("saved_usec", entry.saved_at * 1000000)
		# Reading the list never binds another battlefield or runs extensions.
		var id: String = data.get("map_id", Maps.DEFAULT_ID)
		entry.map = data.get("map_name", id.replace("-", " ").capitalize())
		entry.mode = "No Rush" if data.get("no_rush", true) else "Classic"
		entry.phase = data.get("phase", "prep")
		entry.wave = data.wave
		entry.credits = data.credits
		entry.buildings = data.layout.size()
		entry.valid = true
	return entries


func _valid_header(data: Dictionary) -> bool:
	if not data.get("version") is int or data.version != City.VERSION:
		return false
	if not data.get("layout") is Array or data.layout.is_empty() or data.layout.size() > 1024:
		return false
	if not data.get("industry") is Dictionary or not data.get("army") is Array or not data.get("explored") is PackedByteArray:
		return false
	if not data.get("wave") is int or data.wave < 1 or data.wave > Mission.WAVE_COUNT:
		return false
	if not data.get("credits") is int or data.credits < 0 or data.credits > 2147483647:
		return false
	if not data.get("no_rush", true) is bool or data.get("phase", "prep") not in ["prep", "combat"]:
		return false
	if data.has("saved_usec") and (not data.saved_usec is int or data.saved_usec < 1):
		return false
	if data.has("map_id") or data.has("map_digest"):
		if not data.get("map_id") is String or not data.get("map_digest") is String:
			return false
		if data.map_id.is_empty() or data.map_id.length() > 40 or data.map_digest.length() != 64:
			return false
	if data.has("map_name") and (not data.map_name is String or data.map_name.is_empty() or data.map_name.length() > 40):
		return false
	return true


func save(game, slot: int = 0) -> bool:
	var file := _file(slot)
	if file.is_empty():
		message = "Choose a valid save slot."
		return false
	var data := City.capture(game)
	if data.is_empty():
		message = "You cannot save this game right now."
		return false
	data.map_name = Terrain.current.name
	# Filesystem modification times only distinguish whole seconds. Continue
	# also needs the order of two saves made in the same second.
	data.saved_usec = int(Time.get_unix_time_from_system() * 1000000)
	message = "Could not save the game. Check available disk space."
	var temp := file + ".new"
	var directory := DirAccess.open(file.get_base_dir() if not file.get_base_dir().is_empty() else ".")
	if not directory or directory.is_link(temp.get_file()) or directory.is_link(file.get_file()):
		return false
	var out := FileAccess.open(temp, FileAccess.WRITE)
	if not out:
		return false
	# Retain the old length-prefixed Variant and append a checksum so we can
	# reject damaged payloads before decoding. Never encode objects.
	var bytes := var_to_bytes(data)
	out.store_32(bytes.size())
	out.store_buffer(bytes)
	out.store_buffer(_checksum(bytes))
	out.flush()
	var ok := out.get_error() == OK
	out.close()
	if not ok or _read(temp) != data:
		DirAccess.remove_absolute(temp)
		return false
	# Even after explicit overwrite confirmation, preserve an unreadable file.
	if exists(slot) and not _valid_header(_read(file)):
		var backup := "%s.damaged-%d" % [file, Time.get_unix_time_from_system()]
		if FileAccess.file_exists(backup) or DirAccess.copy_absolute(file, backup) != OK:
			message = "Could not back up this damaged save. Choose another slot."
			DirAccess.remove_absolute(temp)
			return false
	if DirAccess.rename_absolute(temp, file) != OK:
		DirAccess.remove_absolute(temp)
		return false
	message = ""
	return true


static func _checksum(bytes: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish()


func _read(file: String) -> Dictionary:
	if not FileAccess.file_exists(file):
		return {}
	var input := FileAccess.open(file, FileAccess.READ)
	if not input or input.get_length() < 12 or input.get_length() > MAX_BYTES:
		return {}
	var size := input.get_32()
	var trailer := input.get_length() - 4 - size
	if size < 8 or trailer not in [0, CHECKSUM_BYTES]:
		return {}
	var bytes := input.get_buffer(size)
	if bytes.size() != size or bytes.decode_u32(0) != TYPE_DICTIONARY:
		return {}
	if trailer == CHECKSUM_BYTES and _checksum(bytes) != input.get_buffer(CHECKSUM_BYTES):
		return {}
	var value: Variant = bytes_to_var(bytes)
	return value if value is Dictionary else {}


func resume(extras: Dictionary, catalog := Maps.new(), slot: int = 0) -> Mission:
	if _file(slot).is_empty():
		message = "Choose a valid save slot."
		return null
	if not exists(slot):
		message = "This slot is empty."
		return null
	var data := _read(_file(slot))
	if not _valid_header(data):
		message = "This save is damaged or uses an unsupported version."
		return null
	catalog.discover()
	var item := catalog.find(data.get("map_id", Maps.DEFAULT_ID))
	if item.is_empty() or data.get("map_digest", item.digest) != item.digest:
		message = "This save needs its original map. Import it in New Game first."
		return null
	var before := Terrain.current
	Terrain.use_map(item)
	var restored := City.restore(data, extras)
	if not restored:
		Terrain.use_map(before)
		message = "Could not restore this game. Check enabled extensions and save data."
	else:
		message = ""
	return restored
