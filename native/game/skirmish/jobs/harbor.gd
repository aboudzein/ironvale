extends RefCounted
## Resolve the same point for a preview, a plan and the actual building.
const Terrain = preload("res://game/terrain.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const SLIP := 190.0


static func deposits(s) -> Array:
	var result := []
	for i in Terrain.DEPOSITS.size():
		var pos := Terrain.DEPOSITS[i]
		if not s.intel.known(pos):
			continue
		if s.buildings.any(func(b): return b.pos == pos) or s.scouted.values().any(func(b): return b.pos == pos):
			continue
		if s.game.ruins.any(func(r): return r.pos == pos and r.get("burn", 0) > 0 and (r.owner == s.id or s.sees(pos))):
			continue
		result.append(i)
	return result


static func snap(s, kind: String, pos: Vector2, angle: float) -> Dictionary:
	var site: String = Buildings.spec(kind).get("site", "")
	if site == "shore":
		var shore := Terrain.shore(pos)
		if not shore or shore.distance > 120:
			return {"error": "Build it on the shore"}
		pos = shore.pos
		angle = shore.normal.angle()
	elif site == "deposit":
		for i in deposits(s):
			if Terrain.distance(pos, Terrain.DEPOSITS[i]) <= 120:
				return {"pos": Terrain.DEPOSITS[i], "angle": angle}
		return {"error": "Build it on an offshore deposit"}
	elif site == "coast":
		var shore := Terrain.shore(pos)
		if not shore or shore.distance > 220:
			return {"error": "Too far from the shore"}
	return {"pos": pos, "angle": angle}


static func fits(spec: Dictionary, p: Vector2, angle: float) -> bool:
	match spec.get("site", ""):
		"shore":
			var shore := Terrain.shore(p)
			var normal := Vector2.from_angle(angle)
			if not shore or shore.distance > 0.01 or normal.dot(shore.normal) < 0.9999:
				return false
			var hall := p - normal * 50 / Terrain.GROUND
			# The last ten units of the hall overhang the shore.
			return not Terrain.blocked(hall, 49.99) and not Terrain.intersects(hall, 60, Terrain.WORLD, Terrain._shapes) \
					and Terrain.afloat(p + normal * 60 / Terrain.GROUND, 50)
		"deposit":
			return p in Terrain.DEPOSITS and Terrain.afloat(p, spec.radius)
		"coast":
			return Terrain.coastal and Terrain.shore(p).get("distance", INF) <= 220 and not Terrain.blocked(p, spec.radius)
	return not Terrain.blocked(p, spec.radius)


static func slip(pos: Vector2, angle: float) -> Vector2:
	return pos + Vector2.from_angle(angle) * SLIP / Terrain.GROUND


static func exit_clear(g, s, p: Vector2, angle: float) -> bool:
	return g.planner(s.id, Units.spec("frigate").radius, 0, true).open_sea(slip(p, angle))
