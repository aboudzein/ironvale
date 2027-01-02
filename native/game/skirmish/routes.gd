extends "res://game/navigation.gd"
## For an assault, try hard obstacles first. Only if the destination is
## sealed do we charge for destroying enemy footprints. Walk the weighted
## grid path BEFORE smoothing so shortcuts cannot skip a cheaper breach.
const Regions = preload("regions.gd")
var _soft := []
var _weighted := {}
var _focus := -1
var _gates := []
var _regions: Regions
var _first := INVALID
# Each side reuses a grid per footprint. Keep terrain solids intact when
# overlapping building footprints are removed, captured or ignored for fire.
var _revision_seen := -1
var _ignore := -1
var _cells := {}
var _overlap := {}
var _shapes: Array[Vector4] = []
# Most line tests are short probes near an endpoint. Index expanded
# footprints by bucket, with enough margin for an entire short probe.
const PAD := 64.0
const BLOCK := 256.0
var _local := {}
var _terrain := {}
var _indexed := false
# The shuttle asks for the same berths and shortcuts after every
# collapse. Keep only geometric queries. Connectivity and the cheapest
# grid path are always checked on the current layout.
var remember := false
var _lines := {}
var _anchors := {}


func _invalidate(shape: Vector3) -> void:
	if not remember:
		return
	var p := Vector2(shape.x, shape.y)
	for point: Vector2 in _anchors.keys():
		# The anchor search reaches at most two and a half cells on
		# either axis. Include the grid's extra five units of clearance.
		if Terrain.distance(point, p) <= shape.z + 120:
			_anchors.erase(point)
	var center := p * Terrain.GROUND
	for line: Vector4 in _lines.keys():
		var a := Vector2(line.x, line.y) * Terrain.GROUND
		var b := Vector2(line.z, line.w) * Terrain.GROUND
		if center.distance_to(Geometry2D.get_closest_point_to_segment(center, a, b)) <= shape.z + 0.1:
			_lines.erase(line)


func _cover(index: Dictionary, center: Vector2, radii: Vector2, shape: Variant, add: bool) -> void:
	var pad := radii + Vector2.ONE * PAD / Terrain.GROUND
	var first := Vector2i(((center - pad) / BLOCK).floor())
	var last := Vector2i(((center + pad) / BLOCK).floor())
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, y)
			if add:
				index.get_or_add(key, []).append(shape)
			else:
				index[key].erase(shape)


func _open(p: Vector2) -> bool:
	if not _indexed:
		return super(p)
	if _terrain_blocked(p, _radius):
		return false
	for b: Vector3 in _local.get(Vector2i(p / BLOCK), []):
		if Terrain.distance(p, Vector2(b.x, b.y)) < b.z:
			return false
	return true


func prepare() -> void:
	_indexed = true
	for shape: Vector4 in _shapes:
		_cover(_terrain, Vector2(shape.x, shape.y), Vector2(shape.z, shape.w), shape, true)
	for b in _obstacles:
		_cover(_local, Vector2(b.x, b.y), Vector2.ONE * b.z / Terrain.GROUND, b, true)
	_prepare_grid()
	_regions = Regions.new(_grid)


func route(origin: Vector2, goal: Vector2) -> Array[Vector2]:
	_first = INVALID
	if _gates and not _open(origin):
		var exits := _exits(origin)
		exits.sort_custom(func(a, b): return Terrain.distance(a, goal) < Terrain.distance(b, goal))
		for point in exits:
			_first = INVALID
			var path := super(point, goal)
			if path:
				path.push_front(point)
				return path
		return []
	return super(origin, goal)


# A gate can close over its occupants. Permit just the first leg out
# along the normal on either side, with every other obstacle intact.
func _exits(origin: Vector2) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for gate in _gates:
		var reach: float = gate.radius + _radius
		if not gate.slots.any(func(p): return Terrain.distance(origin, p) < reach):
			continue
		var normal := Vector2.from_angle(gate.angle + PI / 2)
		var offset: float = ((origin - gate.pos) * Terrain.GROUND).dot(normal)
		for signum in [-1, 1]:
			var point: Vector2 = origin + normal * ((reach + 1) * signum - offset) / Terrain.GROUND
			if _open(point) and _clear(origin, point, gate.slots):
				points.append(point)
		break
	return points


