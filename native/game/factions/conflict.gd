extends RefCounted
## Continuous war. The only source of attackers is the rival factory's paid
## inventory. There is no convoy, wave clock or automatic end to a quiet front.
const Sides = preload("res://game/factions/sides.gd")
const Roster = preload("res://game/factions/roster.gd")
const Terrain = preload("res://game/terrain.gd")
const Behavior = preload("res://game/behavior.gd")
const Routes = preload("res://game/navigation.gd")
const Combat = preload("res://game/combat.gd")


static func advance(g) -> void:
	var roster: Roster = g.factions
	roster.rival.step()
	if g.phase != "combat":
		return
	if roster.strike_ticks > 0:
		roster.strike_ticks -= 1
		g.strike_ready = roster.strike_ticks == 0
	roster.service_ticks = (roster.service_ticks + 1) % Roster.SERVICE_PERIOD
	if roster.service_ticks == 0:
		for b: Dictionary in g.buildings:
			b.charge = mini(b.stats.shield, b.charge + 1)
	if roster.service_ticks % 60 == 0:
		roster.rival.repair()


static func deploy(g) -> void:
	var roster: Roster = g.factions
	var rival := roster.rival
	roster.launch_ticks = maxi(0, roster.launch_ticks - 1)
	if roster.launch_ticks > 0 or rival.stock.is_empty() or g.enemies.size() >= Roster.MAX_ACTIVE:
		return
	var origin := rival.launch
	for other: Dictionary in g.enemies:
		if Terrain.distance(other.pos, origin) < rival.LAUNCH_BUFFER:
			return
	var kind: String = rival.stock.pop_front()
	var unit := Roster.enemy_spec(kind)
	var health := Roster.enemy_health(kind)
	var path: Array = g._launches[0].duplicate()
	unit.merge({"id": g._next_id, "owner": Roster.RIVAL, "pos": origin, "path": path,
		"angle": origin.angle_to_point(path[0]), "distance": Routes.length_from(origin, path),
		"slow": 0.0, "hp": health, "max_hp": health})
	Behavior.spawn(unit)
	g.enemies.append(unit)
	g._next_id += 1
	g.remaining = g.enemies.size()
	roster.launch_ticks = Roster.LAUNCH_DELAY


static func _damage(g, site: Dictionary, amount: int) -> void:
	g.factions.rival.damage(site.id, amount)
	if site.hp == 0:
		if g.factions.focus == site.id:
			g.factions.focus = ""
		g.events.append({"type": "rival_destroyed", "kind": site.kind, "pos": site.pos})


static func strike(g, pos: Vector2) -> void:
	g.factions.strike_ticks = Roster.STRIKE_DELAY
	for site: Dictionary in g.factions.rival.sites:
		if Sides.opponent(site) and site.hp > 0 and Terrain.distance(pos, site.pos) <= Combat.STRIKE_RADIUS and g.intel.visible(site.pos):
			_damage(g, site, 275)


static func priority(g) -> Dictionary:
	if not g.factions.focus.is_empty():
		for site: Dictionary in g.factions.rival.sites:
			if site.id == g.factions.focus and g.intel.visible(site.pos):
				return site
	return {}


static func _fire(g, vehicle: Dictionary, id: int, reach: float, damage: int) -> bool:
	var target := {}
	var nearest := INF
	for site: Dictionary in g.factions.rival.sites:
		if site.hp <= 0 or not Sides.opponent(site):
			continue
		var distance := Terrain.distance(vehicle.pos, site.pos)
		if distance > reach or not g.intel.visible(site.pos):
			continue
		if site.id == g.factions.focus:
			target = site
			break
		if distance < nearest:
			target = site
			nearest = distance
	if target.is_empty():
		return false
	if not vehicle.moving:
		vehicle.angle = vehicle.pos.angle_to_point(target.pos)
	g.events.append({"type": "shot", "kind": "tank", "site": id, "from": vehicle.pos, "to": target.pos})
	_damage(g, target, damage)
	return true


# Share weapon cooldowns with mobile combat so a vehicle never fires twice.
static func siege(g) -> void:
	if g._combat._tank_reload <= 0 and _fire(g, g.tank, -1, Combat.TANK_RANGE, 30 + (g.buildings[0].level - 1) * 15):
		g._combat._tank_reload = 0.8
	for unit: Dictionary in g.army.units:
		if not unit.refitting and unit.cooldown <= 1e-10 and _fire(g, unit, unit.id, unit.range, unit.damage):
			unit.cooldown = unit.interval
