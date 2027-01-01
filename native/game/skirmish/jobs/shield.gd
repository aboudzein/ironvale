extends RefCounted
const Terrain = preload("res://game/terrain.gd")


static func absorb(g, target: Dictionary) -> bool:
	var side = g.side(target.owner)
	for b in side.shields:
		if b.hp > 0 and b.charge > 0 and Terrain.distance(b.pos, target.pos) <= b.stats.range:
			b.charge -= 1
			g.event(side, "shield", {"id": b.id, "pos": target.pos, "from": b.pos, "amount": 1})
			return true
	return false


static func step(side) -> void:
	for b in side.shields:
		b.charge = mini(b.stats.shield, b.charge + 1)
