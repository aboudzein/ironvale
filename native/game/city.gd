extends RefCounted
## A city save records choices and progress. Rebuild stats, routes and sight from the
## installed catalog, so a save never supplies code, scripts or arbitrary weapon data.
const Mission = preload("res://game/mission.gd")
const Catalog = preload("res://game/catalog.gd")
const Terrain = preload("res://game/terrain.gd")
const Routes = preload("res://game/navigation.gd")
const WaveSave = preload("res://game/wave_save.gd")
const FactionSave = preload("res://game/factions/faction_save.gd")
const VERSION := 1


static func capture(g: Mission) -> Dictionary:
	if g.phase not in ["prep", "combat"] or not g.deployment_error.is_empty():
		return {}
	var layout := []
	for b: Dictionary in g.buildings:
		layout.append([b.kind, b.pos, b.level])
	var data := {
		"map_id": Terrain.current.id, "map_digest": Terrain.current.digest,
		"defenses": g.defenses.snapshot(g.buildings),
		"tank_path": g.tank_route(),
		"no_rush": g.no_rush, "phase": g.phase, "hauling": g.hauling.snapshot(),
		"version": VERSION, "layout": layout, "wave": g.wave, "hp": g.hp,
		"credits": g.credits, "kills": g.kills, "claimed": g.claimed.duplicate(),
		"outposts": g.outposts.duplicate(), "explored": g.intel.explored(),
		"vanguard": g.tank.pos, "heading": g.tank.angle, "destination": g.destination,
		"army": g.army.snapshot(), "industry": g.industry.snapshot(),
		"directives": g.directives.snapshot(),
	}
	if g.factions:
		data.mode = "skirmish"
		data.factions = g.factions.snapshot()
		data.samples = g.intel.samples()
		data.battle = FactionSave.capture(g)
	else:
		data.battle = WaveSave.capture(g)
	return data


static func valid_mode(data: Dictionary) -> bool:
	if not data.get("no_rush", true) is bool or data.get("phase", "prep") not in ["prep", "combat"]:
		return false
	# Original Classic and No Rush files have no explicit mode field.
	if not data.has("mode"):
		return not data.has("factions") and not data.has("samples")
	if not data.mode is String or data.mode != "skirmish" or not data.get("no_rush", false) or data.get("wave") != 1:
		return false
	if not data.has("map_id") or not data.has("phase") or not data.get("factions") is Dictionary:
		return false
	if not data.get("samples") is PackedVector2Array or data.samples.size() != data.army.size() + 1:
		return false
	return data.get("battle") is Dictionary and data.battle.get("phase") is String and data.battle.phase == data.phase


static func _valid_ids(value: Variant, size: int) -> bool:
	if not value is Array or value.size() > size:
		return false
	var seen := {}
	for id in value:
		if not id is int or id < 0 or id >= size or seen.has(id):
			return false
		seen[id] = true
	return true


static func _layout(g: Mission, layout: Array) -> bool:
	if layout.is_empty() or layout.size() > 1024:
		return false
	g.buildings.clear()
	for row in layout:
		if not row is Array or row.size() != 3 or not row[0] is String or not row[1] is Vector2 or not row[2] is int:
			return false
		var kind: String = row[0]
		if not g.catalog.has(kind) or (kind == "hq") != g.buildings.is_empty() or row[2] < 1 or row[2] > 3:
			return false
		var b := Catalog.structure(g.catalog[kind], kind, row[1])
		if Terrain.blocked(b.pos, b.radius):
			return false
		for other in g.buildings:
			if Terrain.distance(b.pos, other.pos) < b.radius + other.radius + 8:
				return false
		g.buildings.append(b)
		while b.level < row[2]:
			b.spent += g.upgrade_cost(g.buildings.size() - 1)
			b.level += 1
		b.stats = g.stats(kind, b.level)
	return g.used() <= g.capacity()


