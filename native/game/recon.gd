extends RefCounted
## Visibility belongs to the mission. Cells never return to uncharted after discovery.
const Terrain = preload("res://game/terrain.gd")
const CELL := 20
const UNKNOWN := 244
const MEMORY := 105
const SCOUT_RADIUS := 710.0
const POST_RADIUS := 760.0
const UNTOUCHED := 255

var width := ceili(Terrain.WORLD.x / CELL)
var height := ceili(Terrain.WORLD.y / CELL)
var revision := 0
var coverage := PackedByteArray()
# The latest revision only. A consumer that skipped one needs all of coverage.
var full_refresh := true
var changed_cells := PackedInt32Array()
var _remembered := PackedByteArray()
var _observers := PackedInt32Array()
var _batching := false
var _previous := PackedByteArray()
# Slot 0 is Vanguard. Other slots follow army order and hold the exact
# positions last drawn, never references to mutable vehicle dictionaries.
var _positions := PackedVector2Array()
var _radii := PackedFloat64Array()


func _init() -> void:
	_remembered.resize(width * height)
	_remembered.fill(UNKNOWN)
	_observers.resize(width * height)
	_previous.resize(width * height)
	_previous.fill(UNTOUCHED)
	_clear_live()


func _clear_live() -> void:
	full_refresh = true
	changed_cells.clear()
	coverage = _remembered.duplicate()
	_observers.fill(0)
	_positions.clear()
	_radii.clear()


func _index(pos: Vector2) -> int:
	return mini(floori(pos.y / CELL), height - 1) * width + mini(floori(pos.x / CELL), width - 1)


func known(pos: Vector2) -> bool:
	return Terrain.inside(pos) and coverage[_index(pos)] < UNKNOWN


func visible(pos: Vector2) -> bool:
	return Terrain.inside(pos) and coverage[_index(pos)] == 0


# Permanent sources change only when the base changes or a lookout is captured.
func rebuild(buildings: Array, outposts: Array, tank: Vector2, units: Array = []) -> void:
	_clear_live()
	# A standard observer covers about 1,400 to 3,300 cells. Once the
	# footprints cover a grid's worth of work, accumulate span endpoints
	# and count overlapping sources in a single pass over the grid.
	_batching = (buildings.size() + outposts.size() + units.size() + 1) * 1024 >= coverage.size()
	for b: Dictionary in buildings:
		var reach := 450.0 if b.sprite in ["radar", "mortar", "shield"] else maxf(450, b.stats.range + 110)
		if b.kind == "hq":
			reach = 685 + b.level * 35 + 295.0 * (Terrain.regional_scale() - 1.0)
		_change(b.pos, reach)
	for i in outposts:
		_change(Terrain.CAMPS[i], POST_RADIUS)
	scout(tank, units)
	if _batching:
		_finish_rebuild()
		_batching = false


func _finish_rebuild() -> void:
	var count := 0
	for i in _observers.size():
		count += _observers[i]
		_observers[i] = count
		if count > 0:
			coverage[i] = 0
			_remembered[i] = MEMORY


func scout(pos: Vector2, units: Array = []) -> void:
	if not _needs_refresh(pos, units):
		return
	changed_cells.clear()
	full_refresh = _positions.is_empty()
	var size := units.size() + 1
	for i in range(size, _positions.size()):
		_change(Vector2.ZERO, -1.0, _positions[i], _radii[i])
	if size < _positions.size():
		_positions.resize(size)
		_radii.resize(size)
	_sync(0, pos, SCOUT_RADIUS)
	for i in units.size():
		_sync(i + 1, units[i].pos, units[i].sight)
	_finish_changes()
	revision += 1


# Preserve the original sampling cadence. Crossing a cell refreshes every
# pending fractional move, even those that stayed inside their own cell.
func _needs_refresh(pos: Vector2, units: Array) -> bool:
	if units.size() + 1 != _positions.size() or Vector2i(pos / CELL) != Vector2i(_positions[0] / CELL):
		return true
	for i in units.size():
		var unit: Dictionary = units[i]
		if unit.sight != _radii[i + 1]:
			return true
		if unit.pos != _positions[i + 1] and Vector2i(unit.pos / CELL) != Vector2i(_positions[i + 1] / CELL):
			return true
	return false


func _sync(slot: int, pos: Vector2, radius: float) -> void:
	if slot == _positions.size():
		_change(pos, radius)
		_positions.append(pos)
		_radii.append(radius)
	elif _positions[slot] != pos or _radii[slot] != radius:
		_change(pos, radius, _positions[slot], _radii[slot])
		_positions[slot] = pos
		_radii[slot] = radius


