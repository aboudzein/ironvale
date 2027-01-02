extends "res://tests/union_test.gd"
const Base = preload("res://game/skirmish/commander/base.gd")
const Strategy = preload("res://game/skirmish/commander/strategy.gd")


func _initialize() -> void:
	if "rest" in OS.get_cmdline_user_args():
		Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
		for owner in ["rival", "player"]:
			for threat in ["nobody", "scout", "camp", "plant"]:
				_rest(owner, threat)
		quit(1 if failed else 0)
		return
	if "ceasefire" in OS.get_cmdline_user_args():
		_ceasefire(OS.get_cmdline_user_args())
		return
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for owner in ["player", "rival"]:
		for scene in [[0.7, 1.0, 0], [0.7, 0.999, 0], [0.7, 0.3, 0], [0.7, 0.3, 4], [0.7, 0.999, 4], [1.0, 0.3, 4]]:
			_guard_home(owner, scene[0], scene[1], scene[2])
		_guard_home(owner, 0.3, 0.05, 0, true)
		for level in [1, 3]:
			_search(owner, level, false)
			_search(owner, level, true)
	Terrain.use_map(Terrain.decode(preload("res://maps/twin-lakes.json").data))
	_budget()
	_power_gap()
	_blackout()
	_rebuild_income()
	_outer_site()
	_launch()
	_combined()
	_first_column()
	_finish()
	_old_report()
	_cover()
	for size in ["medium", "large"]:
		_build(size)
	_lots()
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
	# Allow the first complete two minutes of service before conversion.
	for i in 164:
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


func _power_gap() -> void:
	var g := Game.new({"seed": 145, "rival_size": "large", "style": "air"})
	var s := g.rival
	var ai: Commander = s.commander
	s.credits = 90000
	for b in s.buildings:
		if b.kind in ["power", "factory"]:
			b.raising = 3
			g.finish_site(b)
	g.refresh(s, true)
	ai._observe(g, s)
	while ai.state.plan.pending:
		Base.advance(ai.state.plan, Base.POINTS)
	# Highland Reach 145 had one maxed plant, thirty-five spare
	# power and a Lab waiting for forty. Buy a second plant first.
	s.demand = s.supply - 35
	Industry.step(s, ai.state)
	_check(s.buildings.any(func(b): return b.kind == "power" and not b.ready),
			"Power a Lab before waiting for the Reactor it unlocks")


func _blackout() -> void:
	var g := Game.new({"seed": 145, "rival_size": "large", "style": "armor"})
	var s := g.rival
	var ai: Commander = s.commander
	g.player.declare_war()
	var mill: Dictionary = s.buildings[2]
	var home: Vector2 = g.find(s.hq).pos
	g.structure(s, "depot", home)
	g.structure(s, "factory", home)
	g.structure(s, "factory", home)
	g.remove(s.buildings[1])
	g.refresh(s, true)
	s.credits = 0
	_check(mill.id in s.dark, "Loss of the only Plant stops the ore road")
	Industry.step(s, ai.state)
	_check(mill.working and s.orders.cuts.back() == "production", "Restore the Refinery while the Plant is down")
	_check(not s.buildings.any(func(b): return b.kind == "depot") and s.buildings.back().kind == "power"
			and not s.buildings.back().ready, "Sell spare equipment to pay for emergency power")
	_check(ai.state.has("shed") and ai.restore(ai.snapshot()), "Save the list of disconnected loads")
	var count: int = s.size
	g.update(9)
	_check(s.size == count and mill.working, "No new loads or repeated sales before restoration")
	g.update(16)
	_check(not ai.state.has("shed") and s.buildings.all(func(b): return b.on), "Reconnect after the grid recovers")


func _rebuild_income() -> void:
	var g := Game.new({"seed": 201, "rival_size": "large", "style": "shadow"})
	var s := g.rival
	g.player.declare_war()
	g.remove(s.buildings[2])
	g.remove(s.buildings[1])
	g.refresh(s, true)
	s.credits = 0
	g.update(1)
	_check(s.buildings.back().kind == "power" and not s.buildings.back().ready, "Replace power before ore")
	# Five credits per second from headquarters, then 34 seconds to build.
	g.update(240)
	_check(s.buildings.any(func(b): return b.kind == "refinery" and b.working), "Recover income after losing both producers")


