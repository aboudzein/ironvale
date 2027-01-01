extends "res://game/navigation.gd"
## For an assault, try hard obstacles first. Only if the destination is
## sealed do we charge for destroying enemy footprints. Walk the weighted
## grid path BEFORE smoothing so shortcuts cannot skip a cheaper breach.
var _soft := []


static func obstacles(game, owner: String, ignore := 0) -> Array:
	var result := []
	for b in game.structures:
		if b.id == ignore or (b.owner == owner and b.jobs.has("gate") and b.working):
			continue
		for p in b.slots:
			result.append({"pos": p, "radius": b.radius, "id": b.id, "owner": b.owner, "hp": b.hp})
	return result


func _init(layout: Array, radius: float, attacker := "") -> void:
	var solid := []
	for b in layout:
		if attacker != "" and b.owner != attacker:
			_soft.append(b)
		else:
			solid.append(b)
	super(solid, radius)


func _prepare_grid() -> void:
	super()
	for b in _soft:
		var r: float = b.radius + _radius + 5
		var pad := Vector2(r, r * Terrain.ASPECT)
		var lo := Vector2i((b.pos - pad) / CELL).max(Vector2i.ZERO)
		var hi := Vector2i((b.pos + pad) / CELL).min(_bounds.size - Vector2i.ONE)
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var cell := Vector2i(x, y)
				if Terrain.distance(_grid.get_point_position(cell), b.pos) <= r:
					_grid.set_point_weight_scale(cell, _grid.get_point_weight_scale(cell) + b.hp / 120.0)


func breach(origin: Vector2, goal: Vector2, reach: float) -> Dictionary:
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
			return {"path": approach(origin, path, struck.pos, reach), "breach": struck.id}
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
