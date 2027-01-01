extends "res://tests/skirmish_sea_test.gd"


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	_two_crews()
	_firing_line()
	_berths()
	_sub()
	_flotilla()
	print("Coast orders: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _separate(group: Array) -> bool:
	for a in group:
		for b in group:
			if a.id < b.id and Terrain.distance(a.pos, b.pos) < a.radius + b.radius:
				return false
	return true


func _two_crews() -> void:
	var g := _bay()
	var s := g.player
	var men := []
	var craft := []
	for i in 2:
		var ship := g.spawn(s, "lander", Vector2(1900, 2870 - i * 370))
		craft.append(ship)
		var team := []
		for kind in ["tank", "rifle", "siege", "engineer"]:
			var u := g.spawn(s, kind, Vector2(1400, 2650 + men.size() * 75))
			team.append(u.id)
			men.append(u)
		g.refresh(s, true)
		check(not s.load(ship.id, team), "Board a full craft")
	g.update(25)
	for ship in craft:
		check(ship.aboard.size() == 4 and not s.unload(ship.id, Vector2(3600, 2900)), "Choose the same beach")
	g.update(30)
	check(men.all(func(u): return not u.inside and u.pos.x > 3000) and _separate(men), "Eight separate footprints")


func _firing_line() -> void:
	var g := Game.new({"commander": false})
	var rig := g.structure(g.rival, "offshore", Terrain.DEPOSITS[0])
	var tanks := []
	for i in 8:
		tanks.append(g.spawn(g.player, "tank", Vector2(1300 + i % 4 * 100, 1500 - floori(i / 4.0) * 100)))
	g.spawn(g.player, "boat", rig.pos + Vector2(240, 0))
	for s in g.sides:
		g.refresh(s, true)
	g.player.declare_war()
	g.update(Game.TICK)
	var issue := g.player.attack(tanks.map(func(t): return t.id), rig.id)
	check(not issue, "Order a column against a rig " + issue)
	for i in 10:
		rig.hp = rig.max_hp
		g.update(1)
	var waiting := tanks.filter(func(t): return Terrain.distance(t.pos, rig.pos) > t.range)
	check(waiting and waiting.size() < tanks.size() and waiting.all(func(t): return t.why == Game.Movement.WAITING), "Explain waiting behind the front rank")
	var copy := Save.restore(Save.capture(g))
	check(copy != null and waiting.all(func(t): return copy.find(t.id).why == t.why), "Keep the reason on load")


func _berths() -> void:
	var g := _bay()
	var fleet := []
	var p := Vector2(2360, 2920)
	for i in 6:
		var ship := g.spawn(g.player, "frigate", p + Vector2(35 * i, 0))
		ship.order = {"type": "attack", "target": g.rival.hq, "pos": p}
		fleet.append(ship)
	g.refresh(g.player, true)
	g.player.declare_war()
	# The last contact was here but the moving target has gone.
	for ship in fleet:
		ship.order.target = g._next_id + 10
	g.update(5)
	check(fleet.all(func(u): return u.order.type == "hold" and not u.moving) and _separate(fleet), "Spread out after contact is lost")
	var target := g.spawn(g.rival, "lander", Vector2(3200, 2920))
	g.refresh(g.rival, true)
	var plans := {}
	for u in fleet:
		Game.Movement.chase(g, u, target, plans)
	for u in fleet:
		check(not u.moving or not Game.Movement._taken(g.player, u, u.destination), "Chasing ships keep their berths")


func _sub() -> void:
	var g := _bay()
	var sub := g.spawn(g.player, "submarine", Vector2(2220, 2900))
	var hull := g.spawn(g.rival, "lander", Vector2(2519, 2900))
	sub.order = {"type": "attack", "target": hull.id, "pos": hull.pos}
	for team in g.sides:
		g.refresh(team, true)
	var plan := Game.Movement.assault(g, sub, hull)
	check(plan.get("why", "") != Game.Movement.SPOTTER, "A submarine never asks for a spotter")


func _flotilla() -> void:
	var g := _bay()
	var s := g.player
	var foe := g.rival
	var craft := g.spawn(s, "lander", Vector2(2080, 2850))
	var sub := g.spawn(s, "submarine", craft.pos + Vector2(150, 0))
	var station := g.structure(foe, "satellite", EAST + Vector2(500, 850))
	var dome := g.structure(s, "bastion", WEST + Vector2(-200, 930))
	for team in g.sides:
		g.structure(team, "reactor", g.find(team.hq).pos + Vector2(0, 600))
		g.refresh(team, true)
	check(not foe.scan(station.id, craft.pos) and foe.shows(craft) and not foe.shows(sub), "Scan is no sonar")
	check(not s.protect(dome.id, craft.pos, [craft.id]), "Shield a ship")
	for kind in ["rifle", "tank", "engineer", "rocket"]:
		var u := g.spawn(s, kind, craft.pos)
		craft.aboard.append(u.id)
		u.inside = craft.id
	g.refresh(s, true)
	var crew: Array = craft.aboard.duplicate()
	g.strategic._blast(g, station.id, foe.id, "missile", craft.pos, 350, 3000, 600)
	Weapon.resolve(g)
	check(craft.hp == craft.max_hp and sub.hp == sub.max_hp and crew.all(func(id): return g.find(id).inside == craft.id), "Shield covers hull, crew and submerged boat")
	g.update(12)
	g.strategic._blast(g, station.id, foe.id, "missile", craft.pos, 350, 3000, 600)
	Weapon.resolve(g)
	check(not g.find(craft.id) and not g.find(sub.id) and crew.all(func(id): return not g.find(id)), "Bare hull takes its passengers down")
