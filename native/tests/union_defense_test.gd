extends "res://tests/union_test.gd"
const Base = preload("res://game/skirmish/commander/base.gd")
const Line = preload("res://game/skirmish/commander/gun_line.gd")


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	_observations()
	_hold_the_line()
	for size in ["medium", "large"]:
		for style in Commander.STYLES:
			_outpost(size, style)
	print("Union defenses: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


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
	if size == "large":
		_check(Line.SPECIALTY[style].all(func(kind): return s.buildings.any(func(b): return b.kind == kind and b.ready)),
				"Preserve the specialist buildings " + note)
	_check(seen.size() >= 2 and Line.OPEN[style].all(func(k): return k in seen), "Style before contact " + note)
	_check(ai.state.line.get("ready") and ai.restore(ai.snapshot()), "Save the completed line " + note)
	_check(Commander.Strategy.SITES.all(func(k): return s.buildings.any(func(b): return b.kind == k and b.ready)),
			"Make room for strategic sites " + note)
