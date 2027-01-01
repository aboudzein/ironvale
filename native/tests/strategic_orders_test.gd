extends "res://tests/skirmish_signals_test.gd"


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for owner in ["player", "rival"]:
		_automation(owner)
		_meet(owner)
		_hacks(owner)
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
	for i in 3:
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
	check(s.domes()[0].pos == (group[1].pos + group[2].pos) * 0.5, "Shield tracks center")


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
	for kind in ["silo", "satellite", "bastion", "interceptor", "reactor"]:
		var b := g.structure(s, kind, AT)
		var op := "lock"
		if kind == "interceptor":
			op = "takeover"
		elif kind == "reactor":
			op = "blackout"
		check(Game.Hack.accepts(b, op), "Hack " + kind)
