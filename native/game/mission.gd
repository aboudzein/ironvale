extends RefCounted
## Skirmish simulation. Commands return an empty string on success or a reason
## for failure. Callers decide how to present the simulation's event queue.

const Terrain = preload("res://game/terrain.gd")
const Catalog = preload("res://game/catalog.gd")
const Routes = preload("res://game/navigation.gd")
const Waves = preload("res://game/waves.gd")
const Defenses = preload("res://game/defenses.gd")
const Behavior = preload("res://game/behavior.gd")
const Combat = preload("res://game/combat.gd")

const Directives = preload("res://game/directives.gd")
const Hauling = preload("res://game/hauling.gd")
const Industry = preload("res://game/industry.gd")
const Army = preload("res://game/army.gd")
const Deployment = preload("res://game/deployment.gd")
const Recon = preload("res://game/recon.gd")
const Roster = preload("res://game/factions/roster.gd")
const Conflict = preload("res://game/factions/conflict.gd")
const Assault = preload("res://game/factions/assault.gd")
const CAPTURE_RANGE := 157.0
const TICK := 1.0 / 60.0
const MAX_HP := 20
const WAVE_COUNT := 12
const TANK_SPEED := 230.0
const IDLE := Vector2(-1, -1)

var factions: Roster
var catalog: Dictionary
var no_rush := false
var mode: String:
	get: return "no_rush" if no_rush else "classic"
var defenses := Defenses.new()
var hauling := Hauling.new()
var industry := Industry.new()
var directives := Directives.new()
var deployment_error := ""
var buildings: Array = []
var enemies: Array = []
var events: Array = []
var claimed: Array = []
var army := Army.new(claimed)
var outposts: Array[int] = []
var intel := Recon.new()
var tank := {"pos": Terrain.TANK_START, "angle": 2.5, "moving": false}
var destination := IDLE
var credits := 850
var hp := MAX_HP
var wave := 1
var phase := "prep"
var remaining := 0
var total := 0
var kills := 0
var strike_ready := false

var _combat := Combat.new()
var _tank_path: Array[Vector2] = []
var _launches: Array = []
var _deployed := 0
var _next_id := 1
var _spawn_delay := 0.0
var _bank := 0.0


func _init(extras: Dictionary = {}, site := IDLE, industrial := false, skirmish := false) -> void:
	no_rush = industrial or skirmish
	catalog = Catalog.create(extras, no_rush)
	if site == IDLE:
		for i in Catalog.STARTING.size():
			var id: String = Catalog.STARTING[i]
			buildings.append(Catalog.structure(catalog[id], id, Terrain.START[i]))
	else:
		deployment_error = Deployment.problem(site, skirmish)
		if not deployment_error.is_empty():
			return
		buildings.append(Catalog.structure(catalog.hq, "hq", site))
		tank.pos = Deployment.escort(site)
		credits = Deployment.funds()
	if skirmish:
		if not configure_skirmish():
			deployment_error = "No reachable rival base. Choose another starting location or mode."
			return
		factions.outpost_start = site == IDLE
		tank.pos = factions.rival.escort
	elif not _reroute(buildings):
		deployment_error = "Choose a site reachable from every approach."
		return
	intel.rebuild(buildings, outposts, tank.pos, army.units)
	if no_rush:
		hauling.rebuild(player_obstacles(), intel)
	if not skirmish:
		_stage()


func configure_skirmish() -> bool:
	var roster := Roster.new()
	if not roster.rival.setup(buildings):
		return false
	factions = roster
	catalog.shield.description = "Absorbs hits on nearby defenses or HQ. Recovers one charge every 30 seconds during war."
	if not _reroute(buildings):
		factions = null
		return false
	army.foreign_sites = factions.rival.sites
	tank.owner = Roster.PLAYER
	for b: Dictionary in buildings:
		b.owner = Roster.PLAYER
		b.charge = b.stats.shield
	phase = "prep"
	total = 0
	remaining = 0
	_combat.reset()
	defenses.index(buildings)
	return true


func player_obstacles() -> Array:
	return buildings if factions == null else buildings + factions.rival.sites


func enemy_obstacles(layout: Array) -> Array:
	var obstacles := layout.slice(1)
	if factions != null:
		obstacles.append_array(factions.rival.sites)
	return obstacles


func _finished() -> bool:
	return phase == "lost" or phase == "won"


func fronts() -> Array[Vector2]:
	var result: Array[Vector2] = []
	if factions != null:
		result.append(factions.rival.launch)
		return result
	for index in Waves.DATA[wave - 1].entrances:
		result.append(Terrain.FRONTS[index])
	return result


