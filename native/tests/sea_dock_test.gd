extends "res://tests/skirmish_sea_test.gd"


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	for owner in ["player", "rival"]:
		_queue(owner)
		_retreat(owner)
		_crossing_repairs(owner)
		_loss(owner)
	_capture()
	_launches()
	_clear_quay()
	print("Slip repairs: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _yard(g: Game, s) -> Dictionary:
	var west: bool = s == g.player
	var b := g.structure(s, "shipyard", WEST if west else EAST, 0 if west else PI)
	g.refresh(s, true)
	return b


func _queue(owner: String) -> void:
	var g := _bay()
	var s := g.side(owner)
	var b := _yard(g, s)
	var slip := Harbor.slip(b.pos, b.angle)
	var first := g.spawn(s, "frigate", slip)
	var next := g.spawn(s, "lander", slip + Vector2(0, 200))
	first.hp = 320
	next.hp = 220
	g.refresh(s, true)
	check(not s.repair(first.id) and not s.repair(next.id) and not s.repair(first.id)
			and b.dock == [first.id, next.id], "Queue orders are stable and unique")
	g.update(4)
	check(first.mending and first.hp > 320 and next.hp == 220 and next.why == Game.Dock.WAIT, "Only the first hull is serviced")
	check(Terrain.distance(first.pos, slip) >= first.radius + 64 and Terrain.distance(next.pos, slip) >= next.radius + 64,
			"Both ships keep clear of launches")
	var cash := s.credits
	var metal := s.alloy
	var before: int = first.hp
	s.switch(b.id)
	g.update(0.4)
	check(first.hp == before and not first.mending and first.why == "Switched off", "No work without power")
	s.switch(b.id)
	g.update(0.2)
	check(first.hp == before + 10 and s.credits == cash - Game.Mend._cost(1400, before, 700, 10)
			and s.alloy == metal - Game.Mend._cost(16, before, 700, 10), "Use the same cumulative bill as a Depot")
	var raw := Save.capture(g)
	var copy := Save.restore(raw)
	check(copy != null and raw == Save.capture(copy), "Restore the entire dock queue")
	if not copy:
		return
	g.events.clear()
	g.update(18)
	copy.update(18)
	check(first.hp == 700 and next.hp == 450 and not b.dock and g.events == copy.events
			and Save.capture(g) == Save.capture(copy), "Finish and release both ships in order after a save")
	first.hp -= 1
	s.credits = 0
	check(not s.repair(first.id), "Repair a scratch")
	# The frigate has to sail back to the quay before it gets its bill.
	for tick in 360:
		s.credits = 0
		g.update(Game.TICK)
		if first.why:
			break
	check(first.why == "Repairs wait for credits", "Show the unpaid bill")
	check(not s.move([first.id], Vector2(2500, 2730)) and not b.dock and not first.why and not first.retreating,
			"Manual sailing leaves an unpaid repair immediately")


func _retreat(owner: String) -> void:
	var g := _bay()
	var s := g.side(owner)
	var b := _yard(g, s)
	var pos := Vector2(2180 if s == g.player else 3020, 2190)
	var u := g.spawn(s, "boat", pos)
	g.refresh(s, true)
	u.hp = 25
	s.orders.enabled = true
	s.orders.retreat = 40
	g.update(1)
	check(u.retreating and u.order.type == "repair" and u.order.target == b.id and s.move([u.id], pos) != "", "Retreat below the line")
	g.update(16)
	check(not b.dock and not u.retreating and u.hp == u.max_hp and Terrain.distance(pos, u.pos) < 1, "Return to the post")
	s.switch(b.id)
	u.hp = 25
	check(s.repair(u.id) == Game.Dock.NO_YARD, "Cannot order repairs at a dark Shipyard")
	g.update(1)
	check(u.why == Game.Dock.NO_YARD, "Explain a failed retreat")
	s.switch(b.id)
	var craft := g.spawn(s, "lander", pos + Vector2(0, 100))
	craft.hp = 40
	g.refresh(s, true)
	check(not s.repair(craft.id) and s.load(craft.id, [s.vanguard]) and s.unload(craft.id, pos)
			and craft.id in b.dock and craft.retreating, "Boarding and landing respect the retreat line")


func _crossing_repairs(owner: String) -> void:
	var g := _bay()
	var s := g.side(owner)
	var west := owner == "player"
	var yard := g.structure(s, "shipyard", Vector2(WEST.x if west else EAST.x, 2270), 0 if west else PI)
	var craft := g.spawn(s, "lander", Vector2(1900 if west else 3250, 2870))
	var tank := g.spawn(s, "tank", Vector2(1400 if west else 3800, 2870))
	g.refresh(s, true)
	s.orders.enabled = true
	check(not s.load(craft.id, [tank.id]), "Board before setting out")
	g.update(9)
	check(not s.unload(craft.id, Vector2(3450 if west else 1700, 2870)), "Set a course for the far shore")
	var home := Save.restore(Save.capture(g))
	if not home:
		check(false, "Save before the crossing")
		return
	var near: Dictionary = home.find(craft.id)
	near.hp = 25
	home.update(1)
	check(near.retreating and near.aboard == [tank.id], "Turn back with passengers when the berth is nearer")
	g.update(7)
	craft.hp = 25
	g.update(1)
	check(craft.order.type == "unload" and craft.aboard == [tank.id] and not yard.dock, "Finish the shorter crossing first")
	var copy := Save.restore(Save.capture(g))
	if not copy:
		check(false, "Save the wounded craft on its way to the beach")
		return
	var manual := Save.restore(Save.capture(g))
	check(not manual.side(owner).repair(craft.id) and manual.find(craft.id).retreating, "Manual repairs override the landing")
	g.events.clear()
	g.update(6)
	copy.update(6)
	check(not craft.aboard and not tank.inside and craft.retreating and yard.dock == [craft.id], "Unload before returning for repairs")
	check(g.events == copy.events and Save.capture(g) == Save.capture(copy), "Resume the same landing and return after a save")


func _loss(owner: String) -> void:
	var g := _bay()
	var s := g.side(owner)
	var b := _yard(g, s)
	var slip := Harbor.slip(b.pos, b.angle)
	var u := g.spawn(s, "boat", slip)
	u.hp = 20
	g.refresh(s, true)
	check(not s.repair(u.id) and not s.train(b.id, "boat") and s.sell(b.id) != "", "Cancel production before selling the yard")
	b.progress[0] = 1.0
	g.update(0.9)
	check(s.ships.size() == 2 and u.retreating and not b.queue, "Launch while the repair crew is busy")
	check(not s.sell(b.id) and not u.retreating and not u.moving and not b.dock and u.why, "Sell with a repair alongside")
	b = _yard(g, s)
	check(not s.repair(u.id) and not s.train(b.id, "boat"), "New yard takes over")
	Weapon.hit(g, b, b.hp, g.enemy(owner).hq)
	Weapon.resolve(g)
	check(not u.retreating and not b.dock and s.ships.size() == 2 and Save.restore(Save.capture(g)) != null,
			"Collapse releases repairs without finishing production")


func _capture() -> void:
	var g := _bay()
	var b := _yard(g, g.player)
	var ship := g.spawn(g.player, "boat", Harbor.slip(b.pos, b.angle))
	ship.hp -= 10
	var squad := g.spawn(g.rival, "engineer", b.pos - Vector2(146, 0))
	for s in g.sides:
		g.refresh(s, true)
	b.hp = 50
	g.rival.declare_war()
	check(not g.player.repair(ship.id) and not g.rival.capture([squad.id], b.id), "Order a takeover while repairing")
	g.update(Game.TICK)
	check(b.owner == "rival" and not b.dock and not ship.retreating and ship.owner == "player", "A captured yard does not take the ships")


func _launches() -> void:
	var g := _bay()
	var s := g.player
	for i in 4:
		g.structure(s, "district", WEST - Vector2(670, i * 180))
	var yard := _yard(g, s)
	yard.raising = 3
	g.finish_site(yard)
	g.refresh(s, true)
	for i in 16:
		var kind: String = ["boat", "frigate", "lander", "submarine"][i % 4]
		if s.train(yard.id, kind):
			break
		yard.progress[0] = 1.0
		g.update(6)
		if yard.queue:
			break
	check(s.ships.size() == 16 and not yard.wait, "Launch sixteen ships without a rally point")


func _clear_quay() -> void:
	var g := _bay()
	var s := g.player
	var b := _yard(g, s)
	for kind in ["boat", "frigate", "lander", "submarine"]:
		var ship := g.spawn(s, kind, Vector2(2150, 2150 + 90 * s.ships.size()))
		ship.hp -= 60
		check(not s.repair(ship.id), "Request manual repairs for " + kind)
	g.update(45)
	check(not b.dock and s.ships.all(func(u): return u.hp == u.max_hp and not u.moving and not u.why),
			"All four manual repairs finish")
	for ship in s.ships:
		for other in s.ships:
			if ship.id < other.id:
				check(Terrain.distance(ship.pos, other.pos) >= ship.radius + other.radius,
						"Repaired ships settle in different places")
