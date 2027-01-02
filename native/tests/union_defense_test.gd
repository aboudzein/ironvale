extends "res://tests/union_test.gd"
const Base = preload("res://game/skirmish/commander/base.gd")
const Rampart = preload("res://game/skirmish/commander/rampart.gd")
const Line = preload("res://game/skirmish/commander/gun_line.gd")


func _initialize() -> void:
	if "saves" in OS.get_cmdline_user_args():
		Terrain.use_map(Terrain.decode(preload("res://tests/fixtures/bay.json").data))
		for size in Base.LIMIT:
			for style in Commander.STYLES:
				_all_sites(size, style)
		print("Union saves: %d passed, %d failed" % [passed, failed])
		quit(1 if failed else 0)
		return
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	_open_field(true)
	_open_field(false)
	_observations()
	_hold_the_line()
	_service_life()
	_simultaneous_captures()
	for size in ["medium", "large"]:
		for style in Commander.STYLES:
			_outpost(size, style)
	print("Union defenses: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _service_life() -> void:
	var g := Game.new({"seed": 253, "rival_size": "small"})
	var s := g.rival
	var st: Dictionary = s.commander.state
	var plan: Dictionary = st.plan
	var site: Dictionary = s.buildings.back()
	g.remove(s.buildings.back())
	var yard := g.structure(s, "yard", g.find(s.hq).pos)
	g.refresh(s, true)
	s.credits = 5000
	plan.retire = [yard.pos]
	s.switch(yard.id)
	for i in 120:
		Base.service(s, plan)
	s.switch(yard.id)
	for i in 119:
		Base.service(s, plan)
	_check(not Industry._place(s, st, site) and g.find(yard.id) and s.size == 8, "A rebuilt gun cannot take a ninth lot or sell a new Yard")
	_check(Commander.new().restore(s.commander.snapshot()), "Keep working time through a save")
	s.credits = 0
	_check(Base.may_sell(s, plan, yard), "An empty treasury may sell a new building")
	s.credits = 5000
	Base.service(s, plan)
	_check(Industry._place(s, st, site) and not g.find(yard.id) and s.size == 8, "Two working minutes earn a conversion")


func _observations() -> void:
	var foot := {"id": 1, "pos": Vector2.ZERO, "kind": "rifle"}
	var tank := {"id": 2, "pos": Vector2.ZERO, "kind": "tank"}
	var scout := {"id": 3, "pos": Vector2.ONE, "kind": "scout"}
	var siege := {"id": 4, "pos": Vector2.RIGHT * 600, "kind": "siege"}
	var blind := {"id": 0, "pos": Vector2.ONE, "kind": ""}
	var gun := {"pos": Vector2.ZERO, "stats": {"range": 430}}
	_check(Line.choose([blind], [], []) == "", "Unidentified radar contacts do not reveal a type")
	_check(Line.choose([foot], [], []) == "tesla", "Tesla against soldiers")
	_check(Line.choose([tank], [], []) == "barrage", "Rockets against heavy armor")
	_check(Line.choose([siege], [], []) == "barrage", "Rockets against siege vehicles")
	_check(Line.choose([tank, scout], [], []) == "missile", "Splash against mixed groups")
	_check(Line.choose([siege], [gun], []) == "mortar", "Return fire beyond the gun line")
	tank.pos = Vector2.RIGHT * 510
	_check(Line.choose([tank], [gun], [], {2: tank.pos}) == "mortar", "Reach a stationary vehicle beyond the battery")
	_check(Line.choose([], [], [{"jobs": {"garrison": {}}, "working": true}]) == "mortar", "Bombard a bunker line")
	var g := Game.new({"style": "armor", "rival_size": "small"})
	var ai: Commander = g.rival.commander
	_check(not Line.observe(g.rival, ai.state, [tank]), "Keep the eight-lot opening")


func _simultaneous_captures() -> void:
	var g := Game.new({"style": "armor", "rival_size": "medium"})
	var s := g.rival
	var ai: Commander = s.commander
	for kind in Line.GUNS:
		g.structure(s, kind, Vector2(6500 + 240 * Line.GUNS.find(kind), 3800))
	Line.observe(s, ai.state, [])
	_check(ai.state.line.built == Line.GUNS.slice(0, 2), "Stop counting once two batteries are ready")
	var old := ai.snapshot()
	old.line.built = Line.GUNS.duplicate()
	_check(ai.restore(old) and ai.state.line.built.size() == 2 and old.line.built.size() == 4,
			"Read an older long list without mutating the saved game")
	old.line.built[3] = "hq"
	_check(not ai.restore(old), "Validate even the discarded part of the old list")


func _hold_the_line() -> void:
	var g := Game.new({"style": "air", "rival_size": "large"})
	var s := g.rival
	var ai: Commander = s.commander
	var pos: Vector2 = g.find(s.hq).pos
	var shield := g.structure(s, "shield", pos)
	var bunker := g.structure(s, "bunker", pos)
	g.structure(s, "reactor", pos)
	g.refresh(s, true)
	shield.charge = 0
	bunker.garrison.append(1001)
	Line.observe(s, ai.state, [])
	ai.state.strategy = {"full": true}
	ai.state.line.wanted = ["barrage", "mortar"]
	var kinds := ["airfield", "shipyard", "flak", "skyguard", "offshore", "coastal"]
	Line.large(ai.state, kinds)
	_check("shield" in kinds and "bunker" in kinds and "freight" in kinds and kinds.size() == 22,
			"Keep a depleted shield and a garrison despite new demands on the coast")


func _outpost(size: String, style: String) -> void:
	var g := Game.new({"seed": 145, "style": style, "rival_size": size})
	var s := g.rival
	var ai: Commander = s.commander
	s.credits = 90000
	s.alloy = 900
	# A match has the land ready for the sizes that really drive about. Another one would
	# stop the game for a moment, for 290 ms on Kestrel Sound.
	var sizes := Routes._land.keys()
	var seen := []
	for i in 60:
		g.tick += 60
		ai._observe(g, s)
		while ai.state.plan.pending:
			Base.advance(ai.state.plan, Base.POINTS)
		# Run each construction decision without a production queue.
		# Only the building crew advances in this accelerated fixture.
		var by_kind := {}
		var occupied := {}
		for b in s.buildings:
			by_kind.get_or_add(b.kind, []).append(b)
			occupied[b.pos] = true
		Industry._build(s, ai.state, by_kind, occupied)
		for b in s.buildings:
			if b.raising:
				b.work = 1.0
			if b.kind in Line.GUNS and b.kind not in seen:
				_check(s.missing(b.kind).is_empty(), "A finished Radar Station is required")
				seen.append(b.kind)
		Game.Builders.step(g, s)
		g.refresh(s, true)
		if s.size > Base.LIMIT[size]:
			_check(false, "Over budget " + size)
			return
	var note := "%s %s %s" % [size, style, seen]
	_check(s.forts.any(func(b): return b.kind == "gate" and b.working) and s.forts.size() >= 3, "A short wall and working gate " + note)
	_check(Routes._land.keys() == sizes, "Its plans draw the land for another size: %s, not %s" % [Routes._land.keys(), sizes])
	_check(s.forts.all(func(b): return b.pos not in ai.state.started), "Fortifications stay outside the lot budget")
	if size == "large":
		_check(Line.SPECIALTY[style].all(func(kind): return s.buildings.any(func(b): return b.kind == kind and b.ready)),
				"Preserve the specialist buildings " + note)
	_check(seen.size() >= 2 and Line.OPEN[style].all(func(k): return k in seen), "Style before contact " + note)
	_check(ai.state.line.get("ready") and ai.restore(ai.snapshot()), "Save the completed line " + note)
	if size == "large" and style == "armor" and s.forts.size() >= 3:
		_passage(g, s, ai)
	_check(Commander.Strategy.SITES.all(func(k): return s.buildings.any(func(b): return b.kind == k and b.ready)),
			"Make room for strategic sites " + note)


func _passage(g: Game, s, ai: Commander) -> void:
	var plan: Dictionary = ai.state.plan
	var gate: Dictionary = s.forts.filter(func(b): return b.kind == "gate").front()
	var bad := ai.snapshot()
	bad.plan.barrier[0] = gate.pos
	_check(not ai.restore(bad), "Reject a folded line")
	var roads := Game.Routes.obstacles(g, s.id)
	var normal := Vector2.from_angle(gate.angle + PI / 2) / Terrain.GROUND
	var start: Vector2 = gate.pos - 80 * normal
	var end: Vector2 = gate.pos + 80 * normal
	_check(Routes.new(roads, 40).valid_path(start, [end]), "A tank fits through the finished gate")
	_check(not Routes.new(Game.Routes.obstacles(g, g.player.id), 28)._open(gate.pos), "The other side has to breach the gate")
	for t in s.trucks:
		_check(not plan.barrier.any(func(p): return Base._in_lane(t.rig.path, p, 30)), "Keep the ore run clear")
	var post: Dictionary = s.forts.filter(func(b): return b.kind == "wall").front()
	var count: int = s.forts.size()
	g.remove(post)
	g.refresh(s, true)
	g.tick += 900
	ai.state.danger = {"pos": gate.pos}
	_check(not Rampart.step(s, ai.state) and s.forts.size() == count - 1, "Do not send crews under fire")
	ai.state.danger = {}
	var money: int = s.credits
	s.credits = 100
	_check(not Rampart.step(s, ai.state), "Keep a cash reserve")
	s.credits = money
	_check(Rampart.step(s, ai.state) and s.forts.size() == count and s.credits == money - Game.Buildings.price("wall"),
			"Replace the single missing post once the road is quiet")
	s.commander = null
	var tank := g.spawn(s, "tank", start)
	g.refresh(s, true)
	_check(s.move([tank.id], end) == "", "Order a real crossing")
	g.update(4)
	_check(Terrain.distance(tank.pos, end) < 45, "The column passes through")


# Optional long check (-- saves). Simulate simultaneous captures beyond
# the normal construction budget, including a harbor and a complete line.
func _all_sites(size: String, style: String) -> void:
	var g := Game.new({"seed": 42, "style": style, "rival_size": size})
	var s := g.rival
	g.structure(s, "shipyard", Vector2(3410, 1820), PI)
	g.structure(s, "coastal", Vector2(3550, 2460))
	g.structure(s, "offshore", Terrain.DEPOSITS[1])
	var i := 0
	for kind in Game.Buildings.ids():
		if not s.buildings.any(func(b): return b.kind == kind):
			g.structure(s, kind, Vector2(300 + (i % 12) * 310, 270 + floori(i / 12.0) * 300))
			i += 1
	g.refresh(s, true)
	var note := size + " " + style
	for second in 60:
		g.update(1)
		var data := Save.capture(g)
		var copy := Save.restore(data, func(_game, _side): return Commander.new())
		_check(copy != null and copy.rival.commander.snapshot() == s.commander.snapshot(),
				"All sites at second %d " % (second + 1) + note)
		if not copy:
			return


func _open_field(tanks_first: bool) -> void:
	var g := Game.new({}, Game.Rules.IDLE, true)
	var center := Vector2(5700, 3850)
	var tanks = g.player if tanks_first else g.rival
	var guns = g.rival if tanks_first else g.player
	var bills := []
	for side in g.sides:
		var sign_x := -1 if side == g.player else 1
		g.structure(side, "hq", center + Vector2(1600 * sign_x, 0))
		side.orders.enabled = false
		var bill := Vector2i.ZERO
		var rows := 5 if side == tanks else 3
		for row in rows:
			for rank in 2:
				var offset := Vector2(sign_x * (340 + rank * 94), (row - rows / 2) * 105)
				var u := g.spawn(side, "tank" if side == tanks else "siege", center + offset)
				bill += Vector2i(u.price, u.alloy)
		bills.append(bill)
		g.refresh(side, true)
	_check(bills[0] == bills[1], "Spend the same credits and alloy on both forces")
	g.player.declare_war()
	for side in g.sides:
		var ids: Array = side.units.map(func(u): return u.id)
		_check(not side.guard(ids, center), "Contest the same open ground")
	g.update(45)
	_check(not tanks.units.is_empty() and guns.units.is_empty(), "Ten Tanks beat six Siege Vehicles in the open")
