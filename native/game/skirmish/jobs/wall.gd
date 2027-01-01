extends RefCounted
const Terrain = preload("res://game/terrain.gd")
const STEP := 52.0
const MIN_STEP := 39.99
const ALIGNMENT := STEP - MIN_STEP
# Two 30-unit posts leave room for a 26-radius squad at exactly 112.
const CLEARANCE := 112.0


static func slots(kind: String, pos: Vector2, angle: float) -> Array:
	if kind != "gate":
		return [pos]
	var offset := Vector2.from_angle(angle) * STEP / Terrain.GROUND
	return [pos - offset, pos, pos + offset]


static func snap(side, point: Vector2) -> Vector2:
	var best := 40.0
	var result := point
	for b in side.forts:
		for p in b.slots:
			var distance := Terrain.distance(p, point)
			if distance <= best:
				result = p
				best = distance
	return result


static func line(side, start: Vector2, end: Vector2) -> Array:
	if not Terrain.inside(start) or not Terrain.inside(end):
		return []
	var a := snap(side, start)
	var b := snap(side, end)
	var length := Terrain.distance(a, b)
	# Evenly distribute the rounding error. A span under 80 cannot
	# accommodate an intermediate post without violating minimum spacing.
	var count := mini(floori(length / MIN_STEP), maxi(roundi(length / STEP), ceili(length / 62.0)))
	var points := []
	for i in count + 1:
		var p := a.lerp(b, float(i) / count) if count else a
		# Joined endpoints are already paid for.
		if not occupied(side, p):
			points.append(p)
	return points


static func occupied(side, pos: Vector2) -> bool:
	for b in side.forts:
		for p in b.slots:
			if Terrain.distance(pos, p) < MIN_STEP:
				return true
	return false


static func links(side) -> void:
	var neighbours := {}
	for b in side.forts:
		b.links.clear()
		neighbours[b.id] = {}
	for i in side.forts.size():
		var a: Dictionary = side.forts[i]
		for j in range(i + 1, side.forts.size()):
			var b: Dictionary = side.forts[j]
			var gap := Terrain.distance(a.pos, b.pos)
			if gap >= CLEARANCE + 2 * STEP:
				continue
			for p in a.slots:
				for q in b.slots:
					gap = minf(gap, Terrain.distance(p, q))
			if gap < CLEARANCE:
				neighbours[a.id][b.id] = gap
				neighbours[b.id][a.id] = gap
	# A nearer common neighbour already closes this span. Avoid drawing
	# through the next post in a straight run or diagonally over a corner.
	for b in side.forts:
		var near: Dictionary = neighbours[b.id]
		for id in near:
			if not _via_post(near, neighbours[id], near[id]):
				b.links.append(id)


static func _via_post(a: Dictionary, b: Dictionary, gap: float) -> bool:
	for id in a:
		if a[id] < gap and b.get(id, INF) < gap:
			return true
	return false
