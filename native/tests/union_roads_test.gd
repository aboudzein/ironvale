extends "res://tests/union_test.gd"


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for owner in ["rival", "player"]:
		_rebuild_column(owner, true)
		_rebuild_column(owner, false)
	Terrain.use_map(Terrain.decode(preload("res://maps/twin-lakes.json").data))
	_capture_lot()
	_lost_lot()
	_field_budget()
	_ore_road()
	_stockpile()
	_pack_targets()
	_reserves()
	_breach()
	print("Union roads: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


# Keep income falling for eight minutes after losing the army. A new
# Works cannot train a Tank until level two, even with a full treasury.
func _rebuild_column(owner: String, hall: bool) -> void:
	var g := Game.new({"seed": 201, "rival_size": "large", "style": "armor", "commander": false})
	var s := g.side(owner)
	# Vale opens with two guns where the Union has producers.
	var first: Dictionary = s.buildings[4 if owner == "rival" else 1]
	var hall_site: Dictionary = s.buildings[3 if owner == "rival" else 2]
	g.remove(first)
	g.remove(hall_site)
	var works := g.structure(s, "factory", first.pos)
	var barracks := g.structure(s, "barracks", hall_site.pos) if hall else {}
	s.commander = Commander.new("armor", "large")
	s.commander.prepare(g, s)
	var st: Dictionary = s.commander.state
	g.tick = 540 * 60
	g.time = 540
	g.phase = "combat"
	s.credits = 5000
	s.alloy = 600
	g.refresh(s, true)
	for second in 480:
		if second % 60 == 0:
			st.plan.income = s.per_minute + 1000
			st.plan.losses = {Vector2(200, 200): {"last": g.tick, "until": 0}}
		g.update(1)
		g.events.clear()
		if second == 0 and hall:
			_check(barracks.queue == ["rifle"], owner + " trains defenders while the Works upgrades")
	var fighters := 0
	for u in s.units:
		if u.layer == "ground" and u.damage and not u.inside and not u.retreating and not u.refitting:
			fighters += 1
	_check(works.level >= 2 and fighters >= 4, "%s replaces defenders with Barracks %s" % [owner, hall])


func _capture_lot() -> void:
	var g := Game.new({"seed": 201, "rival_size": "small", "style": "armor"})
	var s := g.rival
	var st: Dictionary = s.commander.state
	var apron: Vector2 = st.plan.apron
	g.player.declare_war()
	var gun := g.structure(g.player, "skyguard", apron)
	var engineer := g.spawn(s, "engineer", apron + Vector2(210, 0))
	gun.hp = 1
	s.scouted.clear()
	g._observe()
	s.intel.remember(s, gun)
	s.commander._support(s)
	_check(s.size == st.limit and engineer.order.type != "capture", "A full base cannot add a captured Skyguard")
	g.remove(s.buildings.back())
	g.refresh(s, true)
	s.commander._support(s)
	_check(engineer.order.type == "capture" and Industry.committed_sites(s) == st.limit,
			"Reserve the empty lot while the squad approaches")
	s.hold([engineer.id])
	_check(Industry.committed_sites(s) == st.limit - 1, "Cancelling the capture releases the last lot")


func _lost_lot() -> void:
	var g := Game.new({"seed": 242, "rival_size": "large", "style": "air"})
	var s := g.rival
	var ai: Commander = s.commander
	var st: Dictionary = ai.state
	var plan: Dictionary = st.plan
	Industry.Base.modernize(st, false)
	g.player.declare_war()
	for b in s.buildings:
		if b.jobs.has("weapon"):
			s.switch(b.id)
	var factory: Dictionary = s.buildings[4]
	var lot: Vector2 = factory.pos
	Weapon.hit(g, factory, factory.hp, g.player.hq)
	Weapon.resolve(g)
	Industry.Base.watch(s, plan)
	Industry.Base.watch(s, plan)
	_check(not Industry.Base.exposed_lot(s, plan, lot, "factory"), "The same ruin twice still counts as one loss")
	g.tick += 299 * 60
	g.time += 299
	s.credits = 2000
	var terminal := g.structure(s, "freight", lot)
	Weapon.hit(g, terminal, terminal.hp, g.player.hq)
	Weapon.resolve(g)
	Industry.Base.watch(s, plan)
	_check(Industry.Base.exposed_lot(s, plan, lot, "factory"), "Two losses close a footprint for two minutes")
	_check(Commander.new().restore(ai.snapshot()), "Save the time and place of the losses")
	var bad := ai.snapshot()
	bad.plan.losses[lot].until = "never"
	_check(not Commander.new().restore(bad), "Reject an invalid closure time")
	s.credits = 2000
	Industry.step(s, st)
	_check(s.buildings.any(func(b): return b.kind == "factory" and b.pos != lot and not b.ready),
			"Restore the Factory elsewhere rather than waiting under fire")
	g.tick += 119 * 60
	g.structure(g.player, "power", lot)
	g._observe()
	s.credits = 2399
	Industry.Base.watch(s, plan)
	_check(Industry.Base.exposed_lot(s, plan, lot, "freight"), "A thin bank waits for the full two minutes")
	for kind in ["gate", "wall", "bunker", "cannon", "mortar", "flak"]:
		_check(not Industry.Base.exposed_lot(s, plan, lot, kind), "Rebuild the defence immediately: " + kind)
	s.credits += 1
	_check(not Industry.Base.exposed_lot(s, plan, lot, "freight"), "Three times the price covers a fresh attempt")
	s.credits = 0
	g.tick += 60
	Industry.Base.watch(s, plan)
	_check(not Industry.Base.exposed_lot(s, plan, lot, "freight"), "A visible Plant cannot extend the delay")
	for i in 2:
		g.ruins.append({"owner": s.id, "pos": lot, "at": g.tick / 60.0})
		Industry.Base.watch(s, plan)
		g.tick += 240 * 60 - 1
		_check(Industry.Base.exposed_lot(s, plan, lot, "freight"), "Four minutes for later losses")
		g.tick += 1
		_check(not Industry.Base.exposed_lot(s, plan, lot, "freight"), "Later rests also have a fixed end")


func _field_budget() -> void:
	var g := Game.new({"seed": 242, "rival_size": "large", "style": "air"})
	var s := g.rival
	var st: Dictionary = s.commander.state
	g.player.declare_war()
	g.tick = 3601
	st.failed = true
	st.plan.income = 1800
	s.per_minute = 600
	s.credits = 1500
	s.alloy = 100
	Industry.Base.modernize(st, false)
	var factory: Dictionary = s.buildings[4]
	factory.raising = 2
	g.finish_site(factory)
	g.refresh(s, true)
	Industry.step(s, st)
	_check(factory.queue == ["tank"] and not s.buildings[0].raising, "Rebuild the column before upgrading the city")


func _ore_road() -> void:
	var g := Game.new({"rival_size": "medium", "seed": 201, "style": "armor"})
	var s := g.rival
	var t: Dictionary = s.trucks.front()
	_check(g.find(s.hq).pos == Vector2(768, 896) and s.size == 8, "Keep the exposed mining flank and its eight lots")
	_check(s.buildings.any(func(b): return b.kind == "cannon" and Terrain.distance(b.pos, t.dock) <= b.stats.range \
			and Terrain.distance(b.pos, t.mine) <= b.stats.range), "One Cannon covers both ends of the first ore run")
	g.player.commander = Commander.new("air", "medium")
	g.update(60)
	g.player.declare_war()
	g.update(60)
	_check(s.lost.get("truck", 0) == 1 and s.trucks.size() == 1, "The raid hurts, then the replacement makes it through")
	_check(s.buildings.any(func(b): return b.kind == "district"), "Fund crew for the counterattack")


func _pack_targets() -> void:
	var g := Game.new({"style": "shadow"})
	var s := g.rival
	var ai: Commander = s.commander
	for kind in ["bunker", "refinery"]:
		var b := g.structure(g.player, kind, g.find(g.player.hq).pos)
		s.scouted.clear()
		s.intel.remember(s, b)
		s.scouted[b.id].kind = "custom_site"
		_check(ai._target(s, 5) == b.id, "Recognize the jobs of an extension " + kind)


func _stockpile() -> void:
	var g := Game.new({"rival_size": "medium", "seed": 202, "style": "air"})
	var s := g.rival
	var st: Dictionary = s.commander.state
	var works: Dictionary = s.buildings[4]
	works.raising = 3
	g.finish_site(works)
	g.remove(s.buildings[2])
	g.refresh(s, true)
	s.credits = 5000
	s.alloy = 100
	s.lost = {"truck": 2, "tank": 2, "scout": 2, "rifle": 2, "rocket": 2}
	g.player.declare_war()
	st.plan.threat = g.find(g.player.hq).pos
	Industry.step(s, st)
	_check(works.queue == ["siege"], "Use stockpiled alloy to break the blockade even after losing the refinery")


func _reserves() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/kestrel-sound.json").data))
	var g := Game.new({"rival_size": "large", "seed": 168, "style": "armor"})
	var s := g.rival
	var ai: Commander = s.commander
	var st := ai.state
	var home: Vector2 = st.plan.apron
	g.player.declare_war()
	g.tick = Siege.FORWARD * 60
	g.time = Siege.FORWARD
	st.sortie = 2
	st.goal = g.player.hq
	s.scouted[st.goal] = g.find(st.goal).duplicate(true)
	var gun := g.spawn(s, "siege", home)
	var crew := g.spawn(s, "engineer", home + Vector2.LEFT * 1200)
	g.refresh(s, true)
	ai._field(g, s)
	_check(st.plan.has("battery") and Terrain.distance(st.plan.battery, home) > 3000, "A distant assembly point beyond the pass")
	_check(Siege.rally(s, st) == home and not st.messengers.any(func(m): return gun.id in m.ids),
			"Keep the first replacement and the next factory exit on the near side of the pass")
	var damaged := g.spawn(s, "siege", crew.pos + Vector2.RIGHT * 65)
	damaged.hp -= 100
	ai._support(s)
	_check(crew.order.type == "mend" and crew.order.target == damaged.id, "Use an engineer beside a damaged gun")
	for i in 14:
		g.spawn(s, "siege", home)
	g.refresh(s, true)
	_depart(g, s)
	_check(gun.id in st.wave and s.vanguard in st.wave and st.wave.size() > 5, "The heavy column leaves together with Vanguard")
	_check(Commander.new().restore(ai.snapshot()), "Resume a distant column with the home rally intact")


func _breach() -> void:
	var g := Game.new({"rival_size": "large", "style": "shadow"})
	var s := g.rival
	var ai: Commander = s.commander
	var st := ai.state
	st.goal = g.player.hq
	st.target = st.goal
	st.plan.battery = st.plan.apron
	var target := g.find(st.goal).duplicate(true)
	s.scouted[st.goal] = target
	target.hp = target.max_hp / 3
	g.time = Siege.MOBILIZE + 40.0
	g.tick = int(g.time * 60)
	st.launched = Siege.MOBILIZE * 60
	st.wave = [s.vanguard]
	var first := g.spawn(s, "siege", st.plan.apron)
	var second := g.spawn(s, "siege", st.plan.apron)
	Commander.Reserves.reinforce(s, st, [first.id], true, false, ai._send)
	_check(not st.messengers, "One gun waits for a partner")
	Commander.Reserves.reinforce(s, st, [first.id, second.id], true, false, ai._send)
	_check(st.wave.size() == 3 and st.messengers.size() == 2 and st.messengers.all(func(m): return m.target == st.goal),
			"Help the surviving assault before the enemy closes the breach")