func valid_path(origin: Vector2, path: Array) -> bool:
	if _gates and not _open(origin):
		for point in _exits(origin):
			if not path or (path[0] is Vector2 and Terrain.distance(point, path[0]) < 0.1 \
					and super(path[0], path.slice(1))):
				return true
		return false
	return super(origin, path)


# Destinations are already in preference order. Resolve connectivity
# before asking AStar for a single road, picking the nearest usable dock.
func road(docks: Array, destinations: Array) -> Array:
	if not docks or not destinations:
		return []
	var starts := {}
	for dock in docks:
		if _open(dock):
			var cell := super._anchor(dock)
			if cell != INVALID:
				starts[dock] = cell
	if not starts:
		return []
	# Navigation looks up to two cells away for an anchor.
	var area := _regions.extent(_grid, starts.values()).grow(2)
	for p: Vector2 in destinations:
		if not area.has_point(Vector2i(p / CELL)) or not _open(p):
			continue
		var end := super._anchor(p)
		if end == INVALID:
			continue
		var best := INF
		var choice := Vector2.INF
		for dock in starts:
			var distance := Terrain.distance(dock, p)
			if distance < best and _regions.connected(_grid, starts[dock], end):
				best = distance
				choice = dock
		if choice.is_finite():
			return [choice, p]
	return []


# Search the formation's three-ring neighbourhood when a building
# covers its destination. Check connectivity before spending a route
# search, so a sealed pocket cannot trigger hundreds of AStar calls.
func nearby(origin: Vector2, goal: Vector2) -> Array:
	_first = INVALID
	var start := _anchor(origin)
	if start == INVALID:
		return []
	var center := Vector2i(goal / CELL)
	var best := 300.0
	var point := Vector2.INF
	for y in range(center.y - 10, center.y + 11):
		for x in range(center.x - 10, center.x + 11):
			var cell := Vector2i(x, y)
			if not _bounds.has_point(cell) or _grid.is_point_solid(cell):
				continue
			var candidate := _grid.get_point_position(cell)
			var distance := Terrain.distance(goal, candidate)
			if distance < best and _regions.connected(_grid, start, cell):
				best = distance
				point = candidate
	return route(origin, point) if point.is_finite() else []


# A large selection often shares most of a long detour. Reuse a
# corridor only within this command and vehicle radius. Each new link
# is checked against the current obstacles. Paths have private arrays
# because advance consumes waypoints as each vehicle reaches them.
func formation(origin: Vector2, goal: Vector2, guides: Dictionary) -> Array:
	if not _open(origin):
		return route(origin, goal)
	if not _open(goal):
		return []
	# Over water a long straight sweep may visit dozens of coast
	# buckets. Followers can try the leader's safe corridor first.
	var follow := _sea and guides.has(_radius)
	if not follow and _visible(origin, goal):
		return [goal]
	if guides.has(_radius):
		var guide: Array = guides[_radius]
		if Terrain.distance(origin, guide.front()) <= 900 and Terrain.distance(goal, guide.back()) <= 900:
			var path := _join(origin, goal, guide)
			if path:
				return path
	var path := route(origin, goal)
	if path.size() >= 2 and Terrain.distance(origin, goal) > 1500:
		guides[_radius] = [origin] + path
	return path


func _join(origin: Vector2, goal: Vector2, guide: Array) -> Array:
	var path := []
	if not _visible(origin, guide[1]):
		path = route(origin, guide.front())
		if not path or length_from(origin, path) > 1200:
			return []
	path.append_array(guide.slice(1, -1))
	if goal == guide.back() or _visible(guide[-2], goal):
		path.append(goal)
	else:
		var exit := route(guide.back(), goal)
		if not exit or length_from(guide.back(), exit) > 1200:
			return []
		path.append(guide.back())
		path.append_array(exit)
	return path


# The parent first checks direct visibility, then asks for the two grid
# anchors. An isolated landing must not make AStar visit the entire map.
func _anchor(p: Vector2) -> Vector2i:
	var cell := INVALID
	if remember and _anchors.has(p):
		cell = _anchors[p]
	else:
		cell = super(p)
		if remember:
			if _anchors.size() >= 256:
				_anchors.clear()
			_anchors[p] = cell
	if _regions and cell != INVALID:
		if _first == INVALID:
			_first = cell
		elif not _regions.connected(_grid, _first, cell):
			return INVALID
	return cell


