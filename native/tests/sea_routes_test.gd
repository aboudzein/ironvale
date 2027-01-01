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
