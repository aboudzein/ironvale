extends RefCounted
## Wave-specific checkpoints derive enemy kinds from the scripted column.
const Routes = preload("res://game/navigation.gd")
const Waves = preload("res://game/waves.gd")
const BattleSave = preload("res://game/battle_save.gd")


static func capture(g) -> Dictionary:
	var data := BattleSave.capture(g)
	if not data.is_empty():
		data.deployed = g._deployed
		data.spawn_delay = g._spawn_delay
	return data


static func restore(g, data: Variant) -> bool:
	if not BattleSave.valid(g, data):
		return false
	var prep: bool = data.phase == "prep"
	var wave: Dictionary = Waves.DATA[g.wave - 1]
	var initial := maxi(3, wave.entrances.size())
	if not data.get("deployed") is int or data.deployed < 0 or data.deployed > g.total:
		return false
	if (prep and data.deployed != g._deployed) or (not prep and data.deployed < initial):
		return false
	# Legacy peaceful saves started a new sequence of enemy IDs on load.
	var limit := 1 + int(data.deployed)
	for i in g.wave - 1:
		limit += Waves.DATA[i].column.length()
	if data.next_id <= data.deployed or data.next_id > limit:
		return false
	if not data.get("spawn_delay") is float or not is_finite(data.spawn_delay) or data.spawn_delay > 0.48:
		return false
	if data.enemies.size() > data.deployed:
		return false
	if prep and (data.spawn_delay != g._spawn_delay or data.enemies.size() != data.deployed):
		return false
	var remaining: int = g.total - data.deployed + data.enemies.size()
	if remaining <= 0:
		return false
	var first: int = data.next_id - data.deployed
	var planner := Routes.new(g.buildings.slice(1), Routes.UNIT_RADIUS)
	var enemies := []
	var seen := {}
	for row in data.enemies:
		if not row is Dictionary or not row.get("id") is int or row.id < first or row.id >= data.next_id or seen.has(row.id):
			return false
		var spec: Dictionary = Waves.UNITS[wave.column[row.id - first]]
		var health := roundi(wave.health * spec.armor)
		var unit := BattleSave.enemy(row, spec, health, g.buildings[0], planner)
		if unit.is_empty() or (prep and (unit.hp != unit.max_hp or unit.slow > 0)):
			return false
		if prep and (unit.action != "advance" or unit.shots != 0 or unit.action_left != 0.0):
			return false
		seen[unit.id] = true
		enemies.append(unit)
	if not BattleSave.restore(g, data, enemies, first):
		return false
	g._deployed = data.deployed
	g._spawn_delay = data.spawn_delay
	g.remaining = remaining
	return true
