extends RefCounted
## Prefer authored starts. Reserve a route from the escort to the apron,
## then fill clear sites around that corridor, with ore close to the refinery.
const Terrain = preload("res://game/terrain.gd")
const Rules = preload("res://game/rules.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Deployment = preload("res://game/deployment.gd")
const Routes = preload("res://game/navigation.gd")
const Haul = preload("res://game/haul_routes.gd")
const Commander = preload("commander/commander.gd")
const Base = preload("commander/base.gd")


## A bare site starts with the price of the outpost it goes without.
static func funds() -> int:
	return Rules.OUTPOST.reduce(func(sum: int, kind: String) -> int: return sum + Buildings.price(kind), Rules.CREDITS)


## `turn` is the angle of a headquarters on a site of the player's choice. The outpost
## stands the way its map was drawn.
static func setup(g, site: Vector2, turn := 0.0) -> String:
	var escort := Terrain.TANK_START
	if not Rules.stands(turn):
		return "Invalid angle"
	if site == Rules.IDLE:
		for i in Rules.OUTPOST.size():
			g.structure(g.player, Rules.OUTPOST[i], Terrain.START[i])
	else:
		var error := Deployment.problem(site, true)
		if error != "":
			return error
		g.structure(g.player, "hq", site, turn)
		escort = Deployment.escort(site)
		g.player.credits = funds()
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
	# Nearly equidistant authored flanks should not always favour the
	# first one. Manual deployments still get the farthest opponent.
	var choices := []
	for p in Terrain.current.starts:
		if Terrain.distance(home, p) >= 1100 and Base.clear(p, 117, g.structures):
			choices.append(p)
	if choices:
		choices.sort_custom(farther)
		var farthest := Terrain.distance(home, choices.front())
		var floor_distance := farthest * 0.98 if site == Rules.IDLE else farthest
		choices = choices.filter(func(p): return Terrain.distance(home, p) >= floor_distance)
	elif site == Rules.IDLE:
		choices = _mining_starts(g, fallback, home)
	# A near-tie on a coastal map can otherwise put the Union behind
	# the passes, too far inland to contest the player's shore.
	if Terrain.coastal and site == Rules.IDLE and Terrain.shore(home).distance <= 900:
		var ports := choices.filter(func(p): return Terrain.shore(p).distance <= 900)
		if ports:
			choices = ports
			if choices.size() == 1:
				candidates.push_front(choices.front())
	if choices.size() > 1:
		candidates.push_front(choices[g.rng.randi_range(0, choices.size() - 1)])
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

# On a map without a second authored site compare actual one-way haul
# lengths. The nearest ore can be across water, or right behind the dock.
static func _mining_starts(g, ranked: Array, home: Vector2) -> Array:
	var route := Haul.new(g.structures).plan(Terrain.START[4], Terrain.ORE)
	if not route:
		return []
	var distance := Routes.length_from(route.dock, route.path)
	var choices := []
	var checked := 0
	for p in ranked:
		var ore := Base.local_ore(p)
		if Terrain.distance(home, p) < 1100 or not ore or not Base.clear(p, 117, g.structures):
			continue
		if choices.any(func(q): return Terrain.distance(p, q) < 500):
			continue
		var layout := Base.opening(p, g.structures)
		if not layout or layout.sites.size() != Base.OPENING.size():
			continue
		route = Haul.new(g.structures + layout.sites).plan(layout.sites[2].pos, Terrain.ORE)
		if route and absf(Routes.length_from(route.dock, route.path) - distance) <= distance * 0.35:
			choices.append(p)
		checked += 1
		if choices.size() >= 2 or checked >= 10:
			break
	return choices
