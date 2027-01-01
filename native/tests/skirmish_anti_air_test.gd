extends "res://tests/skirmish_air_test.gd"


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	_weapons()
	_bursts()
	_cadence()
	_missiles()
	_swarm()
	_warning()
	_priorities()
	print("Skirmish air defense: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _weapons() -> void:
	var g := Game.new()
	var s := g.player
	var target := g.spawn(g.rival, "gunship", AT)
	var opposite := g.spawn(g.rival, "jet", AT)
	var guns := []
	var gunship := g.spawn(s, "gunship", AT - Vector2(200, 0))
	for kind in Game.Buildings.ids():
		if Game.Buildings.spec(kind).jobs.has("weapon"):
			guns.append(g.structure(s, kind, AT - Vector2(222, 0) / Terrain.GROUND))
	for kind in Game.Units.ids():
		var spec := Game.Units.spec(kind)
		if spec.damage and spec.layer == "ground":
			guns.append(g.spawn(s, kind, AT - Vector2(100, 0) / Terrain.GROUND))
	g.refresh(s, true)
	g.refresh(g.rival, true)
	for flight in ["parked", "rolling", "flying", "landing"]:
		var up: bool = flight in ["flying", "landing"]
		target.flight = flight
		target.armor = "air" if up else "light"
		opposite.flight = "parked" if up else "flying"
		opposite.armor = "light" if up else "air"
		# Keep the opposite layer in splash range, but out of target
		# selection until the shot is fired.
		g.index_field(g.rival)
		for gun in guns:
			var mobile: bool = gun.has("order")
			var stats: Dictionary = gun if mobile else gun.stats
			target.hp = target.max_hp
			opposite.hp = 0
			var t := Weapon._choose(g, gun, stats, mobile)
			opposite.hp = opposite.max_hp
			var allowed: bool = ("air" if up else "ground") in stats.aims
			check((t == target) == allowed, "%s targets %s" % [gun.kind, flight])
			if not t:
				continue
			if gun.has("bursts"):
				gun.bursts = 0
			Weapon._fire(g, gun, t, stats, mobile)
			for shot in g.shots:
				if shot.has("homing"):
					shot.pos = target.pos
					Weapon.Air.advance(g, shot, {})
				else:
					Weapon._impact(g, shot)
			g.shots.clear()
			check(target.hp < target.max_hp and opposite.hp == opposite.max_hp, "%s stays in layer on %s" % [gun.kind, flight])
		target.hp = target.max_hp
		gunship.cooldown = 0.0
		Game.Flight._engage(g, gunship, target, AT)
		check((target.hp < target.max_hp) == (not up), "Gunship rockets against " + flight)
		var before: int = target.hp
		Weapon._impact(g, {"side": s.id, "weapon": "bomb", "id": s.hq, "damage": 100, "splash": 55, "to": AT})
		check((target.hp < before) == (not up), "Bomb against " + flight)


func _priorities() -> void:
	var g := Game.new()
	var drone := g.spawn(g.rival, "drone", AT)
	var jet := g.spawn(g.rival, "jet", AT)
	var rifle := g.spawn(g.player, "rifle", AT)
	var rocket := g.spawn(g.player, "rocket", AT)
	g.structure(g.rival, "factory", AT)
	g.refresh(g.rival, true)
	check(Weapon._choose(g, rifle, rifle, true) == jet, "Armed aircraft before drone and building")
	var tank := g.spawn(g.rival, "tank", AT)
	g.refresh(g.rival, true)
	check(Weapon._choose(g, rifle, rifle, true) == tank and Weapon._choose(g, rocket, rocket, true) == jet, "Each layer in preference order")
	jet.hp = 0
	check(Weapon._choose(g, rocket, rocket, true) == drone, "Rocket prefers drones over ground")


func _bursts() -> void:
	var g := Game.new()
	var gun := g.structure(g.player, "flak", AT)
	var jet := g.spawn(g.rival, "jet", AT)
	var drone := g.spawn(g.rival, "drone", AT)
	g.refresh(g.rival, true)
	for i in 2:
		Weapon._fire(g, gun, jet, gun.stats, false)
	check(gun.bursts == 2 and jet.hp == 215 and drone.hp == 35, "Every second fast burst goes wide")
	var wide: Dictionary = g.events.back()
	check(wide.kind == "flak" and wide.wide and wide.height == 1.0 and wide.to != jet.pos, "Trailing burst position")
	Weapon._fire(g, gun, drone, gun.stats, false)
	check(drone.hp == 10 and gun.bursts == 2, "Slower aircraft take every burst")


func _missiles() -> void:
	var f := _base("rival")
	var g: Game = f.g
	var jet := g.spawn(g.rival, "jet", AT)
	Pads.bind(jet, f.b, 0)
	var gun := g.structure(g.player, "skyguard", AT + Vector2(720, 0) / Terrain.GROUND)
	g.refresh(g.player, true)
	g.refresh(g.rival, true)
	check(not Weapon._choose(g, gun, gun.stats, false), "Long range needs spotting")
	g.structure(g.player, "radar", gun.pos + Vector2(200, 0))
	g.structure(g.player, "power", gun.pos + Vector2(500, 0))
	g.refresh(g.player, true)
	check(not g.player.sees(AT) and Weapon._choose(g, gun, gun.stats, false) == jet, "Fire on radar contact")
	g.player.declare_war()
	g.rival.move([jet.id], AT + Vector2(0, 1200))
	g.update(Game.TICK)
	check(g.shots.size() == 1 and g.shots[0].homing == jet.id, "Launch at the jet")
	var before: Vector2 = g.shots[0].to
	g.update(0.15)
	check(g.shots[0].to == jet.pos and jet.pos != before, "Follow the moving aircraft")
	g = _twin(g, "missile in flight")
	jet = g.find(jet.id)
	Game.Flight._park(g, jet, g.find(jet.home))
	jet.order.type = "hold"
	g.update(1)
	check(not g.shots and jet.hp == jet.max_hp, "Landing sheds a missile")


func _swarm() -> void:
	var g := Game.new()
	var gun := g.structure(g.player, "skyguard", AT)
	g.structure(g.player, "power", AT - Vector2(250, 0))
	for i in 10:
		g.spawn(g.rival, "drone", AT + Vector2(250, i))
	for s in g.sides:
		g.refresh(s, true)
	for i in 160:
		Weapon.step(g)
	check(g.rival.aircraft.size() == 6 and gun.rounds == 0 and gun.cooldown > 9, "Ten drones empty a pod")
	var left: float = gun.cooldown
	g.player.switch(gun.id)
	for i in 120:
		Weapon.step(g)
	check(left == gun.cooldown, "No reload without power")
	g.player.switch(gun.id)
	for i in 600:
		Weapon.step(g)
	check(gun.rounds == 3 and g.rival.aircraft.size() == 5, "Resume and fire a fresh pod")
	for i in 3:
		g.structure(g.player, "skyguard", gun.pos)
	g.structure(g.player, "power", gun.pos)
	g.refresh(g.player, true)
	Weapon.step(g)
	check(g.shots.size() == 3 and g.shots[0].homing != g.shots[1].homing and g.shots[1].homing != g.shots[2].homing, "Share missiles already in flight")


func _warning() -> void:
	var g := Game.new()
	var site := g.structure(g.player, "factory", AT)
	var u := g.spawn(g.rival, "jet", AT + Vector2(2550, 0) / Terrain.GROUND)
	g.events.clear()
	Weapon.Air.listen(g, g.player, g.rival)
	check(g.events == [{"type": "alert", "side": "player", "kind": "air", "pos": AT, "id": site.id}], "Siren reveals only the nearest site")
	g.tick += 2000
	Weapon.Air.listen(g, g.player, g.rival)
	g.tick += 1800
	Weapon.Air.listen(g, g.player, g.rival)
	check(g.events.size() == 2, "No repeat before 30 quiet seconds")
	g.tick += 1801
	Weapon.Air.listen(g, g.player, g.rival)
	check(g.events.size() == 3 and not g.player.sees(u.pos), "Siren after 30 quiet seconds under fog")


func _cadence() -> void:
	var g := Game.new()
	var gun := g.structure(g.player, "flak", AT)
	gun.raising = 2
	g.finish_site(gun)
	g.structure(g.player, "power", AT - Vector2(225, 0))
	var target := g.spawn(g.rival, "gunship", AT)
	for side in g.sides:
		g.refresh(side, true)
	for i in 91:
		Weapon.step(g)
	check(target.hp == target.max_hp - 5 * 25, "Five bursts from tick zero through tick 90")
