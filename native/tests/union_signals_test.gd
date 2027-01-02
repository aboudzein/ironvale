extends SceneTree
const Game = preload("res://game/skirmish/skirmish.gd")
const Fog = preload("res://game/skirmish/fog.gd")
const Industry = preload("res://game/skirmish/commander/industry.gd")
const Terrain = preload("res://game/terrain.gd")
const Base = preload("res://game/skirmish/commander/base.gd")
const Signals = preload("res://game/skirmish/commander/signals.gd")
const Commander = preload("res://game/skirmish/commander/commander.gd")
const Mend = preload("res://game/skirmish/jobs/mend.gd")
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
	_rollout()
	_replan()
	_plans()
	_projects()
	_breach()
	_support()
	_freight()
	_twin_lakes()
	_forward_bureau()
	_covered()
	_one_building()
	_wounded()
	_coast()
	_strait()
	print("Union signals: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _announcements() -> void:
	for i in 20:
		var g := Game.new({"seed": i, "rival_size": "small", "style": Commander.STYLES[i % 3]})
		var s := g.rival
		var ai: Commander = s.commander
		_check(ai.next_attack().is_empty(), "No target under fog")
		# Establish a real connection while the script holds the Union
		# still. All subsequent observations come through the side API.
		s.commander = null
		g.spawn(g.player, "operator", ai.state.plan.apron)
		Fog.remember(g.player, g.find(s.hq))
		var spy: int = g.player.hackers[0].id
		_check(g.player.hack(spy, "investigate", s.hq) == "", "Investigate the commander")
		g.update(8)
		s.commander = ai
		var b: Dictionary = g.player.buildings[i % 5]
		# Isolate the announced target even if the mine guard sees another gun.
		s.scouted.clear()
		Fog.remember(s, b)
		for j in 2 + i % 4:
			g.spawn(s, "siege", ai.state.plan.apron)
		g.spawn(s, "tank", ai.state.plan.apron)
		g.spawn(s, "engineer", ai.state.plan.apron)
		g.spawn(s, "operator", ai.state.plan.apron)
		ai._field(g, s)
		_check(g.player.reading(spy).attack.is_empty(), "Gather without promising an attack in the truce")
		g.player.declare_war()
		ai._field(g, s)
		var reading: Dictionary = g.player.reading(spy).attack
		var start := g.tick
		for second in 20:
			var report := reading.duplicate()
			report["in"] = 20 - second
			_check(g.player.reading(spy).attack == report and not ai.state.wave, "Count down to attack %d" % i)
			g.tick += 60
			g.time += 1
			ai._field(g, s)
		_check(ai.state.launched == start + 1200, "Meet the advertised time")
		while ai.state.messengers:
			ai._dispatch(s)
		var sent := s.units.filter(func(u): return u.order.type == "attack" and u.order.target == b.id)
		_check(sent.size() == 4 + i % 4 and reading == {"by": "ground", "size": sent.size(), "target": b.id,
			"pos": b.pos, "in": 20}, "Announced force matches dispatched orders %d" % i)
		reading["in"] = 0
		_check(g.player.reading(spy).attack == reading, "Attack underway")
		if i == 0:
			s.scouted.erase(b.id)
			var other: Dictionary = g.player.buildings[3]
			Fog.remember(s, other)
			ai._field(g, s)
			_check(g.player.reading(spy).attack == {"by": "ground", "size": sent.size(), "target": other.id, "pos": other.pos, "in": 0}
					and ai.state.messengers.all(func(order): return order.target == other.id), "Publish the changed orders immediately")
			s.scouted.clear()
			ai._field(g, s)
			_check(g.player.reading(spy).attack.is_empty(), "Withdraw the reading with the column")


# Reproduce the production boundary in the normal tick loop. The final
# vehicle rolls out between the reading and launch. A new escort does too.
func _rollout() -> void:
	for size in ["medium", "large"]:
		var g := Game.new({"rival_size": size, "style": "armor", "seed": 101})
		var s := g.rival
		var ai: Commander = s.commander
		var factory: Dictionary = s.buildings[4]
		factory.level = 3
		s.credits = 750
		_check(s.train(factory.id, "siege") == "", "Pay for the last siege vehicle")
		factory.progress[0] = 1.0
		_check(Industry.arriving(s, 20) == 0, "A completed vehicle stuck at the door cannot join the column")
		factory.progress[0] = 0.0
		var strength: int = ai.state.need
		for i in strength - 1:
			g.spawn(s, "siege", ai.state.plan.apron)
		Fog.remember(s, g.find(g.player.hq))
		Fog.remember(s, g.player.buildings[4])
		g.player.declare_war()
		g.update(5)
		_check(ai.next_attack().is_empty(), "No orders until the last vehicle is due")
		g.update(1)
		var plan := ai.next_attack()
		_check(plan.get("in") == 20 and plan.get("target") == g.player.hq and plan.get("size") == strength,
				"Score headquarters for the whole column while the factory is running")
		g.update(10)
		var copy := Commander.new()
		var data := ai.snapshot()
		_check(copy.restore(data) and copy.next_attack().get("in") == 10, "Resume a half-finished countdown")
		var bad := data.duplicate(true)
		bad.countdown = -1
		_check(not copy.restore(bad), "Reject invalid departure time")
		data.erase("countdown")
		var old := Commander.new()
		_check(old.restore(data) and old.next_attack().is_empty(), "Do not publish a guess from an older save")
		s.commander = copy
		var extra := g.spawn(s, "tank", ai.state.plan.apron)
		g.update(10)
		_check(not factory.queue and copy.state.wave.size() == plan.get("size")
				and copy.state.target == plan.get("target") and extra.id not in copy.state.wave,
				"Match the twenty-second reading after rollout and reload on " + size)


func _replan() -> void:
	var g := Game.new({"rival_size": "small"})
	var s := g.rival
	var ai: Commander = s.commander
	var hq := g.find(g.player.hq)
	Fog.remember(s, hq)
	for i in 2:
		g.spawn(s, "siege", ai.state.plan.apron)
	var tank := g.spawn(s, "tank", ai.state.plan.apron)
	g.player.declare_war()
	ai._field(g, s)
	var first := ai.next_attack()
	g.remove(tank)
	g.tick += 60
	ai._field(g, s)
	var revised := ai.next_attack()
	_check(first.get("size") == 4 and revised.get("size") == 3 and revised.get("in") == 20,
			"Replace the reading as soon as an escort is lost")
	for i in 19:
		g.tick += 60
		ai._field(g, s)
	_check(not ai.state.wave and ai.next_attack().get("in") == 1, "Cancel the original departure")
	g.tick += 60
	ai._field(g, s)
	_check(ai.state.wave.size() == 3 and ai.state.target == hq.id, "Leave twenty seconds after the revision")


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
	# Shadow's opening already paid for a Bureau and the first seat.
	var g := Game.new({"style": "shadow"})
	var s := g.rival
	var b := _bureau(g, s)
	var lab := g.structure(s, "lab", b.pos)
	g.refresh(s, true)
	s.credits = 1300
	s.recruit(b.id)
	Industry._services(s, s.commander.state)
	_check(lab.project == "mining" and s.credits == 0, "Release the Shadow hiring reserve once the seat is filled")


func _bureau(g, s) -> Dictionary:
	var home: Vector2 = g.find(s.hq).pos
	g.structure(s, "power", home)
	var b: Dictionary = g.structure(s, "bureau", home + Vector2.RIGHT * 330)
	g.refresh(s, true)
	return b


func _breach() -> void:
	var g := Game.new({"style": "armor", "seed": 13})
	var s := g.rival
	var ai: Commander = s.commander
	# Isolate the alert and the trace from normal scouting.
	s.commander = null
	var source := _bureau(g, g.player)
	var victim: Dictionary = s.buildings[2]
	Fog.remember(g.player, victim)
	g.player.recruit(source.id)
	var spy: Dictionary = g.player.hackers[0]
	_check(g.player.hack(spy.id, "investigate", victim.id) == "", "Breach the refinery")
	g.update(1)
	Signals.guard(s, ai.state)
	_check(not victim.on and not spy.op and ai.state.breached, "Interrupt a probe without knowing its operation")
	var copy := Commander.new()
	_check(copy.restore(ai.snapshot()), "Remember when to restore power")
	g.update(3)
	Signals.guard(s, copy.state)
	_check(victim.working, "Restart the disconnected site")
	_bureau(g, s)
	var money := s.credits
	Signals.guard(s, copy.state)
	_check(s.hackers.size() == 1 and s.hackers[0].op == "defend" and s.credits == money - 300,
			"Hire a defender after the first breach")
	Fog.remember(g.player, g.find(s.hq))
	_check(g.player.hack(spy.id, "investigate", s.hq) == "" and g.player.due(spy.id) == 16, "Double the next break-in")
	var tower := g.structure(s, "veil", g.find(s.hq).pos + Vector2.RIGHT * 280)
	g.refresh(s, true)
	_check(tower.working and g.player.due(spy.id) == 32, "Veil the HQ in addition to the defender")
	g.update(78)
	_check(spy.rest and s.scouted.has(source.id), "Locate the attacker by tracing the connection")
	s.declare_war()
	for i in copy.state.need:
		g.spawn(s, "siege", copy.state.plan.apron)
	for second in 21:
		if second:
			g.tick += 60
			g.time += 1
		copy._field(g, s)
	_check(copy.next_attack().get("target") == source.id and copy.state.wave, "Dispatch against the traced Bureau")


func _support() -> void:
	for style in Commander.STYLES:
		var g := Game.new({"style": style, "seed": 13})
		var s := g.rival
		var state: Dictionary = s.commander.state
		state.offensive = true
		var b := _bureau(g, s)
		s.scouted.clear()
		s.credits = 600
		Signals.step(s, state)
		_check(not s.hackers, "A hidden base offers no target")
		var hq := g.find(g.player.hq)
		Fog.remember(s, hq)
		state.target = hq.id
		Signals.step(s, state)
		_check(s.hackers.size() == 1 and s.hackers[0].op == "investigate" and s.credits == 300,
				"Pay to investigate before marching")
		var h: Dictionary = s.hackers[0]
		s.commander = null
		g.update(21)
		Signals.step(s, state)
		_check(state.has("report"), "Complete a reading in the ceasefire")
		s.unhack(h.id)
		g.player.declare_war()
		for site in g.player.buildings:
			Fog.remember(s, site)
		s.credits = 200
		Signals.step(s, state)
		_check(h.op == "siphon", "Steal to replenish an empty treasury")
		g.update(21)
		_check(s.flows.siphoned == 60, "The siphon actually pays")
		s.unhack(h.id)
		g.update(18)
		var works := g.structure(g.player, "factory", hq.pos + Vector2.RIGHT * 280)
		g.refresh(g.player, true)
		Fog.remember(s, works)
		state.wave = [s.vanguard]
		s.credits = 0
		Signals.step(s, state)
		var expected: String = {"armor":"blackout", "air":"lock", "shadow":"takeover"}[style]
		_check(h.op == expected, style + " supports its column with " + expected + " got " + h.op)
		if style == "shadow":
			var gun: Dictionary = s.scouted[h.target]
			g.update(15)
			_check(s.weapon_owner(gun) == s.id and gun not in s.hostile_guns()
					and g.find(gun.id) in g.player.hostile_guns(), "Turn the gun and account for its new owner")
		s.unhack(h.id)
		if style == "shadow":
			var gate := g.structure(g.player, "gate", hq.pos + Vector2.RIGHT * 460)
			g.refresh(g.player, true)
			s.scouted.clear()
			Fog.remember(s, hq)
			Fog.remember(s, gate)
			Signals.step(s, state)
			_check(h.op == "open" and h.target == gate.id, "Open the gate by the attack")
			g.update(10.25)
			_check(gate.spell.has("open") and gate.open == 1.0, "Keep the gate open for the column")
			s.unhack(h.id)
			for site in g.player.buildings:
				Fog.remember(s, site)
		g.update(1) # Allow a cancelled break-in to clear.
		state.counter = "cannon"
		Signals.step(s, state)
		_check(h.op == "blackout", "Cut power after being repelled by guns")
		g.update(12)
		_check(g.player.buildings[3].spell.has("blackout"), "The outage reaches the plant")
		g.remove(b)
		_check(not s.hackers and not g.player.buildings[3].spell, "Destroying the Bureau ends the attack")


func _freight() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	var g := Game.new({"commander": false, "seed": 42})
	var s := g.rival
	var terminal := g.structure(s, "freight", Vector2(4900, 840))
	var scout := g.spawn(s, "scout", Vector2(4700, 980))
	g.refresh(s, true)
	s.alloy = 60
	Industry._services(s, {"danger": {}})
	g.update(2)
	_check(terminal.wait == "Scout the map's edge" and Industry.explore_trade_route(s, scout), "Send a scout when trucks lack a known market")
	g.update(50)
	_check(s.flows.sold >= 120, "Freight reached the edge and paid for the alloy")


func _forward_bureau() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	var g := Game.new({"seed": 42, "style": "shadow", "rival_size": "large"})
	var s := g.rival
	var target := g.find(g.player.hq)
	var b := _bureau(g, s)
	b.spent = 1200
	g.structure(s, "radar", b.pos + Vector2.UP * 300)
	g.refresh(s, true)
	var ai: Commander = s.commander
	ai.prepare(g, s)
	ai.state.goal = target.id
	s.lost.operator = 2
	s.credits = 1300
	var count := s.size
	_check(not Signals._relocate(s, ai.state, b, target.pos) and g.find(b.id) == b,
			"Keep the Bureau while both approaches are unexplored")
	Fog.remember(s, target)
	s.lost.operator = 4
	s.credits = 800
	Signals._staff(s, ai.state, target)
	_check(not b.queue and s.credits == 800 and Signals.saving_for_move(s, ai.state, b),
			"Save for the Bureau after repeated operator losses")
	s.credits = 1300
	var back: Vector2 = ((b.pos - target.pos) * Terrain.GROUND).normalized()
	for turn in [0.0, 0.4, -0.4, 0.8, -0.8]:
		s.intel.scout(target.pos + back.rotated(turn) * 2320 / Terrain.GROUND)
	var site: Dictionary = ai.state.plan.sites.filter(func(x): return x.kind == "bureau")[0]
	var spot := Signals.forward_site(s, ai.state, site, target.pos)
	g.spawn(g.player, "tank", spot)
	_check(s.relocate(b.id, spot) == "Cannot build here" and g.find(b.id) == b and s.credits == 1300,
			"A construction crew at the lot limit checks the new site before committing a sale")
	_check(not s.sees(spot) and not Signals._relocate(s, ai.state, b, target.pos) and g.find(b.id) == b and s.credits == 1300,
			"An unseen tank cannot cost us our working Bureau")
	_check(Signals.forward_site(s, ai.state, site, target.pos) != spot, "Try another site after a failed move under fog")
	Signals._staff(s, ai.state, target)
	var replacement: Dictionary = s.buildings.back()
	_check(not g.find(b.id) and replacement.kind == "bureau" and not replacement.ready and s.size == count,
			"Replace the distant Bureau in the same slot after losing operators")
	_check(s.credits == 1000 and Terrain.distance(replacement.pos, target.pos) <= b.stats.reach,
			"Pay the difference between sale and new construction within reach of headquarters")
	var copy := Commander.new()
	_check(copy.restore(ai.snapshot()) and replacement.pos in copy.state.started and b.pos not in copy.state.started,
			"Keep the forward building site across a save")
	var saved := copy.snapshot()
	var moved: Dictionary = saved.plan.sites.filter(func(x): return x.kind == "bureau")[0]
	_check(moved.get("forward", false) and Signals.avoid(saved, spot), "Keep a forward assignment until the first reading")
	saved.report = g.tick
	_check(not Signals.avoid(saved, spot), "After a reading use the ordinary rules for rebuilding a Bureau")
	moved.forward = "yes"
	_check(not Commander.new().restore(saved), "Reject a damaged forward assignment")
	g.finish_site(replacement)
	g.refresh(s, true)
	s.credits = 600
	_check(s.recruit(replacement.id) == "" and s.hack(s.hackers[0].id, "defend") == "",
			"Seat a defender first after a breach")
	Signals._staff(s, copy.state, target)
	_check(s.hackers.size() == 2 and s.credits == 0, "Fund the missing reading after two operator losses")


func _twin_lakes() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/twin-lakes.json").data))
	for pos in Terrain.current.starts + [Terrain.START[0]]:
		var g := Game.new({}, Game.Rules.IDLE, true)
		var s := g.rival
		var terminal := g.structure(s, "freight", pos)
		g.structure(s, "power", pos + Vector2.RIGHT * 205)
		var scout := g.spawn(s, "scout", pos + Vector2.LEFT * 165)
		g.refresh(s, true)
		s.alloy = 60
		Industry._services(s, {"danger": {}})
		g.update(1)
		_check(terminal.why == "Scout a way to the edge of the map" and Industry.explore_trade_route(s, scout),
				"The Union scouts a reachable approach from " + str(pos))
		g.update(65)
		_check(s.flows.sold >= 120 and not Industry.explore_trade_route(s, scout),
				"Sell the first Twin Lakes shipment from " + str(pos))


# An operator outside a base where guns cover every way to the headquarters.
func _covered() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for style in ["shadow", "armor"]:
		var g := Game.new({"seed": 42, "style": style, "commander": false})
		var s := g.rival
		var hq := g.find(g.player.hq)
		var state := {"style": style, "offensive": true, "goal": hq.id, "target": hq.id, "wave": [], "sortie": 0,
			"plan": {"sites": [{"kind": "hq", "pos": g.find(s.hq).pos}]}}
		g.player.credits = 9000
		for i in 12:
			g.structure(g.player, "cannon", hq.pos + Vector2.from_angle(i * TAU / 12) * 600 / Terrain.GROUND)
		var away: Vector2 = ((g.find(s.hq).pos - hq.pos) * Terrain.GROUND).normalized()
		var houses := []
		for turn in [-0.2, 0.2]:
			houses.append(g.structure(g.player, "district", hq.pos + away.rotated(turn) * 1550 / Terrain.GROUND))
		g.structure(g.player, "power", hq.pos + Vector2.DOWN * 250)
		g.structure(g.player, "reactor", hq.pos + Vector2.UP * 260)
		g.refresh(g.player, true)
		for b in g.player.buildings:
			Fog.remember(s, b)
		var u := g.spawn(s, "operator", hq.pos + away * 1400 / Terrain.GROUND)
		g.refresh(s, true)
		var h: Dictionary = s.hackers[0]
		var doors := []
		for second in 60:
			Signals.step(s, state)
			if h.op and h.target not in doors:
				doors.append(h.target)
				if doors.size() == 1:
					g.player.switch(h.target)
			g.update(1)
			if state.has("report"):
				break
		if style == "armor":
			_check(not doors and not state.has("settled"), "Other styles wait for a safe way to the headquarters")
			continue
		_check(doors.size() == 2 and doors.all(func(id): return houses.any(func(b): return b.id == id)),
				"Try the next building after the first one went dark " + str(doors))
		_check(state.has("report") and g.find(u.id) and state.settled == u.id, "Read a building on the edge of a covered base")
		_check(Signals.valid(state) and not Signals.valid({"settled": "x"}) and not Signals.valid({"tried": 0.5}),
				"Keep the choice of building in a save")


# Only one outlying building is within reach. Its owner switches it
# off for three seconds, then needs fifteen seconds to react again.
func _one_building() -> void:
	var g := Game.new({"style": "shadow", "commander": false})
	var s := g.rival
	var hq := g.find(g.player.hq)
	var pos: Vector2 = hq.pos.lerp(g.find(s.hq).pos, 0.5)
	var wall := g.structure(g.player, "wall", pos + Vector2.UP * 200)
	var house := g.structure(g.player, "district", pos)
	var u := g.spawn(s, "operator", pos + Vector2.RIGHT * 200)
	g.spawn(s, "operator", pos + Vector2.RIGHT * 300)
	g.refresh(g.player, true)
	g.refresh(s, true)
	s.scouted.clear()
	Fog.remember(s, hq)
	Fog.remember(s, wall)
	Fog.remember(s, house)
	var state := {"style": "shadow", "offensive": true, "goal": hq.id, "target": hq.id, "wave": [], "settled": u.id, "next_move": 3600}
	var h: Dictionary = s.hackers[0]
	Signals.step(s, state)
	_check(h.target == house.id and state.get("retry_hack") == g.tick + 300, "One fast retry with only one building in reach")
	g.player.switch(house.id)
	g.update(3)
	g.player.switch(house.id)
	g.update(2)
	Signals.step(s, state)
	_check(h.target == house.id and state.get("retry_hack") == g.tick + 1200, "Resume the usual interval after one retry")
	g.player.switch(house.id)
	g.update(3)
	g.player.switch(house.id)
	g.update(17)
	Signals.step(s, state)
	_check(h.target == house.id and state.retry_hack == g.tick + 2400 and state.settled == u.id,
			"Two operators share a growing pause and prefer the house to the wall")
	_check(Signals._repelled(s, {"style": "shadow", "refused": 6}) == 2, "Six refused probes justify a move")
	g.update(9)
	Signals.step(s, state)
	_check(h.state == "connected" and h.held < 600 and state.has("report"), "Use a brief reading before the next switch")
	s.unhack(h.id)
	g.update(61)
	Signals.step(s, state)
	_check(h.target == house.id and state.retry_hack == g.tick + 5400, "Space out further attempts once we have read the building")


# Two minutes on foot, shot at the far end, and two minutes back.
func _wounded() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	var g := Game.new({"seed": 42, "style": "shadow", "rival_size": "large"})
	var s := g.rival
	var ai: Commander = s.commander
	ai.prepare(g, s)
	var hq := g.find(g.player.hq)
	var b := _bureau(g, s)
	g.structure(s, "yard", b.pos + Vector2.UP * 400)
	g.refresh(s, true)
	Fog.remember(s, hq)
	ai.state.goal = hq.id
	ai.state.target = hq.id
	s.commander = null
	var u := g.spawn(s, "operator", b.pos + Vector2.LEFT * 900)
	s.credits = 5000
	Signals.step(s, ai.state)
	_check(not b.queue, "One operator at a time")
	u.hp = 20
	_check(not Mend.dispatch(g, s, u), "Walk home for repairs")
	Signals.step(s, ai.state)
	_check(u.retreating and "operator" in b.queue, "Send another one while the first is in repair")
	u.hp = u.max_hp
	s.guard([u.id], hq.pos + Vector2.LEFT * 500)
	ai.state.next_move = 0
	Signals.step(s, ai.state)
	_check(u.order.type == "move" and Terrain.distance(u.order.pos, hq.pos) > 1200, "Choose a new way after repairs")


func _planned(state: Dictionary) -> Array:
	return state.plan.sites.map(func(b): return b.kind) + state.plan.pending


func _coast() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/kestrel-sound.json").data))
	for size in ["small", "medium", "large"]:
		var g := Game.new({"style": "shadow", "rival_size": size, "seed": 13})
		var state: Dictionary = g.rival.commander.state
		var bank := Terrain.shore(g.find(g.rival.hq).pos)
		state.sea = {"shipyard": bank.pos, "coastal": bank.pos, "offshore": bank.pos}
		state.air = {"field": bank.pos, "flak": true, "skyguard": true}
		Base.modernize(state, true)
		_check("bureau" in _planned(state) and "shipyard" in _planned(state), "A %s base on a coast has a Bureau and a dock" % size)
		if size != "small":
			state.strategy = {"full": true}
			Base.modernize(state, true)
			_check("bureau" in _planned(state), "A %s base keeps the Bureau until it has read something" % size)
		state.report = 1
		Base.modernize(state, true)
		_check(("bureau" in _planned(state)) == (size == "large"), "After that a %s base may use the lot" % size)


func _strait() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/kestrel-sound.json").data))
	var g := Game.new({"style": "shadow", "rival_size": "medium", "seed": 13})
	var s := g.rival
	var ai: Commander = s.commander
	ai.prepare(g, s)
	var hq := g.find(g.player.hq)
	var b := _bureau(g, s)
	b.spent = 1200
	g.structure(s, "radar", b.pos + Vector2.UP * 300)
	g.refresh(s, true)
	var site: Dictionary = {"kind": "bureau", "pos": Vector2(6188, 6791), "radius": b.radius}
	ai.state.plan.sites.append(site)
	ai.state.goal = hq.id
	s.credits = 1300
	s.intel.scout(Vector2(4207, 1560)) # Where the road comes ashore.
	for other in g.player.buildings:
		Fog.remember(s, other)
	_check(Signals.forward_site(s, ai.state, site, hq.pos, false) == site.pos, "Nothing we know of lies on our side of the target")
	var p := Signals.forward_site(s, ai.state, site, hq.pos)
	_check(p != site.pos and s.problem("bureau", p) == "" and Terrain.distance(p, hq.pos) <= b.stats.reach,
			"Find a site on the other side of the strait")
	_check(Base.ground_guns(s).all(func(gun): return Terrain.distance(gun.pos, p) > gun.stats.range), "Out of reach of the known guns")
	s.lost.operator = 1
	_check(not Signals.stranded(s, ai.state) and not Signals.saving_for_move(s, ai.state, b), "Try the other side after the first loss")
	var u := g.spawn(s, "operator", b.pos + Vector2.DOWN * 300)
	u.retreating = true
	_check(Signals.stranded(s, ai.state) and Signals.saving_for_move(s, ai.state, b), "Count a wounded operator as the second loss")
