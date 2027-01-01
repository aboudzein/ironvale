extends "res://game/spatial/targets.gd"
## Most shots need just the first mobile in range, falling back to the
## first structure. The field is in permanent id order, as is each bucket.
## Stop each scan at the best mobile already found, without sorting a copy.


# Reuse the grid while records stay in their cells. Exact distances use
# live positions. Roster changes always replace the entire field.
func moved(before: Vector2, after: Vector2) -> void:
	if not _buckets.is_empty() and (before * Terrain.GROUND / CELL).floor() != (after * Terrain.GROUND / CELL).floor():
		_buckets.clear()


func preferred(origin: Vector2, reach: float) -> Dictionary:
	var bounds := _bounds(origin, reach)
	var building := {}
	if not bounds.has_area():
		for t: Dictionary in _column:
			if t.hp <= 0 or Terrain.distance(origin, t.pos) > reach:
				continue
			if t.armor != "building":
				return t
			if not building:
				building = t
		return building
	var best := _column.size()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var group: Variant = _buckets.get(Vector2i(x, y))
			if group == null:
				continue
			for i: int in group:
				if i >= best:
					break
				var t: Dictionary = _column[i]
				if t.hp <= 0 or Terrain.distance(origin, t.pos) > reach:
					continue
				if t.armor != "building":
					best = i
					break
				if not building or t.id < building.id:
					building = t
	return building if best == _column.size() else _column[best]