func configure(g, owner: String, ignore: int, friendly_only := false) -> void:
	if _revision_seen == g.layout_revision and _ignore == ignore:
		return
	_ignore = ignore
	_revision_seen = g.layout_revision
	set_obstacles(g.structures, owner, ignore, friendly_only)


func set_obstacles(structures: Array, owner: String, ignore := 0, friendly_only := false) -> void:
	var current := {}
	_obstacles.clear()
	_gates.clear()
	for b in structures:
		if _sea and b.fort:
			continue
		if friendly_only and b.owner != owner:
			continue
		if b.id == ignore or (b.jobs.has("gate") and b.working and (b.owner == owner or b.spell.has("open"))):
			continue
		if b.jobs.has("gate"):
			_gates.append(b)
		for p: Vector2 in b.slots:
			var obstacle := Vector3(p.x, p.y, b.radius + _radius)
			current[obstacle] = true
			_obstacles.append(obstacle)
	for obstacle in _cells.keys():
		if current.has(obstacle):
			continue
		for cell in _cells[obstacle]:
			_overlap[cell] -= 1
			if _overlap[cell] == 0:
				_grid.set_point_solid(cell, false)
				if _regions:
					_regions.changed(cell.y, true)
				_overlap.erase(cell)
		_invalidate(obstacle)
		_cells.erase(obstacle)
		if _indexed:
			_cover(_local, Vector2(obstacle.x, obstacle.y), Vector2.ONE * obstacle.z / Terrain.GROUND, obstacle, false)
	for obstacle in _obstacles:
		if _cells.has(obstacle):
			continue
		var covered := []
		var p := Vector2(obstacle.x, obstacle.y)
		var pad := Vector2.ONE * (obstacle.z + 5) / Terrain.GROUND
		var lo := Vector2i((p - pad) / CELL).max(Vector2i.ZERO)
		var hi := Vector2i((p + pad) / CELL).min(_bounds.size - Vector2i.ONE)
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var cell := Vector2i(x, y)
				if Terrain.distance(_grid.get_point_position(cell), p) >= obstacle.z + 5:
					continue
				if _overlap.has(cell):
					_overlap[cell] += 1
				elif not _grid.is_point_solid(cell):
					_grid.set_point_solid(cell)
					if _regions:
						_regions.changed(cell.y)
					_overlap[cell] = 1
				else:
					continue
				covered.append(cell)
		_invalidate(obstacle)
		_cells[obstacle] = covered
		if _indexed:
			_cover(_local, p, Vector2.ONE * obstacle.z / Terrain.GROUND, obstacle, true)


# Intersect each expanded ellipse directly. Long shortcuts used to resample
# the terrain at eight-unit intervals on every probe during path smoothing.
func _visible(a: Vector2, b: Vector2) -> bool:
	if not remember:
		return _clear(a, b, [])
	var key := Vector4(a.x, a.y, b.x, b.y)
	if not _lines.has(key):
		if _lines.size() >= 1024:
			_lines.clear()
		_lines[key] = _clear(a, b, [])
	return _lines[key]


func _clear(a: Vector2, b: Vector2, leaving: Array) -> bool:
	var start := a * Terrain.GROUND
	var end := b * Terrain.GROUND
	if Terrain.coastal and not Terrain._coast.clear(start, end, _radius):
		return false
	var lo := a.min(b)
	var hi := a.max(b)
	var nearby := _indexed and start.distance_squared_to(end) < 4 * PAD * PAD
	var key := Vector2i((a + b) / (2 * BLOCK))
	for obstacle: Vector3 in (_local.get(key, []) if nearby else _obstacles):
		if obstacle.x + obstacle.z < lo.x or obstacle.x - obstacle.z > hi.x \
				or obstacle.y + obstacle.z < lo.y or obstacle.y - obstacle.z > hi.y:
			continue
		if leaving and Vector2(obstacle.x, obstacle.y) in leaving:
			continue
		var center := Vector2(obstacle.x, obstacle.y) * Terrain.GROUND
		if center.distance_squared_to(Geometry2D.get_closest_point_to_segment(center, start, end)) < obstacle.z * obstacle.z:
			return false
	# At sea most of the terrain ellipses lie far inland. Each
	# half-step fits within the padding of its midpoint's bucket.
	if _indexed and _sea and not nearby:
		var count := ceili(start.distance_to(end) / (2 * PAD - 1))
		var previous := Vector2i(-1, -1)
		for i in count:
			key = Vector2i(a.lerp(b, (i + 0.5) / count) / BLOCK)
			if key != previous and _terrain.has(key) and not _clear_shapes(_terrain[key], a, b, lo, hi):
				return false
			previous = key
		return true
	return _clear_shapes(_terrain.get(key, []) if nearby else _shapes, a, b, lo, hi)


