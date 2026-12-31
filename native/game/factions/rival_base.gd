extends RefCounted
## Geometry is derived from the map and original HQ. A later player building
## can invalidate a saved layout, but must never relocate the rival on load.
const Sides = preload("res://game/factions/sides.gd")
const Terrain = preload("res://game/terrain.gd")
const Routes = preload("res://game/navigation.gd")
const Catalog = preload("res://game/catalog.gd")
const Industry = preload("res://game/industry.gd")
const Deployment = preload("res://game/deployment.gd")
const SEPARATION := 900.0
const LAUNCH_BUFFER := 105.0
const DURABILITY := {"hq": 1600, "factory": 850, "refinery": 650}
const TIER := 3


static func _site(kind: String, pos: Vector2) -> Dictionary:
	var spec: Dictionary = Industry.STRUCTURES.factory if kind == "factory" else Catalog.CORE[kind]
	var site := Catalog.structure(spec, kind, pos)
	site.level = TIER
	site.stats = Catalog.stats(spec, TIER)
	site.merge({"owner": Sides.RIVAL, "id": kind, "hp": DURABILITY[kind], "max_hp": DURABILITY[kind]})
	return site


static func _available(pos: Vector2, radius: float, player: Vector2) -> bool:
	if Terrain.blocked(pos, radius) or Terrain.distance(pos, player) < SEPARATION:
		return false
	for supply in Terrain.SUPPLIES:
		if Terrain.distance(pos, supply) < radius + Routes.TANK_RADIUS:
			return false
	for front in Terrain.FRONTS:
		if Terrain.distance(pos, front) < radius + 100.0:
			return false
	return true


static func fits(sites: Array[Dictionary], launch: Vector2, buildings: Array) -> bool:
	for building: Dictionary in buildings:
		if Terrain.distance(building.pos, launch) < building.radius + LAUNCH_BUFFER:
			return false
		for site in sites:
			if Terrain.distance(building.pos, site.pos) < building.radius + site.radius + 8:
				return false
	return true


static func _origins(player: Vector2) -> Array[Vector2]:
	# Prefer the map author's most distant start. Maps with a single
	# starting point also support a rival through a sparse interior grid.
	var farther := func(a: Vector2, b: Vector2) -> bool:
		var x := Terrain.distance(a, player)
		var y := Terrain.distance(b, player)
		return a < b if x == y else x > y
	var starts: Array[Vector2] = Terrain.current.starts.duplicate()
	starts.sort_custom(farther)
	for divisions in [10, 20]:
		var fallback: Array[Vector2] = []
		for y in range(1, divisions):
			for x in range(1, divisions):
				if divisions == 20 and x % 2 == 0 and y % 2 == 0:
					continue
				fallback.append((Vector2(x, y) * Terrain.WORLD / divisions).round())
		fallback.sort_custom(farther)
		starts.append_array(fallback)
	return starts


static func locate(player: Vector2) -> Dictionary:
	if Terrain.blocked(player, Catalog.CORE.hq.radius):
		return {}
	var escort := Terrain.TANK_START if player == Terrain.START[0] else Deployment.escort(player)
	if escort == Vector2.INF:
		return {}
	var initial := []
	if player == Terrain.START[0]:
		for i in range(1, Terrain.START.size()):
			initial.append({"pos": Terrain.START[i], "radius": Terrain.OUTPOST_RADII[i]})
	for home in _origins(player):
		if not _available(home, Catalog.CORE.hq.radius, player):
			continue
		var heading := ((player - home) * Terrain.GROUND).normalized()
		# The deployment apron sits between the two production sites. A
		# friendly tank on the apron can reach all three sites with its gun.
		for turn in [0, 1, -1, 2, -2, 3, -3, 4]:
			var axis := heading.rotated(turn * PI / 4.0)
			var launch := (home + axis * 225.0 / Terrain.GROUND).round()
			var side := axis.orthogonal() * 193.0 / Terrain.GROUND
			var factory := (launch + side).round()
			var refinery := (launch - side).round()
			if not _available(launch, Routes.TANK_RADIUS, player) \
					or not _available(factory, Industry.STRUCTURES.factory.radius, player) \
					or not _available(refinery, Catalog.CORE.refinery.radius, player):
				continue
			var sites: Array[Dictionary] = [
				_site("hq", home), _site("factory", factory), _site("refinery", refinery),
			]
			if not fits(sites, launch, initial):
				continue
			var layout := initial + sites
			if Routes.new(layout, Routes.UNIT_RADIUS).route(launch, player).is_empty():
				continue
			layout.append({"pos": player, "radius": Catalog.CORE.hq.radius})
			var planner := Routes.new(layout, Routes.TANK_RADIUS)
			var start := escort
			if planner.route(start, launch).is_empty():
				if player == Terrain.START[0]:
					continue
				# A lakeside HQ can leave the first clear parking space isolated.
				start = Deployment.escort(player, func(p): return not planner.route(p, launch).is_empty())
				if start == Vector2.INF:
					continue
			return {"sites": sites, "launch": launch, "escort": start}
	return {}
