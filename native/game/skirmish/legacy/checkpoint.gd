extends "res://game/mission.gd"
## Read-only adapter for 0.10 city checkpoints. Reconstruct the original
## obstructions and launch lane before accepting routes or standing orders.
const Roster = preload("roster.gd")
const Battle = preload("faction_save.gd")
var factions: Roster


func restore_base(data: Dictionary) -> bool:
	factions = Roster.new()
	if not factions.rival.setup(buildings) or not factions.restore(data.factions):
		return false
	if factions.outpost_start and buildings[0].pos != Terrain.START[0]:
		return false
	var planner := Routes.new(enemy_obstacles(buildings), Routes.UNIT_RADIUS)
	if planner.route(factions.rival.launch, buildings[0].pos).is_empty():
		return false
	if not Routes.new(player_obstacles(), Routes.TANK_RADIUS).valid_path(data.vanguard, []):
		return false
	_stage()
	total = 0
	remaining = 0
	phase = data.phase
	return true


func player_obstacles() -> Array:
	return buildings + factions.rival.sites if factions else buildings


func enemy_obstacles(layout: Array) -> Array:
	var obstacles := layout.slice(1)
	if factions:
		obstacles.append_array(factions.rival.sites)
	return obstacles


func _staging_problem(pos: Vector2, radius: float) -> String:
	var rival := factions.rival
	if Terrain.distance(pos, rival.launch) < radius + rival.LAUNCH_BUFFER:
		return "Rival deployment area"
	for site in rival.sites:
		if Terrain.distance(pos, site.pos) < radius + site.radius + 8:
			return "Rival base"
	return ""
