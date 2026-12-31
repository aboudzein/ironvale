extends RefCounted
## An alternate skirmish starts with HQ, its scout and the cash value of the original base.
const Terrain = preload("res://game/terrain.gd")
const Catalog = preload("res://game/catalog.gd")
const Navigation = preload("res://game/navigation.gd")
const FRONT_BUFFER := 510.0


static func funds() -> int:
	var total := 850
	for kind in Catalog.STARTING:
		total += Catalog.CORE[kind].cost
	return total


static func problem(pos: Vector2, skirmish := false) -> String:
	var radius: float = Catalog.CORE.hq.radius
	if Terrain.blocked(pos, radius):
		return "Find clear ground for the HQ."
	if not skirmish:
		for front in Terrain.FRONTS:
			if Terrain.distance(pos, front) < FRONT_BUFFER:
				return "Too close to an enemy approach."
	for crate in Terrain.SUPPLIES:
		if Terrain.distance(pos, crate) < radius + Navigation.TANK_RADIUS:
			return "Keep supply caches accessible."
	if escort(pos) == Vector2.INF:
		return "Leave room for Vanguard."
	return ""


static func escort(pos: Vector2, reachable := Callable()) -> Vector2:
	for i in 12:
		var offset := Vector2.from_angle(PI * (0.88 + i / 6.0)) * 197 / Terrain.GROUND
		var at := pos + offset
		if Terrain.blocked(at, Navigation.TANK_RADIUS):
			continue
		var clear := true
		for p in Terrain.SUPPLIES:
			if Terrain.distance(at, p) < 68:
				clear = false
				break
		if clear and (not reachable.is_valid() or reachable.call(at)):
			return at
	return Vector2.INF
