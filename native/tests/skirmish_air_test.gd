extends "res://tests/skirmish_signals_test.gd"
const Pads = preload("res://game/skirmish/jobs/pads.gd")
const Rules = preload("res://game/rules.gd")


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for owner in ["player", "rival"]:
		_airfield(owner)
		_sortie(owner)
	_checkpoints()
	print("Skirmish air: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _base(owner: String) -> Dictionary:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	s.credits = 30000
	s.alloy = 100
	g.structure(s, "power", AT - Vector2(300, 0))
	g.structure(s, "power", AT - Vector2(300, 180))
	g.structure(s, "district", AT - Vector2(500, -180))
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


func _twin(g: Game, label: String) -> Game:
	var raw := Save.capture(g)
	var twin := Save.restore(bytes_to_var(var_to_bytes(raw)))
	check(twin != null and Save.capture(twin) == raw, "Save and open " + label)
	if not twin:
		return g
	g.events.clear()
	for i in 600:
		g.update(Game.TICK)
		twin.update(Game.TICK)
		if g.events != twin.events:
			check(false, "Events differ during " + label)
			break
		g.events.clear()
		twin.events.clear()
	check(Save.capture(g) == Save.capture(twin), "Replay 600 ticks of " + label)
	return Save.restore(raw)


func _checkpoints() -> void:
	var f := _base("player")
	var g: Game = f.g
	var s := g.player
	var b: Dictionary = f.b
	var enemy := g.structure(g.rival, "factory", AT + Vector2(1000, 0))
	g.spawn(s, "scout", enemy.pos + Vector2(450, 0))
	g.refresh(g.rival, true)
	g.refresh(s, true)
	g._observe()
	check(s.mark(enemy.id) == "" and s.unmark(enemy.id) == "" and s.mark(s.hq) != "", "Mark only scouted enemy sites")
	check(s.orders.change("auto/mark/%d" % enemy.id) == "" and s.orders.marks == [enemy.id], "Mark by key")
	check(s.watch_over(AT) == "" and s.orders.change("auto/watch_at/clear") == "" and s.orders.watch_at == Rules.IDLE, "Clear watch")
	check(s.watch_over(AT) == "" and s.orders.change("auto/cover/2") == "" and s.orders.cover == 2, "Keep two jets")
	check(s.strike_ready() != "" and s.strike(enemy.pos) != "", "No peacetime strike")
	s.train(b.id, "jet")
	s.train(b.id, "jet")
	g = _twin(g, "pad reservations and orders")
	g.update(30.1)
	g = _twin(g, "rollout")
	g.update(33)
	var jet: int = g.find(b.id).pads[0]
	var other: int = g.find(b.id).pads[1]
	check(g.player.patrol([jet], AT + Vector2(900, 100), AT) == "", "Jet patrol")
	g.update(1)
	g = _twin(g, "climb")
	g.update(2)
	g = _twin(g, "patrol")
	g.player.home([jet])
	g.update(9)
	g.player.declare_war()
	check(g.player.strike_ready() == "" and g.player.strike(enemy.pos) == "" and g.player.strike_ready() != "", "Dispatch two jets once")
	check(g.events.any(func(e): return e.type == "strike" and e.ids.size() == 2), "Strike includes both ids")
	for i in 720:
		g.update(Game.TICK)
		if g.find(jet).run and g.find(jet).run.dropped:
			break
	check(g.find(jet).run and g.find(jet).run.dropped and g.shots, "Save with falling bombs")
	g = _twin(g, "bomb run")
	for i in 720:
		g.update(Game.TICK)
		if g.find(jet).flight == "landing":
			break
	check(g.find(jet).flight == "landing", "Jet on final approach")
	g = _twin(g, "landing")
	g.update(2)
	check(g.player.armed_in(jet) > 0 and g.player.strike_ready() != "", "Arming countdown")
	g = _twin(g, "arming")
	var data := Save.capture(g)
	check(data.version == Save.VERSION and not data.player.has("strike_ticks"), "Version four removes the old clock")
	var bad := data.duplicate(true)
	bad.units.filter(func(row): return row.id == jet)[0].pad = 40
	var fixed := Save.restore(bad)
	check(fixed != null and fixed.find(jet).retreating, "Find a new pad on load")
	bad = data.duplicate(true)
	bad.units.filter(func(row): return row.id == jet)[0].pos = AT + Vector2(1100, 0)
	fixed = Save.restore(bad)
	check(fixed != null and fixed.find(jet).retreating and fixed.find(jet).flight == "flying", "Resample a misplaced aircraft and send it home")
	bad = data.duplicate(true)
	bad.units.filter(func(row): return row.id == jet)[0].height = NAN
	check(Save.restore(bad) == null, "Reject non-finite altitude")
	bad = data.duplicate(true)
	bad.units.filter(func(row): return row.id == jet)[0].home = 999999
	check(Save.restore(bad) == null, "Reject unknown Airfield")
	Weapon.hit(g, g.find(b.id), 20000, g.rival.hq)
	Weapon.resolve(g)
	check(g.find(jet).flight == "circling" and g.find(other).flight == "circling", "Evacuate both pads")
	g = _twin(g, "fuel clock")