func explored() -> PackedByteArray:
	return _remembered.duplicate()


# Vehicles can move within their current cell between visibility updates.
# Rebuilding from their newer coordinates would reveal ground on every load.
func samples() -> PackedVector2Array:
	return _positions.duplicate()


func rebuild_sampled(data: Variant, buildings: Array, outposts: Array, tank: Vector2, units: Array) -> bool:
	if not data is PackedVector2Array or data.size() != units.size() + 1:
		return false
	var observers := []
	for i in data.size():
		var sample: Vector2 = data[i]
		var vehicle: Vector2 = tank if i == 0 else units[i - 1].pos
		if not Terrain.inside(sample) or Vector2i(sample / CELL) != Vector2i(vehicle / CELL):
			return false
		if i > 0:
			observers.append({"pos": sample, "sight": units[i - 1].sight})
	rebuild(buildings, outposts, data[0], observers)
	return true


func restore(data: PackedByteArray) -> bool:
	if data.size() != width * height:
		return false
	for value in data:
		if value != UNKNOWN and value != MEMORY:
			return false
	_remembered = data.duplicate()
	# Saves contain exploration only. City supplies the loaded stations and
	# mobile sources in rebuild() before the next rendered revision.
	_clear_live()
	return true


# A missing observer has a negative radius. For a short move only the
# exposed edges of each row change. Each span is a half-open interval.
func _change(pos: Vector2, radius: float, old := Vector2.ZERO, reach := -1.0) -> void:
	var mid := pos / CELL - Vector2(0.5, 0.5)
	var r := radius / CELL
	var y0 := maxi(0, ceili(mid.y - r * Terrain.ASPECT)) if radius >= 0 else height
	var y1 := mini(height - 1, floori(mid.y + r * Terrain.ASPECT)) if radius >= 0 else -1
	if _batching:
		# Rebuild starts empty. A half-open span ends at the first
		# excluded cell, possibly on the next row or past the grid.
		for y in range(y0, y1 + 1):
			var span := _span(mid, r, y)
			if span.x < span.y:
				_observers[span.x] += 1
				if span.y < _observers.size():
					_observers[span.y] -= 1
		return
	var prev := old / CELL - Vector2(0.5, 0.5)
	var s := reach / CELL
	var prev_y0 := maxi(0, ceili(prev.y - s * Terrain.ASPECT)) if reach >= 0 else height
	var prev_y1 := mini(height - 1, floori(prev.y + s * Terrain.ASPECT)) if reach >= 0 else -1
	for y in range(mini(y0, prev_y0), maxi(y1, prev_y1) + 1):
		var before := _span(prev, s, y) if y >= prev_y0 and y <= prev_y1 else Vector2i.ZERO
		var after := _span(mid, r, y) if y >= y0 and y <= y1 else Vector2i.ZERO
		if before == after:
			continue
		if before.x < after.x:
			_remove(before.x, mini(before.y, after.x))
		if before.y > after.y:
			_remove(maxi(before.x, after.y), before.y)
		if after.x < before.x:
			_add(after.x, mini(after.y, before.x))
		if after.y > before.y:
			_add(maxi(after.x, before.y), after.y)


func _span(mid: Vector2, radius: float, y: int) -> Vector2i:
	var dy := (y - mid.y) / Terrain.ASPECT
	var half := sqrt(maxf(0, radius * radius - dy * dy))
	var left := maxi(0, ceili(mid.x - half))
	var right := mini(width - 1, floori(mid.x + half))
	return Vector2i(y * width + left, y * width + right + 1)


func _remove(start: int, end: int) -> void:
	for i in range(start, end):
		_observers[i] -= 1
		if _observers[i] == 0:
			_mark(i)
			coverage[i] = MEMORY


func _add(start: int, end: int) -> void:
	for i in range(start, end):
		_observers[i] += 1
		if _observers[i] == 1:
			if not full_refresh:
				_mark(i)
			coverage[i] = 0
			_remembered[i] = MEMORY


# During a handoff, a cell can lose its last observer and regain one in
# the same update. Compare with its value before the first transition.
func _mark(i: int) -> void:
	if _previous[i] == UNTOUCHED:
		_previous[i] = coverage[i]
		changed_cells.append(i)


func _finish_changes() -> void:
	var kept := 0
	for i in changed_cells:
		if _previous[i] != coverage[i]:
			changed_cells[kept] = i
			kept += 1
		_previous[i] = UNTOUCHED
	changed_cells.resize(kept)
