extends "res://tests/skirmish_sea_test.gd"
const Sound = preload("res://maps/kestrel-sound.json")
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	rng.seed = 1400
	for map in [Bay, Sound]:
		Terrain.use_map(Terrain.decode(map.data))
		var g := Game.new({"commander": false})
		_harbor(g, Vector2(1740, 1820) if map == Bay else Vector2(6550, 1777))
		for kind in ["boat", "lander", "submarine", "frigate", "tank"]:
			_orders(g, kind)
		_fleet(g, map == Bay)
		if map == Bay:
			_across()
		else:
			_bombard(false)
			_bombard(true)
	print("Sea routes: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _harbor(g: Game, p: Vector2) -> void:
	var s := g.player
	s.credits = 10000
	g.structure(s, "factory", p - Vector2(500, 400))
	g.structure(s, "radar", p - Vector2(300, 200))
	g.spawn(s, "drone", Terrain.DEPOSITS[0])
	g.refresh(s, true)
	var error := s.place("shipyard", p)
	check(not error, Terrain.current.name + " shipyard " + error)
	if error:
		return
	var yard: Dictionary = s.buildings.back()
	yard.work = 1.0
	Game.Builders.step(g, s)
	g.refresh(s, true)
	error = s.place("offshore", Terrain.DEPOSITS[0])
	check(not error, Terrain.current.name + " deposit " + error)


func _orders(g: Game, kind: String) -> void:
	var sea := kind != "tank"
	var planner := g.planner("player", Game.Units.spec(kind).radius, 0, sea)
	var full := Game.Routes.new(Game.Routes.obstacles(g, "player"), planner._radius, "", sea)
	var count := 0
	var u := {}
	for attempt in 20000:
		var goal := Vector2(rng.randf(), rng.randf()) * Terrain.WORLD
		if not planner._open(goal):
			continue
		if not u:
			if sea and not planner.open_sea(goal):
				continue
			u = g.spawn(g.player, kind, goal)
			continue
		check(planner._visible(u.pos, goal) == full._visible(u.pos, goal), "Indexed sweep agrees with every terrain ellipse")
		if g.player.move([u.id], goal):
			continue
		check(full.valid_path(u.pos, u.path) and _clear(planner, u, sea), "%s %s from %s via %s" % [Terrain.current.name, kind, u.pos, u.path])
		u.pos = u.destination
		Game.Movement.stop(u)
		count += 1
		if count == 200:
			break
	check(count == 200, "200 accepted orders for " + kind)
	print(Terrain.current.name, " ", kind, " ", count)


func _clear(planner, u: Dictionary, sea: bool) -> bool:
	if not u.moving or not planner.valid_path(u.pos, u.path):
		return false
	var origin: Vector2 = u.pos
	for end: Vector2 in u.path:
		var steps := ceili(Terrain.distance(origin, end) / 12.0)
		for i in steps:
			var p := origin.lerp(end, float(i) / steps)
			if not (Terrain.afloat(p, u.radius) if sea else not Terrain.blocked(p, u.radius)):
				return false
		origin = end
	return true


func _fleet(g: Game, bay: bool) -> void:
	var group := []
	var origin := Vector2(2190, 1380) if bay else Vector2(3500, 3500)
	var goal := Vector2(2900, 2920) if bay else Vector2(9200, 4100)
	var planner := g.planner("player", 36, 0, true)
	for i in 20:
		var p := origin + Vector2(i % 4, i / 4) * 85 / Terrain.GROUND
		check(planner._open(p), "Fleet starts in water " + str(p))
		group.append(g.spawn(g.player, "boat", p).id)
	var start := Time.get_ticks_usec()
	var error := g.player.move(group, goal)
	print(Terrain.current.name, " formation of 20 in ", (Time.get_ticks_usec() - start) / 1000.0, " ms")
	check(not error, "Order entire fleet " + error)
	for id in group:
		check(_clear(planner, g.find(id), true), "Entire path cleared for ship " + str(id))


func _separate(group: Array) -> bool:
	for u in group:
		var p: Vector2 = u.destination if u.moving else u.pos
		for v in group:
			if u.id < v.id and Terrain.distance(p, v.destination if v.moving else v.pos) < u.radius + v.radius:
				return false
	return true


func _bombard(seen: bool) -> void:
	var g := Game.new({"commander": false, "seed": 2})
	var s := g.player
	var hq := g.find(g.rival.hq)
	s.researched.append("barrels")
	var origin := Vector2(6500, 2120) if seen else Vector2(6310, 4090)
	for i in 20:
		var p := origin + Vector2(i % 5 - 2, i / 5) * 120 / Terrain.GROUND
		g.spawn(s, "frigate", p)
	if seen:
		g.spawn(s, "scout", hq.pos + Vector2(345, 180))
	g.refresh(s, true)
	s.intel.remember(s, hq)
	s.declare_war()
	var ids: Array = s.ships.map(func(u): return u.id)
	var start := Time.get_ticks_usec()
	var issue := s.attack(ids, hq.id)
	print("20 frigates, spotted ", seen, ": ", (Time.get_ticks_usec() - start) / 1000.0, " ms")
	check(not issue and _separate(s.ships), "Reserve different firing and waiting positions")
	g.update(4)
	var copy := Save.restore(Save.capture(g)) if not seen else null
	g.update(70 if seen else 32)
	if not seen:
		if copy:
			copy.update(32)
		check(copy != null and Save.capture(g) == Save.capture(copy), "Save the fleet on its way to the firing line")
	var front: Array = s.ships.filter(func(u): return Terrain.distance(u.pos, hq.pos) <= u.range)
	check(front.size() >= 3 and _separate(s.ships) and s.ships.all(func(u): return not u.moving),
			"Twenty frigates settle in separate ranks")
	check(s.detected(hq.pos) == seen and (hq.hp < hq.max_hp) == seen, "Only a spotted HQ takes fire")
	var settled: Array = s.ships.map(func(u): return u.pos)
	g.update(4)
	check(settled == s.ships.map(func(u): return u.pos), "Nobody circles while the firing line is full")
	if seen or not front:
		return
	check(front.all(func(u): return u.why == Game.Movement.SPOTTER), "Each hull at the bank asks for sight")
	var first: Dictionary = front.front()
	var point: Vector2 = first.pos
	g.remove(first)
	g.update(7)
	check(s.ships.any(func(u): return Terrain.distance(point, u.pos) < 10), "A waiting ship takes a vacant berth")
	var late := g.spawn(s, "frigate", Vector2(6310, 4320))
	check(not s.attack([late.id], hq.id) and _separate(s.ships), "A late ship respects the whole fleet")
	var blocker := g.spawn(s, "lander", late.destination)
	g.update(35)
	check(not late.moving and Terrain.distance(late.pos, blocker.pos) >= late.radius + blocker.radius and _separate(s.ships),
			"A place taken en route sends the newcomer to a free berth")


func _across() -> void:
	var g := Game.new({"commander": false})
	var target := g.spawn(g.rival, "lander", Vector2(1900, 2820))
	g.spawn(g.player, "scout", Vector2(1600, 2820))
	var guns := []
	for i in 8:
		var u := g.spawn(g.player, "siege", Vector2(850, 2490 + i * 85))
		u.cooldown = 30
		guns.append(u)
	for s in g.sides:
		g.refresh(s, true)
	g.player.declare_war()
	check(not g.player.attack(guns.map(func(u): return u.id), target.id), "Order siege vehicles against a ship")
	g.update(12)
	check(_separate(guns) and guns.all(func(u): return not u.moving and Terrain.distance(u.pos, target.pos) <= u.range),
			"Ground guns spread out on their own side of the beach")