func _clear_shapes(shapes: Array, a: Vector2, b: Vector2, lo: Vector2, hi: Vector2) -> bool:
	for shape: Vector4 in shapes:
		if shape.x + shape.z < lo.x or shape.x - shape.z > hi.x or shape.y + shape.w < lo.y or shape.y - shape.w > hi.y:
			continue
		var center := Vector2(shape.x, shape.y)
		var scale := Vector2(shape.z, shape.w)
		var closest := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, (a - center) / scale, (b - center) / scale)
		if closest.length_squared() < 1.0:
			return false
	return true


static func obstacles(game, owner: String, ignore := 0) -> Array:
	var result := []
	for b in game.structures:
		if b.id == ignore or (b.jobs.has("gate") and b.working and (b.owner == owner or b.spell.has("open"))):
			continue
		for p in b.slots:
			var shape := {"pos": p, "center": b.pos, "radius": b.radius, "id": b.id, "owner": b.owner, "hp": b.hp}
			if b.jobs.has("gate") and p == b.pos:
				shape.gate = b
			result.append(shape)
	return result


func _init(layout: Array, radius: float, attacker := "", at_sea := false) -> void:
	_sea = at_sea
	var solid := []
	for b in layout:
		if attacker != "" and b.owner != attacker:
			_soft.append(b)
		else:
			solid.append(b)
			if b.has("gate"):
				_gates.append(b.gate)
	super(solid, radius)
	for shape: Vector4 in Terrain._shapes:
		_shapes.append(shape + Vector4(0, 0, radius, radius * Terrain.ASPECT))


func _prepare_grid() -> void:
	super()
	_weights()


# Health can change without a layout revision. Reapply contributions in
# footprint order from a clean weight of one, including overlapping slots.
func assault_mask(g, owner: String, ignore: int) -> void:
	configure(g, owner, 0, true)
	_focus = ignore
	_soft.clear()
	for b in g.structures:
		if b.owner == owner or b.id == ignore or (b.working and b.spell.has("open")):
			continue
		for p in b.slots:
			_soft.append({"pos": p, "center": b.pos, "radius": b.radius, "id": b.id, "hp": b.hp})
	for cell in _weighted:
		_grid.set_point_weight_scale(cell, 1.0)
	_weighted.clear()
	_weights()


func _weights() -> void:
	for b in _soft:
		var r: float = b.radius + _radius + 5
		var pad := Vector2(r, r * Terrain.ASPECT)
		var lo := Vector2i((b.pos - pad) / CELL).max(Vector2i.ZERO)
		var hi := Vector2i((b.pos + pad) / CELL).min(_bounds.size - Vector2i.ONE)
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var cell := Vector2i(x, y)
				if Terrain.distance(_grid.get_point_position(cell), b.pos) <= r:
					_weighted[cell] = true
					_grid.set_point_weight_scale(cell, _grid.get_point_weight_scale(cell) + b.hp / 120.0)


# The grid adds five units of padding. In a small pocket some open
# cells may connect only by a short leg between nonadjacent cells.
# Test that leg against the exact footprints. Cache even a failed exit
# for the entire connected pocket during this command or replan tick.
func pocket(origin: Vector2, goal: Vector2, plans: Dictionary) -> Array:
	if not _open(origin) or not _open(goal):
		return []
	var first := super._anchor(origin)
	var last := super._anchor(goal)
	if first == INVALID or last == INVALID or _regions.connected(_grid, first, last) or _regions.largest(_grid, first):
		return []
	var key := [self, _ignore, goal, _regions.component(_grid, first)]
	if not plans.has(key):
		plans[key] = _exit_path(first, last, goal)
	var exit: Array = plans[key]
	if not exit:
		return []
	var path := route(origin, exit[0])
	if path:
		path.append_array(exit.slice(1))
	return path


