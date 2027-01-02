extends SceneTree
## Play whole matches twice, once with the rules from before buildings could turn and once
## with the rules of today. Nobody turns anything, so nothing may differ: not the events
## and not a sum of every record on any tick, and not the saved state on any second.
##
##   <map.json> <seed>   both sides under a commander, from the outpost, until one wins
##   <map.json> <seed> start   the same from the first site of the map
##   <save.iv>           the match of a released version goes on for ten minutes
const Commander = preload("res://game/skirmish/commander/commander.gd")
const Game = preload("res://game/skirmish/skirmish.gd")
const Save = preload("res://game/skirmish/save.gd")
const Terrain = preload("res://game/terrain.gd")
const WAR := 540
const LONGEST := 1500
var land = load("res://released/terrain.gd")
var old_game = load("res://released/skirmish/skirmish.gd")
var old_save = load("res://released/skirmish/save.gd")
var old_commander = load("res://released/skirmish/commander/commander.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	quit(0 if (_resume(args[0]) if args[0].ends_with(".iv") else _match(args)) else 1)


func _match(args: PackedStringArray) -> bool:
	_use(FileAccess.get_file_as_string(args[0]))
	var seed := args[1].to_int()
	var styles: Array = Commander.STYLES
	var options := {"seed": seed, "rival_size": ["small", "medium", "large"][seed % 3], "style": styles[seed % styles.size()]}
	var site: Vector2 = Vector2(-1, -1) if "start" not in args else Terrain.current.starts[0]
	var before = old_game.new(options.duplicate(), site)
	var after := Game.new(options.duplicate(), site)
	before.player.commander = old_commander.new(styles[(seed + 1) % styles.size()], options.rival_size)
	after.player.commander = Commander.new(styles[(seed + 1) % styles.size()], options.rival_size)
	return _compare("%s seed %d%s" % [Terrain.current.id, seed, " at a start" if "start" in args else ""], before, after, LONGEST)


func _resume(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	var data: Dictionary = bytes_to_var(file.get_buffer(file.get_32()))
	_use(JSON.stringify(load("res://maps/%s.json" % data.map_id).data))
	var before = old_save.restore(data, func(_g, _s): return old_commander.new())
	var after = Save.restore(data, func(_g, _s): return Commander.new())
	return _compare("/".join(path.split("/").slice(-2)), before, after, 600)


func _use(text: String) -> void:
	land.use_map(land.parse(text))
	Terrain.use_map(Terrain.parse(text))


func _compare(title: String, before, after, seconds: int) -> bool:
	if not before or not after or before.deployment_error or after.deployment_error:
		push_error("%s does not open" % title)
		return false
	var built := {}
	var events := 0
	for second in seconds:
		if second == WAR and before.phase == "prep":
			before.player.declare_war()
			after.player.declare_war()
		for i in 60:
			before.update(Game.TICK)
			after.update(Game.TICK)
			if before.events != after.events or _sum(before) != _sum(after):
				push_error("%s differs on tick %d" % [title, after.tick])
				return false
			for event in after.events:
				if event.type == "build":
					built[event.kind] = built.get(event.kind, 0) + 1
			events += after.events.size()
			before.events.clear()
			after.events.clear()
		var a: Dictionary = old_save.capture(before)
		var b := Save.capture(after)
		if a != b or before.phase != after.phase:
			push_error("%s differs at %d s in %s" % [title, second + 1, a.keys().filter(func(key): return a[key] != b.get(key))])
			return false
		if after.finished():
			break
	print("%s: the same for %d ticks, %d events and %d new buildings of %d kinds, %s" % [
		title, after.tick, events, built.values().reduce(func(sum, n): return sum + n, 0), built.size(), after.phase])
	return true


func _sum(g) -> int:
	var list := [g.tick, g.rng.state, g.layout_revision, g.ruins.size(), g.shots.size()]
	for s in g.sides:
		list.append_array([s.credits, s.alloy, s.crew_used, s.supply, s.demand, s.projects])
	for u in g.units:
		list.append_array([u.id, u.pos, u.angle, u.hp, u.cooldown, u.destination])
	for b in g.structures:
		list.append_array([b.id, b.pos, b.angle, b.hp, b.work, b.cooldown, b.working, b.progress])
	for t in g.trucks:
		list.append_array([t.id, t.pos, t.hp, t.rig.angle, t.rig.cargo])
	return hash(list)
