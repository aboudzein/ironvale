extends "res://tests/skirmish_signals_test.gd"
const Pads = preload("res://game/skirmish/jobs/pads.gd")
const Rules = preload("res://game/rules.gd")


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for owner in ["player", "rival"]:
		_airfield(owner)
		_sortie(owner)
	print("Skirmish air: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _base(owner: String) -> Dictionary:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	s.credits = 30000
	s.alloy = 100
	g.structure(s, "power", AT - Vector2(300, 0))
	g.structure(s, "power", AT - Vector2(300, 180))
	g.structure(s, "district", AT - Vector2(300, -180))
	var b := g.structure(s, "airfield", AT, 0.45)
	g.refresh(s, true)
	return {"g": g, "s": s, "b": b}


func _airfield(owner: String) -> void:
	var f := _base(owner)
	var g: Game = f.g
	var s = f.s
	var b: Dictionary = f.b
	check(b.pads == [0, 0] and not b.booked and s.train(b.id, "gunship") != "", "Two pads at level one")
	check(s.train(b.id, "drone") == "" and s.train(b.id, "jet") == "" and b.booked == [0, 1], "Book in queue order")
	check(s.train(b.id, "drone") != "" and s.untrain(b.id) == "" and b.booked == [0], "Release only the cancelled pad")
	g.update(8.4)
	var u := g.find(b.pads[0])
	check(u.flight == "rolling" and u.armor == "light" and u in s.field_records and not b.booked, "Roll out onto reserved pad")
	g.update(2)
	check(u.flight == "parked" and u.pos == Pads.spot(b, 0) and s.sell(b.id) != "", "Park in the rotated frame")
	s.switch(b.id)
	var goal := AT + Vector2(820, 20)
	check(s.patrol([u.id], goal, AT) == "", "Patrol order")
	g.update(1)
	check(u.flight == "parked", "Dark field cannot launch")
	s.switch(b.id)
	g.update(1.1)
	check(u.flight == "flying" and u.armor == "air" and u not in s.field_records and u in s.sky.candidates(u.pos, 10), "Take off")
	check(s.refit(u.id) != "" and s.home([s.vanguard]) != "" and s.patrol([s.vanguard], goal, AT) != "", "Respect layers")
	g.update(4)
	check(u.chasing and u.order.to == AT, "Turn on patrol")
	check(s.home([u.id]) == "", "Recall")
	g.update(6)
	check(u.flight == "parked" and u.pos == Pads.spot(b, 0), "Land")
	s.guard([u.id], goal)
	g.update(2)
	check(s.sell(b.id) == "" and u.flight == "circling" and u.left == 3600, "Run out of pads")
	g.update(59.99)
	check(u.left == 1 and g.find(u.id) == u, "Fuel remains until the last tick")
	g.update(Game.TICK)
	check(not g.find(u.id) and s.lost.drone == 1 and g.events.any(func(e): return e.get("why") == "fuel"), "Fuel loss")


func _sortie(owner: String) -> void:
	var f := _base(owner)
	var g: Game = f.g
	var s = f.s
	var b: Dictionary = f.b
	b.raising = 2
	g.finish_site(b)
	g.refresh(s, true)
	check(s.train(b.id, "jet") == "" and s.train(b.id, "gunship") == "", "Second level unlocks Gunships")
	g.update(70)
	var jet := g.find(b.pads[0])
	var gun := g.find(b.pads[1])
	var site := g.structure(g.enemy(owner), "factory", AT + Vector2(1200, 0))
	g.refresh(g.enemy(owner), true)
	g.spawn(s, "scout", site.pos + Vector2(430, 0))
	g.refresh(s, true)
	g._observe()
	s.declare_war()
	check(s.attack([jet.id], site.id) == "", "Attack a visible factory")
	g.update(12)
	check(site.hp == site.max_hp - 600 and jet.arms == 0 and jet.flight == "parked", "Six bombs and a landing")
	check(s.armed_in(jet.id) > 0 and s.armed_in(jet) <= 12, "Whole seconds until armed")
	s.hold([jet.id])
	g.update(13)
	check(s.armed_in(jet.id) == 0 and jet.arms == 1.0, "Rearm")
	check(s.attack([gun.id], site.id) == "", "Gunship attack")
	g.update(9)
	check(site.hp < site.max_hp - 600 and gun.arms < 1.0 and gun.arms > 0.0, "Gunship fires rockets")
