extends SceneTree
const Game = preload("res://game/skirmish/skirmish.gd")
const Save = preload("res://game/skirmish/save.gd")
const Terrain = preload("res://game/terrain.gd")
const Trade = preload("res://game/skirmish/jobs/trade.gd")
const Weapon = preload("res://game/skirmish/jobs/weapon.gd")
const AT := Vector2(8000, 3700)
var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	_specialties()
	for owner in ["player", "rival"]:
		_connections(owner)
		_defense(owner)
		_operator(owner)
		_training(owner)
		_losses(owner)
		_repeat(owner)
	print("Skirmish signals: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _specialties() -> void:
	var g := Game.new({"commander": false})
	var s := g.player
	s.credits = 10000
	g.structure(s, "power", AT - Vector2(250, 0))
	var lab := g.structure(s, "lab", AT)
	var dock := g.structure(s, "freight", AT + Vector2(0, 250))
	dock.raising = 2
	g.finish_site(dock)
	g.refresh(s, true)
	var o := s.orders
	for key in ["hack/count/15", "hack/watch", "hack/guard", "hack/strike", "hack/siphon/450",
			"stock/low/20", "stock/high/80", "project/ghost", "project/grid"]:
		check(o.change("auto/" + key) == "", "Standing order " + key)
	var report := o.report()
	check(report.notes.size() == 12 and report.notes.has_all(["scan", "dome"]) and report.notes.values().all(func(text): return text.length() <= 36), "Short ledger notes")
	check(o.change("auto/stock/high/29") != "" and o.stock == [20, 80], "Keep a load between the two thresholds")
	check(o.change("auto/hack/siphon/6000") == "" and o.siphon == 5000, "Siphon ceiling")
	check(o.change("auto/project/grid") == "" and o.projects == ["ghost"], "Remove a queued project")
	check(report.hackers == 12 and report.watch and report.guard and report.strike and report.siphon == 450
			and report.stock == [20, 80] and report.projects == ["ghost", "grid"], "Signal directives")
	check(o.change("auto/project/unknown") != "" and o.change("auto/stock/other/10") != "", "Invalid directives")
	check(s.researchable(lab.id, "mining") == "" and s.researchable(lab.id, "ghost") == s.research(lab.id, "ghost"), "Preview uses the same checks")
	check(s.research(dock.id, "armor") != "" and s.research(lab.id, "ghost") != "", "Wrong Lab or level")
	check(s.research(lab.id, "armor") == "" and s.credits == 9000 and s.research(lab.id, "mining") != "", "Pay for a single project")
	check(s.trade(lab.id, "sell") != "" and s.trade(dock.id, "swap") != "" and s.trade(dock.id, "auto") == "", "Trade modes")
	s.trade(dock.id, "hold")
	g.update(5)
	check(dock.freight.size() == 2 and dock.freight.all(func(id):
		var t := g.find(id)
		return t.kind == "freight" and t.state == "idle" and t.progress == 0 and t.cargo == 0 and t in s.trucks),
		"Two empty freight trucks")
	var raw := Save.capture(g)
	var copy := Save.restore(raw)
	check(raw.version == Save.VERSION and copy != null and Save.capture(copy) == raw, "Save the project, trucks and orders")
	var t := g.find(dock.freight[0])
	var metal := s.alloy
	var bank := s.credits
	var sale := Trade.load_goods(g, t, "sell")
	check(s.alloy == metal - 10 and s.credits == bank, "Debit alloy at dispatch")
	Trade.deliver(g, t, sale)
	check(s.flows.sold == 120 and s.credits == bank + 120, "Pay at the market")
	var purchase := Trade.load_goods(g, t, "buy")
	check(s.flows.bought == 160 and s.credits == bank - 40 and s.alloy == metal - 10, "Pay before collection")
	Trade.deliver(g, t, purchase)
	check(s.alloy == metal and g.events.back().type == "trade" and g.events.back().id == dock.id
			and g.events.back().way == "buy" and g.events.back().amount == 160 and g.events.back().alloy == 10, "Delivery receipt")
	Weapon.hit(g, t, t.hp, g.rival.hq)
	Weapon.resolve(g)
	check(s.lost == {"freight_truck": 1} and dock.freight.size() == 1 and g.events.any(func(e): return e.type == "truck_lost" and e.kind == "freight_truck"), "Lost freight")
	var before := s.credits
	check(s.abandon(lab.id) == "" and s.credits == before + 850 and not lab.project, "Refund only unfinished research")
	if copy:
		var saved := copy.find(lab.id)
		var paused: float = saved.research
		copy.player.switch(lab.id)
		copy.update(1)
		check(saved.research == paused, "Research waits for power")
		copy.player.switch(lab.id)
		copy.update(29)
		check(copy.player.researched == ["armor"] and copy.find(lab.id).finished == ["armor"]
				and copy.player.research(lab.id, "mining") != "", "One choice per Lab level")
		check(copy.events.any(func(e): return e.type == "project" and e.id == lab.id and e.project == "armor"), "Completion event")
	for patch in [{"stock": [20, 5]}, {"projects": ["armor", "armor"]}, {"hackers": 13}]:
		var bad := raw.duplicate(true)
		bad.player.orders.merge(patch, true)
		check(Save.restore(bad) == null, "Reject bad directives")


const CENTER := Vector2(8600, 1400)


# Scout the targets once, then leave both teams outside each other's vision.
func _field(owner: String) -> Dictionary:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var victim := g.enemy(owner)
	s.credits = 10000
	victim.credits = 10000
	g.structure(s, "power", CENTER - Vector2(490, 400))
	g.structure(victim, "power", CENTER + Vector2(490, -400))
	var bureau := g.structure(s, "bureau", CENTER - Vector2(490, 0))
	var plant := g.structure(victim, "power", CENTER + Vector2(245, 0))
	var factory := g.structure(victim, "factory", CENTER + Vector2(245, 200))
	var mine := g.structure(victim, "refinery", CENTER + Vector2(245, -200))
	var scout := g.spawn(s, "scout", CENTER)
	g.refresh(s, true)
	g.refresh(victim, true)
	g._observe()
	g.remove(scout)
	g.refresh(s, true)
	g._observe()
	check(s.scouted.has(mine.id) and not s.sees(mine.pos) and not victim.sees(bureau.pos), "Targets remembered under fog")
	return {"g": g, "s": s, "victim": victim, "bureau": bureau, "plant": plant, "factory": factory, "mine": mine}


func _connections(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var s = f.s
	var victim = f.victim
	var cash: int = s.credits
	check(s.recruit(f.bureau.id) == "" and s.recruit(f.bureau.id) == "" and s.recruit(f.bureau.id) != "", "Two seats")
	check(s.credits == cash - 600 and s.crew_used == 2, "Hire costs crew and credits")
	var a: Dictionary = s.hackers[0]
	var b: Dictionary = s.hackers[1]
	check(victim.hack(a.id, "defend", 0) != "" and s.hackable(a.id, "lock", 0) != "", "Ownership and ceasefire")
	check(s.hackable(a.id, "investigate", 0) == "" and s.hack(a.id, "investigate", 0) != "", "Aim before picking a target")
	check(s.hack(a.id, "investigate", f.plant.id) == "" and s.due(a.id) == 8, "Investigate in peace")
	check(s.hack(b.id, "investigate", f.plant.id) != "", "No stacking")
	s.declare_war()
	check(s.hackable(b.id, "blackout") == "" and s.hackable(b.id, "lock", f.plant.id) != "", "Preview operation and target")
	check(s.unhack(a.id) == "", "Leave the first assignment")
	g.update(1)
	check(s.hack(a.id, "blackout", f.plant.id) == "", "Change assignment")
	check(s.hack(b.id, "lock", f.factory.id) == "", "Lock a production line")
	f.bureau.raising = 2
	g.finish_site(f.bureau)
	g.refresh(s)
	check(s.recruit(f.bureau.id) == "", "New seat")
	var c: Dictionary = s.hackers.back()
	check(s.hack(c.id, "siphon", f.mine.id) == "", "Siphon from a refinery")
	var supply: int = victim.supply
	g.update(6)
	var breach: Dictionary = f.plant.breaches[0]
	check(breach.op == "" and breach.hacker == a.id and is_equal_approx(breach.work, 0.5)
			and breach.left == s.due(a.id) and breach.left == 6, "Report progress without revealing the operation")
	check(g.events.any(func(e): return e.type == "alert" and e.kind == "breach" and e.side == victim.id and e.id == f.plant.id), "Breach alert")
	check(victim.train(f.factory.id, "scout") == "", "Queue before lock")
	g.update(6)
	check(f.plant.spell == {"blackout": a.id} and not f.plant.working and victim.supply == supply - 60, "Plant goes dark")
	check(f.factory.spell == {"lock": b.id} and victim.train(f.factory.id, "scout") != "", "Doors locked")
	var progress: Array = f.factory.progress.duplicate()
	g.update(8)
	check(f.factory.progress == progress and f.factory.queue == ["scout"], "Lock freezes a paid unit")
	check(s.flows.siphoned == 60 and victim.flows.stolen == 60 and g.events.any(func(e): return e.type == "siphon" \
			and e.side == s.id and e.amount == 60 and e.target == f.mine.id), "Credit transfer")
	g.update(11.5)
	check(s.due(a.id) == 1 and a.trace > 0.97, "Trace nearly full")
	var raw := Save.capture(g)
	check(not raw[owner].scouted[f.plant.id].has("stats") and not raw[owner].scouted[f.plant.id].has("jobs")
			and not raw.structures[0].has("spell"), "Omit installed rules and transient intrusions")
	var copy := Save.restore(bytes_to_var(var_to_bytes(raw)))
	check(copy != null and Save.capture(copy) == raw and copy.find(f.plant.id).breaches == f.plant.breaches, "Restore three connections")
	if copy:
		g.events.clear()
		var same := true
		for i in 600:
			g.update(Game.TICK)
			copy.update(Game.TICK)
			if g.events != copy.events:
				same = false
				break
			g.events.clear()
			copy.events.clear()
		check(same and Save.capture(copy) == Save.capture(g), "Exactly the same next 600 ticks")
		check(a.state == "cut" and victim.supply == supply and victim.scouted.has(f.bureau.id), "Cut off, plant restored, Bureau exposed")
	var malformed := raw.duplicate(true)
	malformed[owner].hackers[0] = null
	check(Save.restore(malformed) == null, "Reject an unreadable seat before counting crew")
	for patch in [{"id": s.hq}, {"trace": 2.0}, {"unit": s.vanguard}, {"seat": f.plant.id}, {"op": "unknown"}, {"held": -1}]:
		var bad := raw.duplicate(true)
		bad[owner].hackers[0].merge(patch, true)
		check(Save.restore(bad) == null, "Refuse corrupt hacker " + str(patch))


func _defense(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var s = f.s
	var v = f.victim
	var defense := g.structure(v, "bureau", CENTER + Vector2(490, 400))
	g.refresh(v, true)
	check(v.recruit(defense.id) == "" and s.recruit(f.bureau.id) == "", "Hire on both sides")
	var guard: Dictionary = v.hackers[0]
	var h: Dictionary = s.hackers[0]
	s.declare_war()
	check(v.hack(guard.id, "defend") == "" and v.due(guard.id) == -1, "Immediate defense")
	check(s.hack(h.id, "blackout", f.plant.id) == "" and s.due(h.id) == 24, "Double break-in")
	g.update(24)
	check(h.state == "connected" and s.due(h.id) == 10, "Twice the trace speed")
	g.update(9)
	check(s.unhack(h.id) == "" and h.trace > 0.89 and not v.scouted.has(f.bureau.id), "Leave before detection")
	g.update(4.5)
	check(is_equal_approx(h.trace, 0.8), "Trace drains while idle")
	check(s.hack(h.id, "blackout", f.plant.id) == "" and v.unhack(guard.id) == "" and s.due(h.id) == 12, "Drop defense immediately")
	g.update(16)
	check(h.rest == 3600 and s.hackable(h.id, "defend") != "" and not f.plant.spell, "Full trace removes the effect")
	check(g.events.filter(func(e): return e.type == "alert" and e.kind == "traced").size() == 2, "Both sides alerted")
	check(Save.restore(Save.capture(g)) != null, "Save on the trace tick")
	g.update(60)
	check(h.state == "idle" and h.trace == 0 and s.hackable(h.id, "defend") == "", "Ready after one minute")


func _operator(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var s = f.s
	var v = f.victim
	var u := g.spawn(s, "operator", CENTER - Vector2(490, 200))
	g.refresh(s, true)
	var h: Dictionary = s.hackers[0]
	check(h.unit == u.id and not h.seat and s.crew_used == 1 and s.dismiss(h.id) != "", "Operator supplies a hacker")
	check(s.hackable(h.id, "investigate", f.plant.id) != "", "Operator out of reach")
	check(s.move([u.id], CENTER - Vector2(380, 0)) == "", "Walk into reach")
	g.update(5)
	check(s.hack(h.id, "investigate", f.plant.id) == "", "Stationary operator")
	check(s.move([u.id], CENTER - Vector2(350, 0)) == "" and not h.op and not f.plant.breaches, "Movement disconnects immediately")
	g.update(2)
	s.declare_war()
	check(s.hack(h.id, "blackout", f.plant.id) == "", "Operator starts attack")
	g.update(32)
	check(not v.sees(u.pos) and v.contacts().any(func(c): return c.id == u.id), "Tracing exposes a hidden operator")
	check(Save.restore(Save.capture(g)) != null, "Save traced contact")
	g.update(10)
	check(not v.contacts().any(func(c): return c.id == u.id), "Contact fades after ten seconds")
	Weapon.hit(g, u, u.hp, v.hq)
	Weapon.resolve(g)
	check(not s.hackers and not s.crew_used, "Losing operator removes hacker")


func _training(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var s = f.s
	var bunker := g.structure(s, "bunker", CENTER - Vector2(245, 200))
	g.refresh(s, true)
	check(s.train(f.bureau.id, "operator") == "", "Train an operator")
	g.update(14)
	check(s.hackers.size() == 1 and s.crew_used == 1, "Operator has one crew after rollout")
	if not s.hackers:
		return
	var h: Dictionary = s.hackers.front()
	check(s.hack(h.id, "defend") == "" and s.enter([h.unit], bunker.id) == "" and not h.op, "Leave to garrison")
	g.update(10)
	check(g.find(h.unit).inside == bunker.id and s.hackable(h.id, "defend") != "", "Cannot defend from a Bunker")
	check(s.leave(bunker.id) == "" and s.hackable(h.id, "defend") == "", "Connect after leaving a Bunker")


func _losses(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var s = f.s
	var v = f.victim
	s.recruit(f.bureau.id)
	var h: Dictionary = s.hackers[0]
	s.declare_war()
	s.hack(h.id, "blackout", f.plant.id)
	v.switch(f.plant.id)
	check(not h.op and not f.plant.breaches, "Switch off during break-in")
	v.switch(f.plant.id)
	s.hack(h.id, "blackout", f.plant.id)
	g.update(12)
	s.switch(f.bureau.id)
	check(not h.op and f.plant.working and s.crew_used == 1, "Bureau power cut frees the plant")
	s.switch(f.bureau.id)
	v.sell(f.plant.id)
	check(s.hack(h.id, "blackout", f.plant.id) == "", "Removed building gives nothing away")
	g.update(12)
	check(not h.op and g.events.any(func(e): return e.type == "hack" and e.why == "Nothing answers there"), "Wait out a stale sighting")
	s.hack(h.id, "blackout", f.plant.id)
	var scout := g.spawn(s, "scout", CENTER)
	g.refresh(s, true)
	g._observe()
	check(not h.op and not s.scouted.has(f.plant.id) and Save.restore(Save.capture(g)) != null, "Scout confirms vanished target")
	g.remove(scout)
	g.refresh(s, true)
	var bank: int = s.credits
	check(s.dismiss(h.id) == "" and not s.crew_used and s.credits == bank, "Dismiss without refund")
	s.recruit(f.bureau.id)
	s.recruit(f.bureau.id)
	s.hack(s.hackers[0].id, "siphon", f.mine.id)
	s.hack(s.hackers[1].id, "lock", f.factory.id)
	Weapon.hit(g, f.bureau, f.bureau.hp, v.hq)
	Weapon.resolve(g)
	check(not s.hackers and not s.crew_used and not f.mine.breaches and not f.factory.breaches, "Lose every seat and free crew")


func _repeat(owner: String) -> void:
	var f := _field(owner)
	var s = f.s
	var g: Game = f.g
	s.recruit(f.bureau.id)
	s.recruit(f.bureau.id)
	var h: Dictionary = s.hackers.front()
	g.events.clear()
	for i in 50:
		s.hack(h.id, "investigate", f.plant.id)
		s.unhack(h.id)
	check(g.events.filter(func(e): return e.type == "alert" and e.kind == "breach").size() == 1, "One warning per attempt")
	var copy := Save.restore(Save.capture(g))
	check(copy != null and copy.side(owner).hack(h.id, "investigate", f.plant.id) != "", "Save the retry pause")
	g.update(1)
	s.declare_war()
	g.events.clear()
	check(s.hack(h.id, "investigate", f.plant.id) == "" and s.hack(s.hackers.back().id, "blackout", f.plant.id) == "",
			"After the pause, two operations may share the target")
	check(g.events.filter(func(e): return e.type == "alert" and e.kind == "breach").size() == 1, "One warning per affected building")