func _exit_path(first: Vector2i, last: Vector2i, goal: Vector2) -> Array:
	var queue := [first]
	var previous := {first: INVALID}
	var cursor := 0
	while cursor < queue.size() and cursor < 32:
		var cell: Vector2i = queue[cursor]
		cursor += 1
		var start := _grid.get_point_position(cell)
		for y in range(cell.y - 4, cell.y + 5):
			for x in range(cell.x - 4, cell.x + 5):
				var next := Vector2i(x, y)
				if previous.has(next) or not _bounds.has_point(next) or _grid.is_point_solid(next):
					continue
				var point := _grid.get_point_position(next)
				if not _visible(start, point):
					continue
				previous[next] = cell
				if _regions.connected(_grid, next, last):
					var path := route(point, goal)
					if path:
						while next != INVALID:
							path.push_front(_grid.get_point_position(next))
							next = previous[next]
						return path
				queue.append(next)
	return []


# A sealed shore has no reachable firing point on the ordinary grid.
# Find one on the assault grid, then inspect the unsmoothed weighted
# path for the first section to destroy, just as for a land target.
func breach_shore(origin: Vector2, goal: Vector2, reach: float) -> Dictionary:
	if not _regions:
		_regions = Regions.new(_grid)
	var path := firing_path(origin, goal, reach)
	return breach(origin, path.back(), reach) if path else {}


func breach(origin: Vector2, goal: Vector2, reach: float) -> Dictionary:
	_first = INVALID
	if _soft.is_empty() or not _open(origin) or not _open(goal):
		return {}
	if not _grid:
		_prepare_grid()
	var first := _anchor(origin)
	var last := _anchor(goal)
	if first == INVALID or last == INVALID:
		return {}
	var raw := _grid.get_point_path(first, last)
	if raw.is_empty():
		return {}
	raw.append(goal)
	var path := []
	var previous := origin
	for point in raw:
		var struck := {}
		var distance := INF
		for b in _soft:
			var closest := Geometry2D.get_closest_point_to_segment(b.pos * Terrain.GROUND,
					previous * Terrain.GROUND, point * Terrain.GROUND)
			var d := closest.distance_to(b.pos * Terrain.GROUND)
			if d < b.radius + _radius and d < distance:
				distance = d
				struck = b
		if struck:
			return {"path": approach(origin, path, struck.center, reach), "breach": struck.id}
		path.append(point)
		previous = point
	return {}


static func approach(origin: Vector2, path: Array, goal: Vector2, reach: float) -> Array:
	var result := []
	if Terrain.distance(origin, goal) <= reach:
		return result
	for p in path:
		if Terrain.distance(p, goal) <= reach:
			var low := 0.0
			var high := 1.0
			for i in 14:
				var mid := (low + high) * 0.5
				if Terrain.distance(origin.lerp(p, mid), goal) > reach:
					low = mid
				else:
					high = mid
			result.append(origin.lerp(p, high))
			break
		result.append(p)
		origin = p
	return result


# One boarding command can try dozens of island beaches. Keep the
# passenger's start cell for that command and reject disconnected banks
# before searching any route for the group.
func same_bank(origin: Vector2, foot: Vector2, starts: Dictionary) -> bool:
	if not _open(foot):
		return false
	if not starts.has(origin):
		starts[origin] = super._anchor(origin)
	var cell := Vector2i(foot / CELL)
	if _grid.is_point_solid(cell) or not _visible(foot, _grid.get_point_position(cell)):
		cell = super._anchor(foot)
	if cell == INVALID or starts[origin] == INVALID:
		return _visible(origin, foot)
	return _regions.connected(_grid, starts[origin], cell)


# The ground around a place, by the component of the grid it belongs to. -1 if no cell is
# in reach. Every order begins at such a cell, so that is where nobody gets away from.
func land(p: Vector2) -> int:
	var cell := super._anchor(p)
	return _regions.component(_grid, cell) if cell != INVALID else -1


