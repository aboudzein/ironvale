extends RefCounted
const Terrain = preload("res://game/terrain.gd")


static func step(side, b: Dictionary) -> void:
	var near := false
	if b.working:
		for u in side.field.candidates(b.pos, 120.0):
			if u.armor != "building" and Terrain.distance(u.pos, b.pos) <= 120:
				near = true
				break
	b.open = move_toward(b.open, 1.0 if near else 0.0, 0.1)
