extends RefCounted
## How loud the player wants the music and the effects, from 0 to 1, kept between games.
const STEPS := 10

var volumes := {"music": 0.8, "effects": 1.0}
var _path: String


func _init(path := "user://sound.json") -> void:
	_path = path


func restore() -> void:
	if not FileAccess.file_exists(_path):
		return
	var saved = JSON.parse_string(FileAccess.get_file_as_string(_path))
	if typeof(saved) != TYPE_DICTIONARY:
		return
	for key: String in volumes:
		if typeof(saved.get(key)) in [TYPE_FLOAT, TYPE_INT]:
			volumes[key] = clampf(saved[key], 0.0, 1.0)


func set_step(key: String, step: int) -> void:
	if not volumes.has(key):
		return
	volumes[key] = clampi(step, 0, STEPS) / float(STEPS)
	# A volume that can't be saved still counts until the game is closed.
	var file := FileAccess.open(_path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(volumes))