func room(which: int) -> int:
	return _regions.room(_grid, which)


# The way out of a gap that the grid takes for closed. See regions.gd.
func legs(p: Vector2, enough: int) -> Array[Vector2]:
	var cell := super._anchor(p)
	if cell == INVALID or _regions.room(_grid, _regions.component(_grid, cell)) >= enough:
		return []
	return _regions.way_out(_grid, cell, enough, _visible)


# The whole way from a place in such a gap to the land outside. Everybody in the same gap
# leaves it at the same point, so `plans` keeps that point, or that there is none, for as
# long as an order is worked out.
func leave(origin: Vector2, enough: int, plans: Dictionary) -> Array:
	var key := [self, _ignore, land(origin)]
	if not plans.has(key):
		plans[key] = legs(origin, enough)
	var ways: Array = plans[key]
	return Array(route(origin, ways[0])) + ways.slice(1) if ways else []


func squeeze(origin: Vector2, goal: Vector2, enough: int, plans: Dictionary) -> Array:
	var way := leave(origin, enough, plans)
	if not way:
		return []
	var rest := route(way.back(), goal)
	return way + Array(rest) if rest else []


func open_sea(pos: Vector2) -> bool:
	if not _open(pos):
		return false
	var cell := super._anchor(pos)
	return cell != INVALID and _regions.largest(_grid, cell)


# A gun can reach across the beach even when its target is on a different
# grid. Pick one reachable firing position before asking AStar for a route.
func firing_path(origin: Vector2, goal: Vector2, reach: float, close_in := false) -> Array:
	if not close_in:
		if Terrain.distance(origin, goal) <= reach:
			return [origin]
		var direction := ((origin - goal) * Terrain.GROUND).normalized()
		var near := goal + direction * reach / Terrain.GROUND
		if _open(near) and _visible(origin, near):
			return [near]
	elif not Terrain.water(goal):
		# A frigate without a spotter can go right up to the bank.
		# The nearest point often falls between navigation cells.
		var bank := Terrain.shore(goal)
		var edge: Vector2 = bank.pos + bank.normal * (_radius + 0.5) / Terrain.GROUND
		if Terrain.distance(edge, goal) <= reach and _open(edge):
			var coast := route(origin, edge)
			if coast:
				return coast
	var first := super._anchor(origin)
	if first == INVALID:
		return []
	var center := Vector2i(goal / CELL)
	var extent := ceili(reach / CELL.x) + 1
	var best := Terrain.distance(origin, goal) if close_in else INF
	var point := origin if close_in and best <= reach else Vector2.INF
	for y in range(maxi(0, center.y - extent), mini(_bounds.size.y, center.y + extent + 1)):
		for x in range(maxi(0, center.x - extent), mini(_bounds.size.x, center.x + extent + 1)):
			var cell := Vector2i(x, y)
			if _grid.is_point_solid(cell):
				continue
			var p := _grid.get_point_position(cell)
			if Terrain.distance(p, goal) > reach:
				continue
			var d := Terrain.distance(p, goal if close_in else origin)
			if d < best and _regions.connected(_grid, first, cell):
				point = p
				best = d
	return route(origin, point) if point.is_finite() else []


# Sample the firing line and the water or land behind it once per group.
# Keep overflow ranks close enough to fill a vacancy at the front.
func firing_places(center: Vector2, goal: Vector2, reach: float) -> Array:
	var ranked := []
	var step := 2 * _radius + 8
	var bearing := ((center - goal) * Terrain.GROUND).angle()
	# Cover the outer arc exactly, even when only a thin strip of the
	# beach lies within range. Try closer rows before the waiting ranks.
	for row in range(-floori(reach / step), 6):
		var radius := reach + step * row
		var count := maxi(1, floori(TAU * radius / step))
		for i in count:
			var angle := bearing + TAU * (i + 0.5 * (row & 1)) / count
			var p := goal + Vector2.from_angle(angle) * radius / Terrain.GROUND
			if not _open(p):
				continue
			ranked.append([maxi(0, row), Terrain.distance(p, center), p])
	ranked.sort()
	var result := []
	for entry in ranked:
		result.append(entry[2])
	result.reverse()
	return result
