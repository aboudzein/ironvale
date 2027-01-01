extends RefCounted
const Terrain = preload("res://game/terrain.gd")


static func covers(side, pos: Vector2) -> bool:
	for b in side.veils:
		if Terrain.distance(pos, b.pos) <= b.stats.cover:
			return true
	return false
