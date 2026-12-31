extends RefCounted
## A catalog of local, data-only battlefield definitions. Discovery validates
## files without changing the active mission, even when a map is rejected.
const Terrain = preload("res://game/terrain.gd")
const API := 1
const DEFAULT_ID := "twin-lakes"
const MAX_BYTES := 131072
const LIMITS := {
	"starts": [1, 8], "start": [5, 5], "fronts": [8, 8],
	"ore": [0, 64], "supplies": [0, 64], "camps": [0, 64],
	"groves": [0, 144], "rocks": [0, 96], "edges": [0, 192],
	"lakes": [0, 64], "roads": [0, 32],
}
const OUTPOST_RADII := [117.0, 58.0, 53.0, 68.0, 77.0]
var items: Array[Dictionary] = []
var errors: Array[String] = []
var installed_id := ""
var _bundled_root: String
var _user_root: String


func _init(bundled_root := "res://maps", user_root := "user://maps") -> void:
	_bundled_root = bundled_root
	_user_root = user_root


static func default_map() -> Dictionary:
	var data := Terrain.decode(Terrain.DEFAULT.data)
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
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return {"error": "Map exceeds 128 KiB"}
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"error": "Invalid JSON on line %d" % json.get_error_line()}
	if not json.data is Dictionary:
		return {"error": "Expected a JSON object"}
	var raw: Dictionary = json.data
	var error := _validate(raw)
	if not error.is_empty():
		return {"error": error}
	var map := Terrain.decode(raw)
	error = _placement_error(map)
	if not error.is_empty():
		return {"error": error}
	return map


static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= low and value <= high


static func _point(row: Variant, world: Vector2, size := 2) -> bool:
	return row is Array and row.size() == size and _number(row[0], 0, world.x) and _number(row[1], 0, world.y)


static func _validate(raw: Dictionary) -> String:
	for key in raw:
		if key not in LIMITS and key not in ["api", "id", "name", "world", "tank_start"]:
			return "Unknown map field '%s'" % key
	if not _number(raw.get("api"), API, API):
		return "Unsupported map API, expected %d" % API
	const LETTERS := "abcdefghijklmnopqrstuvwxyz"
	if not raw.get("id") is String or raw.id.is_empty() or raw.id.length() > 40 or raw.id[0] not in LETTERS:
		return "Invalid map id"
	for character in raw.id:
		if character not in LETTERS + "0123456789-_":
			return "Use lowercase letters, digits, - and _ in the map id"
	if not raw.get("name") is String or raw.name.is_empty() or raw.name.length() > 40 or raw.name.strip_edges() != raw.name:
		return "Invalid map name"
	for character in raw.name:
		if character.unicode_at(0) < 32 or character in "[]":
			return "Invalid map name"
	if not _point(raw.get("world"), Vector2(16384, 12288)) or raw.world[0] < 1920 or raw.world[1] < 1280:
		return "World must be between 1920 × 1280 and 16384 × 12288"
	for side in raw.world:
		if floorf(side) != side:
			return "Use whole numbers for the world size"
	var world := Vector2(raw.world[0], raw.world[1])
	if world.aspect() < 0.75 or world.aspect() > 3.0:
		return "World width must be 0.75 to 3 times the height"
	if not _point(raw.get("tank_start"), world):
		return "Invalid Vanguard position"
	for key in LIMITS:
		var limit: Array = LIMITS[key]
		if not raw.get(key) is Array or raw[key].size() < limit[0] or raw[key].size() > limit[1]:
			return "Expected %d to %d entries in %s" % [limit[0], limit[1], key]
	for key in ["starts", "start", "fronts", "ore", "supplies", "camps"]:
		for row in raw[key]:
			if not _point(row, world):
				return "Invalid or out-of-bounds point in %s" % key
	var forest := 0.0
	for row in raw.groves:
		if not _point(row, world, 3) or not _number(row[2], 20, 250):
			return "Invalid grove, expected [x, y, radius 20–250]"
		forest += row[2] * row[2]
	var relief := 0.0
	for row in raw.edges:
		if not _point(row, world, 4) or not _number(row[2], 12, 1800) or not _number(row[3], 12, 1800):
			return "Invalid edge, expected [x, y, radius_x, radius_y] with radii 12–1800"
		relief += row[2] * row[3]
	if forest > 2300000 or relief > 17000000:
		return "Reduce the overall size of groves or terrain features"
	for row in raw.rocks:
		if not _point(row, world, 3) or not _number(row[2], 12, 110):
			return "Invalid rock, expected [x, y, radius 12–110]"
	var seen := {}
	for i in raw.lakes:
		if not _number(i, 0, raw.edges.size() - 1) or floorf(i) != i or seen.has(i):
			return "Lakes must be unique zero-based edge indices"
		seen[i] = true
	var work := 0.0
	for path in raw.roads:
		if not path is Array or path.size() < 2 or path.size() > 40:
			return "Roads need 2 to 40 points"
		var previous := Vector2.INF
		for row in path:
			if not _point(row, world):
				return "Invalid road point"
			var p := Vector2(row[0], row[1])
			if p == previous:
				return "Repeated road point"
			if previous.is_finite():
				var delta := (p - previous).abs() * Terrain.GROUND
				work += (delta.x + 200.0) * (delta.y + 200.0)
			previous = p
	if work > 120000000:
		return "Shorten roads or divide long diagonals into smaller segments"
	return ""


static func _placement_error(map: Dictionary) -> String:
	var shapes := Terrain.obstacles(map)
	var sites: Array = map.start.duplicate()
	sites.append(map.tank_start)
	var radii := OUTPOST_RADII + [40.0]
	for i in sites.size():
		if Terrain.intersects(sites[i], radii[i], map.world, shapes):
			return "Starting outpost obstructed at index %d" % i
		for j in i:
			if Terrain.distance(sites[i], sites[j]) < radii[i] + radii[j] + 8.0:
				return "Starting outpost overlaps"
	for key in ["fronts", "starts", "supplies", "ore", "camps"]:
		var points: Array = map[key]
		for i in points.size():
			var p: Vector2 = points[i]
			for j in i:
				if Terrain.distance(points[j], p) < 100.0:
					return "Too close together in %s" % key
			if key in ["ore", "camps"]:
				if Terrain.intersects(p, 0.0, map.world, map.edges):
					return "Inaccessible site in %s" % key
				continue
			var radius := 117.0 if key == "starts" else 40.0
			if Terrain.intersects(p, radius, map.world, shapes):
				return "Obstructed point in %s" % key
			if key == "starts":
				for supply in map.supplies:
					if Terrain.distance(p, supply) < 157:
						return "Start overlaps a supply cache"
			else:
				for j in sites.size():
					if Terrain.distance(p, sites[j]) < radius + radii[j]:
						return "Starting outpost obstructs %s" % key
			if key == "fronts":
				for hq in map.starts + [map.start[0]]:
					if Terrain.distance(p, hq) < 510:
						return "Enemy approach too close to a starting HQ"
	return ""
