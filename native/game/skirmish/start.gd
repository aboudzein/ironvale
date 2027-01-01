extends RefCounted
## Prefer authored starts. Reserve a route from the escort to the apron,
## then fill clear sites around that corridor, with ore close to the refinery.
const Terrain = preload("res://game/terrain.gd")
const Rules = preload("res://game/rules.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Deployment = preload("res://game/deployment.gd")
const Routes = preload("res://game/navigation.gd")
const UNION := ["hq", "power", "refinery", "barracks", "factory", "cannon", "gatling", "cannon"]


static func setup(g, site: Vector2) -> String:
	var escort := Terrain.TANK_START
	if site == Rules.IDLE:
		for i in Rules.OUTPOST.size():
			g.structure(g.player, Rules.OUTPOST[i], Terrain.START[i])
	else:
		var error := Deployment.problem(site, true)
		if error != "":
			return error
		g.structure(g.player, "hq", site)
		escort = Deployment.escort(site)
		for kind in Rules.OUTPOST:
			g.player.credits += Buildings.price(kind)
	var home: Vector2 = g.structures[0].pos
	var candidates: Array = Terrain.current.starts.duplicate()
	var fallback := []
	for y in range(1, 10):
		for x in range(1, 10):
			fallback.append((Terrain.WORLD * Vector2(x, y) / 10).round())
	var farther := func(a, b): return Terrain.distance(home, a) > Terrain.distance(home, b)
	candidates.sort_custom(farther)
	fallback.sort_custom(farther)
	candidates.append_array(fallback)
	for origin in candidates:
		if Terrain.distance(home, origin) < 1100 or not _clear(origin, 117, g.structures):
			continue
		var layout := _layout(origin, home, g.structures)
		if layout.is_empty():
			continue
		var planner := Routes.new(g.structures + layout.sites, 40.0)
		var start := escort
		if planner.route(start, layout.apron).is_empty():
			if site == Rules.IDLE:
				continue
			start = Deployment.escort(site, func(p): return not planner.route(p, layout.apron).is_empty())
			if start == Vector2.INF:
				continue
		for b in layout.sites:
			g.structure(g.rival, b.kind, b.pos)
		g.spawn(g.player, "vanguard", start)
		g.spawn(g.rival, "vanguard", layout.apron)
		return ""
	return "No reachable Union base. Choose another site."


static func _clear(p: Vector2, r: float, obstacles: Array) -> bool:
	if Terrain.blocked(p, r):
		return false
	for crate in Terrain.SUPPLIES:
		if Terrain.distance(p, crate) < r + 40:
			return false
	for b in obstacles:
		if Terrain.distance(p, b.pos) < r + b.radius + 12:
			return false
	return true


static func _layout(origin: Vector2, home: Vector2, player: Array) -> Dictionary:
	var heading := ((home - origin) * Terrain.GROUND).normalized()
	var apron := origin + heading * 230 / Terrain.GROUND
	if not _clear(apron, 40, player):
		return {}
	var sites := [{"kind": "hq", "pos": origin, "radius": 117}]
	var reserved := player + [{"pos": apron, "radius": 70}]
	var points := []
	for r in [265, 475, 670]:
		for i in 24:
			points.append((origin + heading.rotated(i * TAU / 24) * r / Terrain.GROUND).round())
	for kind in UNION.slice(1):
		var radius: float = Buildings.spec(kind).radius
		var best := INF
		var at := Vector2.INF
		for p in points:
			if not _clear(p, radius, reserved + sites):
				continue
			var cost := Terrain.distance(origin, p)
			if kind == "refinery":
				var ore := INF
				for deposit in Terrain.ORE:
					if Terrain.distance(origin, deposit) <= 720 + 295 * (Terrain.regional_scale() - 1.0):
						ore = minf(ore, absf(Terrain.distance(p, deposit) - 240))
				cost = minf(ore, 2000) + cost * 0.1
			elif kind in ["cannon", "gatling"]:
				cost = Terrain.distance(home, p)
			elif kind in ["factory", "barracks"]:
				cost = Terrain.distance(apron, p)
			if cost < best:
				best = cost
				at = p
		if at == Vector2.INF:
			return {}
		sites.append({"kind": kind, "pos": at, "radius": radius})
	return {"sites": sites, "apron": apron}
