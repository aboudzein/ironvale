extends SceneTree
## Two simple policies, no grants or edits to live records. Both receive a
## map objective. They need a scout before they can designate a building.
const Game = preload("res://game/skirmish/skirmish.gd")
const Terrain = preload("res://game/terrain.gd")
const Routes = preload("res://game/skirmish/routes.gd")
const Units = preload("res://game/catalogs/units.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
var failed := 0
var passed := 0


class Scripted:
	var objective: Vector2
	var goal := 0
	var sent := {}
	var plan := []
	var rally := Vector2.ZERO
	var ticks := 0
	var returned := false
	var apron := Vector2.ZERO
	var armor := false

	func _init(target: Vector2, attacker: bool) -> void:
		objective = target
		armor = attacker
		plan = ["power", "district", "district", "district", "district"] if armor \
				else ["barracks", "district", "power", "district", "bunker", "cannon"]

	func tick(g, s) -> void:
		ticks += 1
		if g.tick % 60 != 1:
			return
		var home: Vector2 = g.find(s.hq).pos
		if ticks == 1:
			apron = g.find(s.vanguard).pos
			s.move([s.vanguard], objective)
			# Keep the assembly point clear of the enemy gun line even
			# when the two headquarters are on neighbouring shores.
			var forward := ((objective - home) * Terrain.GROUND).normalized()
			var distance := minf(800, Terrain.distance(home, objective) - 850) if armor else 200.0
			rally = home + forward * distance / Terrain.GROUND
			if armor and Routes.new(s.buildings, 40).route(apron, rally).is_empty():
				rally = apron
		if not goal:
			for b in s.scouted.values():
				if b.kind == "hq":
					goal = b.id
		if goal and not returned and s.vanguard:
			returned = s.move([s.vanguard], home) == ""
		var producer := {}
		for b in s.buildings:
			if b.kind == ("factory" if armor else "barracks"):
				producer = b
		if not s.builders_used:
			if armor and s.crew_total >= 22 and s.crew_total < 50:
				for b in s.buildings:
					if b.kind == "district" and b.level < 3:
						s.upgrade(b.id)
						break
			if armor and producer and producer.level < 3:
				s.upgrade(producer.id)
			elif plan and s.credits >= Buildings.price(plan[0]):
				_build(s, home)
		if producer and producer.working:
			s.rally(producer.id, rally)
			if armor and producer.level == 3 and producer.queue.size() < 2:
				s.train(producer.id, "siege")
			elif not armor and producer.queue.is_empty() and s.crew_used < 12:
				s.train(producer.id, "rifle")
		if armor and producer and producer.level == 3 and g.phase == "prep":
			s.declare_war()
		if g.phase != "combat":
			return
		var squad := []
		for u in s.units:
			if u.kind != "vanguard" and not sent.has(u.id):
				squad.append(u.id)
		# Keep the cost of a replacement in reserve before mobilising.
		if not armor or squad.size() < 16 or s.credits < Units.spec("siege").price:
			return
		var result: String = s.attack(squad, goal) if goal else s.move(squad, objective)
		if result == "":
			for id in squad:
				sent[id] = true

	func _build(s, home: Vector2) -> void:
		for radius in [370, 530, 650]:
			for i in 24:
				var p: Vector2 = home + Vector2.from_angle(i * TAU / 24) * radius / Terrain.GROUND
				if s.buildings.any(func(b): return b.jobs.has("produce") and Terrain.distance(p, b.pos) < 270):
					continue
				if s.problem(plan[0], p) != "":
					continue
				if armor:
					var layout: Array = s.buildings + [{"pos": p, "radius": Buildings.spec(plan[0]).radius}]
					if Routes.new(layout, 40).route(apron, rally).is_empty():
						continue
				if s.place(plan[0], p) == "":
					plan.pop_front()
					return


func _initialize() -> void:
	_play(Terrain.decode(preload("res://maps/highland-reach.json").data))
	_play(Terrain.decode(Terrain.DEFAULT.data))
	for path in OS.get_cmdline_user_args():
		_play(Terrain.parse(FileAccess.get_file_as_string(path)))
	print("Skirmish matches: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _play(map: Dictionary) -> void:
	Terrain.use_map(map)
	var g := Game.new({"seed": 42, "rival_size": "large"})
	g.player.commander = Scripted.new(g.find(g.rival.hq).pos, false)
	g.rival.commander = Scripted.new(g.find(g.player.hq).pos, true)
	var recruits := {"player": 0, "rival": 0}
	for _minute in 40:
		g.update(60)
		for e in g.events:
			if e.type == "trained":
				recruits[e.side] += 1
		g.events.clear()
		if g.finished():
			break
	var ok: bool = g.phase in ["won", "lost"] and g.time >= 720 and g.time <= 2400 \
			and g.find(g.player.hq).is_empty() != g.find(g.rival.hq).is_empty() \
			and recruits.player > 0 and recruits.rival > 0 and g.rival.commander.ticks == g.tick
	if ok:
		passed += 1
	else:
		failed += 1
		push_error("Unresolved match on " + map.id)
	print("%s %s after %.2fs, trained %s" % [map.id, g.phase, g.time, recruits])