static func restore(data: Dictionary, extras: Dictionary) -> Mission:
	# Pre-map saves were all played on the bundled Twin Lakes.
	if data.has("map_id") or data.has("map_digest"):
		if data.get("map_id") != Terrain.current.id or data.get("map_digest") != Terrain.current.digest:
			return null
	elif Terrain.current.id != "twin-lakes":
		return null
	if data.get("version") != VERSION or not data.get("layout") is Array:
		return null
	if not data.get("industry") is Dictionary or not data.get("army") is Array or not data.get("explored") is PackedByteArray:
		return null
	if not _valid_ids(data.get("claimed"), Terrain.SUPPLIES.size()) or not _valid_ids(data.get("outposts"), Terrain.CAMPS.size()):
		return null
	for key in ["hp", "wave", "kills", "credits"]:
		if not data.get(key) is int or data[key] < 0 or data[key] > 2147483647:
			return null
	if data.wave < 1 or data.wave > Mission.WAVE_COUNT or data.hp < 1 or data.hp > Mission.MAX_HP:
		return null
	if not data.get("vanguard") is Vector2 or not data.get("destination") is Vector2 or not data.get("heading") is float or not is_finite(data.heading):
		return null
	if not valid_mode(data):
		return null
	var skirmish := data.has("mode")
	var g := Mission.new(extras, Mission.IDLE, data.get("no_rush", true))
	g.enemies.clear()
	g._next_id = 1
	if not _layout(g, data.layout) or not g.intel.restore(data.explored):
		return null
	if Terrain.blocked(data.vanguard, Routes.TANK_RADIUS):
		return null
	# Locate the rival from this save's HQ, before validating any unit routes.
	if skirmish:
		if not g.configure_skirmish():
			return null
		g.phase = data.phase
		if not g.factions.restore(data.factions):
			return null
		if g.factions.outpost_start and g.buildings[0].pos != Terrain.START[0]:
			return null
	elif not g._reroute(g.buildings):
		return null
	var obstacles: Array = g.player_obstacles()
	if skirmish and not Routes.new(obstacles, Routes.TANK_RADIUS).valid_path(data.vanguard, []):
		return null
	if not g.army.restore(data.army, obstacles) or not g.industry.restore(data.industry, g.buildings, g.army):
		return null
	g.wave = data.wave
	g.kills = data.kills
	g.credits = data.credits
	g.hp = data.hp
	g.claimed.assign(data.claimed)
	g.outposts.assign(data.outposts)
	g.tank.pos = data.vanguard
	g.tank.angle = data.heading
	if skirmish:
		if not g.intel.rebuild_sampled(data.get("samples"), g.buildings, g.outposts, g.tank.pos, g.army.units):
			return null
	else:
		g.intel.rebuild(g.buildings, g.outposts, g.tank.pos, g.army.units)
	if g.no_rush:
		if not data.has("hauling"):
			g.hauling.trucks.clear()
			g.hauling.rebuild(obstacles, g.intel)
		elif not g.hauling.restore(data.hauling, obstacles, g.intel):
			return null
	elif not g.army.units.is_empty():
		return null
	# Restore marked sites only after their explored ground and supply claims.
	if g.no_rush and data.has("directives") and not g.directives.restore(data.directives, g):
		return null
	if data.has("tank_path"):
		var path: Variant = data.tank_path
		if not path is Array or path.size() > 4096 or path.is_empty() != (data.destination == Mission.IDLE):
			return null
		if not path.is_empty():
			if path.back() != data.destination or not Routes.new(obstacles, Routes.TANK_RADIUS).valid_path(g.tank.pos, path):
				return null
			g._tank_path.assign(path)
			g.destination = data.destination
			g.tank.moving = true
	elif data.destination != Mission.IDLE:
		g.order(data.destination)
	if skirmish:
		if not FactionSave.restore(g, data.battle):
			return null
	else:
		g._stage()
		if data.has("battle"):
			if not WaveSave.restore(g, data.battle) or g.phase != data.get("phase"):
				return null
		elif not g.no_rush or data.get("phase", "prep") != "prep":
			return null
	if not g.defenses.restore(data.get("defenses", {}), g.buildings, g.phase):
		return null
	return g