func _outer_site() -> void:
	var g := Game.new({"seed": 145, "rival_size": "large", "style": "air"})
	var s := g.rival
	var ai: Commander = s.commander
	var home: Vector2 = g.find(s.hq).pos
	s.credits = 9000
	g.structure(s, "reactor", home)
	g.structure(s, "satellite", home)
	g.refresh(s, true)
	ai.state.strategy = {"full": true}
	# Reserve the inner rings to simulate a fully occupied outpost.
	ai.state.plan.sites[0].radius = 490
	var site := {"kind": "silo", "radius": 100.0, "pos": home + Vector2(20, 0)}
	_check(Industry._resite(s, ai.state, site) and Terrain.distance(home, site.pos) > 600 and not s.place(site.kind, site.pos),
			"A crowded Large base can move its Silo to a surveyed outer lot")


# No scouts and no hostile clock. A charged missile should prompt
# a search, even when the one known building has full protection.
func _search(owner: String, level: int, covered: bool) -> void:
	var g := Game.new({"seed": 5, "commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var ai := Commander.new("armor", "large")
	ai.prepare(g, s)
	ai.state.strategy = {"full": true}
	for u in s.units.duplicate():
		g.remove(u)
	for b in foe.buildings.duplicate():
		if b.id != foe.hq:
			g.remove(b)
	var home: Vector2 = g.find(s.hq).pos
	var hq := g.find(foe.hq)
	g.structure(s, "reactor", home)
	var silo := g.structure(s, "silo", home)
	silo.clock = 0
	var station := g.structure(s, "satellite", home)
	if level > 1:
		station.raising = level
		g.finish_site(station)
	var offset := Vector2.RIGHT * 700 / Terrain.GROUND
	var plant := g.structure(foe, "power", hq.pos + offset if Terrain.inside(hq.pos + offset) else hq.pos - offset)
	g.phase = "combat"
	s.scouted.clear()
	if covered:
		var battery := g.structure(foe, "interceptor", hq.pos)
		g.refresh(foe, true)
		s.intel.remember(s, hq)
		s.intel.remember(s, battery)
	g.refresh(s, true)
	var note := "%s level %d covered=%s" % [owner, level, covered]
	Strategy.step(s, ai.state)
	_check(station.ready_in > 0 and s.scans().size() == 1, "Search without a known strike target " + note)
	var cursor: int = ai.state.strategy.get("search", 0)
	Strategy.step(s, ai.state)
	_check(ai.state.strategy.get("search", 0) == cursor, "Wait for another ready scan " + note)
	for i in 5:
		if ai.next_attack():
			break
		station.ready_in = 0
		Strategy.step(s, ai.state)
	var report := ai.next_attack()
	_check(report.get("by") == "missile" and (not covered or report.target == plant.id),
			"Use the exposed target found by the station " + note)


func _launch() -> void:
	var g := Game.new({"seed": 141, "style": "air", "rival_size": "medium"})
	var s := g.rival
	var ai: Commander = s.commander
	var home := g.find(s.hq)
	var enemy := g.find(g.player.hq)
	g.structure(s, "reactor", home.pos)
	var silo := g.structure(s, "silo", home.pos)
	var station := g.structure(s, "satellite", home.pos)
	var second := g.structure(s, "silo", home.pos)
	g.refresh(s, true)
	ai.state.strategy = {"full": true}
	ai.state.goal = enemy.id
	s.intel.remember(s, enemy)
	silo.clock = 0
	Strategy.step(s, ai.state)
	_check(not ai.next_attack() and not station.ready_in, "Hold the scan and missile during the truce")
	g.player.declare_war()
	var plant := g.structure(g.player, "power", enemy.pos + Vector2(0, 740))
	var gun := g.structure(g.player, "cannon", plant.pos + Vector2(100, 0))
	var battery := g.structure(g.player, "interceptor", enemy.pos)
	g.refresh(g.player, true)
	for b in [plant, gun, battery]:
		s.intel.remember(s, b)
	Strategy.step(s, ai.state)
	var report := ai.next_attack()
	_check(station.ready_in and report.get("by") == "missile" and report["in"] == 20 and report.target in [gun.id, plant.id],
			"Scan before announcing the exposed power and gun cluster")
	if not report:
		return
	_check(second.clock > 0 and ai.state.strategy.strike.source == silo.id, "Prefer a ready Silo over a newer empty one")
	_check(s.scans()[0].pos == report.pos, "Verify the proposed impact point before announcing it")
	var bad := ai.snapshot()
	bad.strategy.strike["in"] = 0
	_check(not ai.restore(bad), "Reject a launch with no time left")
	for i in 20:
		g.tick += 60
		if i == 9:
			_check(ai.restore(ai.snapshot()) and ai.next_attack()["in"] == 11, "Save the remaining warning")
		_check(not s.missiles() and ai.next_attack().get("target") == report.target, "Keep a single aim until launch")
		Strategy.step(s, ai.state)
	_check(s.missiles().size() == 1 and s.missiles()[0].to == report.pos and silo.clock and not ai.next_attack(),
			"Launch at the announced point and begin the next missile")
	s.scouted.clear()
	s.intel.remember(s, enemy)
	s.intel.remember(s, battery)
	silo.clock = 0
	Strategy.step(s, ai.state)
	_check(not ai.next_attack(), "Hold the last missile against a covered HQ")
	battery.rounds = 2
	s.intel.remember(s, battery)
	_check(not s.sees(battery.pos) and not Strategy._safe(s, enemy.pos, silo.stats.reach),
			"Assume an unseen launcher has reloaded since the last sighting")
	station.ready_in = 0
	s.scan(station.id, enemy.pos)
	Strategy.step(s, ai.state)
	_check(ai.next_attack().get("target") == enemy.id, "Two rounds cannot stop a strategic missile")
	battery.rounds = 3
	s.intel.remember(s, battery)
	Strategy.step(s, ai.state)
	_check(not ai.next_attack(), "Abort the announcement when coverage returns")


func _old_report() -> void:
	var g := Game.new({"seed": 141, "style": "air"})
	var s := g.rival
	var ai: Commander = s.commander
	var home: Vector2 = g.find(s.hq).pos
	g.structure(s, "reactor", home)
	g.structure(s, "satellite", home)
	var silo := g.structure(s, "silo", home)
	g.refresh(s, true)
	g.player.declare_war()
	silo.clock = 0
	ai.state.strategy = {"full": true}
	ai.state.goal = g.player.hq
	var pos: Vector2 = g.find(g.player.hq).pos + Vector2(0, 740)
	var plant := g.structure(g.player, "power", pos)
	s.scouted.clear()
	s.intel.remember(s, plant)
	_check(not g.player.sell(plant.id) and s.scouted.has(plant.id), "A sale beyond sight leaves a stale report")
	Strategy.step(s, ai.state)
	_check(s.scans().size() == 1 and s.scans()[0].pos == pos and not s.scouted.has(plant.id) and not ai.next_attack(),
			"Scan a distant plant before spending a missile on empty ground")


func _cover() -> void:
	var g := Game.new({"seed": 142, "style": "armor", "rival_size": "small"})
	var s := g.rival
	var ai: Commander = s.commander
	var home := g.find(s.hq)
	var enemy := g.find(g.player.hq)
	var launcher := g.structure(g.player, "silo", enemy.pos)
	g.structure(g.player, "reactor", enemy.pos)
	g.refresh(g.player, true)
	g.player.declare_war()
	launcher.clock = 0
	s.intel.remember(s, launcher)
	ai._observe(g, s)
	var kinds: Array = ai.state.plan.sites.map(func(b): return b.kind) + ai.state.plan.pending
	_check(kinds.size() == 8 and "interceptor" in kinds and "silo" not in kinds and "factory" in kinds,
			"Small keeps production and buys only the defensive chain")
	_check(ai._target(s, 10) == launcher.id, "A sighted Silo takes priority")
	g.structure(s, "reactor", home.pos)
	var dome := g.structure(s, "bastion", home.pos)
	var battery := g.structure(s, "interceptor", home.pos)
	g.refresh(s, true)
	s.orders.change("auto/enabled/on")
	Strategy.step(s, ai.state)
	_check(s.orders.dome == "both" and battery.ration, "Cover the column and home and save three rounds")
	battery.rounds = 0
	g.player.fire_silo(launcher.id, home.pos)
	var hp: int = home.hp
	for i in 720:
		g.strategic.advance(g)
		g.strategic.expire(g)
	_check(home.hp == hp and dome.ready_in, "With empty launchers the shield covers impact")


func _combined() -> void:
	var g := Game.new({"seed": 201, "style": "armor", "rival_size": "large"})
	var s := g.rival
	var ai: Commander = s.commander
	var st: Dictionary = ai.state
	var home: Vector2 = g.find(s.hq).pos
	var enemy := g.find(g.player.hq)
	var gun := g.structure(g.player, "barrage", enemy.pos + Vector2(0, -260))
	g.structure(s, "reactor", home)
	var silo := g.structure(s, "silo", home)
	var station := g.structure(s, "satellite", home)
	var shield := g.structure(s, "bastion", home)
	g.refresh(s, true)
	g.refresh(g.player, true)
	g.player.declare_war()
	st.strategy = {"full": true}
	st.goal = enemy.id
	st.target = gun.id
	st.aim = gun.pos
	for b in [gun, enemy]:
		s.intel.remember(s, b)
	Strategy.losses(st, gun.pos)
	Strategy.regroup(st)
	_check(not Strategy.obstacle(s, st), "One defeat does not commit the next column")
	Strategy.losses(st, gun.pos + Vector2(25, 0))
	Strategy.regroup(st)
	_check(Strategy.obstacle(s, st).get("id") == gun.id, "Two losses on one approach identify the battery")
	silo.clock = 0
	st.countdown = 20
	st.expected = 3
	Strategy.step(s, st)
	_check(ai.next_attack().get("by") == "ground" and not st.strategy.has("strike"), "Keep the column's own warning")
	st.erase("countdown")
	for i in 3:
		var u := g.spawn(s, "siege", gun.pos - Vector2(760 + i * 35, 0))
		st.wave.append(u.id)
	st.launched = g.tick
	st.initial = 3
	g.refresh(s, true)
	_check(Strategy.coordinate(s, st, gun, ai._send), "Stage outside the blast")
	g.tick += 60
	Strategy.step(s, st)
	var report := ai.next_attack()
	_check(report.get("by") == "missile" and report.get("in") == 20 and report.target == gun.id and station.ready_in,
			"Scan the battery and give its own full warning")
	var restored := Commander.new()
	_check(restored.restore(ai.snapshot()) and restored.next_attack() == report, "Restore a coordinated strike")
	var invalid := ai.snapshot()
	invalid.assault.last = Vector2.INF
	_check(not restored.restore(invalid), "Reject an invalid loss position")
	for i in 20:
		g.tick += 60
		Strategy.step(s, st)
	_check(s.missiles().size() == 1 and st.commit == g.tick + 720, "Resume the march at impact")
	g.tick = st.commit - 60
	Strategy.step(s, st)
	_check(shield.ready_in > 0, "Protect the approaching battery")


# Hold the army and the bank fixed. The three raiders are behind the
# apron and a direct march to the enemy base takes the guard away.
func _free(g, near: Vector2, radius: int) -> Vector2:
	for r in range(100, 1200, 40):
		for i in 24:
			var p := near + Vector2.from_angle(i * TAU / 24) * r / Terrain.GROUND
			if Terrain.blocked(p, radius) or g.units.any(func(u): return Terrain.distance(u.pos, p) < u.radius + radius):
				continue
			if not g.structures.any(func(b): return b.slots.any(func(q): return Terrain.distance(p, q) < b.radius + radius + 8)):
				return p
	return Vector2.INF


# Optional long regression. Run union_strategy_test.gd -- rest for
# both sides with an empty approach, a scout, a camp and a visible Plant.
func _rest(owner: String, threat: String) -> void:
	var g := Game.new({"seed": 201, "rival_size": "large", "style": "armor"})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	foe.commander = null
	s.commander = Commander.new("armor", "large")
	s.credits += 6000
	for i in 540 * 60:
		g.update(Game.TICK)
		g.events.clear()
	g.phase = "combat"
	var plan: Dictionary = s.commander.state.plan
	var losses := {}
	for b in s.buildings.duplicate():
		if b.kind not in ["hq", "power", "refinery", "factory"]:
			losses[b.pos] = {"last": g.tick, "until": g.tick + 120 * 60}
			Weapon.hit(g, b, b.hp, foe.hq)
	for u in s.units.duplicate():
		if u.id != s.vanguard:
			g.remove(u)
	g.update(Game.TICK)
	g.events.clear()
	g.ruins.clear()
	plan.losses = losses
	var at := _free(g, g.find(s.hq).pos + plan.front * 560 / Terrain.GROUND, 90)
	match threat:
		"scout":
			foe.hold([g.spawn(foe, "scout", at).id])
		"camp":
			for i in 3:
				foe.hold([g.spawn(foe, "siege", at + Vector2(70 * i, 0)).id])
		"plant":
			g.structure(foe, "power", at)
	g.refresh(s, true)
	g.refresh(foe, true)
	s.credits = 4000
	var built := 0
	for i in 600 * 60:
		g.update(Game.TICK)
		for e in g.events:
			if e.side == owner and e.type == "build" and e.kind not in ["wall", "gate"]:
				built += 1
		g.events.clear()
		if g.finished():
			break
	print("REST ", owner, " ", threat, " orders ", built, " lots ", s.size, " credits ", s.credits)
	_check(built > 0 and (s.size > 8 or s.credits < 3000 or g.finished()),
			owner + " resumes construction after ten minutes near " + threat)


func _guard_home(owner: String, mine: float, theirs: float, guns: int, race := false) -> void:
	var g := Game.new({"seed": 201, "rival_size": "large", "style": "armor"})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	foe.commander = null
	s.commander = Commander.new("armor", "large")
	for i in 120:
		g.update(Game.TICK)
	g.tick = 60 * 1560
	g.time = 1560.0
	g.player.declare_war()
	var home := g.find(s.hq)
	var enemy := g.find(foe.hq)
	s.projects.clear()
	s.active.clear()
	for b in s.buildings:
		b.raising = 0
	while home.level < 3:
		home.raising = home.level + 1
		g.finish_site(home)
	home.hp = int(home.max_hp * mine)
	enemy.hp = int(enemy.max_hp * theirs)
	for b in g.structures.duplicate():
		if b.jobs.has("weapon"):
			g.remove(b)
	for u in g.units.duplicate():
		g.remove(u)
	var st: Dictionary = s.commander.state
	var apron: Vector2 = st.plan.apron
	var guards := []
	if race:
		# Two guns are already on the far side, beyond the reach of
		# the raiders. They can finish the base before the tanks do.
		var forward: Vector2 = enemy.pos + ((home.pos - enemy.pos) * Terrain.GROUND).normalized() * 950 / Terrain.GROUND
		for i in 2:
			guards.append(g.spawn(s, "siege", _free(g, forward, 42)).id)
	else:
		for kind in ["tank", "tank", "tank", "rocket", "rocket", "siege"]:
			guards.append(g.spawn(s, kind, _free(g, apron, 42)).id)
	var attackers := []
	for i in 3:
		attackers.append(g.spawn(foe, "tank", _free(g, home.pos - (apron - home.pos) * 1.2, 42)).id)
	for i in guns:
		var gun := g.structure(foe, "cannon", _free(g, enemy.pos, 70))
		gun.raising = 2
		g.finish_site(gun)
	g.refresh(s, true)
	g.refresh(foe, true)
	s.intel.remember(s, enemy)
	foe.intel.remember(foe, home)
	st.goal = enemy.id
	g._observe()
	foe.credits = 0
	s.tax = 0
	var start: int = home.hp
	var departed := false
	var said := -1
	var left := -1
	for tick in (180 if race else 90) * 60:
		for id in attackers:
			if g.find(id) and g.find(id).order.type != "attack":
				foe.attack([id], home.id)
		s.credits = 0
		g.update(Game.TICK)
		g.events.clear()
		if said < 0 and st.has("countdown"):
			said = tick
		if left < 0 and st.wave:
			left = tick
		if g.finished():
			break
		if not race:
			if not attackers.any(func(id): return g.find(id) != {}):
				break
			departed = departed or not st.wave.is_empty()
	if race:
		_check(not g.find(enemy.id) and g.find(home.id) and said >= 0 and left - said == 1200,
				owner + " wins an open race on the announced second")
	else:
		_check(not departed and start - home.hp < 1000 and guards.all(func(id): return g.find(id) != {})
				and not attackers.any(func(id): return g.find(id) != {}),
				"%s clears three tanks before leaving (%.1f vs %.3f, %d Cannons)" % [owner, mine, theirs, guns])


func _finish() -> void:
	var g := Game.new({"rival_size": "large", "seed": 145})
	var s := g.rival
	var ai: Commander = s.commander
	g.player.declare_war()
	g.tick = Siege.MOBILIZE * 60
	g.time = Siege.MOBILIZE
	var st: Dictionary = ai.state
	var home := g.find(s.hq)
	var enemy := g.find(g.player.hq)
	st.goal = enemy.id
	s.intel.remember(s, enemy)
	home.hp = 4000
	ai._field(g, s)
	_check(st.reason.begins_with("Recall"), "A new hit at home calls back the column")
	g.tick += 19 * 60
	ai._field(g, s)
	_check(st.reason.begins_with("Recall") and Commander.new().restore(ai.snapshot()), "Recall for twenty seconds survives a save")
	g.tick += 60
	ai._field(g, s)
	_check(not st.reason.begins_with("Recall"), "Leave home once the approach is clear")
	home.hp = home.max_hp
	enemy.hp = home.hp - 1
	s.intel.remember(s, enemy)
	st.need = 10
	ai._muster(s, s.scouted[enemy.id], 3, 0, Commander.NOTICE)
	_check(not Strategy.finish(s, st) and not st.has("countdown"), "A scratch does not trigger an assault")
	home.raising = 2
	g.finish_site(home)
	home.hp = int(home.max_hp * 0.36)
	enemy.hp = int(enemy.max_hp * 0.40)
	s.intel.remember(s, enemy)
	_check(home.hp > enemy.hp and not Strategy.finish(s, st), "Compare the fraction left at different HQ levels")
	home.hp = 4000
	enemy.hp = 3000
	_check(not Strategy.finish(s, st), "Do not read unseen damage at the enemy base")
	s.intel.remember(s, enemy)
	st.danger = {"kind": "tank", "pos": home.pos}
	var scout := g.spawn(s, "scout", st.plan.apron)
	for kind in ["tank", "tank", "siege", "siege"]:
		g.spawn(s, kind, st.plan.apron)
	g.refresh(s, true)
	_depart(g, s)
	_check(st.target == enemy.id and scout.id in st.wave and st.wave.size() >= 5, "A weaker enemy HQ draws the whole column despite the recall")
	g.structure(s, "reactor", home.pos)
	var silo := g.structure(s, "silo", home.pos)
	g.refresh(s, true)
	silo.clock = 0
	st.strategy = {"full": true}
	Strategy.step(s, st)
	_check(ai.next_attack().get("by") == "missile" and ai.next_attack().target == enemy.id, "The missile follows the column toward an exposed HQ")


func _first_column() -> void:
	var g := Game.new({"seed": 201, "style": "armor", "rival_size": "large"})
	var s := g.rival
	var ai: Commander = s.commander
	var st: Dictionary = ai.state
	g.player.declare_war()
	g.time = 1100
	g.tick = 66000
	st.goal = g.player.hq
	s.intel.remember(s, g.find(st.goal))
	for kind in ["siege", "siege", "siege", "siege", "tank", "tank"]:
		g.spawn(s, kind, st.plan.apron)
	ai._field(g, s)
	_check(not st.has("countdown"), "Keep saving until the Silo is funded")
	g.structure(s, "silo", st.plan.apron, 0, false)
	ai._field(g, s)
	_check(st.get("countdown") == 20 and st.expected >= 6, "Send four guns with escorts before the Silo is finished")


# Optional long check (-- ceasefire <map path> <style>).
func _ceasefire(args: PackedStringArray) -> void:
	var map := Terrain.parse(FileAccess.get_file_as_string(args[1]))
	Terrain.use_map(map)
	var g := Game.new({"seed": 4063489754, "rival_size": "large", "style": args[2], "outpost": true})
	var s := g.rival
	var gap := 0
	var longest := 0
	var last: int = s.earned
	var dry := 0
	var slowest := 0
	var times := {}
	for second in 2700:
		g.update(1)
		g.events.clear()
		gap = gap + 1 if s.supply < s.demand else 0
		longest = maxi(longest, gap)
		dry = dry + 1 if s.earned == last else 0
		slowest = maxi(slowest, dry)
		last = s.earned
		for b in s.buildings:
			if b.ready and b.kind not in times:
				times[b.kind] = second + 1
		if second % 300 == 299:
			print("PREP ", map.id, " ", args[2], " ", second + 1, " credits ", s.credits, " power ", s.supply - s.demand,
					" sites ", s.size, " income ", s.per_minute, " strategy ", s.commander.state.get("strategy"))
	var st: Dictionary = s.commander.state
	print("QUIET ", map.id, " ", args[2], " sites ", s.size, " gap ", longest, " dry ", slowest, " income ", s.per_minute, " ", times)
	_check(g.phase == "prep" and longest <= 60 and slowest <= 60 and s.per_minute > 0, "Sustain the grid and income in peace")
	_check(Strategy.SITES.all(func(k): return s.buildings.any(func(b): return b.kind == k and b.working)), "All five strategic buildings work")
	_check(s.size == st.limit, "Use every available lot")
	if failed:
		print("PLAN ", st.plan.sites.map(func(site):
			return [site.kind, site.pos, s.problem(site.kind, site.pos)] if site.pos not in st.started else site.kind))
		print("ACTUAL ", s.buildings.map(func(b): return [b.kind, b.pos, b.level, b.on, b.working, b.pos in st.plan.retire]))
		print("ARMY ", s.units.map(func(u): return u.kind))
		for site in st.plan.sites:
			if site.pos in st.started:
				continue
			print("BLOCK ", site.kind, " ", st.plan.apron, " ", s.units.filter(
					func(u): return Terrain.distance(u.pos, site.pos) < site.radius + u.radius).map(
					func(u): return [u.kind, u.pos, u.moving]), " ", Industry._resite(s, st, site.duplicate()))
	quit(1 if failed else 0)


# Exercise the combinations of shore sites, air cover, strategy and
# reports that may arrive in any order. A plan over the limit cannot load.
func _lots() -> void:
	for map in [preload("res://maps/highland-reach.json"), preload("res://maps/twin-lakes.json"), preload("res://maps/kestrel-sound.json")]:
		Terrain.use_map(Terrain.decode(map.data))
		for style in Commander.STYLES:
			for size in Base.LIMIT:
				var g := Game.new({"style": style, "rival_size": size, "seed": 13})
				var ai: Commander = g.rival.commander
				var pos: Vector2 = ai.state.plan.apron
				if Terrain.coastal:
					pos = Terrain.shore(g.find(g.rival.hq).pos).pos
				for bits in 2048:
					if bits & 240 and not Terrain.coastal:
						continue
					var st := ai.snapshot()
					st.air = {}
					if bits & 1:
						st.air.field = pos
					if bits & 2:
						st.air.flak = true
					if bits & 4:
						st.air.skyguard = true
					if bits & 8:
						st.air.reinforce = true
						st.air.protection = st.plan.apron
					if Terrain.coastal:
						st.sea = {}
						if bits & 16:
							st.sea.shipyard = pos
						if bits & 32:
							st.sea.coastal = pos
						if bits & 64:
							st.sea.offshore = pos
						if bits & 128:
							st.sea.joint = true
					if bits & 256:
						st.strategy = {"alarm": true}
					if bits & 512:
						st.get_or_add("strategy", {}).full = true
					if bits & 1024:
						st.report = 1
					Base.modernize(st, ai._offensive(g))
					_check(st.plan.sites.size() + st.plan.pending.size() <= st.limit,
							"Too many lots on %s %s %s flags %d" % [Terrain.current.id, style, size, bits])
