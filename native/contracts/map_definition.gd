extends RefCounted
## Stateless map format shared by the catalog and simulation. Validation and
## geometry operate entirely on supplied values, without an active battlefield.
const DEFAULT_PATH := "res://maps/twin-lakes.json"
const API := 2
const Coast = preload("coast.gd")
const DEFAULT_ID := "twin-lakes"
const MAX_BYTES := 131072
const LIMITS := {
	"starts": [1, 8], "start": [5, 5], "fronts": [8, 8],
	"ore": [0, 64], "supplies": [0, 64], "camps": [0, 64],
	"groves": [0, 144], "rocks": [0, 96], "edges": [0, 192],
	"lakes": [0, 64], "roads": [0, 32],
}
const OUTPOST_RADII := [117.0, 58.0, 53.0, 68.0, 77.0]
const ASPECT := 0.72
const GROUND := Vector2(1.0, 1.0 / ASPECT)


static func _points(rows: Array) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for pair: Array in rows:
		points.append(Vector2(pair[0], pair[1]))
	points.make_read_only()
	return points


## Decode only the trusted bundled default or a validated map from the catalog.
## Sorted JSON keys and full numeric precision give the same map a stable identity
## across different folder names, whitespace and object property order.
static func decode(raw: Dictionary) -> Dictionary:
	var item := {
		"id": raw.id, "name": raw.name, "api": int(raw.api),
		"digest": JSON.stringify(raw, "", true, true).sha256_text(),
		"world": Vector2(raw.world[0], raw.world[1]),
		"tank_start": Vector2(raw.tank_start[0], raw.tank_start[1]),
	}
	for key in ["starts", "start", "fronts", "ore", "supplies", "camps"]:
		item[key] = _points(raw[key])
	for key in ["groves", "rocks"]:
		var groups: Array[Vector3] = []
		for row: Array in raw[key]:
			groups.append(Vector3(row[0], row[1], row[2]))
		groups.make_read_only()
		item[key] = groups
	var edges: Array[Vector4] = []
	for row: Array in raw.edges:
		edges.append(Vector4(row[0], row[1], row[2], row[3]))
	edges.make_read_only()
	item.edges = edges
	var lakes: Array[int] = []
	for index in raw.lakes:
		lakes.append(int(index))
	lakes.make_read_only()
	item.lakes = lakes
	var roads := []
	for path: Array in raw.roads:
		roads.append(_points(path))
	roads.make_read_only()
	item.roads = roads
	if item.api == 2:
		var sea := []
		for outline: Array in raw.sea:
			sea.append(_points(outline))
		sea.make_read_only()
		item.sea = sea
		item.deposits = _points(raw.deposits)
	return item


static func obstacles(data: Dictionary) -> Array[Vector4]:
	var shapes: Array[Vector4] = data.edges.duplicate()
	for p: Vector3 in data.rocks:
		shapes.append(Vector4(p.x, p.y, p.z, p.z * ASPECT))
	for p: Vector2 in data.ore:
		shapes.append(Vector4(p.x, p.y, 62, 45))
	for p: Vector2 in data.camps:
		shapes.append(Vector4(p.x, p.y, 49, 35))
	return shapes


static func distance(a: Vector2, b: Vector2) -> float:
	return ((a - b) * GROUND).length()


static func intersects(pos: Vector2, radius: float, bounds: Vector2, shapes: Array) -> bool:
	if minf(pos.x, bounds.x - pos.x) < radius + 24.0 or minf(pos.y, bounds.y - pos.y) < radius * ASPECT + 24.0:
		return true
	for shape: Vector4 in shapes:
		var dx := (pos.x - shape.x) / (shape.z + radius)
		var dy := (pos.y - shape.y) / (shape.w + radius * ASPECT)
		if dx * dx + dy * dy < 1.0:
			return true
	return false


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
	var map := decode(raw)
	error = _placement_error(map)
	if not error.is_empty():
		return {"error": error}
	return map


static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= low and value <= high


static func _point(row: Variant, world: Vector2, size := 2) -> bool:
	return row is Array and row.size() == size and _number(row[0], 0, world.x) and _number(row[1], 0, world.y)


