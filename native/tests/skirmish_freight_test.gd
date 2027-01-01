extends "res://tests/skirmish_signals_test.gd"
const HOME := Vector2(5800, 480)
const EDGE := Vector2(5800, 90)


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for owner in ["player", "rival"]:
		_exchange(owner)
		_robbery(owner)
		_roads(owner)
		_budget(owner)
		_auto(owner)
		_replacements(owner)
	_restore_road()
	_coincide()
	_markets()
	print("Skirmish freight: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _port(owner: String, sight := true) -> Dictionary:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	s.credits = 10000
	for site in s.buildings:
		if site.jobs.has("truck"):
			s.switch(site.id)
	s.alloy = 100
	var b := g.structure(s, "freight", HOME)
	if sight:
		g.spawn(s, "scout", EDGE + Vector2(100, 0))
	g.refresh(s, true)
	g.update(Game.TICK)
	var t := g.find(b.freight.front())
	check(t.state == "idle" and t.dock != b.pos and t.pos == t.dock, "Idle bay")
	return {"g":g, "s":s, "b":b, "t":t}


func _until(f: Dictionary, state: String, limit := 1800) -> bool:
	for i in limit:
		if f.t.state == state:
			return true
		f.g.update(Game.TICK)
	return f.t.state == state


func _round_trip(g: Game, label: String) -> void:
	var raw := Save.capture(g)
	var copy := Save.restore(bytes_to_var(var_to_bytes(raw)))
	check(copy != null and Save.capture(copy) == raw, "Restore " + label)
	if copy:
		g.events.clear()
		for i in 5:
			g.update(Game.TICK)
			copy.update(Game.TICK)
		check(copy.events == g.events and Save.capture(copy) == Save.capture(g), "Continue " + label)


func _exchange(owner: String) -> void:
	var f := _port(owner)
	var s = f.s
	var t: Dictionary = f.t
	var g: Game = f.g
	s.trade(f.b.id, "sell")
	g.update(Game.TICK)
	check(t.state == "loading" and s.alloy == 90 and t.progress > 0 and t.cargo == t.progress, "Debit on loading")
	_round_trip(g, "loading")
	check(_until(f, "outbound") and t.cargo == 1.0 and t.mine.x == HOME.x and Trade.at_edge(t.mine), "Nearest explored edge")
	_round_trip(g, "outbound")
	check(_until(f, "trading") and t.pos == t.mine and t.cargo == 0 and s.flows.sold == 120, "Pay sale at edge")
	_round_trip(g, "trading")
	s.trade(f.b.id, "hold")
	check(_until(f, "returning") and t.cargo == 0 and t.rig.work == 0, "Return empty after sale")
	_round_trip(g, "returning")
	check(_until(f, "idle"), "Park on hold")
	var bank: int = s.credits
	s.trade(f.b.id, "buy")
	g.update(Game.TICK)
	check(s.credits == bank - 160 and s.flows.bought == 160 and t.cargo == 0, "Pay before departure")
	check(_until(f, "returning") and t.cargo == 1 and s.alloy == 90, "Carry purchased alloy")
	s.trade(f.b.id, "hold")
	check(_until(f, "unloading") and s.alloy == 90, "Alloy waits for unloading")
	_round_trip(g, "unloading")
	check(_until(f, "idle") and s.alloy == 100 and t.rig.deliveries == 2, "Pay once after unloading")


func _robbery(owner: String) -> void:
	var f := _port(owner)
	var g: Game = f.g
	var s = f.s
	s.trade(f.b.id, "sell")
	check(_until(f, "outbound"), "Shipment leaves")
	g.update(1)
	s.trade(f.b.id, "hold")
	var before: int = s.credits
	Weapon.hit(g, f.t, f.t.hp, g.enemy(owner).hq)
	Weapon.resolve(g)
	check(not f.b.freight and s.lost.get("freight_truck") == 1 and s.flows.sold == 0, "Destroy cargo on road")
	g.update(Game.TICK)
	check(s.credits == before and not f.b.freight and s.alloy == 90, "Hold keeps the lost truck off the road")
	s.trade(f.b.id, "sell")
	s.orders.reserve = before - 249
	g.fleet.plan(g)
	check(s.credits == before and not f.b.freight, "Replacement respects the reserve")
	s.orders.reserve = before - 250
	s.declare_war()
	var tank := g.spawn(g.enemy(owner), "tank", EDGE)
	g.fleet.plan(g)
	check(s.credits == before and not f.b.freight and "fire" in f.b.wait, "Enemy covers the road")
	tank.pos = HOME
	g.update(Game.TICK)
	g.fleet.plan(g)
	check(s.credits == before and not f.b.freight, "Enemy covers the Terminal")
	g.remove(tank)
	g.update(Game.TICK)
	g.fleet.plan(g)
	check(s.credits == before - 250 and f.b.freight.size() == 1 and f.b.freight[0] != f.t.id, "Pay once when clear")


func _replacements(owner: String) -> void:
	var f := _port("player")
	var g: Game = f.g
	var side := g.side(owner)
	side.credits = 10000
	side.alloy = 100
	var other := g.structure(side, "freight", HOME + Vector2(1400, 0))
	g.spawn(side, "scout", EDGE + Vector2(1400, 0))
	g.spawn(g.rival, "tank", EDGE)
	g.refresh(side, true)
	g.update(Game.TICK)
	g.player.declare_war()
	g.player.trade(f.b.id, "sell")
	side.trade(other.id, "sell")
	for id in f.b.freight + other.freight:
		Weapon.hit(g, g.find(id), 9999, 0)
	Weapon.resolve(g)
	g.update(2)
	check(not f.b.freight and other.freight.size() == 1, "A threatened road cannot block another replacement for " + owner)


func _roads(owner: String) -> void:
	var f := _port(owner, false)
	var g: Game = f.g
	var s = f.s
	s.trade(f.b.id, "sell")
	g.update(Game.TICK)
	check(f.t.state == "blocked" and f.b.why and s.alloy == 100, "Wait for explored road")
	g.spawn(s, "scout", EDGE + Vector2(100, 0))
	var walls := []
	for i in 24:
		walls.append(g.structure(s, "wall", HOME + Vector2.from_angle(TAU * i / 24) * 225 / Terrain.GROUND))
	g.refresh(s, true)
	g.update(Game.TICK)
	check(f.t.state == "blocked" and f.b.why and s.alloy == 100, "Wait behind a sealed ring")
	var scanned: int = f.t.rig.scanned
	s.intel.revision += 1
	g.update(1)
	check(f.t.rig.scanned == scanned, "A new sighting inland does not retry a sealed road")
	_round_trip(g, "blocked")
	for i in [17, 18, 19]:
		g.remove(walls[i])
	g.refresh(s, true)
	check(_until(f, "outbound"), "Resume through a gap")
	g.update(2.8)
	var p: Vector2 = f.t.pos
	var obstacle := g.structure(s, "wall", p)
	g.refresh(s, true)
	_round_trip(g, "pending freight detour")
	check(Terrain.distance(f.t.pos, p) >= obstacle.radius + f.t.radius and f.t.cargo == 1.0, "Yield without losing cargo")
	g.remove(obstacle)
	g.refresh(s, true)
	check(_until(f, "trading") and s.flows.sold == 120, "Deliver after construction")


func _auto(owner: String) -> void:
	var f := _port(owner)
	var s = f.s
	var g: Game = f.g
	f.b.raising = 2
	g.finish_site(f.b)
	f.b.raising = 3
	g.finish_site(f.b)
	g.refresh(s, true)
	s.alloy = 38
	s.trade(f.b.id, "auto")
	g.update(1)
	check(f.b.freight.size() == 2 and s.alloy == 28, "Automatic sale stops inside band")
	check(g.find(f.b.freight[0]).dock != g.find(f.b.freight[1]).dock, "Separate loading bays")
	g.update(25)
	check(s.flows.sold == 140, "Upgrade price")
	s.alloy = 0
	g.update(25)
	check(s.flows.bought == 140 and s.alloy == 10, "Count pending purchases once")


func _coincide() -> void:
	var f := _field("player")
	var g: Game = f.g
	var s = f.s
	g.structure(s, "power", HOME + Vector2(200, 0))
	var terminal := g.structure(s, "freight", HOME)
	var lab := g.structure(s, "lab", CENTER - Vector2(245, 200))
	g.spawn(s, "scout", EDGE + Vector2(100, 0))
	g.refresh(s, true)
	s.recruit(f.bureau.id)
	s.recruit(f.bureau.id)
	s.declare_war()
	var lock: Dictionary = s.hackers[0]
	var siphon: Dictionary = s.hackers[1]
	s.hack(lock.id, "lock", f.factory.id)
	s.hack(siphon.id, "siphon", f.mine.id)
	s.research(lab.id, "mining")
	g.update(14)
	s.trade(terminal.id, "sell")
	g.update(4)
	var t := g.find(terminal.freight.front())
	check(t.state == "outbound" and lock.state == "connected" and siphon.state == "connected", "Simultaneous jobs")
	t.rig.pos = t.mine + Vector2(0, 0.1)
	t.rig.angle = -PI / 2
	g.fleet._sync(t)
	siphon.held = 599
	lock.trace = 1 - Game.TICK / 30.0
	lab.research = 1 - Game.TICK * 30 / 1000.0
	g.events.clear()
	g.update(Game.TICK)
	check(lock.state == "cut" and s.flows.siphoned == 60 and s.flows.sold == 120 and "mining" in s.researched,
			"Trace, transfer, sale and research on one tick")
	_round_trip(g, "simultaneous payments, project and trace")


func _budget(owner: String) -> void:
	var f := _port(owner)
	f.b.raising = 2
	f.g.finish_site(f.b)
	f.g.refresh(f.s, true)
	f.s.trade(f.b.id, "sell")
	f.g.update(Game.TICK)
	check(f.s.alloy == 90, "Only one departure is planned per tick")
	_round_trip(f.g, "waiting for a search")
	check(f.s.alloy == 80 and f.b.freight.all(func(id): return f.g.find(id).state == "loading"),
			"Plan the second truck on the following tick")


func _markets() -> void:
	for file in ["res://maps/twin-lakes.json", "res://maps/highland-reach.json", "../examples/maps/foundry-plains.json"]:
		var path: String = file if file.begins_with("res://") else ProjectSettings.globalize_path("res://") + file
		Terrain.use_map(Terrain.parse(FileAccess.get_file_as_string(path)))
		for pos in Terrain.current.starts + [Terrain.START[0]]:
			var g := Game.new({}, Game.Rules.IDLE, true)
			var s := g.player
			var b := g.structure(s, "freight", pos)
			g.structure(s, "power", pos + Vector2(210, 0))
			g.refresh(s, true)
			s.alloy = 20
			s.trade(b.id, "sell")
			s.intel.coverage.fill(105)
			g.fleet.advance(g)
			var t := g.find(b.freight[0])
			check(t.state == "loading" and Trade.at_edge(t.mine) and s.alloy == 10, "Market from %s %s" % [file, pos])
			if file.ends_with("twin-lakes.json"):
				check(t.mine in Terrain.FRONTS, "Use a map approach behind the cliffs")


func _restore_road() -> void:
	var f := _port("player")
	f.s.trade(f.b.id, "sell")
	check(_until(f, "outbound"), "Leave with cargo for a road recovery")
	f.g.update(1)
	for field in ["pos", "dock", "leg"]:
		var data := Save.capture(f.g)
		var r: Dictionary = data.trucks.back().rig
		if field == "leg":
			r.leg.push_front(HOME)
		else:
			r[field] = HOME
		var copy := Save.restore(data)
		check(copy != null and copy.find(f.t.id).rig.layout == -1, "Invalidate freight " + field)
		if copy:
			var truck := copy.find(f.t.id)
			copy.update(Game.TICK)
			var road := copy.planner(truck.owner, truck.radius)
			check(truck.cargo == 1.0 and truck.rig.bill == r.bill and road._open(truck.dock)
					and road.valid_path(truck.pos, truck.rig.leg), "Replan freight without losing cargo " + field)