func stats(kind: String, level: int) -> Dictionary:
	return Catalog.stats(catalog[kind], level) if catalog.has(kind) else {}


func ore_bonus(pos: Vector2) -> int:
	return Terrain.ore_bonus(pos)


func income() -> int:
	if no_rush:
		return industry.income(buildings)
	var value := 0
	for b: Dictionary in buildings:
		value += b.stats.income
		if b.sprite == "refinery":
			value += ore_bonus(b.pos)
	return value


func capacity() -> int:
	var value := 0
	for b: Dictionary in buildings:
		value += maxi(0, -b.stats.power)
	return value


func used() -> int:
	var value := 0
	for b: Dictionary in buildings:
		value += maxi(0, b.stats.power)
	return value


func _valid(site: int) -> bool:
	return site >= 0 and site < buildings.size()


func upgrade_cost(site: int) -> int:
	if not _valid(site) or buildings[site].level >= 3:
		return 0
	var b: Dictionary = buildings[site]
	if b.kind == "hq":
		return 375 if b.level == 1 else 550
	return roundi(catalog[b.kind].cost * (0.8 if b.level == 1 else 1.2))


func refund(site: int) -> int:
	if not _valid(site) or site == 0:
		return 0
	return floori(buildings[site].spent * 0.75)


# A commander may mark a site before its funds, power or workforce arrive.
func site_problem(kind: String, pos: Vector2) -> String:
	if _finished():
		return "Mission complete"
	if not catalog.has(kind) or kind == "hq":
		return "Invalid structure"
	if not intel.known(pos):
		return "Scout this area with Vanguard first"
	var spec: Dictionary = catalog[kind]
	var radius: float = spec.radius
	if Terrain.blocked(pos, radius):
		return "Terrain obstructed"
	if factions == null:
		for entrance: Vector2 in Terrain.FRONTS:
			if Terrain.distance(pos, entrance) < radius + 100:
				return "Enemy staging area"
	else:
		if Terrain.distance(pos, factions.rival.launch) < radius + factions.rival.LAUNCH_BUFFER:
			return "Rival deployment area"
		for site in factions.rival.sites:
			if Terrain.distance(pos, site.pos) < radius + site.radius + 8:
				return "Rival base"
	for i in Terrain.SUPPLIES.size():
		if i not in claimed and Terrain.distance(pos, Terrain.SUPPLIES[i]) < radius + Routes.TANK_RADIUS:
			return "Collect supplies first"
	for b: Dictionary in buildings:
		if Terrain.distance(pos, b.pos) < radius + b.radius + 8:
			return "Site occupied"
	return ""


func can_build(kind: String, pos: Vector2) -> String:
	var error := site_problem(kind, pos)
	if error != "":
		return error
	var spec: Dictionary = catalog[kind]
	var radius: float = spec.radius
	if army.obstructs(pos, radius):
		return "Move your vehicles first"
	if Terrain.distance(tank.pos, pos) < radius + Routes.TANK_RADIUS:
		return "Move your tank first"
	for unit: Dictionary in enemies:
		if Terrain.distance(unit.pos, pos) < radius + Routes.UNIT_RADIUS:
			return "Vehicle in the way"
	if credits < spec.cost:
		return "Insufficient credits"
	if used() + spec.power > capacity():
		return "Insufficient power"
	return ""


func build(kind: String, pos: Vector2) -> String:
	var error := can_build(kind, pos)
	if error != "":
		return error
	var candidate := buildings.duplicate()
	candidate.append(Catalog.structure(catalog[kind], kind, pos))
	if not _reroute(candidate):
		return "Keep a route to headquarters open"
	buildings = candidate
	if factions != null:
		buildings.back().owner = Roster.PLAYER
	elif phase == "combat":
		buildings.back().charge = 0
	defenses.index(buildings)
	if no_rush:
		directives.dispatch.built(self, buildings.back())
	credits -= catalog[kind].cost
	intel.rebuild(buildings, outposts, tank.pos, army.units)
	if no_rush:
		hauling.rebuild(player_obstacles(), intel)
	events.append({"type": "build", "pos": pos, "site": buildings.size() - 1, "kind": kind})
	return ""


func can_upgrade(site: int) -> String:
	if _finished():
		return "Mission complete"
	if not _valid(site):
		return "No structure"
	var b: Dictionary = buildings[site]
	if b.level >= 3:
		return "Maximum level"
	if credits < upgrade_cost(site):
		return "Insufficient credits"
	if used() - b.stats.power + stats(b.kind, b.level + 1).power > capacity():
		return "Insufficient power"
	return ""


