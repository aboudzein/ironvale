extends RefCounted
## Read 0.10 through its original validator. Only choices and surviving sites
## cross the boundary. Rebuild all health, prices and jobs from the registries.
const City = preload("res://game/city.gd")
const Game = preload("skirmish.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const Rules = preload("res://game/rules.gd")
const Terrain = preload("res://game/terrain.gd")
const Movement = preload("movement.gd")
const Routes = preload("routes.gd")
const Produce = preload("jobs/produce.gd")


static func convert(data: Dictionary, extras: Dictionary, make_commander := Callable()) -> Game:
	if data.get("mode") != "skirmish":
		return null
	var old := City.restore(data, extras)
	if not old is City.Checkpoint:
		return null
	var previous := Buildings.use_packs(extras)
	var match_game := _convert(old, make_commander)
	if not match_game:
		Buildings.use_packs(previous)
	return match_game


static func _convert(old: City.Checkpoint, make_commander: Callable) -> Game:
	var g := Game.new({"outpost": old.factions.outpost_start}, Rules.IDLE, true)
	g.phase = old.phase
	g.claimed.assign(old.claimed)
	g.outposts.assign(old.outposts)
	g.player.strike_ticks = old.factions.strike_ticks
	g.player.credits = old.credits
	g.player.alloy = old.industry.alloy
	if not g.intel.restore(old.intel.explored()):
		return null
	for site in old.buildings:
		if not Buildings.spec(site.kind):
			return null
		var b := _site(g, g.player, site)
		if b.kind == "factory":
			b.queue = old.industry.queue_for(b.pos)
			b.progress[0] = old.industry.progress(b.pos)
	if not _directives(g.player.orders, old.directives):
		return null
	var base := old.factions.rival
	g.rival.credits = base.credits
	g.rival.alloy = base.alloy
	# The old Union had no Vanguard. Use the same replacement clock as a loss.
	g.rival.recovery = 3600
	for site in base.sites:
		if site.hp == 0:
			continue
		var b := _site(g, g.rival, site)
		if b.kind == "factory" and base.producing:
			b.queue.append(base.producing)
			b.progress[0] = base.progress()
	var v := g.spawn(g.player, "vanguard", old.tank.pos, old.tank.angle)
	_route(v, old.tank_route())
	for vehicle in old.army.units:
		var u := g.spawn(g.player, vehicle.kind, vehicle.pos, vehicle.angle)
		u.level = vehicle.level
		var stats := Units.stats(u.kind, u.level)
		u.damage = stats.damage
		u.range = stats.range
		u.refitting = vehicle.refitting
		u.refit_progress = vehicle.refit_progress
		_route(u, vehicle.path)
	# The old enemy column had a smaller footprint. Move only vehicles that
	# would otherwise resume inside an obstacle, then unpack the paid reserve.
	var routes := Routes.new(Routes.obstacles(g, "rival"), Routes.TANK_RADIUS)
	for vehicle in old.enemies:
		var p := _park(g, routes, vehicle.pos)
		if p == Rules.IDLE:
			return null
		g.spawn(g.rival, vehicle.kind, p, vehicle.angle)
	for kind in base.stock:
		var p := _park(g, routes, base.launch, true)
		if p == Rules.IDLE:
			return null
		g.spawn(g.rival, kind, p)
	for s in g.sides:
		g.refresh(s, true)
	g.fleet.discover(g)
	g.fleet.plan(g)
	g._observe()
	if make_commander.is_valid():
		g.rival.commander = make_commander.call(g, g.rival)
		if not g.rival.commander:
			return null
		if g.rival.commander.has_method("prepare"):
			g.rival.commander.prepare(g, g.rival)
	g.events.clear()
	g.prepare_routes()
	return g


static func _site(g, side, site: Dictionary) -> Dictionary:
	var b: Dictionary = g.structure(side, site.kind, site.pos)
	while b.level < site.level:
		b.raising = b.level + 1
		g.finish_site(b)
	return b


static func _directives(orders, old) -> bool:
	orders.enabled = old.enabled
	orders.reserve = old.reserve
	orders.alloy = old.alloy
	orders.priority = old.priority
	orders.targets.merge(old.targets, true)
	orders.rally = old.dispatch.rally
	for kind in orders.levels:
		if old.levels.has(kind):
			orders.levels[kind] = old.levels[kind]
		elif Buildings.spec(kind).jobs.has("weapon"):
			orders.levels[kind] = old.levels.defense
	for plan in old.dispatch.plans:
		if not Buildings.spec(plan.kind):
			return false
		orders.plans.append({"kind": plan.kind, "pos": plan.pos, "angle": 0.0})
	return true


static func _route(u: Dictionary, path: Array) -> void:
	if path:
		Movement.follow(u, path.duplicate())
		u.post = u.destination
		u.order = {"type": "move", "target": 0, "pos": u.destination}


static func _park(g, routes: Routes, at: Vector2, reserve := false) -> Vector2:
	if routes._open(at) and (not reserve or not Produce._occupied(g, at, 40)):
		return at
	for ring in range(1, 25):
		for i in 32:
			var p := at + Vector2.from_angle(TAU * i / 32) * (24 * ring) / Terrain.GROUND
			if routes._open(p) and not Produce._occupied(g, p, 40):
				return p
	return Rules.IDLE
