extends RefCounted
## Attack orders reserve a firing position for the entire selection before
## changing any route. A rejected order also leaves the old fire priority intact.
const Sides = preload("res://game/factions/sides.gd")
const Terrain = preload("res://game/terrain.gd")
const Routes = preload("res://game/navigation.gd")
const Army = preload("res://game/army.gd")
const Combat = preload("res://game/combat.gd")


static func targetable(g, site: Dictionary) -> bool:
	return Sides.opponent(site) and site.hp > 0 and (site.id == "hq" or g.intel.visible(site.pos))


static func order(g, ids: Array, with_vanguard: bool, site_id: String) -> String:
	if g.factions == null or g.phase not in ["prep", "combat"]:
		return "Attack unavailable"
	if g.phase == "prep":
		return "Declare war before attacking the rival base"
	var target := {}
	for site: Dictionary in g.factions.rival.sites:
		if site.id == site_id and targetable(g, site):
			target = site
			break
	if target.is_empty():
		return "Target unavailable"
	var selected := {}
	for id in ids:
		if not id is int or g.army.get_unit(id).is_empty() or not Sides.local(g.army.get_unit(id)):
			return "Select a vehicle first"
		selected[id] = true
	if selected.is_empty() and not with_vanguard:
		return "Select a vehicle first"

	var reserved: Array[Vector2] = []
	var group: Array[Dictionary] = []
	if with_vanguard:
		group.append({"id": -1, "pos": g.tank.pos, "range": Combat.TANK_RANGE})
	else:
		reserved.append(g.destination if g.tank.moving else g.tank.pos)
	for unit: Dictionary in g.army.units:
		if selected.has(unit.id):
			if unit.refitting:
				return "Wait for the refit or select ready vehicles"
			group.append(unit)
		else:
			reserved.append(unit.destination if unit.moving else unit.pos)

	# Short-range vehicles have fewer legal positions. Break ties by production
	# order so selecting the same squad in a different order gives the same move.
	group.sort_custom(func(a, b): return a.id > b.id if a.range == b.range else a.range < b.range)
	var planner := Routes.new(g.player_obstacles(), Routes.TANK_RADIUS)
	var paths := {}
	for unit in group:
		var path := _approach(planner, unit, target, reserved)
		if path.is_empty():
			return "No open firing position. Try a smaller squad or another target."
		paths[unit.id] = path
		reserved.append(path.back())
	if with_vanguard:
		g.follow_tank_path(paths[-1])
	for id in selected:
		Army._follow(g.army.get_unit(id), paths[id])
	g.factions.focus = site_id
	return ""


static func _approach(planner: Routes, unit: Dictionary, target: Dictionary, reserved: Array[Vector2]) -> Array[Vector2]:
	if Terrain.distance(unit.pos, target.pos) <= unit.range and Army._available(unit.pos, reserved):
		return planner.route(unit.pos, unit.pos)
	# Sweep from the near side in ground space. Offset both edges of the
	# firing annulus so a rounded endpoint stays clear and within gun range.
	var bearing: float = ((unit.pos - target.pos) * Terrain.GROUND).angle()
	var radius: float = unit.range - 4.0
	while radius >= target.radius + Routes.TANK_RADIUS + 4.0:
		var count := ceili(TAU * radius / (Army.SPACING * 0.5))
		for i in count:
			var turn := ceili(i / 2.0) * (-1 if i % 2 else 1)
			var offset := Vector2.from_angle(bearing + turn * TAU / count) * radius
			var slot: Vector2 = target.pos + offset / Terrain.GROUND
			if not Army._available(slot, reserved):
				continue
			var path := planner.route(unit.pos, slot)
			if not path.is_empty():
				return path
		radius -= Army.SPACING * 0.5
	return []