func upgrade(site: int) -> String:
	var error := can_upgrade(site)
	if error != "":
		return error
	var b: Dictionary = buildings[site]
	var cost := upgrade_cost(site)
	credits -= cost
	b.spent += cost
	b.level += 1
	b.stats = stats(b.kind, b.level)
	if phase == "prep" or factions != null:
		b.charge = b.stats.shield
	intel.rebuild(buildings, outposts, tank.pos, army.units)
	if no_rush:
		hauling.refresh(player_obstacles(), intel)
		if hauling.trucks.has(b.pos):
			hauling.trucks[b.pos].level = b.level
	events.append({"type": "upgrade", "pos": b.pos, "site": site, "kind": b.kind})
	return ""


func can_sell(site: int) -> String:
	if _finished():
		return "Mission complete"
	if not _valid(site):
		return "No structure"
	if site == 0:
		return "Command center required"
	if used() - buildings[site].stats.power > capacity():
		return "Power plant required"
	if no_rush:
		return industry.can_sell(site, buildings, army)
	return ""


func sell(site: int) -> String:
	var error := can_sell(site)
	if error != "":
		return error
	var b: Dictionary = buildings[site]
	credits += refund(site)
	buildings.remove_at(site)
	defenses.index(buildings)
	_reroute(buildings)
	intel.rebuild(buildings, outposts, tank.pos, army.units)
	if no_rush:
		hauling.rebuild(player_obstacles(), intel)
	events.append({"type": "sell", "pos": b.pos, "site": site, "kind": b.kind})
	return ""


# Plan every route first. Only commit a construction if every current unit
# and every future entrance can still reach headquarters.
func _reroute(layout: Array) -> bool:
	var planner := Routes.new(enemy_obstacles(layout), Routes.UNIT_RADIUS)
	var hq: Vector2 = layout[0].pos
	var launches := []
	var entrances: Array = Terrain.FRONTS if factions == null else [factions.rival.launch]
	for entrance: Vector2 in entrances:
		var path := planner.route(entrance, hq)
		if path.is_empty():
			return false
		launches.append(path)
	var paths := []
	for unit: Dictionary in enemies:
		var path := planner.route(unit.pos, hq)
		if path.is_empty():
			return false
		paths.append(path)
	_launches = launches
	for i in enemies.size():
		var unit: Dictionary = enemies[i]
		unit.path = paths[i]
		unit.distance = Routes.length_from(unit.pos, unit.path)
	var solids: Array = layout if factions == null else layout + factions.rival.sites
	if not army.units.is_empty():
		army.reroute(solids)
	if tank.moving:
		_tank_path = Routes.new(solids, Routes.TANK_RADIUS).route(tank.pos, destination)
		if _tank_path.is_empty():
			tank.moving = false
			destination = IDLE
	return true


func train(site: int, kind: String) -> String:
	if not no_rush or _finished():
		return "Vehicle production unavailable"
	var error := industry.enqueue(site, kind, credits, buildings, army)
	if error == "":
		credits -= Industry.UNITS[kind].cost
	return error


func cancel_training(site: int) -> String:
	if not no_rush or _finished() or not _valid(site):
		return "Vehicle production unavailable"
	var refund_amount := industry.cancel(buildings[site].pos)
	if refund_amount == 0:
		return "No vehicles queued"
	credits += refund_amount
	return ""


func refit_cost(id: int) -> Dictionary:
	var unit := army.get_unit(id)
	if unit.is_empty() or unit.level >= Army.MAX_LEVEL:
		return {"credits": 0, "alloy": 0, "seconds": 0}
	var spec: Dictionary = Industry.UNITS[unit.kind]
	var scale := 0.5 if unit.level == 1 else 1.0
	return {"credits": ceili(spec.cost * scale), "alloy": ceili(spec.alloy * scale),
		"seconds": Army.REFIT_SECONDS[unit.level - 1]}


func refit_problem(id: int) -> String:
	if not no_rush or _finished():
		return "Field refits unavailable"
	if id == -1:
		return "Upgrade headquarters to improve Vanguard"
	var unit := army.get_unit(id)
	if unit.is_empty():
		return "Select a trained vehicle"
	if unit.refitting:
		return "Refit in progress"
	if unit.level >= Army.MAX_LEVEL:
		return "Maximum level"
	var cost := refit_cost(id)
	if credits < cost.credits:
		return "Insufficient credits"
	if industry.alloy < cost.alloy:
		return "Need more alloy from refineries"
	return ""


