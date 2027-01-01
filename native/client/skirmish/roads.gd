extends "res://client/terrain/streets.gd"
## The service roads and cleared ground of a growing base. streets.gd lays a whole
## town at once. Here one building is added or lost at a time, so only the plants,
## pairs and roads near it are looked at again, a few on each frame.
##
##   add(lot), remove(id)   a building's footprint, its apron and the ground it
##                          shares with close neighbours
##   haul(key, path)        the road a truck keeps clear, or an empty one
##   step()                 one small piece of whatever is waiting, and what it cost
const Lane = preload("lane.gd")
## Neighbours whose walls are closer than this share their ground, in metres.
const CLOSE := 1.15
const CORRIDOR := 0.36
## How many roads lie at heights of their own before two may share one.
const LAYERS := 41

## What the last frame could see of the planning, for tests and timings.
var routed := 0
var _plots := {}
var _joined := {}
var _hauls := {}
# Each stretch of cleared ground with the plants under it, how many stretches
# want it, and how many lie over each plant.
var _stretches := {}
var _wanted := {}
var _shade := {}
var _waiting: Array[Array] = []
# Every pair of districts near enough for a road, as span, first id, second id.
var _pairs := {}
var _roads := {}
var _laid := {}
var _stale := false
var _plan: Array = []
var _at := 0
var _group := {}
var _chosen := {}


func index_cover(clusters: Array) -> void:
	super(clusters)
	for store: Dictionary in [_plots, _joined, _hauls, _stretches, _wanted, _shade, _pairs, _roads, _laid]:
		store.clear()
	_waiting.clear()


# What stands ------------------------------------------------------------------

## A lot is {id, pos, radius, guns, bare}. A district is anything but a gun or wall.
func add(lot: Dictionary) -> void:
	remove(lot.id)
	var at := Camera.ground(lot.pos)
	var reach: float = lot.radius / Camera.UNITS
	var plot := {"id": lot.id, "pos": lot.pos, "at": at, "reach": reach, "bare": lot.get("bare", false),
		"town": not lot.get("guns", false) and not lot.get("bare", false), "own": [], "mates": {}}
	_plots[lot.id] = plot
	if plot.bare:
		_claim(plot.own, at, at, 0.34)
		return
	_claim(plot.own, at, at, reach + (0.48 if plot.town else 0.24))
	for id: int in _plots:
		var other: Dictionary = _plots[id]
		if id == lot.id or other.bare:
			continue
		var span: float = reach + other.reach
		if at.distance_to(other.at) < span + CLOSE:
			var shared := []
			_claim(shared, at, other.at, minf(reach, other.reach) * 0.9)
			plot.mates[id] = shared
			other.mates[lot.id] = shared
		if plot.town and other.town:
			var far := Terrain.distance(lot.pos, other.pos)
			if far <= MAX_SPAN:
				_pairs[_pair(lot.id, id)] = Vector3(far, mini(lot.id, id), maxi(lot.id, id))
	_disturb(plot)


func remove(id: int) -> void:
	if not _plots.has(id):
		return
	var plot: Dictionary = _plots[id]
	_plots.erase(id)
	_yield(plot.own)
	for other: int in plot.mates:
		_yield(plot.mates[other])
		_plots[other].mates.erase(id)
	if plot.town:
		for other: int in _plots:
			var pair := _pair(id, other)
			_pairs.erase(pair)
			_roads.erase(pair)
	if not plot.bare:
		_disturb(plot)


