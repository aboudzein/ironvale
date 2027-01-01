extends RefCounted
## Prefer authored starts. Reserve a route from the escort to the apron,
## then fill clear sites around that corridor, with ore close to the refinery.
const Terrain = preload("res://game/terrain.gd")
const Rules = preload("res://game/rules.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Deployment = preload("res://game/deployment.gd")
const Routes = preload("res://game/navigation.gd")
const Commander = preload("commander/commander.gd")
const Base = preload("commander/base.gd")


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
	for y in range(2, 19):
		for x in range(2, 19):
			fallback.append((Terrain.WORLD * Vector2(x, y) / 20).round())
	var farther := func(a, b): return Terrain.distance(home, a) > Terrain.distance(home, b)
	candidates.sort_custom(farther)
	var scores := {}
	for p: Vector2 in fallback:
		var edge := p.min(Terrain.WORLD - p) * Terrain.GROUND
		var score := Terrain.distance(home, p) + minf(640, minf(edge.x, edge.y))
		for deposit in Base.local_ore(p):
			score += maxf(0, 650 - 4 * absf(Terrain.distance(p, deposit) - 465))
		for i in 16:
			if not Terrain.blocked(p + Vector2.from_angle(i * TAU / 16) * 500 / Terrain.GROUND, 80):
				score += 85
		scores[p] = score
	fallback.sort_custom(func(a, b): return scores[a] > scores[b])
	# Prefer a real mining start over an isolated corner on player maps.
	for mining in [true, false]:
		for p in fallback:
			if mining == (not Base.local_ore(p).is_empty()):
				candidates.append(p)
	var best := {}
	var launch := escort
	for origin in candidates:
		if Terrain.distance(home, origin) < 1100 or not Base.clear(origin, 117, g.structures):
			continue
		var layout := Base.opening(origin, g.structures)
		if layout.is_empty() or (best and layout.sites.size() <= best.sites.size()):
			continue
		var planner := Routes.new(g.structures + layout.sites, 40.0)
		var start := escort
		if planner.route(start, layout.apron).is_empty():
			if site == Rules.IDLE:
				continue
			start = Deployment.escort(site, func(p): return not planner.route(p, layout.apron).is_empty())
			if start == Vector2.INF:
				continue
		best = layout
		launch = start
		if best.sites.size() == Base.OPENING.size():
			break
	if best.is_empty():
		return "No reachable Union base. Choose another site."
	for b in best.sites:
		g.structure(g.rival, b.kind, b.pos)
	g.spawn(g.player, "vanguard", launch)
	g.spawn(g.rival, "vanguard", best.apron)
	if g.config.get("commander", true):
		g.rival.commander = Commander.new()
		g.rival.commander.prepare(g, g.rival)
	return ""
