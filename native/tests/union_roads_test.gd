extends "res://tests/union_test.gd"


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/twin-lakes.json").data))
	_ore_road()
	_stockpile()
	print("Union roads: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _ore_road() -> void:
	var g := Game.new({"rival_size": "medium", "seed": 201, "style": "armor"})
	var s := g.rival
	var t: Dictionary = s.trucks.front()
	_check(g.find(s.hq).pos == Vector2(768, 896) and s.size == 8, "Keep the exposed mining flank and its eight lots")
	_check(s.buildings.any(func(b): return b.kind == "cannon" and Terrain.distance(b.pos, t.dock) <= b.stats.range \
			and Terrain.distance(b.pos, t.mine) <= b.stats.range), "One Cannon covers both ends of the first ore run")
	g.player.commander = Commander.new("air", "medium")
	g.update(60)
	g.player.declare_war()
	g.update(60)
	_check(s.lost.get("truck", 0) == 1 and s.trucks.size() == 1, "The raid hurts, then the replacement makes it through")
	_check(s.buildings.any(func(b): return b.kind == "district"), "Fund crew for the counterattack")


func _stockpile() -> void:
	var g := Game.new({"rival_size": "medium", "seed": 202, "style": "air"})
	var s := g.rival
	var st: Dictionary = s.commander.state
	var works: Dictionary = s.buildings[4]
	works.raising = 3
	g.finish_site(works)
	g.remove(s.buildings[2])
	g.refresh(s, true)
	s.credits = 5000
	s.alloy = 100
	s.lost = {"truck": 2, "tank": 2, "scout": 2, "rifle": 2, "rocket": 2}
	g.player.declare_war()
	st.plan.threat = g.find(g.player.hq).pos
	Industry.step(s, st)
	_check(works.queue == ["siege"], "Use stockpiled alloy to break the blockade even after losing the refinery")