static func _pair(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


## Roads whose corridor this building touches have to be planned again.
func _disturb(plot: Dictionary) -> void:
	_stale = true
	for pair: Vector2i in _roads.keys():
		if plot.id == pair.x or plot.id == pair.y or _roads[pair].area.grow(plot.reach * Camera.UNITS + 14.0).has_point(plot.pos):
			_roads.erase(pair)


## Keep a truck's road clear of soft ground cover.
func haul(key: Variant, path: Array) -> void:
	var old: Dictionary = _hauls.get(key, {"path": [], "own": []})
	if old.path == path:
		return
	var row := {"path": path.duplicate(), "own": []}
	for i in range(1, path.size()):
		_claim(row.own, Camera.ground(path[i - 1]), Camera.ground(path[i]), CORRIDOR)
	_yield(old.own)
	if path.is_empty():
		_hauls.erase(key)
	else:
		_hauls[key] = row


func haulers() -> Array:
	return _hauls.keys()


# Cleared ground ---------------------------------------------------------------

func _claim(own: Array, a: Vector3, b: Vector3, radius: float) -> void:
	var key := [Vector2(a.x, a.z), Vector2(b.x, b.z), radius]
	own.append(key)
	_wanted[key] = _wanted.get(key, 0) + 1
	if _wanted[key] == 1:
		_waiting.append(key)


func _yield(own: Array) -> void:
	for key: Array in own:
		_wanted[key] -= 1
		if _wanted[key] == 0:
			_waiting.append(key)


## Bring one stretch in line with what is wanted now. It may have changed its mind
## while it waited.
func _clear(key: Array) -> void:
	var wanted: bool = _wanted.get(key, 0) > 0
	if wanted == _stretches.has(key):
		return
	if wanted:
		_stretches[key] = _under(key[0], key[1], key[2])
		for plant: Root in _stretches[key]:
			_shade[plant] = _shade.get(plant, 0) + 1
			if _shade[plant] == 1:
				_trimmed[plant] = true
				if not _provisional.erase(plant):
					_hide(plant)
	else:
		for plant: Root in _stretches[key]:
			_shade[plant] -= 1
			if _shade[plant] == 0:
				_shade.erase(plant)
				_trimmed.erase(plant)
				_show(plant)
		_stretches.erase(key)
		_wanted.erase(key)
		# The building in hand may still need this ground. Look again.
		_radius = -1.0


func _under(start: Vector2, stop: Vector2, radius: float) -> Array[Root]:
	var found: Array[Root] = []
	var rect := Rect2(start, Vector2.ZERO).expand(stop).grow(radius + _spread)
	for y in range(floori(rect.position.y), ceili(rect.end.y)):
		for x in range(floori(rect.position.x), ceili(rect.end.x)):
			for plant: Root in _cover.get(Vector2i(x, y), []):
				var near := start if start == stop else Geometry2D.get_closest_point_to_segment(plant.point, start, stop)
				var reach := radius + plant.reach
				if plant.point.distance_squared_to(near) < reach * reach:
					found.append(plant)
	return found


func _hide(plant: Root) -> void:
	if not _render:
		return
	var cluster := plant.cluster
	if cluster.multimesh == _sources[cluster]:
		cluster.multimesh = cluster.multimesh.duplicate()
	# Keep hidden trees inside their original tile's horizontal bounds.
	cluster.multimesh.set_instance_transform(plant.slot,
		Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(plant.point.x, -1.8, plant.point.y)))


func _show(plant: Root) -> void:
	if _render:
		plant.cluster.multimesh.set_instance_transform(plant.slot, _sources[plant.cluster].get_instance_transform(plant.slot))


# Roads ------------------------------------------------------------------------

func busy() -> bool:
	return _stale or not _plan.is_empty() or not _waiting.is_empty()


## Do one piece of work. The answer is roughly how many tenths of a millisecond it
## took, so the caller can stop in time.
func step() -> int:
	if not _waiting.is_empty():
		_clear(_waiting.pop_front())
		return 1
	if _stale:
		_stale = false
		_begin()
		return 4
	if not _plan.is_empty():
		return _connect_next()
	return 0


## Shortest links first, with at most one way between any two districts.
func _begin() -> void:
	_plan = _pairs.values()
	_plan.sort()
	_at = 0
	_chosen = {}
	_group = {}
	for id: int in _plots:
		if _plots[id].town:
			_group[id] = id


func _root(id: int) -> int:
	while _group[id] != id:
		_group[id] = _group[_group[id]]
		id = _group[id]
	return id


