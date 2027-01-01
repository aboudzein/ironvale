extends SceneTree
const Save = preload("res://game/skirmish/save.gd")
const Game = preload("res://game/skirmish/skirmish.gd")
const Terrain = preload("res://game/terrain.gd")
const Weapon = preload("res://game/skirmish/jobs/weapon.gd")
const Save = preload("res://game/skirmish/save.gd")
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
	for owner in ["player", "rival"]:
		_bunker(owner)
		_cover(owner)
		_repairs(owner)
		_capture(owner)
		_gate(owner)
		_return(owner)
		_interrupted(owner)
		_repair_queue(owner)
		_depot_reserve(owner)
		_refit(owner)
	print("Skirmish service: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _bunker(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var b := g.structure(s, "bunker", AT)
	var a := g.spawn(s, "rifle", AT - Vector2(220, 0))
	var c := g.spawn(s, "rocket", AT + Vector2(0, 120))
	var d := g.spawn(s, "rifle", AT + Vector2(0, -300))
	var foe := g.spawn(g.enemy(owner), "tank", AT + Vector2(230, 0))
	for side in g.sides:
		g.refresh(side, true)
	check(s.enter([a.id, c.id], b.id) == "" and s.enter([d.id], b.id) != "", "Reserve two seats")
	check(s.enter([s.vanguard], b.id) != "", "No armored passengers")
	g.update(2)
	check(b.garrison == [a.id, c.id] and a.inside == b.id and not a.moving, "Arrive inside")
	check(s.move([a.id], AT) != "", "No orders through walls")
	s.declare_war()
	g.update(Game.TICK)
	check(foe.hp == 229 and b.hp == 1973 and a.hp == a.max_hp, "Squad weapons, range bonus and cover")
	check(s.leave(b.id) == "" and not c.inside and a.pos != c.pos, "Disembark")
	s.orders.change("auto/toggle")
	s.orders.change("auto/fill")
	g.update(3)
	check(b.garrison.size() == 2, "Automatic occupancy")
	Weapon.hit(g, b, b.hp, foe.id)
	Weapon.resolve(g)
	check(not a.inside and not c.inside and a.hp > 0 and c.hp > 0, "Survivors escape")


func _repairs(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var b := g.structure(s, "power", AT)
	var e := g.spawn(s, "engineer", AT + Vector2(200, 0))
	g.refresh(s, true)
	b.hp -= 800
	s.credits = 1000
	check(s.repair(b.id) == "", "Request a crew")
	g.update(1)
	check(b.hp == 805 and b.mending, "HQ repairs at five per second")
	check(s.mend([e.id], b.id) == "", "Send an engineer")
	g.update(3)
	check(b.hp > 840 and b.mending, "Engineer approaches then repairs")
	g.update(32)
	check(b.hp == b.max_hp and not b.mending and s.credits == 1000 + s.earned - 75, "Proportional building cost")
	for site in s.buildings:
		if site.kind == "refinery":
			s.switch(site.id)
	var depot := g.structure(s, "depot", AT + Vector2(420, 0))
	var patients := []
	for i in 3:
		var u := g.spawn(s, "tank", depot.pos + Vector2.from_angle(i * TAU / 3) * 160 / Terrain.GROUND)
		u.hp = 1
		patients.append(u)
	g.refresh(s, true)
	s.alloy = 0
	g.update(0.2)
	check(patients[0].hp == 1, "No alloy")
	s.alloy = 30
	g.update(0.2)
	check(patients[0].hp == 11 and patients[1].hp == 11 and patients[2].hp == 1, "Two bays")
	s.switch(depot.id)
	g.update(0.2)
	check(not patients[0].mending and patients[0].hp == 11, "Power cut")
	s.switch(depot.id)
	depot.raising = 3
	g.finish_site(depot)
	g.refresh(s, true)
	b.hp -= 100
	var credits: int = s.credits - s.earned
	var alloy := s.alloy
	g.update(6)
	check(b.hp == b.max_hp and patients.all(func(u): return u.hp == u.max_hp), "Building circle and extra bays")
	check(credits - (s.credits - s.earned) == 669 and alloy - s.alloy == 9, "Vehicle and building bills")
	var scout := g.spawn(s, "scout", depot.pos + Vector2(0, 160) / Terrain.GROUND)
	scout.hp = 1
	s.alloy = 1
	g.refresh(s, true)
	g.update(3.2)
	check(scout.hp == scout.max_hp and s.alloy == 0, "Finish already paid repair pulses")


func _capture(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var enemy := g.enemy(owner)
	var b := g.structure(enemy, "factory", AT)
	var e := g.spawn(s, "engineer", AT - Vector2(250, 0))
	for side in g.sides:
		g.refresh(side, true)
	check(enemy.train(b.id, "scout") == "", "Opponent starts production")
	b.hp = 1000
	s.declare_war()
	check(s.capture([e.id], b.id) != "" and s.capture([e.id], enemy.hq) != "", "Strict capture threshold")
	b.hp -= 1
	check(s.capture([e.id], b.id) == "", "Approach enemy site")
	g.update(2)
	check(g.find(b.id).owner == s.id and b.style == ("vale" if s == g.player else "cinder"), "Same site changes hands")
	check(not g.find(e.id) and b.queue.is_empty() and enemy.crew_used == 0, "Spend squad, release crew")
	check(b in s.buildings and b not in enemy.buildings and s.train(b.id, "scout") == "", "Operate captured producer")


func _return(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	g.structure(s, "depot", AT)
	g.structure(s, "barracks", AT + Vector2(0, 400))
	var tank := g.spawn(s, "tank", AT - Vector2(420, 0))
	var rifle := g.spawn(s, "rifle", AT + Vector2(-420, 400))
	var home: Vector2 = tank.pos
	var post: Vector2 = rifle.pos
	g.refresh(s, true)
	tank.hp = 70
	rifle.hp = 40
	s.orders.change("auto/toggle")
	s.orders.change("auto/reserve/0")
	g.update(1)
	check(tank.retreating and rifle.retreating and tank.order.target != rifle.order.target, "Seek matching repair stations")
	g.update(16)
	check(not tank.retreating and tank.hp == tank.max_hp and tank.pos == home, "Armor returns to post")
	check(not rifle.retreating and rifle.hp == rifle.max_hp and rifle.pos == post, "Infantry returns to post")


func _refit(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var tank := g.spawn(s, "tank", AT)
	var rifle := g.spawn(s, "rifle", AT + Vector2(120, 0))
	g.refresh(s, true)
	check(s.refit(s.vanguard) != "" and s.refit(rifle.id) != "", "Vehicle refits only")
	check(s.refit(tank.id) == "" and s.credits == 625 and s.alloy == 9, "First refit cost")
	g.update(2)
	check(tank.refitting and is_equal_approx(tank.refit_progress, 0.5) and s.move([tank.id], AT) != "", "Busy refit")
	g.update(2)
	check(tank.level == 2 and tank.damage == 49 and s.refit(tank.id) == "" and s.alloy == 3, "Second refit")
	g.update(6)
	check(tank.level == 3 and tank.damage == 61 and tank.range == 372 and s.refit(tank.id) != "", "Final mark")


func _cover(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var b := g.structure(s, "bunker", AT)
	var rifle := g.spawn(s, "rifle", AT - Vector2(110, 0))
	var rocket := g.spawn(s, "rocket", AT + Vector2(110, 0))
	var tank := g.spawn(g.enemy(owner), "tank", AT + Vector2(240, 0))
	for side in g.sides:
		g.refresh(side, true)
	check(s.enter([rifle.id, rocket.id], b.id) == "", "Enter under fire")
	g.update(1)
	tank.order = {"type": "attack", "target": rifle.id, "pos": rifle.pos}
	s.declare_war()
	Weapon.step(g)
	check(rifle.hp == rifle.max_hp and b.hp < b.max_hp, "Focus fire cannot bypass cover")
	Weapon.hit(g, rifle, rifle.hp, tank.id)
	Weapon.resolve(g)
	check(b.garrison == [rocket.id], "Remove a casualty from its seat")
	check(Save.restore(Save.capture(g)) != null,
			"Garrison still restores")
	if b.garrison == [rocket.id]:
		Weapon.hit(g, b, b.hp, tank.id)
		Weapon.resolve(g)
		check(not rocket.inside and not g.find(b.id), "Surviving squad escapes")


func _gate(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var enemy := g.enemy(owner)
	var gate := g.structure(s, "gate", AT)
	var tank := g.spawn(s, "tank", AT)
	g.refresh(s, true)
	check(s.switch(gate.id) == "" and s.move([tank.id], AT + Vector2(0, 240)) == "", "Drive out after shutdown")
	g.update(4)
	check(s.switch(gate.id) == "" and s.move([tank.id], AT) == "", "Park in reopened gate")
	g.update(5)
	check(Terrain.distance(tank.pos, AT) < 1, "Parked on gate")
	var engineer := g.spawn(enemy, "engineer", AT - Vector2(0, 90))
	g.refresh(enemy, true)
	gate.hp = 200
	s.declare_war()
	check(enemy.capture([engineer.id], gate.id) == "", "Capture occupied gate")
	g.update(2)
	check(gate.owner == enemy.id and s.move([tank.id], AT + Vector2(0, 240)) == "", "Drive out after capture")
	check(Save.restore(Save.capture(g)) != null, "Save as tank leaves captured gate")


func _interrupted(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var depot := g.structure(s, "depot", AT)
	var post := AT - Vector2(790, 0)
	var tank := g.spawn(s, "tank", post)
	g.refresh(s, true)
	tank.hp = 60
	s.orders.change("auto/enabled/on")
	s.orders.change("auto/reserve/0")
	g.update(3)
	check(tank.retreating and tank.post == post, "En route to a working depot")
	s.switch(depot.id)
	g.update(0.5)
	check(not tank.retreating and tank.moving and tank.post == post, "A blackout sends the vehicle back to its post")
	s.switch(depot.id)
	var copy := Save.restore(bytes_to_var(var_to_bytes(Save.capture(g))))
	check(copy != null, "Save an interrupted retreat")
	if copy:
		g.events.clear()
		g.update(10)
		copy.update(10)
		check(g.events == copy.events and Save.capture(g) == Save.capture(copy), "Replay 600 ticks after a blackout")
	g.update(30)
	check(tank.hp == tank.max_hp and tank.pos == post, "Retry repairs and return to the original post")
	tank.hp = 60
	g.update(3)
	Weapon.hit(g, depot, depot.hp, g.enemy(owner).hq)
	Weapon.resolve(g)
	g.update(10)
	check(not tank.retreating and tank.pos == post and tank.post == post, "Return after the only station is destroyed")


func _repair_queue(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var first := g.structure(s, "power", AT)
	var second := g.structure(s, "power", AT + Vector2(300, 0))
	g.refresh(s, true)
	first.hp -= 200
	second.hp -= 200
	s.orders.change("auto/enabled/on")
	s.orders.change("auto/repair/on")
	s.orders.change("auto/reserve/5000")
	s.credits = 500
	s.repair(first.id, true)
	s.repair(second.id)
	g.update(0.2)
	check(first.hp == 1400 and second.hp == 1401, "Manual repair bypasses a blocked automatic request")
	s.credits = 6000
	g.update(0.2)
	check(first.hp == 1400 and second.hp == 1402, "Serve the manual request before an affordable automatic one")
	var hq: Dictionary = g.find(s.hq)
	hq.hp -= 2
	s.repair(hq.id, true)
	s.credits = 0
	g.update(0.2)
	check(hq.hp == hq.max_hp - 1, "An unpaid manual job does not stop a free HQ repair")


func _depot_reserve(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var depot := g.structure(s, "depot", AT)
	depot.raising = 3
	g.finish_site(depot)
	var plant := g.structure(s, "power", AT + Vector2(300, 0))
	g.refresh(s, true)
	plant.hp = 200
	s.orders.change("auto/enabled/on")
	s.orders.change("auto/repair/on")
	s.orders.change("auto/reserve/3000")
	s.credits = 1000
	g.update(2)
	check(depot.working and plant.auto_repair and plant.hp == 200 and s.credits == 1000 + s.earned,
			"Level three building repairs respect the standing reserve")
	s.repair(plant.id)
	g.update(1)
	check(plant.hp == 225, "Explicit repair can authorize the depot to spend the reserve")
