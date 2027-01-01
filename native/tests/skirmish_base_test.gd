extends SceneTree
const Game = preload("res://game/skirmish/skirmish.gd")
const Terrain = preload("res://game/terrain.gd")
const Weapon = preload("res://game/skirmish/jobs/weapon.gd")
const Rules = preload("res://game/rules.gd")
var passed := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	var start := Game.new({"commander": false}, Terrain.START[0])
	_check(start.player.size == 1 and start.player.credits == 3150 and Game.Start.funds() == 3150, "Custom site budget")
	var g := Game.new({"commander": false})
	_check(g.deployment_error == "" and g.player.size == 5 and g.rival.size == 8, "Outpost")
	_check(g.rival.supply == 100 and g.rival.demand == 70 and g.player.demand == 50, "Grid")
	_check(g.player.sees(Terrain.START[0]) and not g.rival.sees(Terrain.START[0]), "Independent fog")
	var p := g.player
	var at := Terrain.START[0] - Vector2(0, 245)
	_check(p.missing("bunker") == ["barracks"] and p.place("bunker", at) != "", "Prerequisites")
	_check(p.place("barracks", at) == "" and p.builders_used == 1, "Paid site")
	var first: Dictionary = p.buildings.back()
	g.update(5)
	_check(is_equal_approx(first.work, 0.375) and p.missing("bunker") != [], "Unfinished")
	_check(p.place("power", at + Vector2(220, 0)) != "", "One crew")
	_check(p.cancel(first.id) == "" and p.credits == 725 and not g.find(first.id), "Refund")
	_check(p.place("barracks", at) == "" and p.buildings.back().id > first.id, "Never reuse ids")
	g.update(800 * Game.TICK)
	var b: Dictionary = p.buildings.back()
	_check(b.working and p.missing("bunker").is_empty(), "Ready")
	p.credits = 5000
	_check(p.upgrade(b.id) == "" and b.working and b.raising == 2 and b.level == 1, "Old level remains")
	g.update(640 * Game.TICK)
	_check(b.level == 2 and b.hp == 5000 and b.working, "Upgraded")
	_check(p.place("yard", at + Vector2(220, 0)) == "", "Yard")
	g.update(2000 * Game.TICK)
	var yard: Dictionary = p.buildings.back()
	_check(p.builders_total == 2 and p.upgrade(yard.id) == "" and p.upgrade(b.id) == "", "Parallel jobs")
	g.update(1600 * Game.TICK)
	_check(yard.level == 2 and p.rate == 1.25 and b.level == 3, "Crew speed")
	_check(p.switch(yard.id) == "" and p.builders_total == 1 and p.rate == 1.0, "Yard offline")
	_check(p.switch(yard.id) == "" and p.builders_total == 2, "Yard online")
	var plant: Dictionary = p.buildings[3]
	p.orders.cuts = ["guns", "production", "radar", "shields", "research", "hackers", "trade"]
	_check(p.switch(plant.id) == "" and p.dark[0] == p.buildings[1].id, "Choose guns first")
	p.orders.cuts = Rules.CUTS.duplicate()
	g.update(Game.TICK)
	_check(p.dark[0] == p.buildings[4].id and p.supply == 40, "Production first")
	_check(p.switch(plant.id) == "" and p.dark.is_empty() and b.working, "Grid recovers")
	var cash := p.credits
	b.hp = b.max_hp / 2
	_check(p.sell(b.id) == "" and p.credits == cash + 450, "Damaged sale")
	_check(g.rival.sell(p.hq) != "" and p.refit(p.vanguard) != "", "Command bounds")
	_check(g.events.all(func(e): return e.has("side")), "Event ownership")
	_check(p.place("barracks", at) == "", "New construction")
	var site: Dictionary = p.buildings.back()
	g.update(1)
	Weapon.hit(g, site, site.max_hp, g.rival.hq)
	Weapon.resolve(g)
	_check(p.builders_used == 0 and not g.find(site.id) and not p.missing("bunker").is_empty(), "Site lost")
	_check(p.rebuild(site.id) == "" and p.buildings.back().id > site.id and g.ruins.is_empty(), "Rebuild from ruin")
	g.update(11)
	_check(p.buildings.back().working, "Faster rebuild with Yard")
	_replay()
	_waiting_refinery()
	_fog()
	print("Skirmish construction: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)



func _replay() -> void:
	var a := Game.new({"seed": 17})
	var b := Game.new({"seed": 17})
	for g in [a, b]:
		g.player.place("district", Terrain.START[0] - Vector2(0, 245))
		g.rival.train(g.rival.buildings[3].id, "rifle")
		g.player.move([g.player.vanguard], Terrain.SUPPLIES[0])
	a.update(12.0)
	for i in 360:
		b.update(1.0 / 30)
	_check(a.tick == 720 and a.tick == b.tick and a.events == b.events and a.rng.state == b.rng.state,
			"Frame batching preserves event and random order")
	_check(a.structures == b.structures and a.units == b.units and a.trucks == b.trucks,
			"Frame batching preserves positions and work")


func _waiting_refinery() -> void:
	const Save = preload("res://game/skirmish/save.gd")
	var g := Game.new({"commander": false})
	var s := g.player
	s.credits = 5000
	var yard := g.structure(s, "yard", Terrain.START[0] - Vector2(0, 245))
	var refinery := g.find(s.trucks[0].home)
	g.refresh(s, true)
	_check(s.upgrade(yard.id) == "" and s.upgrade(refinery.id) == "", "Assign both crews")
	s.switch(yard.id)
	g.update(Game.TICK)
	var copy := Save.restore(Save.capture(g))
	_check(copy != null and copy.find(refinery.id).why == refinery.why and refinery.why == "Waiting for a construction crew",
			"Truck planning preserves the queued upgrade reason across saves")
	s.switch(yard.id)
	_check(refinery.why == refinery.wait, "Resume refinery status when crew returns")


func _fog() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	const AT := Vector2(8000, 3700)
	for owner in ["player", "rival"]:
		var g := Game.new({"commander": false})
		var s := g.side(owner)
		var enemy := g.enemy(owner)
		var scout := g.spawn(s, "scout", AT)
		g.refresh(s, true)
		g.remove(scout)
		g.refresh(s, true)
		_check(s.intel.known(AT) and not s.sees(AT) and s.problem("power", AT) == "", "Explored empty site")
		var tank := g.spawn(enemy, "tank", AT)
		var refusal := s.place("power", AT)
		_check(refusal != "" and refusal != "Unit in the way" and s.problem("power", AT) == "", "Hidden vehicle")
		g.remove(tank)
		var gun := g.structure(enemy, "cannon", AT)
		g.refresh(enemy, true)
		_check(s.problem("power", AT) == "" and s.orders.plan("power", AT) == "", "Preview and plan respect fog")
		_check(s.place("power", AT) == refusal and refusal != "Site occupied", "Same refusal for hidden obstacles")
		scout = g.spawn(s, "scout", AT + Vector2(200, 0))
		g.refresh(s, true)
		g._observe()
		g.remove(scout)
		g.refresh(s, true)
		g.remove(gun)
		g.refresh(enemy, true)
		g._observe()
		_check(s.scouted.has(gun.id) and s.problem("power", AT) == "Site occupied", "Last sighting still blocks plans")
