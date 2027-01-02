extends "res://tests/skirmish_signals_test.gd"


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for owner in ["player", "rival"]:
		_automation(owner)
		_meet(owner)
		_hacks(owner)
		_blast_order(owner)
		_column_order(owner)
		_salvo(owner)
	print("Strategic orders: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _automation(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var hq := g.find(s.hq)
	var enemy := g.find(foe.hq)
	for team in g.sides:
		g.structure(team, "reactor", g.find(team.hq).pos + Vector2(800, 0))
	var station := g.structure(s, "satellite", hq.pos)
	var projector := g.structure(s, "bastion", hq.pos)
	var silo := g.structure(foe, "silo", enemy.pos)
	var own := g.structure(s, "silo", hq.pos)
	for team in g.sides:
		g.refresh(team, true)
	s.declare_war()
	own.clock = 0
	var o := s.orders
	check(not o.change("auto/scan/hq") and not o.change("auto/dome/both") and o.change("auto/dome/missile") != "", "Standing keys")
	var report := o.report()
	check(report.scan == "hq" and report.dome == "both" and report.notes.scan.length() <= 36 and report.notes.dome.length() <= 36, "Short notes")
	o.enabled = true
	g.update(1)
	check(not s.scans(), "Cannot guess HQ location")
	s.intel.remember(s, enemy)
	check(o.report().notes.scan and not s.scans(), "Report has no effects")
	g.update(1)
	check(s.scans()[0].pos == enemy.pos and not own.clock and not s.missiles(), "Scan HQ, never launch")
	silo.clock = 0
	foe.fire_silo(silo.id, hq.pos)
	g.update(12)
	check(hq.hp == hq.max_hp and projector.ready_in == 14400, "Shield the HQ automatically")
	g.update(8)
	o.change("auto/scan/attack")
	o.change("auto/dome/army")
	station.ready_in = 0
	projector.ready_in = 0
	var group := []
	for i in 4:
		var t := g.spawn(s, "tank", hq.pos + Vector2(400 + i * 80, 0))
		t.order = {"type": "attack", "target": enemy.id if i else silo.id, "pos": hq.pos + Vector2(800, 0)}
		group.append(t)
	o.ticks = 59
	o.step()
	check(s.scans().size() == 1 and s.scans()[0].pos == group[0].order.pos, "Scan approach")
	Weapon.hit(g, group[0], 1, silo.id)
	check(not s.domes(), "Hold for the largest attack")
	Weapon.hit(g, group[1], 100, silo.id)
	check(s.domes().size() == 1 and group[1].hp == group[1].max_hp, "Shield largest attack under fire")
	group[2].pos += Vector2(200, 0)
	g.strategic.advance(g)
	check(s.domes()[0].pos == (group[1].pos + group[2].pos + group[3].pos) / 3.0, "Shield tracks center")


func _meet(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var a := g.structure(s, "interceptor", AT)
	var b := g.structure(s, "interceptor", AT + Vector2(200, 0))
	var c := g.structure(foe, "silo", AT + Vector2(1200, 0))
	var d := g.structure(foe, "silo", AT + Vector2(1500, 0))
	for team in g.sides:
		g.structure(team, "reactor", g.find(team.hq).pos)
		g.refresh(team, true)
	s.declare_war()
	foe.credits = 9000
	foe.alloy = 40
	for silo in [c, d]:
		silo.clock = 0
		check(not foe.fire_silo(silo.id, AT), "Fire both")
	g.update(11)
	check(not a.rounds and not b.rounds and not s.missiles(), "Two simultaneous missiles stopped")
	a.rounds = 3
	b.rounds = 3
	var jet := g.spawn(foe, "jet", AT)
	var bomb := {"id": jet.id, "flight": 0.2, "weapon": "bomb", "side": foe.id, "to": AT}
	g.shots = [bomb]
	g.strategic.advance(g)
	check(g.shots.size() == 1 and a.rounds == 3, "Reserve three by default")
	s.ration(a.id, false)
	g.strategic.advance(g)
	g.shots = [bomb.duplicate(), bomb.duplicate()]
	g.strategic.advance(g)
	check(not g.shots and a.rounds == 2, "One round per stick")
	var rocket := {"id": c.id, "flight": 0.32, "weapon": "rocket", "side": foe.id, "to": AT}
	g.shots = [rocket, rocket.duplicate(), rocket.duplicate()]
	g.strategic.advance(g)
	check(not g.shots and a.rounds == 1, "One round per salvo")
	var torpedo := {"id": d.id, "flight": 0.2, "weapon": "torpedo", "side": foe.id, "to": AT}
	rocket.side = s.id
	g.shots = [torpedo, rocket]
	g.strategic.advance(g)
	check(g.shots.size() == 2 and a.rounds == 1, "Leave torpedoes and friendly shots alone")


func _hacks(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	s.credits = 20000
	var base := Vector2(5500, 1100)
	g.structure(s, "reactor", base - Vector2(900, 0))
	g.structure(s, "district", base - Vector2(900, 250))
	var desk := g.structure(s, "bureau", base - Vector2(490, 0))
	desk.raising = 3
	g.finish_site(desk)
	var other := g.structure(s, "bureau", base - Vector2(490, 250))
	g.structure(foe, "reactor", base + Vector2(950, 0))
	var plant := g.structure(foe, "reactor", base + Vector2(600, 0))
	var silo := g.structure(foe, "silo", base + Vector2(250, 0))
	var station := g.structure(foe, "satellite", base + Vector2(250, 250))
	var projector := g.structure(foe, "bastion", base + Vector2(250, -250))
	var battery := g.structure(foe, "interceptor", base + Vector2(600, 250))
	for team in g.sides:
		g.refresh(team, true)
	s.declare_war()
	foe.scan(station.id, desk.pos)
	foe.protect(projector.id, battery.pos)
	for b in [plant, silo, station, projector, battery]:
		var op: String = {"reactor": "blackout", "interceptor": "takeover"}.get(b.kind, "lock")
		s.intel.remember(s, b)
		var source := other if b == battery else desk
		check(not s.recruit(source.id) and not s.hack(s.hackers.back().id, op, b.id), "Start " + op + " on " + b.kind)
	g.update(15)
	var left := [silo.clock, station.ready_in, projector.ready_in]
	g.update(1)
	check(left == [silo.clock, station.ready_in, projector.ready_in] and silo.why.contains("Locked"), "Three recharges stop together")
	check(not plant.working and plant.spell.has("blackout"), "Reactor blacked out")
	var rocket := {"id": desk.id, "flight": 0.3, "weapon": "rocket", "side": owner, "to": battery.pos}
	g.shots = [rocket]
	g.strategic.advance(g)
	check(battery.spell.has("takeover") and g.shots.size() == 1 and battery.rounds == 3, "Taken battery lets a rocket through")
	g.shots.clear()
	var copy := Save.restore(Save.capture(g))
	check(copy != null and copy.find(silo.id).spell.has("lock") and copy.find(battery.id).spell.has("takeover")
			and copy.enemy(owner).scans().size() == 1, "Save five simultaneous connections under a scan")
	for h in s.hackers:
		s.unhack(h.id)
	g.update(Game.TICK)
	check(silo.clock == left[0] - 1 and station.ready_in == left[1] - 1 and projector.ready_in == left[2] - 1 and plant.working, "All clocks recover")


func _blast_order(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var plant := g.structure(s, "power", AT)
	g.structure(s, "reactor", AT + Vector2(1000, 0))
	g.structure(s, "bastion", AT + Vector2(800, 0))
	var tank := g.spawn(s, "tank", AT + Vector2(150, 0))
	tank.order = {"type": "attack", "target": foe.hq, "pos": g.find(foe.hq).pos}
	for i in 2:
		var nearby := g.spawn(s, "tank", AT + Vector2(150, 80 - i * 160))
		nearby.order = tank.order.duplicate()
	g.refresh(s, true)
	s.orders.enabled = true
	s.orders.dome = "army"
	g.strategic._blast(g, foe.hq, foe.id, "missile", AT, 350, 3000, 600)
	check(plant.hp == plant.max_hp and tank.hp == tank.max_hp and s.craters()[0].domes.size() == 1,
			"Automatic shield covers the whole blast, including older targets")


func _column_order(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	g.structure(s, "reactor", AT - Vector2(650, 0))
	var b := g.structure(s, "bastion", AT - Vector2(300, 0))
	var group := []
	for x in [0, 490, 620, 640, 1700, 1900, 2100]:
		var u := g.spawn(s, "tank", AT + Vector2(x, 0))
		u.order = {"type": "attack", "target": foe.hq, "pos": g.find(foe.hq).pos}
		group.append(u)
	g.refresh(s, true)
	s.orders.enabled = true
	s.orders.dome = "army"
	Weapon.hit(g, group[4], 1, foe.hq)
	check(s.domes().size() == 1 and g.strategic.shields[0].ids == group.slice(4).map(func(u): return u.id),
			"Shield the local three even when the other wing is larger")
	g.update(Game.TICK)
	g.strategic.shields.clear()
	b.ready_in = 0
	group[5].order.type = "hold"
	Weapon.hit(g, group[4], 1, foe.hq)
	check(not b.ready_in and not s.domes() and group[4].hp == group[4].max_hp - 1, "Two nearby units save the charge")
	Weapon.hit(g, group[0], 1, foe.hq)
	check(s.domes().size() == 1 and group[0].hp == group[0].max_hp, "Protect the unit under fire")
	if not s.domes():
		return
	var front := group.slice(0, 4)
	var pos: Vector2 = s.domes()[0].pos
	check(g.strategic.shields[0].ids == front.map(func(u): return u.id)
			and Terrain.distance(group[0].pos, pos) <= 300.01 and front.all(func(u): return Terrain.distance(u.pos, pos) <= b.stats.reach), "Fit all four even when the middle misses the leader")
	for u in front:
		u.pos += Vector2(40, 0)
	group[6].pos -= Vector2(300, 0)
	g.strategic.advance(g)
	check(s.domes()[0].pos.is_equal_approx(pos + Vector2(40, 0)) and not s.domes()[0].has("offset"), "Follow only the covered wing")
	g.strategic.shields.clear()
	b.ready_in = 0
	var ids := group.map(func(u): return u.id)
	var mid := g.strategic._middle(group)
	check(not s.protect(b.id, AT, ids) and s.domes()[0].pos == mid, "A manual group still uses its plain middle")


func _salvo(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	g.structure(s, "reactor", AT - Vector2(0, 900))
	var a := g.structure(s, "bastion", AT - Vector2(0, 250))
	var b := g.structure(s, "bastion", AT + Vector2(0, 250))
	var group := []
	for x in [0, 150, -260, 450]:
		var u := g.spawn(s, "tank", AT + Vector2(x, 0))
		u.order = {"type": "attack", "target": foe.hq, "pos": g.find(foe.hq).pos}
		group.append(u)
	g.refresh(s, true)
	s.orders.enabled = true
	s.orders.dome = "both"
	a.ready_in = 1
	b.ready_in = 1
	Weapon.hit(g, group[0], 1, foe.hq)
	check(not s.domes() and s.orders.report().notes.dome == "Waiting for incoming fire", "Ignore hits during recharge")
	g.update(Game.TICK)
	Weapon.hit(g, group[0], 1, foe.hq)
	if not s.domes():
		check(false, "A recharged Projector can defend the column")
		return
	var uncovered := group.filter(func(u): return u.id not in g.strategic.shields[0].ids)
	check(uncovered.size() == 1, "Only three of the four fit")
	if uncovered.size() != 1:
		return
	Weapon.hit(g, uncovered[0], 1, foe.hq)
	check(s.domes().size() == 1 and not b.ready_in, "One salvo asks only once about the same attack group")
	g.update(Game.TICK)
	Weapon.hit(g, uncovered[0], 1, foe.hq)
	check(s.domes().size() == 2 and b.ready_in > 0, "Consider an uncovered member again on the next tick")
