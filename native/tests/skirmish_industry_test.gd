extends SceneTree
const Game = preload("res://game/skirmish/skirmish.gd")
const Terrain = preload("res://game/terrain.gd")
const Catalog = preload("res://game/catalogs/structures.gd")
var passed := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	var g := Game.new({"commander": false})
	g.update(4)
	for s in g.sides:
		_check(s.earned == 20 and s.alloy == 12 and s.trucks.size() == 1, "No passive refinery income")
	g.update(10)
	for s in g.sides:
		_check(s.earned == 160 and s.alloy == 15 and s.trucks[0].rig.deliveries == 1, "Unload exactly once")
		var home: Dictionary = g.find(s.trucks[0].home)
		_check(s.switch(home.id) == "", "Refinery off")
	g.update(20)
	for s in g.sides:
		_check(s.earned == 260 and s.alloy == 15, "Tax only during shutdown")
	var s := g.rival
	var barracks: Dictionary = s.buildings[3]
	var factory: Dictionary = s.buildings[4]
	s.credits = 10000
	_check(s.train(factory.id, "tank") != "" and s.train(barracks.id, "rocket") != "", "Tech levels")
	for i in 4:
		_check(s.train(barracks.id, "rifle") == "", "Crew reservation")
	_check(s.crew_used == 4 and s.train(factory.id, "scout") != "", "Crew limit spans producers")
	_check(s.untrain(barracks.id) == "" and s.train(factory.id, "scout") == "", "Release crew")
	_check(s.rally(factory.id, Terrain.START[0] + Vector2(0, -300)) == "", "Rally")
	g.update(7)
	_check(s.units.size() == 3 and s.units.back().moving and s.crew_used == 4, "Rollout and rally")
	_check(s.switch(barracks.id) == "", "Pause production")
	var work: float = barracks.progress[0]
	g.update(4)
	_check(work == barracks.progress[0], "No work during cut")
	_check(s.switch(barracks.id) == "", "Restore production")
	g.update(3)
	_check(s.units.size() == 4 and s.crew_used == 4, "Resume production")
	_check(s.move([s.vanguard, s.units.back().id], Terrain.START[0] + Vector2(0, 260)) == "", "Formation")
	var a: Dictionary = g.find(s.vanguard)
	_check(Terrain.distance(a.destination, s.units.back().destination) >= 90, "Separate slots")
	_check(s.hold([a.id]) == "" and not a.moving, "Stop")
	_check(s.move([g.player.vanguard], a.pos) != "", "Cannot commandeer enemy")
	_check(g.player.move([g.player.vanguard], Terrain.SUPPLIES[0]) == "", "Collect order")
	g.update(6)
	_check(0 in g.claimed and g.events.any(func(e): return e.type == "pickup"), "Supply")
	_check(g.player.move([g.player.vanguard], Terrain.CAMPS[0]) == "", "Lookout order")
	g.update(24)
	_check(0 in g.outposts, "Lookout")
	_parallel()
	_blocked()
	_deposits()
	print("Skirmish industry: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _parallel() -> void:
	var g := Game.new({"commander": false})
	var s := g.rival
	var b: Dictionary = s.buildings[3]
	s.credits = 4000
	for level in [2, 3]:
		_check(s.upgrade(b.id) == "", "Upgrade Barracks")
		g.update(Catalog.seconds("barracks", level))
	_check(b.progress.size() == 2 and s.train(b.id, "engineer") == "" and s.train(b.id, "rifle") == "",
			"Parallel lines")
	g.update(5)
	_check(b.queue == ["engineer"] and is_equal_approx(b.progress[0], 0.5), "Faster second order can exit first")
	g.update(5)
	_check(b.queue.is_empty() and s.units.back().kind == "engineer", "First line kept progress")


func _blocked() -> void:
	var g := Game.new({"commander": false})
	var s := g.rival
	var b: Dictionary = s.buildings[3]
	for i in 12:
		g.spawn(s, "rifle", b.pos + Vector2.from_angle(i * TAU / 12) * 135 / Terrain.GROUND)
	_check(s.train(b.id, "rifle") == "", "Train before obstruction")
	g.update(5)
	_check(b.progress[0] > 0.99 and b.queue.size() == 1 and b.why != "", "Paid blocked unit")
	_check(s.units.any(func(u): return u.moving), "An idle friendly yields to production")
	g.update(4)
	_check(b.queue.is_empty() and s.units.size() == 14 and b.why == "", "Exit clears without deleting blockers")
	for u in s.units.slice(1):
		g.remove(u)
	for i in 12:
		g.spawn(g.player, "rifle", b.pos + Vector2.from_angle(i * TAU / 12) * 135 / Terrain.GROUND)
	s.train(b.id, "rifle")
	g.update(6)
	_check(b.why == "Exit blocked" and not g.player.units.any(func(u): return u.moving), "Enemy holds door")


func _deposits() -> void:
	var g := Game.new({"commander": false})
	var s := g.player
	for p in [Vector2(2320, 1190), Vector2(2500, 1200), Vector2(2500, 1500)]:
		g.structure(s, "refinery", p)
	g.refresh(s, true)
	g.update(Game.TICK)
	var counts := {}
	for t in g.trucks:
		if t.ore in Terrain.ORE:
			counts[t.ore] = counts.get(t.ore, 0) + 1
	_check(counts.values().max() == 2 and counts.size() >= 2, "Two trucks per deposit")
	_check(Catalog.stats("refinery", 2).load == 122 and Catalog.stats("refinery", 3).load == 158, "Load scaling")
