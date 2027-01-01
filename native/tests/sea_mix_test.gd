extends "res://tests/sea_routes_test.gd"
## Every accepted order begins where the last tick actually left the unit.
## Check the whole ordered route, then the moving hull after each change.


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	rng.seed = 1401
	_beach_changes()
	_standing()
	_closed_slip()
	_launch_angle()
	_opposite_slips()
	_mixed()
	_corners()
	print("Sea traffic: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _mixed() -> void:
	var g := _bay()
	var s := g.player
	g.structure(s, "shipyard", WEST)
	var gate: int = g.structure(s, "gate", Vector2(1260, 3020)).id
	var craft: int = g.spawn(s, "lander", Vector2(1900, 2870)).id
	var passengers := []
	for kind in ["rifle", "tank", "engineer", "rocket"]:
		passengers.append(g.spawn(s, kind, Vector2(1450, 2730 + passengers.size() * 90)).id)
	var group := [craft, g.spawn(s, "boat", Vector2(2240, 2290)).id,
		g.spawn(s, "frigate", Vector2(3050, 3130)).id, g.spawn(s, "submarine", Vector2(2880, 2190)).id,
		g.spawn(s, "tank", Vector2(910, 2770)).id]
	g.refresh(s, true)
	check(not s.load(craft, passengers), "Board four before setting out")
	g.update(10)
	check(g.find(craft).aboard.size() == 4, "Four passengers at sea")
	var rig := 0
	var builds := 0
	var burns := 0
	for i in 1000:
		if i % 40 == 0:
			check(not s.switch(gate), "Change passage through the gate")
		if not rig and not s.place("offshore", Terrain.DEPOSITS[0]):
			rig = s.buildings.back().id
			builds += 1
		if rig and g.find(rig).ready and i % 100 == 0:
			Weapon.hit(g, g.find(rig), 10000, g.rival.hq)
			Weapon.resolve(g)
			burns += 1
			rig = 0
			check(0 not in s.offshore_deposits(), "New fire blocks rebuilding")
		var u := g.find(group[i % group.size()])
		var sea: bool = u.layer == "sea"
		var planner := g.planner(s.id, u.radius, 0, sea)
		var accepted := false
		for attempt in 500:
			var p := Terrain.WORLD * Vector2(rng.randf(), rng.randf())
			if not planner._open(p) or s.move([u.id], p):
				continue
			accepted = true
			check(_clear(planner, u, sea), "Order %d %s, %s to %s" % [i, u.kind, u.pos, p])
			break
		if not accepted:
			check(false, "Cannot issue order %d to %s" % [i, u.kind])
			return
		g.update(0.2)
		for id in group:
			var moving := g.find(id)
			check(Terrain.afloat(moving.pos, moving.radius) if moving.layer == "sea" else not Terrain.blocked(moving.pos, moving.radius),
					"Hull and wheels clear after order %d" % i)
		for id in passengers:
			var passenger := g.find(id)
			check(passenger.inside == craft and passenger.pos == g.find(craft).pos and passenger not in s.field_records,
					"Passenger stays aboard through order %d" % i)
		if i % 250 == 124:
			var raw := Save.capture(g)
			var restored := Save.restore(bytes_to_var(var_to_bytes(raw)))
			check(restored != null and Save.capture(restored) == raw, "Reload during order %d" % i)
			if not restored:
				return
			g = restored
			s = g.player
	check(builds >= 2 and burns >= 2, "Build and burn multiple rigs during 1000 orders")


func _beach_changes() -> void:
	var g := _bay()
	var s := g.player
	var craft := g.spawn(s, "lander", Vector2(1900, 2870))
	var ids := []
	for kind in ["tank", "rocket", "engineer", "rifle", "scout"]:
		ids.append(g.spawn(s, kind, Vector2(1440, 2710 + ids.size() * 80)).id)
	g.refresh(s, true)
	var diverted: int = ids.pop_back()
	check(not s.load(craft.id, ids.slice(0, 3) + [diverted]), "Reserve four places")
	g.update(0.2)
	check(not s.hold([diverted]) and not s.load(craft.id, [ids.back()]), "A new order releases a reserved place")
	g.update(9)
	check(not g.find(diverted).inside and craft.aboard.size() == 4, "Only the intended four board")
	var beach := Vector2(3410, 2870)
	check(not s.unload(craft.id, beach), "Start crossing")
	g.update(3)
	var pier := g.structure(g.rival, "shipyard", beach, PI)
	g.refresh(g.rival, true)
	g.update(13)
	check(craft.aboard.size() == 4 and craft.why and not craft.moving, "A new pier stops the landing")
	check(not g.rival.sell(pier.id) and not s.unload(craft.id, beach), "Sale opens the beach")
	for tick in 1200:
		if Terrain.distance(craft.destination, craft.pos) <= craft.speed * Game.TICK:
			break
		g.update(Game.TICK)
	var sunk := Save.restore(Save.capture(g))
	check(sunk != null, "Save on the final approach")
	if sunk:
		var doomed := sunk.find(craft.id)
		Weapon.hit(sunk, doomed, doomed.hp, sunk.rival.hq)
		sunk.update(Game.TICK)
		check(not sunk.find(craft.id) and ids.all(func(id): return not sunk.find(id)), "A lethal hit before arrival takes all aboard")
	g.update(Game.TICK)
	check(not craft.aboard and ids.all(func(id): return not g.find(id).inside), "A live craft unloads on the same tick")
	Weapon.hit(g, craft, craft.hp, g.rival.hq)
	Weapon.resolve(g)
	for id in ids:
		var u := g.find(id)
		check(u and ids.all(func(other):
			var v := g.find(other)
			return id == other or (v and Terrain.distance(u.pos, v.pos) >= u.radius + v.radius)),
			"Mixed-size passengers land clear of one another and survive a later sinking")


func _standing() -> void:
	var g := _bay()
	var s := g.player
	g.structure(s, "yard", Vector2(990, 2800))
	var b := g.structure(s, "shipyard", WEST)
	var rig := g.structure(s, "offshore", Terrain.DEPOSITS[0])
	g.refresh(s, true)
	for command in ["auto/target/boat/1", "auto/level/shipyard/2", "auto/rebuild/on", "auto/enabled/on"]:
		check(not s.orders.change(command), command)
	g.update(2)
	check(b.raising == 2 and b.queue == ["boat"], "Upgrade and train on the same slip")
	g.update(18)
	check(s.ships.size() == 1, "Order fulfilled")
	Weapon.hit(g, rig, rig.hp, g.rival.hq)
	Weapon.hit(g, b, b.hp, g.rival.hq)
	Weapon.resolve(g)
	check(s.orders.plans.size() == 2, "Remember shore and deposit")
	g.update(39)
	check(s.buildings.any(func(site): return site.kind == "shipyard" and site.pos.is_equal_approx(WEST) and is_zero_approx(site.angle))
			and not s.buildings.any(func(site): return site.kind == "offshore"), "Rebuild on the same shore while the deposit burns")
	g.update(15)
	check(s.buildings.any(func(site): return site.kind == "offshore" and site.pos == rig.pos)
			and not s.orders.plans, "Rebuild on the extinguished deposit")


func _closed_slip() -> void:
	var g := _bay()
	var s := g.player
	var b := g.structure(s, "shipyard", WEST)
	# Simulate a row of deposits across the whole fan of launch points.
	var row := []
	for i in [-1, 0, 1]:
		row.append(g.structure(s, "offshore", WEST + Vector2(205, i * 175) / Terrain.GROUND))
	g.refresh(s, true)
	check(not s.train(b.id, "boat"), "Queue in a closed harbor")
	b.progress[0] = 1
	g.update(0.6)
	check(b.queue == ["boat"] and b.wait == "Exit blocked" and not s.ships, "A wall of rigs holds a finished hull")
	g.remove(row[1])
	g.refresh(s, true)
	g.update(0.5)
	check(not b.queue and s.ships.size() == 1 and Terrain.afloat(s.ships[0].pos, 36), "Launch when one passage opens")


func _launch_angle() -> void:
	var g := _bay()
	var shore := Terrain.shore(Vector2(1870, 1295))
	var yard := g.structure(g.player, "shipyard", shore.pos, shore.normal.angle())
	g.refresh(g.player, true)
	check(not g.player.train(yard.id, "boat"), "Launch on an oblique shore")
	yard.progress[0] = 1
	g.update(Game.TICK)
	var ship: Dictionary = g.player.ships.front()
	check(ship.pos.is_equal_approx(Harbor.slip(yard.pos, yard.angle)) and is_equal_approx(ship.angle, yard.pos.angle_to_point(ship.pos))
			and not is_equal_approx(ship.angle, yard.angle), "Ship faces down the slip in map coordinates")


func _opposite_slips() -> void:
	var g := _bay()
	var site := Terrain.shore(Vector2(2400, 950))
	var opposite := Terrain.shore(Vector2(2696, 950))
	var angle: float = site.normal.angle()
	g.structure(g.player, "radar", Vector2(2170, 940))
	g.refresh(g.player, true)
	g.update(Game.TICK)
	check(not g.player.problem("shipyard", site.pos), "Room for the first slip in the inlet")
	var other := g.structure(g.rival, "shipyard", opposite.pos, opposite.normal.angle())
	g.refresh(g.rival, true)
	check(g.player.problem("shipyard", site.pos) == "No way out to sea", "A facing Shipyard closes the narrow inlet")
	check(not g.rival.sell(other.id) and Harbor.exit_clear(g, g.player, site.pos, angle), "The opposite shore opens again after sale")


func _corners() -> void:
	Terrain.use_map(Terrain.decode(Sound.data))
	var g := Game.new({"commander": false})
	var s := g.player
	var craft := g.spawn(s, "lander", Vector2(4200, 3800))
	var ids := []
	for i in 4:
		ids.append(g.spawn(s, "rifle", Terrain.TANK_START - Vector2(i * 60, 0)).id)
	g.refresh(s, true)
	var why := s.load(craft.id, ids)
	check(not why, "Pass the unreachable island and meet on the mainland " + why)
	g.update(160)
	check(craft.aboard.size() == 4, "All four reach the mainland rendezvous")
	var corner := Vector2(2811, 3161)
	check(not s.unload(craft.id, corner), "Accept the corner approach")
	if craft.order.type != "unload":
		return
	var raw := Save.capture(g)
	for damaged in [false, true]:
		if damaged:
			var row: Dictionary = raw.units.filter(func(u): return u.id == craft.id).front()
			row.path = []
		var copy := Save.restore(raw)
		check(copy != null, "Load a corner crossing")
		if copy:
			copy.update(160)
			check(not copy.find(craft.id).aboard and ids.all(func(id): return Terrain.distance(copy.find(id).pos, corner) < 320),
					"Land four on the checked bank after loading, damaged path %s" % damaged)
