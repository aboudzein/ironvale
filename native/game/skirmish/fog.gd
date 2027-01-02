extends "res://game/recon.gd"
## There is no permanent Vanguard slot. All observers can disappear.
const Research = preload("jobs/research.gd")
var mobiles := []
var _stations := {}
var _seen_revision := -1
var _seen_layout := -1
var _visible_sites := []
var _satellite := []
# Coverage without unexplored ground. Keep this picture as local observers
# move so the last tick of a world scan needs only a copy and the Veil holes.
var _charted := PackedByteArray()
var _world := PackedByteArray()
var _holes := []


func _init() -> void:
	super()
	_charted.resize(width * height)
	_charted.fill(MEMORY)


func _add(start: int, end: int) -> void:
	for i in range(start, end):
		_observers[i] += 1
		if _observers[i] == 1:
			if not full_refresh:
				_mark(i)
			_charted[i] = 0
			coverage[i] = 0
			_remembered[i] = MEMORY


func _remove(start: int, end: int) -> void:
	for i in range(start, end):
		_observers[i] -= 1
		if not _observers[i]:
			_charted[i] = MEMORY
			if _world.is_empty() or not _world[i]:
				if not full_refresh:
					_mark(i)
				coverage[i] = MEMORY


func reset(side, samples := PackedVector2Array()) -> void:
	# Observer IDs survive roster changes. A new squad must not force
	# every building and vehicle on the map to repaint its sight circle.
	full_refresh = revision == 0
	changed_cells.clear()
	var stations := {}
	for b in side.buildings:
		if not b.ready or b.stats.sight <= 0:
			continue
		var reach: float = b.stats.sight
		if b.kind == "hq":
			reach += 35.0 * (b.level - 1) + 295.0 * (Terrain.regional_scale() - 1.0)
		elif b.jobs.has("weapon") and not b.stats.has("spot") and not b.stats.has("rounds"):
			reach = maxf(reach, b.stats.range + 110)
		stations[b.id] = Vector3(b.pos.x, b.pos.y, reach)
	for i in side.outposts:
		var p: Vector2 = Terrain.CAMPS[i]
		stations[-1 - i] = Vector3(p.x, p.y, POST_RADIUS)
	var gone: Array[Vector3] = []
	for id in _stations:
		var old: Vector3 = _stations[id]
		if not stations.has(id):
			gone.append(old)
	for id in stations:
		var next: Vector3 = stations[id]
		var old: Vector3 = _stations.get(id, Vector3(0, 0, -1))
		if next != old:
			_change(Vector2(next.x, next.y), next.z, Vector2(old.x, old.y), old.z)
	_stations = stations
	var previous := {}
	for i in mobiles.size():
		previous[mobiles[i].id] = i
	var positions := PackedVector2Array()
	var radii := PackedFloat64Array()
	mobiles = side.units.filter(func(u): return not u.inside)
	for i in mobiles.size():
		var u: Dictionary = mobiles[i]
		var p: Vector2 = u.pos if samples.is_empty() else samples[i]
		var j: int = previous.get(u.id, -1)
		if j < 0:
			_change(p, u.sight)
		elif p != _positions[j] or u.sight != _radii[j]:
			_change(p, u.sight, _positions[j], _radii[j])
		previous.erase(u.id)
		positions.append(p)
		radii.append(u.sight)
	for j in previous.values():
		gone.append(Vector3(_positions[j].x, _positions[j].y, _radii[j]))
	if gone.size() >= 12:
		_finish_changes()
		_withdraw(gone)
	else:
		for observer in gone:
			_change(Vector2.ZERO, -1, Vector2(observer.x, observer.y), observer.z)
		_finish_changes()
	_positions = positions
	_radii = radii
	revision += 1


