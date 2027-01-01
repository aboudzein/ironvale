extends "res://tests/union_test.gd"
const Base = preload("res://game/skirmish/commander/base.gd")
const Strategy = preload("res://game/skirmish/commander/strategy.gd")


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/twin-lakes.json").data))
	_budget()
	for size in ["medium", "large"]:
		_build(size)
	print("Union strategy: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _budget() -> void:
	var g := Game.new({"style": "armor", "rival_size": "medium", "seed": 201})
	var s := g.rival
	var ai: Commander = s.commander
	var old := ai.snapshot()
	_check(ai.restore(old), "A commander without strategic orders still loads")
	s.credits = 5000
	_check(not Strategy.review(s, ai.state), "Save for the initial army first")
	var silo := g.structure(g.player, "silo", g.find(g.player.hq).pos)
	g.structure(g.player, "reactor", silo.pos)
	g.refresh(g.player, true)
	g.player.declare_war()
	s.scouted.clear()
	g.strategic.building(g.player, silo)
	_check(Strategy.review(s, ai.state) and ai.state.strategy.alarm, "The public clock warns us even under fog")
	Base.modernize(ai.state, false)
	var kinds: Array = ai.state.plan.sites.map(func(site): return site.kind) + ai.state.plan.pending
	_check("interceptor" in kinds and "lab" in kinds and "silo" not in kinds and kinds.size() == 14,
			"Only divert funds to the defence chain before the army is ready")


func _build(size: String) -> void:
	var g := Game.new({"seed": 201, "style": "shadow", "rival_size": size})
	var s := g.rival
	var ai: Commander = s.commander
	s.credits = 90000
	s.alloy = 900
	var works: Dictionary = s.buildings[4]
	works.raising = 3
	g.finish_site(works)
	g.refresh(s, true)
	g.tick = 11
	ai._observe(g, s)
	while ai.state.plan.pending:
		Base.advance(ai.state.plan, Base.POINTS)
	# Finish paid jobs immediately. Placement, conversion, prerequisites,
	# power and the cost of every structure still go through the side.
	for i in 44:
		g.tick += 60
		Industry.step(s, ai.state)
		for b in s.buildings:
			if b.raising:
				b.work = 1.0
		Game.Builders.step(g, s)
		g.refresh(s, true)
	var kinds := s.buildings.map(func(b): return b.kind)
	_check(s.size <= Base.LIMIT[size] and s.credits < 75000, size + " pays for conversion within its lot limit")
	for kind in Strategy.SITES:
		_check(kind in kinds, size + " fits " + kind)
	for b in s.buildings:
		if b.kind == "interceptor":
			_check(Terrain.distance(b.pos, g.find(s.hq).pos) <= b.stats.reach, "Cover headquarters")
		if b.kind == "reactor":
			_check(s.buildings.all(func(other): return other.id == b.id or Terrain.distance(b.pos, other.pos) > b.stats.blast_reach),
					"Keep valuable sites outside the meltdown")
	_check(ai.restore(ai.snapshot()), "Restore the modernized plan")
