extends RefCounted
const Terrain = preload("res://game/terrain.gd")
const STEP := 52.0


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
	var delta := (b - a) * Terrain.GROUND
	var count := roundi(delta.length() / STEP)
	var points := []
	for i in count + 1:
		var p := a + delta.normalized() * STEP * i / Terrain.GROUND
		# Joined endpoints are already paid for.
		if snap(side, p) == p and not occupied(side, p):
			points.append(p)
	return points


static func occupied(side, pos: Vector2) -> bool:
	for b in side.forts:
		for p in b.slots:
			if Terrain.distance(pos, p) < 1.0:
				return true
	return false


static func links(side) -> void:
	for b in side.forts:
		b.links.clear()
	for i in side.forts.size():
		var a: Dictionary = side.forts[i]
		for j in range(i + 1, side.forts.size()):
			var b: Dictionary = side.forts[j]
			if Terrain.distance(a.pos, b.pos) > 167:
				continue
			if _joined(a, b):
				a.links.append(b.id)
				b.links.append(a.id)


static func _joined(a: Dictionary, b: Dictionary) -> bool:
	for p in a.slots:
		for q in b.slots:
			if Terrain.distance(p, q) <= 62.01:
				return true
	return false