static func _validate(raw: Dictionary) -> String:
	if not _number(raw.get("api"), 1, API) or raw.api != int(raw.api):
		return "Unsupported map API, expected 1 or 2"
	for key in raw:
		if raw.api == 2 and key in ["sea", "deposits"]:
			continue
		if key not in LIMITS and key not in ["api", "id", "name", "world", "tank_start"]:
			return "Unknown map field '%s'" % key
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
				var delta := (p - previous).abs() * GROUND
				work += (delta.x + 200.0) * (delta.y + 200.0)
			previous = p
	if work > 120000000:
		return "Shorten roads or divide long diagonals into smaller segments"
	if raw.api == 2:
		if not raw.get("sea") is Array or raw.sea.size() not in range(1, 5):
			return "Expected 1 to 4 sea outlines"
		for ring in raw.sea:
			if not ring is Array or ring.size() < 3 or ring.size() > 400:
				return "A sea outline needs 3 to 400 points"
			for point in ring:
				if not point is Array or point.size() != 2 or not _number(point[0], -400, world.x + 400) \
						or not _number(point[1], -400, world.y + 400):
					return "Invalid sea point, at most 400 outside the map"
		if not raw.get("deposits") is Array or raw.deposits.size() > 32:
			return "Expected 0 to 32 offshore deposits"
		for point in raw.deposits:
			if not _point(point, world):
				return "Invalid offshore deposit"
	return ""


static func _placement_error(map: Dictionary) -> String:
	var shapes := obstacles(map)
	var sites: Array = map.start.duplicate()
	sites.append(map.tank_start)
	var radii := OUTPOST_RADII + [40.0]
	for i in sites.size():
		if intersects(sites[i], radii[i], map.world, shapes):
			return "Starting outpost obstructed at index %d" % i
		for j in i:
			if distance(sites[i], sites[j]) < radii[i] + radii[j] + 8.0:
				return "Starting outpost overlaps"
	for key in ["fronts", "starts", "supplies", "ore", "camps"]:
		var points: Array = map[key]
		for i in points.size():
			var p: Vector2 = points[i]
			for j in i:
				if distance(points[j], p) < 100.0:
					return "Too close together in %s" % key
			if key in ["ore", "camps"]:
				if intersects(p, 0.0, map.world, map.edges):
					return "Inaccessible site in %s" % key
				continue
			var radius := 117.0 if key == "starts" else 40.0
			if intersects(p, radius, map.world, shapes):
				return "Obstructed point in %s" % key
			if key == "starts":
				for supply in map.supplies:
					if distance(p, supply) < 157:
						return "Start overlaps a supply cache"
			else:
				for j in sites.size():
					if distance(p, sites[j]) < radius + radii[j]:
						return "Starting outpost obstructs %s" % key
			if key == "fronts":
				for hq in map.starts + [map.start[0]]:
					if distance(p, hq) < 510:
						return "Enemy approach too close to a starting HQ"
	return _coast_error(map, shapes, sites, radii) if map.api == 2 else ""


static func _coast_error(map: Dictionary, shapes: Array, sites: Array, radii: Array) -> String:
	if not Coast.simple(map.sea):
		return "Sea outlines must not cross, touch or double back"
	var coast := Coast.new(map, GROUND)
	for i in sites.size():
		if not coast.fits(sites[i], radii[i], false):
			return "Starting outpost meets the sea at index %d" % i
	for key in ["fronts", "starts", "supplies", "ore", "camps"]:
		for p in map[key]:
			if not coast.fits(p, 117 if key == "starts" else 40, false):
				return "Point in %s meets the sea" % key
	for i in map.deposits.size():
		var p: Vector2 = map.deposits[i]
		if not coast.fits(p, 160, true):
			return "Offshore deposits must be in the sea at least 160 from shore"
		for j in i:
			if distance(p, map.deposits[j]) < 400:
				return "Offshore deposits must be at least 400 apart"
	if not coast.shared(map.starts):
		return "Two starts must be within 900 of the same sea"
	var pair := []
	var longest := 0.0
	for a in map.starts:
		for b in map.starts:
			var d := distance(a, b)
			if d > longest:
				longest = d
				pair = [a, b]
	if not coast.connected(map.world, shapes, pair[0], pair[1]):
		return "The two farthest starts need a route by land"
	return ""