# When a blast wipes out a formation, its overlapping sight circles
# might cover the same cell a hundred times. Count span endpoints and
# subtract all departing observers in one pass over the affected rows.
func _withdraw(gone: Array[Vector3]) -> void:
	var delta := PackedInt32Array()
	delta.resize(_observers.size() + 1)
	var lo := PackedInt32Array()
	var hi := PackedInt32Array()
	lo.resize(height)
	lo.fill(_observers.size())
	hi.resize(height)
	for eye: Vector3 in gone:
		var mid := Vector2(eye.x, eye.y) / CELL - Vector2(0.5, 0.5)
		var r := eye.z / CELL
		for y in range(maxi(0, ceili(mid.y - r * Terrain.ASPECT)), mini(height, floori(mid.y + r * Terrain.ASPECT) + 1)):
			var dy := (y - mid.y) / Terrain.ASPECT
			var half := sqrt(maxf(0, r * r - dy * dy))
			var left := y * width + maxi(0, ceili(mid.x - half))
			var right := y * width + mini(width, floori(mid.x + half) + 1)
			if right <= left:
				continue
			delta[left] += 1
			if right < (y + 1) * width:
				delta[right] -= 1
			lo[y] = mini(lo[y], left)
			hi[y] = maxi(hi[y], right)
	for y in height:
		var count := 0
		for i in range(lo[y], hi[y]):
			count += delta[i]
			if not count:
				continue
			_observers[i] -= count
			if not _observers[i]:
				_charted[i] = MEMORY
				if _world.is_empty() or not _world[i]:
					# Counted until now, this cell cannot also have changed
					# during the earlier handoff between surviving observers.
					if not full_refresh:
						changed_cells.append(i)
					coverage[i] = MEMORY


func advance() -> void:
	var changed := false
	for i in mobiles.size():
		var p: Vector2 = mobiles[i].pos
		if p == _positions[i] or Vector2i(p / CELL) == Vector2i(_positions[i] / CELL):
			continue
		if not changed:
			full_refresh = false
			changed_cells.clear()
			changed = true
		_sync(i, p, mobiles[i].sight)
	if changed:
		_finish_changes()
		revision += 1


func observe(side, enemy, layout: int) -> void:
	if revision != _seen_revision or layout != _seen_layout:
		side.game.strategic.discover(side)
		_seen_revision = revision
		_seen_layout = layout
		_visible_sites.clear()
		for b in enemy.buildings:
			if visible(b.pos):
				_visible_sites.append(b)
		for id in side.scouted.keys():
			if visible(side.scouted[id].pos) and side.game.find(id).is_empty():
				forget(side, id)
	for b in _visible_sites:
		var last: Dictionary = side.scouted.get(b.id, {})
		if not last or not _unchanged(last, b):
			remember(side, b)


func forget(side, id: int) -> void:
	side.game.Hack.forgotten(side, id)
	side.scouted.erase(id)
	side.orders.marks.erase(id)


# Front lines can expose dozens of sites for many minutes. Keep each
# independent snapshot until something observable changes. Stats are
# replaced as a whole by upgrades and completed research.
static func _unchanged(a: Dictionary, b: Dictionary) -> bool:
	return is_same(a.stats, b.stats) and a.hp == b.hp and a.cooldown == b.cooldown \
			and a.work == b.work and a.raising == b.raising and a.ready == b.ready \
			and a.on == b.on and a.powered == b.powered and a.working == b.working \
			and a.why == b.why and a.wait == b.wait and a.charge == b.charge and a.open == b.open \
			and a.repair_requested == b.repair_requested and a.auto_repair == b.auto_repair and a.mending == b.mending \
			and a.rally == b.rally and a.retry == b.retry and a.truck == b.truck and a.lost == b.lost \
			and a.project == b.project and a.research == b.research and a.trade == b.trade \
			and a.replacements == b.replacements and a.freight == b.freight and a.finished == b.finished \
			and (not b.has("pads") or (a.pads == b.pads and a.booked == b.booked)) \
			and (not b.has("rounds") or a.rounds == b.rounds) \
			and (not b.has("clock") or (a.clock == b.clock and a.paid == b.paid and a.started == b.started)) \
			and (not b.has("ready_in") or a.ready_in == b.ready_in) \
			and (not b.has("ration") or (a.ration == b.ration and a.manual == b.manual)) \
			and a.queue == b.queue and a.progress == b.progress and a.garrison == b.garrison and a.links == b.links


