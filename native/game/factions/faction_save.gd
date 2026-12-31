extends RefCounted
## A skirmish can have no attackers even after the war begins. Every hostile
## vehicle must come from the rival's paid production, including casualties.
const Roster = preload("res://game/factions/roster.gd")
const Routes = preload("res://game/navigation.gd")
const BattleSave = preload("res://game/battle_save.gd")


static func capture(g) -> Dictionary:
	var data := BattleSave.capture(g)
	for i in g.enemies.size():
		data.enemies[i].kind = g.enemies[i].kind
		data.enemies[i].owner = g.enemies[i].owner
	return data


static func restore(g, data: Variant) -> bool:
	if not BattleSave.valid(g, data) or data.phase != g.phase:
		return false
	var rival = g.factions.rival
	if rival.sites[0].hp <= 0 or data.enemies.size() > Roster.MAX_ACTIVE:
		return false
	var launched: int = rival.produced - rival.stock.size()
	if data.next_id != launched + 1 or g.kills + data.enemies.size() > launched:
		return false
	if data.phase == "prep":
		if launched != 0 or g.hp != g.MAX_HP or g.factions.strike_ticks != 0:
			return false
		if g.factions.launch_ticks != 0 or g.factions.service_ticks != 0 or not g.factions.focus.is_empty():
			return false
		for site in rival.sites:
			if site.hp != site.max_hp:
				return false
	elif data.strike_ready != (g.factions.strike_ticks == 0):
		return false

	var planner := Routes.new(g.enemy_obstacles(g.buildings), Routes.UNIT_RADIUS)
	var enemies := []
	var seen := {}
	for row in data.enemies:
		if not row is Dictionary or not row.get("id") is int or row.id < 1 or row.id > launched or seen.has(row.id):
			return false
		if not row.get("owner") is String or row.owner != Roster.RIVAL or not row.has("order"):
			return false
		if not row.get("kind") is String or row.kind != rival.kind_for_id(row.id):
			return false
		var spec: Dictionary = Roster.enemy_spec(row.kind)
		if spec.is_empty():
			return false
		var health: int = Roster.enemy_health(row.kind)
		var unit := BattleSave.enemy(row, spec, health, g.buildings[0], planner)
		if unit.is_empty():
			return false
		unit.owner = Roster.RIVAL
		seen[unit.id] = true
		enemies.append(unit)
	if not BattleSave.restore(g, data, enemies, 1):
		return false
	g.remaining = enemies.size()
	return true
