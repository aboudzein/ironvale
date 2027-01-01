extends "res://tests/skirmish_signals_test.gd"
const Bay = preload("res://tests/fixtures/bay.json")
const Harbor = preload("res://game/skirmish/jobs/harbor.gd")
const WEST := Vector2(1740, 1820)
const EAST := Vector2(3410, 1820)


func _initialize() -> void:
	var dry := Game.new({"commander": false})
	check(not dry.player.orders.targets.has("boat") and not dry.player.orders.levels.has("coastal"), "No maritime orders inland")
	check(dry.player.problem("shipyard", Terrain.START[0]) == "Build it on the shore", "No shipyard inland")
	Terrain.use_map(Terrain.decode(Bay.data))
	_sites()
	_routes()
	print("Skirmish sea: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _bay() -> Game:
	var g := Game.new({"commander": false})
	for s in g.sides:
		s.credits = 50000
		s.alloy = 1000
		var west: bool = s == g.player
		var origin := WEST if west else EAST
		for i in 3:
			g.structure(s, "power", origin + Vector2(-900 if west else 900, -950 + i * 160))
		g.structure(s, "factory", origin + Vector2(-440 if west else 440, 600))
		g.structure(s, "radar", origin + Vector2(-300 if west else 300, 0))
		g.structure(s, "district", origin + Vector2(-420 if west else 420, -480))
		g.refresh(s, true)
	return g


func _sites() -> void:
	var g := _bay()
	for s in g.sides:
		var west: bool = s == g.player
		var p := WEST if west else EAST
		var near := p + Vector2(119, 0)
		check(s.problem("shipyard", p + Vector2(121, 0)) == "Build it on the shore", "Snap distance")
		check(s.problem("coastal", p + Vector2(245, 0)) == "Too far from the shore", "Battery needs the coast")
		check(s.problem("offshore", p) == "Build it on an offshore deposit", "Rig needs a deposit")
		var issue: String = s.place("shipyard", near, 1.5)
		check(issue == "", "Build a Shipyard for %s: %s" % [s.id, issue])
		if issue:
			continue
		var b: Dictionary = s.buildings.back()
		check(b.pos.distance_to(p) < 0.01 and is_equal_approx(cos(b.angle), 1.0 if west else -1.0), "Snap and follow the normal")
		check(not g.planner(s.id, 40)._open(p - Vector2.from_angle(b.angle) * 90) and not g.planner(s.id, 40, 0, true)._open(p + Vector2.from_angle(b.angle) * 90), "Yard blocks both grids")
	g.update(47)
	for s in g.sides:
		var i := 0 if s == g.player else 1
		var deposit := Terrain.DEPOSITS[i]
		check(i in s.offshore_deposits(), "Shipyard sees a deposit")
		var issue: String = s.place("offshore", deposit + Vector2(100, 0))
		check(issue == "" and s.buildings.back().pos == deposit and i not in s.offshore_deposits(), "Snap rig once: " + issue)


func _routes() -> void:
	var g := _bay()
	var a := Vector2(2150, 1850)
	var b := Vector2(3000, 1850)
	for radius in [36, 44, 40, 56]:
		var sea := g.planner("player", radius, 0, true)
		var road := sea.route(a, b)
		check(road.size() > 1 and sea.valid_path(a, road), "Detour around island")
		check(not sea.valid_path(a, [b]) and not sea.route(a, WEST - Vector2(110, 0)), "No land shortcut")
		check(not sea.route(a, Vector2(2150, 2580)), "No landing on a reef")
	var land := g.planner("player", 40)
	var start := WEST - Vector2(110, 0)
	var end := EAST + Vector2(110, 0)
	var path := land.route(start, end)
	check(path.size() > 1 and land.valid_path(start, path) and not land.valid_path(start, [end]), "Wheels detour around the bay")
