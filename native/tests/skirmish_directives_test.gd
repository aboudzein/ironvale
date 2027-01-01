extends "res://tests/skirmish_signals_test.gd"
const Fog = preload("res://game/skirmish/fog.gd")
const Operations = preload("res://game/catalogs/operations.gd")


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for owner in ["player", "rival"]:
		_commands(owner)
		_manual(owner)
		_rotate(owner)
	print("Skirmish directives: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _commands(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var s = f.s
	var v = f.victim
	var second := g.structure(s, "bureau", CENTER - Vector2(490, -400))
	for b in [second, f.bureau]:
		for level in [2, 3]:
			b.raising = level
			g.finish_site(b)
	g.structure(s, "power", CENTER - Vector2(245, 400))
	g.structure(s, "power", CENTER - Vector2(245, 200))
	g.structure(s, "district", CENTER - Vector2(245, -200))
	var lab := g.structure(s, "lab", CENTER - Vector2(245, -400))
	var gate := g.structure(v, "gate", CENTER - Vector2(0, 200))
	var gun := g.structure(v, "cannon", CENTER + Vector2(245, 400))
	var tank := g.spawn(s, "tank", CENTER - Vector2(300, 0))
	g.refresh(s, true)
	g.refresh(v, true)
	Fog.remember(s, gate)
	Fog.remember(s, gun)
	var o = s.orders
	for key in ["hack/count/7", "hack/watch", "hack/guard", "hack/strike", "hack/siphon/5000",
			"project/mining", "project/armor", "toggle"]:
		check(o.change("auto/" + key) == "", "Enable " + key)
	s.credits = 500
	g.update(1)
	check(not s.hackers and not lab.project, "Honor reserve")
	s.credits = 4500
	g.update(1)
	check(s.hackers.size() == 7 and lab.project == "mining", "Fill Bureaus and start first choice")
	check(s.hackers.filter(func(h): return h.op in ["investigate", "defend"]).size() == 2
			and o.assigned.size() == 2, "Peaceful work only")
	s.declare_war()
	g.update(1)
	check(o.assigned.size() == 3 and "siphon" in o.assigned.values(), "Low bank starts siphoning")
	check(s.attack([tank.id], f.factory.id) == "", "Approach a production line")
	g.update(1)
	for op in Operations.ids():
		check(op in o.assigned.values(), "Assigned " + op)
	var raw := Save.capture(g)
	var restored := Save.restore(raw)
	check(restored != null and Save.capture(restored) == raw, "Restore who is following orders")
	var notes: Dictionary = o.report().notes
	check(notes.values().all(func(t): return t.length() <= 36) and Save.capture(g) == raw, "Read-only operation notes")
	g.update(15)
	for op in Operations.ids():
		check(s.hackers.any(func(h): return h.op == op and h.state == "connected"), "Connected " + op)
	s.credits = 6000
	s.hold([tank.id])
	g.update(1)
	check(o.assigned.size() == 2 and not gun.spell and not gate.spell and not f.mine.spell, "Leave after attack and replenishment")
	o.change("auto/toggle")
	check(not o.assigned and s.hackers.all(func(h): return not h.op), "Pause cancels automatic connections")


func _manual(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var s = f.s
	s.recruit(f.bureau.id)
	var h: Dictionary = s.hackers.front()
	s.hack(h.id, "defend")
	s.orders.change("auto/hack/guard")
	s.orders.change("auto/toggle")
	g.update(1)
	s.orders.change("auto/toggle")
	check(h.op == "defend" and not s.orders.assigned, "Manual defense stays put")


func _rotate(owner: String) -> void:
	var f := _field(owner)
	var s = f.s
	s.recruit(f.bureau.id)
	s.orders.change("auto/hack/watch")
	s.orders.change("auto/toggle")
	f.g.update(10)
	var h: Dictionary = s.hackers.front()
	check(h.state == "connected" and h.op == "investigate", "Standing watch connected")
	h.trace = 0.85
	f.g.update(2)
	check(not h.op and h.trace > 0 and not s.orders.assigned, "Leave before a trace")
	f.g.update(25)
	check(not h.op and not f.victim.scouted.has(f.bureau.id), "Wait for the entire trace to drain")
	f.g.update(25)
	check(h.op == "investigate" and h.state == "connected" and h.trace < 0.2, "Resume watch safely")