func _connect_next() -> int:
	for i in 24:
		if _at == _plan.size():
			_plan = []
			_pave()
			return 8
		var link: Vector3 = _plan[_at]
		_at += 1
		var a := _root(int(link.y))
		var b := _root(int(link.z))
		if a == b:
			continue
		var pair := Vector2i(int(link.y), int(link.z))
		var cost := 0
		if not _roads.has(pair):
			cost = _survey(pair, link.x)
		if not _roads[pair].path.is_empty():
			_group[b] = a
			_chosen[pair] = true
		if cost:
			return cost
	return 1


func _survey(pair: Vector2i, span: float) -> int:
	var start: Vector2 = _plots[pair.x].pos
	var goal: Vector2 = _plots[pair.y].pos
	# All admissible detours lie within an ellipse around the two ends.
	var width := span * 0.5 * sqrt(DETOUR * DETOUR - 1.0)
	var area := Rect2(start, Vector2.ZERO).expand(goal).grow(width + CLEARANCE)
	var obstacles := []
	for id: int in _plots:
		var plot: Dictionary = _plots[id]
		var radius: float = plot.reach * Camera.UNITS + 14.0
		if id != pair.x and id != pair.y and not plot.bare and area.grow(radius).has_point(plot.pos):
			obstacles.append({"pos": plot.pos, "radius": radius})
	var lane := Lane.new(obstacles, CLEARANCE, area)
	var path := lane.route(start, goal)
	if not path.is_empty() and Routes.length_from(start, path) <= span * DETOUR:
		path.push_front(start)
	else:
		path.clear()
	routed += 1
	_roads[pair] = {"path": path, "area": area}
	return 20 if lane._grid else 3


## Put the chosen roads into one mesh. Each keeps the height it was first given.
func _pave() -> void:
	for pair: Vector2i in _laid.keys():
		if not _chosen.has(pair) or _laid[pair].path != _roads[pair].path:
			_yield(_laid[pair].own)
			_laid.erase(pair)
	var taken := {}
	for pair: Vector2i in _laid:
		taken[_laid[pair].layer] = true
	var layer := 0
	var points := PackedVector3Array()
	var marks := PackedVector2Array()
	for pair: Vector2i in _chosen:
		if not _laid.has(pair):
			while taken.has(layer):
				layer += 1
			taken[layer] = true
			_laid[pair] = _lay(_roads[pair].path, layer)
		points.append_array(_laid[pair].points)
		marks.append_array(_laid[pair].marks)
	_surface.mesh = null if points.is_empty() else _sheet(points, marks)


## A short piece of road, for rehearsal.gd.
func sample() -> void:
	_surface.mesh = _sheet(PackedVector3Array([Vector3.ZERO, Vector3.BACK, Vector3.ONE]), PackedVector2Array([Vector2.ZERO, Vector2.DOWN, Vector2.ONE]))


static func _sheet(points: PackedVector3Array, marks: PackedVector2Array) -> ArrayMesh:
	var normals := PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = marks
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _lay(path: Array, layer: int) -> Dictionary:
	var points := _bevel(path, 0.002 + (layer % LAYERS) * 0.00005)
	var road := {"path": path, "layer": layer, "own": [], "points": PackedVector3Array(), "marks": PackedVector2Array()}
	var distance := 0.0
	var previous := Vector3.ZERO
	for i in points.size():
		var side := (points[mini(points.size() - 1, i + 1)] - points[maxi(0, i - 1)]).normalized().cross(Vector3.UP) * HALF_WIDTH
		if i > 0:
			var start := points[i - 1]
			var end := points[i]
			_claim(road.own, start, end, HALF_WIDTH + 0.05)
			var ahead := distance + start.distance_to(end)
			road.points.append_array(PackedVector3Array([start - previous, end - side, end + side, start - previous, end + side, start + previous]))
			road.marks.append_array(PackedVector2Array([Vector2(-HALF_WIDTH, distance), Vector2(-HALF_WIDTH, ahead), Vector2(HALF_WIDTH, ahead),
				Vector2(-HALF_WIDTH, distance), Vector2(HALF_WIDTH, ahead), Vector2(HALF_WIDTH, distance)]))
			distance = ahead
		previous = side
	return road