func refit(id: int) -> String:
	var error := refit_problem(id)
	if not error.is_empty():
		return error
	var cost := refit_cost(id)
	credits -= cost.credits
	industry.alloy -= cost.alloy
	army.begin_refit(army.get_unit(id), events)
	return ""


func command(ids: Array, pos: Vector2) -> String:
	if not no_rush or _finished():
		return "Army unavailable"
	return army.order(ids, pos, player_obstacles(), tank.pos)


func tank_route() -> Array[Vector2]:
	return _tank_path.duplicate()


func order(pos: Vector2) -> String:
	if _finished():
		return "Mission complete"
	if not Terrain.inside(pos):
		return "Outside the map"
	var planner := Routes.new(player_obstacles(), Routes.TANK_RADIUS)
	var route := planner.route(tank.pos, pos)
	# Issuing an order on a solid lookout sends the tank to the near side.
	if route.is_empty() and (not intel.known(pos) or _on_lookout(pos)):
		var approach: Vector2 = ((tank.pos - pos) * Terrain.GROUND).normalized()
		for ring in [112.0, 145.0, 224.0]:
			for j in [0, 1, -1, 2, -2, 3, -3, 4]:
				var candidate: Vector2 = pos + approach.rotated(j * PI / 4.0) * ring / Terrain.GROUND
				route = planner.route(tank.pos, candidate)
				if not route.is_empty():
					pos = candidate
					break
			if not route.is_empty():
				break
	if route.is_empty():
		return "Tank cannot reach that position"
	follow_tank_path(route)
	return ""


func follow_tank_path(route: Array[Vector2]) -> void:
	_tank_path = route
	destination = route.back()
	tank.moving = true


func attack(ids: Array, with_vanguard: bool, site_id: String) -> String:
	return Assault.order(self, ids, with_vanguard, site_id)


func _on_lookout(point: Vector2) -> bool:
	for site in Terrain.CAMPS:
		if Terrain.distance(site, point) <= 92.0:
			return true
	return false


func _move_tank() -> void:
	Routes.advance(tank, _tank_path, TANK_SPEED * TICK)
	intel.scout(tank.pos, army.units)
	for i in Terrain.CAMPS.size():
		if i not in outposts and Terrain.distance(tank.pos, Terrain.CAMPS[i]) <= CAPTURE_RANGE:
			outposts.append(i)
			intel.rebuild(buildings, outposts, tank.pos, army.units)
			events.append({"type": "capture", "pos": Terrain.CAMPS[i], "site": i})
	for i in Terrain.SUPPLIES.size():
		var cache: Vector2 = Terrain.SUPPLIES[i]
		if i not in claimed and Terrain.distance(tank.pos, cache) <= 60:
			claimed.append(i)
			credits += Terrain.SUPPLY_VALUE
			events.append({"type": "pickup", "pos": cache, "amount": Terrain.SUPPLY_VALUE})
	if _tank_path.is_empty():
		tank.moving = false
		destination = IDLE


func _stage() -> void:
	phase = "prep"
	strike_ready = false
	total = Waves.DATA[wave - 1].column.length()
	remaining = total
	_deployed = 0
	_spawn_delay = 0.45
	# A No Rush production cycle continues across the exact tick of a wave clear.
	if not no_rush:
		_bank = 0.0
	_combat.reset()
	defenses.index(buildings)
	for b: Dictionary in buildings:
		b.cooldown = 0.0
		b.jammed = 0.0
		b.charge = b.stats.shield
	if not no_rush:
		_stage_convoy()


func _stage_convoy() -> void:
	var lanes := fronts().size()
	var count := maxi(3, lanes)
	for i in count:
		_deploy(115.0 + floorf(float(count - 1 - i) / lanes) * 106.0)


func _deploy(progress: float) -> void:
	var entrance := Waves.entrance(wave, _deployed)
	var data: Dictionary = Waves.DATA[wave - 1]
	var path: Array = _launches[entrance].duplicate()
	var origin: Vector2 = Terrain.FRONTS[entrance]
	var unit: Dictionary = Waves.UNITS[data.column[_deployed]].duplicate()
	var health := roundi(data.health * unit.armor)
	unit.merge({
		"pos": origin, "angle": origin.angle_to_point(path[0]), "path": path, "id": _next_id,
		"hp": health, "max_hp": health, "distance": Routes.length_from(origin, path) - progress,
		"slow": 0.0,
	})
	Routes.advance(unit, path, progress)
	Behavior.spawn(unit)
	enemies.append(unit)
	_next_id += 1
	_deployed += 1


func declare_war() -> String:
	if factions == null or phase != "prep":
		return "Declaration unavailable"
	phase = "combat"
	strike_ready = true
	events.append({"type": "war"})
	return ""


