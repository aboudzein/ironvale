extends RefCounted
const Terrain = preload("res://game/terrain.gd")


static func contact(side, pos: Vector2) -> bool:
	for b in side.radars:
		if Terrain.distance(pos, b.pos) <= b.stats.range:
			return true
	return false