# Rules and stats are immutable per level. Snapshot the live collections,
# without disclosing the defending side's list of intruders.
static func remember(side, b: Dictionary, remote := false) -> void:
	var copy := b.duplicate()
	for key in ["queue", "progress", "garrison", "links", "finished", "freight"]:
		copy[key] = b[key].duplicate()
	if b.has("second"):
		copy.second = 0
	if b.has("dock"):
		copy.dock = []
	if b.has("pads"):
		copy.pads = b.pads.duplicate()
		copy.booked = b.booked.duplicate()
	copy.breaches = []
	copy.spell = {}
	# A signal reveals a site, not the projects, cargo and queues behind
	# its walls. A fresh sighting replaces this report in the usual way.
	if remote and not side.sees(b.pos):
		Research.building(copy, [])
		copy.queue.clear()
		if b.has("pads"):
			copy.pads.fill(0)
			copy.booked.clear()
		copy.progress.fill(0.0)
		copy.garrison.clear()
		copy.freight.clear()
		copy.finished.clear()
		copy.project = ""
		copy.research = 0.0
		copy.trade = "hold"
		copy.hp = copy.max_hp
		copy.cooldown = 0.0
		if b.has("rounds"):
			copy.rounds = copy.stats.rounds
		if b.has("ready_in"):
			copy.ready_in = 0
		if b.has("ration"):
			# A new battery reserves rounds when the observer has a Silo.
			copy.ration = side.game.strategic.silos[side.id]
			copy.manual = false
	side.scouted[b.id] = copy


# A sweep is another observer, with the enemy's veil spans punched out.
# Separate spans let a ground observer still see through those holes.
func satellite(side) -> void:
	var next := []
	var enemy = side.game.enemy(side.id)
	var whole := false
	for scan in side.scans():
		if not scan.radius:
			whole = true
			continue
		var mid: Vector2 = scan.pos / CELL - Vector2(0.5, 0.5)
		var radius: float = float(scan.radius) / CELL
		for y in height:
			if absf(mid.y - y) > radius * Terrain.ASPECT:
				continue
			var row := _span(mid, radius, y)
			var spans := [row]
			for tower in enemy.veils:
				var center: Vector2 = tower.pos / CELL - Vector2(0.5, 0.5)
				var cover: float = float(tower.stats.cover) / CELL
				if absf(center.y - y) > cover * Terrain.ASPECT:
					continue
				var gap := _span(center, cover, y)
				for span in spans.duplicate():
					if span.y <= gap.x or span.x >= gap.y:
						continue
					spans.erase(span)
					if span.x < gap.x:
						spans.append(Vector2i(span.x, gap.x))
					if span.y > gap.y:
						spans.append(Vector2i(gap.y, span.y))
			next.append_array(spans)
	var holes := []
	if whole:
		for tower in enemy.veils:
			var center: Vector2 = tower.pos / CELL - Vector2(0.5, 0.5)
			var cover: float = float(tower.stats.cover) / CELL
			var first := maxi(0, ceili(center.y - cover * Terrain.ASPECT))
			var last := mini(height - 1, floori(center.y + cover * Terrain.ASPECT))
			for y in range(first, last + 1):
				holes.append(_span(center, cover, y))
	if next == _satellite and whole == (not _world.is_empty()) and holes == _holes:
		return
	full_refresh = true
	changed_cells.clear()
	for span in _satellite:
		_remove(span.x, span.y)
	for span in next:
		_add(span.x, span.y)
	_satellite = next
	if whole:
		# Keep prior exploration beneath overlapping Veils. Ordinary units
		# and buildings still contribute live visibility inside each hole.
		var prior := _remembered.duplicate()
		_remembered.fill(MEMORY)
		coverage.fill(0)
		_world.resize(coverage.size())
		_world.fill(1)
		for span: Vector2i in holes:
			for i in range(span.x, span.y):
				_world[i] = 0
				_remembered[i] = prior[i]
				coverage[i] = 0 if _observers[i] else prior[i]
	elif not _world.is_empty():
		_world.clear()
		coverage = _charted.duplicate()
		for span: Vector2i in _holes:
			for i in range(span.x, span.y):
				if not _observers[i]:
					coverage[i] = _remembered[i]
	_holes = holes
	_finish_changes()
	revision += 1
