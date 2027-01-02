extends "res://tests/skirmish_air_test.gd"
const Commander = preload("res://game/skirmish/commander/commander.gd")
const Base = preload("res://game/skirmish/commander/base.gd")
const Sorties = preload("res://game/skirmish/commander/sorties.gd")
const Fog = preload("res://game/skirmish/fog.gd")


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	_plans()
	_orders()
	_single_jet()
	_air_losses()
	_column()
	_overlap()
	_repeated_passes()
	_inherited()
	print("Union air: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _plans() -> void:
	for size in ["small", "medium", "large"]:
		var g := Game.new({"style": "air", "rival_size": size})
		var s := g.rival
		var ai: Commander = s.commander
		var old := ai.snapshot()
		check(not old.has("air") and ai.restore(old), "Load the old plan")
		ai._observe(g, s)
		check(not ai.state.air.get("field"), "First tank keeps its place")
		g.spawn(s, "tank", ai.state.plan.apron)
		ai._observe(g, s)
		check("airfield" in ai.state.plan.pending, "Buy the runway after the first tank")
		var jet := g.spawn(g.player, "jet", Terrain.START[0])
		ai._observe(g, s)
		check(not ai.state.air.get("flak"), "Do not anticipate a hidden jet")
		jet.pos = ai.state.plan.apron
		ai._observe(g, s)
		check(ai.state.air.flak and ai.state.air.tracks, "Order cover immediately on sight")
		g.spawn(g.player, "jet", jet.pos)
		ai._observe(g, s)
		while ai.state.plan.pending:
			Base.advance(ai.state.plan)
		var sites: Array = ai.state.plan.sites.map(func(b): return b.kind)
		check(sites.size() <= ai.state.limit and sites.count("skyguard") == 1 and "airfield" in sites,
			"Fit one missile battery and a runway on " + size)
		check(sites.count("flak") == (0 if size == "small" else 1), "No redundant batteries")
		check(ai.restore(ai.snapshot()), "Restore the revised plan")


func _orders() -> void:
	var f := _base("rival")
	var g: Game = f.g
	var s = f.s
	var b: Dictionary = f.b
	b.raising = 2
	g.finish_site(b)
	g.refresh(s, true)
	for kind in ["drone", "jet", "jet", "gunship"]:
		check(s.train(b.id, kind) == "", "Pay for " + kind)
	g.update(120)
	check(s.strike_ready() != "", "Respect the truce")
	var ai := Commander.new("air", "large")
	ai.prepare(g, s)
	var target := g.structure(g.player, "power", AT + Vector2(1000, 0))
	g.spawn(s, "scout", target.pos + Vector2(420, 0))
	g.refresh(s, true)
	g._observe()
	g.spawn(g.player, "operator", ai.state.plan.apron)
	g.refresh(g.player, true)
	Fog.remember(g.player, g.find(s.hq))
	var spy: int = g.player.hackers[0].id
	check(g.player.hack(spy, "investigate", s.hq) == "", "Open a connection")
	g.update(8)
	s.commander = ai
	g.player.declare_war()
	ai._observe(g, s)
	var jet: Dictionary = s.aircraft[1]
	s.orders.change("auto/enabled/on")
	s.orders.change("auto/retreat/25")
	jet.hp = 59
	check(Sorties._ready(s).is_empty(), "No promise with a jet below the Union retreat line")
	jet.hp = 60
	check(jet.id in Sorties._ready(s), "The Union can promise a jet exactly at its retreat line")
	jet.hp = jet.max_hp
	var a: Dictionary = ai.state.air
	a.ready = g.tick - 39 * 60
	Sorties.step(s, ai.state)
	check(ai.next_attack().is_empty(), "No attack during the first minute")
	check(s.aircraft[0].order.type == "patrol", "Keep the drone up")
	s.commander = null
	g.update(1)
	s.commander = ai
	Sorties.step(s, ai.state)
	var reported := {"size": 3, "by": "air", "in": 20, "pos": target.pos, "target": target.id}
	check(g.player.reading(spy).get("attack") == reported, "Investigate sees jets and Gunship")
	var invalid := ai.snapshot()
	invalid.air.flight.ids.append(invalid.air.flight.ids[0])
	check(not ai.restore(invalid), "Reject a duplicate aircraft in the saved flight")
	var raw := Save.capture(g)
	var twin := Save.restore(bytes_to_var(var_to_bytes(raw)), func(_g, _s): return Commander.new())
	check(twin != null and twin.rival.commander.next_attack() == reported, "Restore a pending raid")
	if not twin:
		return
	for second in 20:
		for game in [g, twin]:
			var brain = game.rival.commander
			game.rival.commander = null
			game.update(1)
			game.rival.commander = brain
			Sorties.step(game.rival, brain.state)
		reported["in"] -= 1
		check(ai.next_attack() == reported and twin.rival.commander.next_attack() == reported, "Countdown %d" % second)
	check(g.events.any(func(e): return e.type == "strike" and e.pos == target.pos and e.ids.size() == 2),
		"Pair dispatched through the strike command")
	check(s.aircraft[3].order.target == target.id and s.aircraft[3].order.type == "attack", "Gunship on the same objective")
	check(Save.capture(g) == Save.capture(twin), "Same state after departure")
	s.commander = null
	g.update(1)
	check(s.aircraft.all(func(u): return u.flight == "flying"), "Four aircraft in flight")
	for i in 35:
		g.update(1)
		Sorties.step(s, ai.state)
	check(g.events.filter(func(e): return e.type == "airborne" and e.kind == "jet").size() == 2,
		"Rearming cannot launch an unannounced pass")


func _single_jet() -> void:
	var f := _base("rival")
	var g: Game = f.g
	var s = f.s
	var b: Dictionary = f.b
	b.raising = 2
	g.finish_site(b)
	g.refresh(s, true)
	var ai := Commander.new("air", "small")
	ai.prepare(g, s)
	Commander.Air.train(s, [b], {}, ai.state)
	check(b.queue == ["drone"], "Small scouts first")
	g.update(12)
	Commander.Air.train(s, [b], {"drone": 1}, ai.state)
	check(b.queue == ["jet"], "Small buys a single Jet")
	g.update(78)
	var jet: Dictionary = s.aircraft[1]
	Commander.Air.train(s, [b], {"drone": 1, "jet": 1}, ai.state)
	check(not b.queue and not Sorties._ready(s), "Small stops at one Jet while larger wings need two")
	Commander.Air.train(s, [b], {"drone": 1, "jet": 2}, ai.state)
	check(not b.queue, "An inherited pair does not call for a Gunship on Small")
	var target := g.structure(g.player, "power", AT + Vector2(1000, 0))
	g.spawn(s, "scout", target.pos + Vector2(420, 0))
	g.refresh(s, true)
	g._observe()
	g.player.declare_war()
	ai._observe(g, s)
	ai.state.air.ready = g.tick - 40 * 60
	Sorties.step(s, ai.state)
	var reported := {"size": 1, "by": "air", "in": 20, "pos": target.pos, "target": target.id}
	for second in 20:
		check(ai.next_attack() == reported and jet.order.type != "attack", "Single Jet warning %d" % second)
		g.update(1)
		Sorties.step(s, ai.state)
		reported["in"] -= 1
	check(ai.next_attack() == reported and jet.order.type == "attack" and jet.order.target == target.id,
			"The single Jet attacks the announced target")


func _air_losses() -> void:
	var g := Game.new({"style": "air"})
	var s := g.rival
	var st: Dictionary = s.commander.state
	st.air = {"ready": 0}
	var pos: Vector2 = st.plan.apron
	var pair := [g.spawn(s, "jet", pos), g.spawn(s, "jet", pos + Vector2.RIGHT * 100)]
	var escort := g.spawn(s, "gunship", pos)
	Sorties.track(s, st.air)
	g.remove(pair[0])
	Sorties.track(s, st.air)
	check(not st.air.losses[0].closed, "One loss is not a pattern")
	g.remove(pair[1])
	Sorties.track(s, st.air)
	check(st.air.losses[0].closed and escort.order.type == "home", "Recall the survivor")
	check(s.commander.restore(s.commander.snapshot()), "Restore losses")
	st = s.commander.state
	g.tick += 3600
	var gun := g.structure(g.player, "skyguard", pos + Vector2.LEFT * 200)
	gun.working = true
	Fog.remember(s, gun)
	Sorties.step(s, st)
	check(not st.air.losses.is_empty(), "Stay out while the battery remains")
	g.remove(gun)
	g.refresh(g.player, true)
	g._observe()
	Sorties.step(s, st)
	check(st.air.losses.is_empty(), "Return after seeing the battery is gone")


func _column() -> void:
	var g := Game.new({"style": "armor"})
	var s := g.rival
	var ai: Commander = s.commander
	var at: Vector2 = ai.state.plan.apron
	var track := g.spawn(s, "flaktrack", at)
	var tank := g.spawn(s, "tank", at + Vector2.UP * 120)
	var target := g.find(g.player.hq)
	Fog.remember(s, target)
	g.player.declare_war()
	ai._send([tank.id, track.id], target.id, target.pos)
	ai._dispatch(s)
	check(tank.order.type == "attack" and tank.order.target == target.id, "The Track cannot cancel the tank attack")
	check(track.order.type == "guard" and track.moving, "Cover the last stretch of the approach")
	var gun := g.structure(g.player, "skyguard", at + Vector2.UP * 430)
	gun.working = true
	Fog.remember(s, gun)
	s.scouted[gun.id].kind = "pack_missiles"
	check(Sorties._risk([s.scouted[gun.id]], at, gun.pos) == 10, "An extension missile battery still closes the flight path")
	check(gun.id not in Base.ground_guns(s).map(func(b): return b.id), "Skyguards cannot block a ground advance")


func _overlap() -> void:
	var g := Game.new({"style": "air", "rival_size": "large"})
	var s := g.rival
	var st: Dictionary = s.commander.state
	s.credits = 5000
	g.structure(s, "radar", AT)
	g.structure(s, "power", AT + Vector2(250, 0))
	g.refresh(s, true)
	st.air = {"field": true}
	var gun: Dictionary = s.buildings[7]
	st.plan.retire = [gun.pos]
	st.started.erase(gun.pos)
	var site := {"kind": "airfield", "pos": gun.pos + Vector2(12, 0), "radius": Commander.Buildings.spec("airfield").radius}
	st.plan.sites = [st.plan.sites[0], site]
	check(s.problem("airfield", site.pos) == "Site occupied", "A retired gun clips the runway")
	for second in 120:
		Base.service(s, st.plan)
	Commander.Industry.step(s, st)
	check(g.find(gun.id).is_empty() and s.buildings.any(func(b): return b.kind == "airfield"),
		"Clear the entire footprint even with free lots left")


func _repeated_passes() -> void:
	var g := Game.new({"style": "armor", "rival_size": "medium"})
	var s := g.rival
	var ai: Commander = s.commander
	var plant: Dictionary = s.buildings[1]
	g.spawn(g.player, "jet", plant.pos)
	g.spawn(g.player, "jet", plant.pos + Vector2(90, 0))
	ai._observe(g, s)
	plant.hp -= 100
	ai._observe(g, s)
	g.tick += 15
	plant.hp -= 100
	ai._observe(g, s)
	check(not ai.state.air.has("protection"), "Several bombs can come from one pass")
	check(ai.restore(ai.snapshot()), "Remember the first pass across a save")
	g.tick += 1800
	plant.hp -= 100
	ai._observe(g, s)
	check(ai.state.air.get("protection") == plant.pos, "Protect the repeatedly bombed site")
	while ai.state.plan.pending:
		Base.advance(ai.state.plan)
	var guns: Array = ai.state.plan.sites.filter(func(b): return b.kind == "skyguard")
	check(guns.size() == 2 and guns.any(func(b): return Terrain.distance(b.pos, plant.pos) < 800),
		"Reserve an in-range battery within the building cap")
	g.tick += 1800
	plant.hp -= 100
	ai._observe(g, s)
	check(ai.state.plan.sites.size() <= 14 and not ai.state.plan.pending, "Do not add another battery on every hit")
	check(ai.restore(ai.snapshot()), "Restore the protected lot and both batteries")


func _inherited() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/twin-lakes.json").data))
	var make := func(_g, _s): return Commander.new()
	for version in ["011", "012", "013"]:
		var file := FileAccess.open("res://tests/fixtures/skirmish-%s/late.iv" % version, FileAccess.READ)
		var g := Save.restore(bytes_to_var(file.get_buffer(file.get_32())), make)
		check(g != null and g.rival.commander != null, "Restore the released 0.%s commander" % version.substr(1))
		if not g:
			continue
		g.update(2)
		var st: Dictionary = g.rival.commander.state
		check(not st.has("sea"), "An inland save keeps its inland orders")
		check(st.air.field and (st.plan.sites.any(func(site): return site.kind == "airfield") or "airfield" in st.plan.pending),
			"Plan a runway after loading the old battle")
		var saved := Save.capture(g)
		var restored := Save.restore(bytes_to_var(var_to_bytes(saved)), make)
		check(restored != null and Save.capture(restored) == saved, "Reopen the upgraded battle with the same plan")