func start_wave() -> String:
	if factions != null or phase != "prep":
		return "Wave unavailable"
	if no_rush:
		_stage_convoy()
	phase = "combat"
	strike_ready = true
	events.append({"type": "wave", "wave": wave})
	return ""


func strike(pos: Vector2) -> String:
	if phase != "combat" or not strike_ready:
		return "Airstrike unavailable"
	if not Terrain.inside(pos):
		return "Invalid target"
	if factions != null and not intel.visible(pos):
		return "Scout the strike target first"
	strike_ready = false
	if factions != null:
		Conflict.strike(self, pos)
	events.append({"type": "strike", "pos": pos})
	for unit: Dictionary in enemies:
		if Terrain.distance(unit.pos, pos) <= Combat.STRIKE_RADIUS:
			unit.hp -= 275 if factions != null else 220 + 55 * wave
	_resolve()
	return ""


# Both preparation orders and combat advance in fixed simulation increments.
func update(dt: float) -> void:
	if _finished() or not is_finite(dt) or dt <= 0:
		return
	if phase == "prep" and not tank.moving and not no_rush:
		return
	_bank += dt
	while _bank + 1e-10 >= TICK and not _finished():
		_bank -= TICK
		if tank.moving:
			_move_tank()
		var priority := Conflict.priority(self) if factions != null else {}
		if no_rush:
			var first := events.size()
			credits += industry.step(TICK, buildings, army, tank.pos, events)
			directives.step(self, first)
			if not army.units.is_empty():
				army.step(TICK, phase == "combat", enemies, events, priority)
				intel.scout(tank.pos, army.units)
			hauling.step(self, TICK)
		if factions != null:
			Conflict.advance(self)
		if phase == "combat":
			Behavior.step(self, TICK)
			Routes.march(enemies, TICK)
			if factions != null:
				Conflict.deploy(self)
			else:
				_spawn_delay -= TICK
				if _deployed < total and _spawn_delay <= 0:
					_reinforce()
			_combat.step(TICK, tank, buildings, enemies, events, detected, priority)
			if factions != null:
				Conflict.siege(self)
			_resolve()
		elif not tank.moving and not no_rush:
			_bank = 0.0


func _reinforce() -> void:
	var origin: Vector2 = Terrain.FRONTS[Waves.entrance(wave, _deployed)]
	for unit: Dictionary in enemies:
		if Terrain.distance(unit.pos, origin) < 105.0:
			return
	_deploy(0.0)
	_spawn_delay = 0.48


func detected(pos: Vector2) -> bool:
	return intel.visible(pos) or defenses.detected(pos)


func incoming(unit: Dictionary, target: Vector2, damage: int) -> void:
	events.append({"type": "incoming", "from": unit.pos, "pos": target,
		"kind": unit.kind, "id": unit.id, "amount": damage})
	if damage > 0:
		_damage_hq(damage)
	elif defenses.absorb(target, 1, events) > 0:
		for b: Dictionary in buildings:
			if b.pos == target:
				b.jammed = Defenses.JAM_TIME
				events.append({"type": "jammed", "pos": target})
				break


func _damage_hq(damage: int) -> void:
	var pos: Vector2 = buildings[0].pos
	var through := defenses.absorb(pos, damage, events)
	if through > 0:
		hp = maxi(0, hp - through)
		events.append({"type": "breach", "pos": pos, "amount": through})


func _resolve() -> void:
	var hq: Dictionary = buildings[0]
	for i in range(enemies.size() - 1, -1, -1):
		var unit: Dictionary = enemies[i]
		if unit.hp <= 0:
			kills += 1
			credits += unit.bounty
			events.append({"type": "destroy", "pos": unit.pos, "amount": unit.bounty})
		elif Terrain.distance(unit.pos, hq.pos) <= hq.radius:
			_damage_hq(unit.damage)
		else:
			continue
		remaining -= 1
		enemies.remove_at(i)
	if hp == 0:
		phase = "lost"
		strike_ready = false
		events.append({"type": "defeat"})
	elif factions != null:
		remaining = enemies.size()
		if factions.rival.sites[0].hp == 0:
			phase = "won"
			strike_ready = false
			events.append({"type": "victory", "amount": 0})
	elif remaining == 0:
		var earnings := 0 if no_rush else income()
		credits += earnings
		if wave == WAVE_COUNT:
			phase = "won"
			strike_ready = false
			events.append({"type": "victory", "amount": earnings})
		else:
			events.append({"type": "clear", "amount": earnings, "wave": wave})
			wave += 1
			_stage()
