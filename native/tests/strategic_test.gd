extends "res://tests/skirmish_signals_test.gd"


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for owner in ["player", "rival"]:
		_clock(owner)
		_sight(owner)
		_meltdown(owner)
		_reactor_site(owner)
		_rounds(owner)
		_shield(owner)
		_collateral(owner)
		_overlap(owner)
		_array_blast(owner)
		_rim(owner)
		_taken_clock(owner)
		_crew_clock(owner)
		_intel(owner)
		_investigate(owner)
	print("Strategic: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _clock(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var hq := g.find(foe.hq)
	var plant := g.structure(s, "reactor", AT + Vector2(400, 0))
	var b := g.structure(s, "silo", AT)
	g.refresh(s, true)
	g.update(1)
	check(b.clock == 18000 and b.why.contains("ceasefire") and not s.countdowns()[0].runs, "No peacetime missiles")
	check(not foe.countdowns()[0].has("pos") and s.countdowns()[0].pos == AT, "Only show scouted locations")
	check(s.fire_silo(b.id, hq.pos) != "" and foe.fireable(b.id, AT) != "", "Reject early and hostile launches")
	s.declare_war()
	g.update(Game.TICK)
	check(b.clock == 17999 and foe.countdowns()[0].runs and g.events.any(func(e): return e.type == "alert" and e.kind == "silo" and e.left == 300 and not e.has("pos")), "Public start alert")
	s.switch(b.id)
	g.update(1)
	check(b.clock == 17999 and not s.countdowns()[0].runs, "Switched off")
	s.switch(b.id)
	b.spell.lock = true
	g.update(Game.TICK)
	check(b.clock == 17999, "Lock pauses construction")
	b.spell.clear()
	b.clock = 9000
	b.raising = 2
	g.finish_site(b)
	check(b.clock == 7200 and b.stats.build == 240, "Upgrade keeps fraction built")
	for n in [120, 60, 30, 10, 0]:
		b.clock = n * 60 + 1
		g.events.clear()
		g.update(Game.TICK)
		check(g.events.filter(func(e): return e.type == "silo" and e.left == n).size() == 2, "Both hear %d" % n)
	s.credits = 1499
	s.alloy = 12
	check(not s.fire_silo(b.id, hq.pos) and not b.paid and b.why.contains("1500"), "First missile included")
	check(s.missiles()[0].from == AT and not foe.missiles()[0].has("from") and foe.missiles()[0].to == hq.pos, "Public landing, private launch")
	s.credits = 1500
	s.alloy = 11
	g.update(Game.TICK)
	check(not b.paid and b.clock == 14400, "Wait for alloy too")
	s.alloy = 12
	g.update(Game.TICK)
	check(s.alloy == 0 and s.credits == 0 and b.paid and b.clock == 14399, "Charge once at start")
	g.update(Game.TICK)
	check(b.clock == 14398, "Paid construction continues")
	Weapon.hit(g, b, b.hp, hq.id)
	Weapon.resolve(g)
	g.update(716 * Game.TICK)
	check(hq.hp == hq.max_hp and s.missiles()[0].left == 1, "Flight outlives Silo")
	g.update(Game.TICK)
	check(hq.hp == hq.max_hp - 3000 and hq.hp > 0 and not s.missiles() and s.craters() == foe.craters() and plant.hp == plant.max_hp, "Impact after twelve seconds")


func _sight(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var target := g.find(foe.hq)
	g.structure(s, "reactor", AT + Vector2(400, 0))
	var station := g.structure(s, "satellite", AT)
	g.refresh(s, true)
	check(not s.sees(target.pos) and not s.scan(station.id, target.pos), "Scan a distant base")
	check(s.sees(target.pos) and s.scouted.has(target.id) and s.scans()[0].radius == 450 and not foe.scans(), "Live and private")
	check(s.scannable(station.id, AT) != "", "Recharge")
	s.switch(station.id)
	g.update(20)
	check(station.ready_in == 5400 and not s.scans() and not s.sees(target.pos) and s.scouted.has(target.id), "Sight expires, memory remains")
	s.switch(station.id)
	station.raising = 3
	g.finish_site(station)
	station.ready_in = 0
	g.structure(foe, "reactor", target.pos + Vector2(800, 0))
	var veil := g.structure(foe, "veil", target.pos + Vector2(200, 0))
	g.refresh(foe, true)
	check(not s.scan(station.id, AT) and s.scans()[0].radius == 0 and s.sees(Vector2.ZERO) and not s.sees(target.pos), "World scan respects Veil")
	foe.switch(veil.id)
	check(s.sees(target.pos), "Veil drops during scan")
	foe.switch(veil.id)
	check(not s.sees(target.pos), "Restored Veil")
	g.update(10)
	check(not s.sees(Vector2.ZERO) and station.ready_in == 3000, "Ten seconds of world sight")


func _meltdown(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var a := g.structure(s, "reactor", AT)
	var b := g.structure(s, "reactor", AT + Vector2(220, 0))
	var silo := g.structure(s, "silo", AT + Vector2(520, 0))
	b.hp = 900
	silo.hp = 750
	var ship := g.spawn(foe, "tank", AT - Vector2(200, 0))
	g.refresh(s, true)
	g.refresh(foe, true)
	Weapon.hit(g, a, a.hp, foe.hq)
	Weapon.resolve(g)
	check(not g.find(b.id) and not g.find(silo.id) and not g.find(ship.id), "Chain and edge damage hit both sides")
	check(s.craters().size() == 2 and s.craters()[1].id == b.id, "Only reactors leave scars")


func _rounds(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var a := g.structure(s, "interceptor", AT)
	var b := g.structure(s, "interceptor", AT + Vector2(200, 0))
	var silo := g.structure(foe, "silo", AT + Vector2(1600, 0))
	for team in g.sides:
		g.structure(team, "reactor", g.find(team.hq).pos + Vector2(900, 0))
		g.refresh(team, true)
	s.declare_war()
	silo.clock = 0
	check(not foe.fire_silo(silo.id, AT), "Launch")
	a.rounds = 1
	b.rounds = 1
	a.cooldown = 20.0
	b.cooldown = 20.0
	g.update(11)
	check(a.ration and b.ration and a.rounds == 1 and b.rounds == 1 and s.missiles().size() == 1, "Two rounds do nothing")
	b.rounds = 2
	g.update(Game.TICK)
	check(not s.missiles() and not a.rounds and not b.rounds, "Share three rounds")
	s.switch(a.id)
	g.update(9)
	check(not a.rounds and b.rounds == 1, "Only powered batteries reload")
	check(not s.ration(b.id, false) and not b.ration and foe.ration(b.id, true) != "", "Manual override")


func _shield(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var hq := g.find(s.hq)
	var dome := g.structure(s, "bastion", hq.pos + Vector2(300, 0))
	var silo := g.structure(foe, "silo", AT)
	for team in g.sides:
		g.structure(team, "reactor", g.find(team.hq).pos + Vector2(900, 0))
		g.refresh(team, true)
	s.declare_war()
	silo.clock = 0
	foe.fire_silo(silo.id, hq.pos)
	g.update(719 * Game.TICK)
	check(s.protectable(dome.id, AT) != "" and not s.protect(dome.id, hq.pos), "Project within range and sight")
	g.update(Game.TICK)
	check(hq.hp == hq.max_hp and s.craters()[0].domes.size() == 1 and g.events.any(func(e): return e.type == "held" and e.id == hq.id), "Shield in tick of impact")
	g.update(719 * Game.TICK)
	check(not s.domes() and dome.ready_in == 14400, "Four minutes after shield ends")


func _collateral(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var reactor := g.structure(s, "reactor", AT)
	var jet := g.spawn(foe, "jet", AT + Vector2(40, 0))
	jet.armor = "air"
	jet.flight = "flying"
	var bunker := g.structure(s, "bunker", AT - Vector2(220, 0))
	var crew := g.spawn(s, "rifle", bunker.pos)
	crew.inside = bunker.id
	bunker.garrison.append(crew.id)
	for team in g.sides:
		g.refresh(team, true)
	Weapon.hit(g, reactor, reactor.hp, foe.hq)
	Weapon.resolve(g)
	check(not g.find(jet.id) and bunker.hp > 0 and crew.hp == crew.max_hp, "Meltdown reaches aircraft, garrison stays inside")
	g.strategic._blast(g, foe.hq, foe.id, "missile", bunker.pos, 350, 3000, 600)
	Weapon.resolve(g)
	check(not g.find(bunker.id) and not crew.inside and crew.hp == crew.max_hp, "Only one hit on occupied Bunker")
	var sold := g.structure(s, "reactor", AT + Vector2(900, 0))
	g.refresh(s, true)
	check(not s.sell(sold.id) and s.craters().size() == 2, "A sale is safe")


func _intel(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var reactor := g.structure(s, "reactor", AT)
	var silo := g.structure(s, "silo", AT + Vector2(400, 0))
	var station := g.structure(foe, "satellite", g.find(foe.hq).pos + Vector2(200, 0))
	var battery := g.structure(foe, "interceptor", g.find(foe.hq).pos)
	for team in g.sides:
		g.structure(team, "reactor", g.find(team.hq).pos + Vector2(900, 0))
		g.refresh(team, true)
	check(battery.ration and not foe.countdowns()[0].has("pos"), "Reserve as soon as a Silo is known")
	Weapon.hit(g, reactor, reactor.hp, foe.hq)
	Weapon.resolve(g)
	check(not foe.craters() and s.craters().size() == 1, "Meltdown outside vision is private")
	foe.scan(station.id, AT + Vector2(200, 0))
	check(foe.craters().size() == 1 and foe.countdowns()[0].pos == silo.pos, "Knowledge catches up under a scan")
	s.declare_war()
	silo.clock = 0
	check(not s.fire_silo(silo.id, AT) and foe.missiles()[0].from == silo.pos, "Launch observed")
	Weapon.hit(g, silo, silo.hp, foe.hq)
	Weapon.resolve(g)
	check(not battery.ration and not s.countdowns() and foe.missiles().size() == 1, "Flight survives same-tick collapse")


func _reactor_site(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var gun := g.structure(foe, "cannon", AT + Vector2(200, 0))
	var reactor := g.structure(s, "reactor", AT, 0.0, false)
	reactor.work = 0.99
	s.projects.append([reactor.id])
	g.refresh(s, true)
	g.refresh(foe, true)
	check(reactor.id in s.caught(gun.pos, 300), "A site still counts in the blast preview")
	Weapon.hit(g, reactor, reactor.hp, gun.id)
	Weapon.resolve(g)
	check(not g.find(reactor.id) and gun.hp == gun.max_hp and not s.craters()
			and not g.events.any(func(e): return e.type == "meltdown"), "Unfinished reactor falls quietly")
	var live := g.structure(s, "reactor", AT)
	live.raising = 2
	live.work = 0.1
	s.projects.append([live.id])
	g.refresh(s, true)
	s.switch(live.id)
	Weapon.hit(g, live, live.hp, gun.id)
	Weapon.resolve(g)
	check(gun.hp < gun.max_hp and s.craters().size() == 1 and s.craters()[0].id == live.id,
			"Completed reactor melts down even while offline and upgrading")


func _investigate(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var base := g.find(foe.hq)
	var sites := []
	for kind in ["interceptor", "skyguard", "satellite", "bastion", "silo"]:
		var b := g.structure(foe, kind, base.pos + Vector2(30 * (sites.size() + 1), 0))
		if b.has("rounds"):
			b.rounds = 0
			b.cooldown = 2.0
		if b.has("ready_in"):
			b.ready_in = 180
		if b.has("clock"):
			b.clock = 567
		sites.append(b)
	g.refresh(foe, true)
	var reserve := owner == "rival"
	if reserve:
		g.structure(s, "silo", g.find(s.hq).pos)
		g.refresh(s, true)
	foe.ration(sites[0].id, not reserve)
	for b in foe.buildings:
		if b not in sites:
			s.intel.remember(s, b)
	for b in sites:
		Game.Hack._reveal(g, {"owner": owner}, base)
		var report: Dictionary = s.scouted.get(b.id, {})
		check(not s.sees(b.pos) and report and report.cooldown == 0.0 and not report.get("ready_in", 0)
				and report.get("rounds") == b.stats.get("rounds") and report.get("ration", reserve) == reserve
				and not report.get("manual", false) and report.get("clock") == b.get("clock"),
				"Investigate hides unseen readiness of " + b.kind)
	g.spawn(s, "scout", base.pos)
	g.refresh(s, true)
	g._observe()
	for b in sites:
		var report: Dictionary = s.scouted[b.id]
		check(s.sees(b.pos) and report.cooldown == b.cooldown and report.get("rounds") == b.get("rounds")
				and report.get("ready_in") == b.get("ready_in") and report.get("ration") == b.get("ration"),
				"Direct sight replaces the report for " + b.kind)


func _overlap(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	# Clip spans on the left and right edges, with survivors still
	# watching some of the same ground after both blasts.
	for x in [120, Terrain.WORLD.x - 120]:
		var pos := Vector2(x, 2500)
		var sign_x := 1 if x == 120 else -1
		g.spawn(s, "scout", pos + Vector2(650 * sign_x, 0))
		for i in 24:
			var p := pos + Vector2(i * 7 * sign_x, i * 3)
			if i % 4:
				g.spawn(s, "tank", p)
			else:
				g.structure(s, "power", p)
	g.refresh(s, true)
	var before: PackedByteArray = s.intel.coverage.duplicate()
	var slow := preload("res://game/recon.gd").new()
	slow.restore(s.intel.explored())
	for x in [120, Terrain.WORLD.x - 120]:
		g.strategic._blast(g, foe.hq, foe.id, "missile", Vector2(x, 2500), 350, 3000, 600)
	Weapon.resolve(g)
	for eye: Vector3 in s.intel._stations.values():
		slow._change(Vector2(eye.x, eye.y), eye.z)
	for i in s.intel.mobiles.size():
		slow._change(s.intel._positions[i], s.intel._radii[i])
	check(s.intel._observers == slow._observers and s.intel.coverage == slow.coverage and s.intel.explored() == slow.explored(), "Blast survivors match individual sight circles")
	for i in s.intel.changed_cells:
		before[i] = s.intel.coverage[i]
	check(before == slow.coverage, "Incremental map after simultaneous losses")


func _array_blast(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var hq := g.find(s.hq)
	var array := g.structure(s, "shield", hq.pos + Vector2(365, 0))
	g.structure(s, "power", hq.pos + Vector2(900, 0))
	g.refresh(s, true)
	var charges: int = array.charge
	g.strategic._blast(g, foe.hq, foe.id, "missile", hq.pos, 350, 3000, 600)
	Weapon.resolve(g)
	check(hq.hp == hq.max_hp - 3000 and array.charge == charges, "An Array cannot stop a strategic missile")
	var reactor := g.structure(s, "reactor", hq.pos - Vector2(220, 0))
	g.refresh(s, true)
	Weapon.hit(g, reactor, reactor.hp, foe.hq)
	Weapon.resolve(g)
	check(hq.hp == hq.max_hp - 3950 and array.charge == charges, "Meltdown bypasses the Array too")
	Weapon.hit(g, hq, 100, foe.hq)
	check(hq.hp == hq.max_hp - 3950 and array.charge == charges - 1, "Array still blocks an ordinary shot")


func _rim(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	g.structure(s, "power", AT - Vector2(650, 0))
	var plant := g.structure(foe, "power", AT - Vector2(270, 0))
	var b := g.structure(foe, "bastion", AT)
	for team in g.sides:
		g.refresh(team, true)
	check(s.sees(plant.pos) and not s.sees(AT) and not foe.protect(b.id, AT), "See only the rim of the enemy shield")
	check(s.domes().size() == 1 and g.events.any(func(e): return e.side == owner and e.type == "dome"), "The protected building reveals the shield")
	g.strategic._blast(g, s.hq, owner, "missile", AT, 350, 3000, 600)
	g.remove(plant)
	g.refresh(foe, true)
	check(not s.domes() and s.craters()[0].domes == [{"pos": AT, "radius": 350}], "Remember protected ground after losing sight of the shield")
	var unit := g.spawn(foe, "tank", AT - Vector2(290, 0))
	g.refresh(foe, true)
	check(s.domes().size() == 1, "Visible protected unit reveals the shield")
	unit.pos -= Vector2(100, 0)
	check(s.sees(unit.pos) and not s.domes(), "Visible unit outside the circle reveals nothing")


func _taken_clock(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var b := g.structure(s, "silo", AT)
	var e := g.spawn(foe, "engineer", AT + Vector2(b.radius + 34, 0))
	for team in g.sides:
		g.structure(team, "reactor", g.find(team.hq).pos + Vector2(900, 0))
		g.refresh(team, true)
	s.declare_war()
	g.update(1)
	b.hp = 90
	var left: int = b.clock
	g.events.clear()
	check(not foe.capture([e.id], b.id), "Capture the enemy Silo")
	g.update(Game.TICK)
	var alerts := g.events.filter(func(event): return event.type == "alert" and event.kind == "silo")
	check(b.owner == foe.id and b.clock == left - 1, "Keep building the same missile")
	check(alerts.size() == 1 and alerts[0].side == owner and alerts[0].id == b.id and alerts[0].left == ceili(b.clock / 60.0), "Former owner hears the running clock at capture")
	g.events.clear()
	g.update(1)
	check(not g.events.any(func(event): return event.type == "alert" and event.kind == "silo"), "No second start alert")


func _crew_clock(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	g.structure(s, "reactor", AT + Vector2(500, 0))
	var b := g.structure(s, "silo", AT)
	g.refresh(s, true)
	s.declare_war()
	b.raising = 2
	g.refresh(s)
	g.update(Game.TICK)
	check(b.clock == 17999 and b.why.contains("crew"), "Old Silo works while the upgrade waits")
	check(s.fireable(b.id, AT) == "Missile under construction", "Explain why this Silo cannot fire")
