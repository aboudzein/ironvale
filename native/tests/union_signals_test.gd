extends SceneTree
const Game = preload("res://game/skirmish/skirmish.gd")
const Fog = preload("res://game/skirmish/fog.gd")
const Industry = preload("res://game/skirmish/commander/industry.gd")
const Terrain = preload("res://game/terrain.gd")
const Base = preload("res://game/skirmish/commander/base.gd")
const Commander = preload("res://game/skirmish/commander/commander.gd")
var passed := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	_announcements()
	_plans()
	_projects()
	print("Union signals: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _announcements() -> void:
	for i in 20:
		var g := Game.new({"seed": i, "rival_size": "small", "style": Commander.STYLES[i % 3]})
		var s := g.rival
		var ai: Commander = s.commander
		_check(ai.next_attack().is_empty(), "No target under fog")
		var b: Dictionary = g.player.buildings[i % 5]
		Fog.remember(s, b)
		for j in 2 + i % 4:
			g.spawn(s, "siege", ai.state.plan.apron)
		g.spawn(s, "tank", ai.state.plan.apron)
		g.spawn(s, "engineer", ai.state.plan.apron)
		ai._field(g, s)
		var reading := ai.next_attack()
		g.player.declare_war()
		ai._field(g, s)
		while ai.state.messengers:
			ai._dispatch(s)
		var sent := s.units.filter(func(u): return u.order.type == "attack" and u.order.target == b.id)
		_check(sent.size() == 4 + i % 4 and reading == {"size": sent.size(), "target": b.id,
			"pos": b.pos, "in": -1}, "Announced force matches dispatched orders %d" % i)
		reading["in"] = 0
		_check(ai.next_attack() == reading, "Attack underway")
		if i == 0:
			s.scouted.erase(b.id)
			var other: Dictionary = g.player.buildings[3]
			Fog.remember(s, other)
			ai._field(g, s)
			_check(ai.next_attack() == {"size": sent.size(), "target": other.id, "pos": other.pos, "in": 0}
					and ai.state.messengers.all(func(order): return order.target == other.id), "Publish the changed orders immediately")
			s.scouted.clear()
			ai._field(g, s)
			_check(ai.next_attack().is_empty(), "Withdraw the reading with the column")


func _plans() -> void:
	for size in ["small", "medium", "large"]:
		var g := Game.new({"style": "shadow", "rival_size": size, "seed": 13})
		var ai: Commander = g.rival.commander
		var old := ai.snapshot()
		old.erase("offensive")
		old.plan = Base.begin(g.rival.buildings, Base.OPENING + Base.GROWTH.slice(0, ai.state.limit - 8),
			old.plan.apron, g.rival.deposits)
		old.started = g.rival.buildings.map(func(b): return b.pos)
		_check(ai.restore(old), "Accept a pre-Bureau plan")
		g.update(8)
		var sites: Array = ai.state.plan.sites
		var tower: Array = sites.filter(func(b): return b.kind == "veil")
		_check(sites.size() == ai.state.limit and sites.any(func(b): return b.kind == "bureau")
				and sites.any(func(b): return b.kind == "radar") and tower.size() == 1
				and Terrain.distance(tower[0].pos, sites[0].pos) <= 650, "Retrofit " + size)
		_check(g.rival.size == 8, "Keep the opening until conversion can be paid for")
	for style in ["armor", "air"]:
		var choices := []
		for seed_value in 12:
			var g := Game.new({"seed": seed_value, "style": style, "commander": false})
			var ai := Commander.new(style)
			choices.append(ai._offensive(g))
			if true in choices and false in choices:
				break
		_check(true in choices and false in choices, "Seed varies " + style)


func _projects() -> void:
	for style in Commander.STYLES:
		var g := Game.new({"style": style})
		var s := g.rival
		var home: Vector2 = g.find(s.hq).pos
		g.structure(s, "power", home)
		var lab := g.structure(s, "lab", home)
		var terminal := g.structure(s, "freight", home)
		g.refresh(s, true)
		s.alloy = 40
		s.credits = 2000
		Industry._services(s, s.commander.state)
		_check(lab.project == ("armor" if style == "armor" else "mining") and s.credits == 1000,
				"Paid first project for " + style)
		_check(terminal.trade == "sell", "Trade surplus")
		s.alloy = 30
		Industry._services(s, s.commander.state)
		_check(terminal.trade == "hold", "Keep the next three vehicles' alloy")
