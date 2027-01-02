extends "res://tests/skirmish_sea_test.gd"
const Stage = preload("res://tests/support/stage.gd")
const P := Vector2(2060, 2160)


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	for owner in ["player", "rival"]:
		_torpedo(owner)
		_sonar(owner)
		_battery(owner)
		_lookout(owner)
		_spotting(owner)
		_echo(owner)
		_distance(owner)
		_ranks(owner)
		_air(owner)
		_hackers(owner)
		_shore_attack(owner)
		_shore_service(owner)
		_sealed_dock(owner)
		_splash(owner)
	var pack := {}
	for kind in ["shipyard", "coastal"]:
		var spec := Game.Buildings.spec(kind).duplicate(true)
		spec.merge({"model": kind, "pack": "Port", "pack_version": "1.0.0"})
		pack["port." + kind] = spec
	var previous := Game.Buildings.use_packs(pack)
	_shore_attack("rival", "port.")
	Game.Buildings.use_packs(previous)
	_priority()
	_beach()
	_blackout()
	_approach()
	_spotter()
	print("Sea combat: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _torpedo(owner: String) -> void:
	var g := _bay()
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var sub := g.spawn(s, "submarine", P + Vector2(240, 0))
	var rig := g.structure(foe, "offshore", P)
	for team in g.sides:
		g.refresh(team, true)
	g._observe()
	s.declare_war()
	check(not s.attack([sub.id], rig.id), "Designate rig")
	g.update(Game.TICK)
	check(g.shots.size() == 1 and g.shots[0].pos == sub.pos and g.shots[0].flight == 1.0
			and rig.hp == rig.max_hp and sub.shown == 360 and not sub.hidden, "A first shot leaves a visible trail and reveals its source")
	g.update(0.5)
	if not g.shots:
		return
	check(g.shots[0].pos == P + Vector2(120, 0), "Torpedo halfway")
	var raw := Save.capture(g)
	var copy := Save.restore(raw)
	check(copy != null and raw == Save.capture(copy), "Save torpedo and assigned attack")
	if not copy:
		return
	g.events.clear()
	g.update(0.5)
	copy.update(0.5)
	check(g.events == copy.events and Save.capture(g) == Save.capture(copy)
			and not g.shots and rig.hp == rig.max_hp - 160, "Saved torpedo hits on exactly tick 61")
	var miss := Save.restore(raw)
	Weapon.hit(miss, miss.find(rig.id), rig.max_hp, sub.id)
	Weapon.resolve(miss)
	var empty := Save.restore(Save.capture(miss))
	check(empty != null, "A lost target is still a valid shot")
	if empty:
		empty.update(1)
		check(not empty.shots, "A shot cannot retarget a replacement")
	Weapon.hit(g, rig, rig.hp, sub.id)
	Weapon.resolve(g)
	g.update(5)
	check(sub.hidden and not sub.shown and sub not in s.field_records, "Dive six seconds after the last shot")


func _sonar(owner: String) -> void:
	var g := _bay()
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var firing := g.spawn(s, "submarine", P)
	var sub := g.spawn(foe, "submarine", P + Vector2(220, 0))
	var boat := g.spawn(s, "boat", sub.pos + Vector2(350, 0))
	var drone := g.spawn(s, "drone", sub.pos)
	for team in g.sides:
		g.refresh(team, true)
	Game.Sea.scan(g, foe)
	check(sub.heard and s.shows(sub) and sub in foe.field_records, "Patrol Boat hears at 350")
	s.declare_war()
	check(not s.attack([firing.id], sub.id), "Order torpedo at a heard submarine")
	Weapon._fire(g, firing, sub, firing, true)
	sub.cooldown = sub.interval # Keep it from revealing itself again by returning fire.
	boat.pos.x += 1
	Game.Sea.scan(g, foe)
	check(sub.hidden and foe.shows(sub) and not s.shows(sub) and sub not in foe.field_records
			and s.sees(sub.pos) and drone.sight > 0 and not s.contacts().any(func(c): return c.pos == sub.pos), "No sight, radar or drone contact after diving")
	check(not g.shots[0].tracking and not s.scouted.has(sub.id), "A lost sonar contact leaves no target or map memory")
	boat.pos.x -= 1
	Game.Sea.scan(g, foe, false)
	check(sub.heard and not g.shots[0].tracking, "Regaining contact in the same tick cannot reacquire the torpedo")
	boat.pos.x += 1
	Game.Sea.scan(g, foe, false)
	Weapon._impact(g, {"side": s.id, "id": firing.id, "target": sub.id, "weapon": "siege", "damage": 120, "splash": 120, "to": sub.pos})
	check(sub.hp == sub.max_hp, "Splash misses hidden submarine")
	g.remove(drone)
	g.refresh(s, true)
	var copy := Save.restore(Save.capture(g))
	check(copy != null, "Save a dive during an attack")
	if copy:
		copy.update(1.1)
		check(copy.find(sub.id).hp == sub.max_hp and not copy.shots and copy.find(firing.id).order.type != "attack",
				"Never follow the submerged target on restore")


func _battery(owner: String) -> void:
	var g := _bay()
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var b := g.structure(s, "coastal", Vector2(1600, 2750))
	var sub := g.spawn(foe, "submarine", b.pos + Vector2(600, 0))
	for team in g.sides:
		g.refresh(team, true)
	g.update(Game.TICK)
	check(sub.hidden, "A single barrel has no sonar at level 1")
	b.raising = 2
	g.finish_site(b)
	g.update(Game.TICK)
	check(sub.heard and s.shows(sub), "Battery hears at 600 and shows what it hears")
	s.switch(b.id)
	g.update(Game.TICK)
	check(sub.hidden, "Switched off sonar")
	s.switch(b.id)
	b.raising = 3
	g.finish_site(b)
	s.declare_war()
	g.update(Game.TICK)
	check(sub.hp == 196 and b.second == Game.Sea.FOLLOW_UP, "First barrel")
	var copy := Save.restore(Save.capture(g))
	check(copy != null, "Save a pending second barrel")
	if copy:
		copy.update(14 * Game.TICK)
		check(copy.find(sub.id).hp == 196, "Space shots a quarter of a second apart")
		copy.update(Game.TICK)
		check(copy.find(sub.id).hp == 42 and copy.find(b.id).cooldown > 4.7, "Second barrel keeps first reload deadline")
	s.switch(b.id)
	s.switch(b.id)
	g.update(0.5)
	check(sub.hp == 196 and not b.second, "Shutdown interrupts a pair")


func _beach() -> void:
	var g := _bay()
	var a := g.spawn(g.player, "submarine", Vector2(2260, 1850))
	var b := g.spawn(g.rival, "lander", Vector2(2920, 1850))
	Weapon._fire(g, a, b, a, true)
	var shot: Dictionary = g.shots.front()
	while Game.Sea.advance(g, shot):
		check(Terrain.afloat(shot.pos, 1), "Torpedo stays in the water")
	check(shot.pos.x < 2420 and shot.left > 0 and b.hp == b.max_hp, "Island stops the torpedo")


func _air(owner: String) -> void:
	var g := _bay()
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var boat := g.spawn(foe, "boat", P)
	var sub := g.spawn(foe, "submarine", P + Vector2(40, 0))
	var gun := g.spawn(s, "gunship", P)
	var jet := g.spawn(s, "jet", P)
	var flak := g.structure(foe, "flak", P - Vector2(345, 0))
	var sky := g.structure(foe, "skyguard", P - Vector2(405, 0))
	for team in g.sides:
		g.refresh(team, true)
	Game.Flight._engage(g, gun, boat, P)
	check(boat.hp == 268, "Gunship fires on a ship")
	Weapon._impact(g, {"side": s.id, "weapon": "bomb", "damage": 100, "splash": 55, "id": jet.id, "to": P})
	check(boat.hp == 168 and sub.hp == 350, "Bomb hits only the surface")
	for b in [flak, sky]:
		var t := Weapon._choose(g, b, b.stats, false)
		check(t in [gun, jet], "Anti-air fire over water " + b.kind)


func _hackers(owner: String) -> void:
	var g := _bay()
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var bureau := g.structure(s, "bureau", Vector2(1370, 2810))
	var yard := g.structure(foe, "shipyard", WEST)
	var gun := g.structure(foe, "coastal", Vector2(1610, 2400))
	var rig := g.structure(foe, "offshore", P)
	bureau.raising = 2
	g.finish_site(bureau)
	for team in g.sides:
		g.refresh(team, true)
	for b in [yard, gun, rig]:
		s.intel.remember(s, b)
		check(not s.recruit(bureau.id), "Hire hacker")
	s.declare_war()
	if s.hackers.size() < 3:
		return
	for i in 3:
		var b: Dictionary = [yard, gun, rig][i]
		var op: String = ["lock", "takeover", "siphon"][i]
		var h: int = s.hackers[i].id
		for other in ["blackout", "takeover", "lock", "siphon", "open", "investigate"]:
			check((not s.hackable(h, other, b.id)) == (other in [op, "investigate"]), "%s on %s" % [other, b.kind])
		check(not s.hack(h, op, b.id), "Start " + op)
	g.update(20)
	check(foe.train(yard.id, "boat") == "Locked by hackers" and g.weapon_owner(gun) == s.id and s.flows.siphoned == 60,
			"Lock a Shipyard, take its coastal gun, siphon rig income")


func _blackout() -> void:
	var g := Game.new({"commander": false})
	var victim := g.player
	var s := g.rival
	var plant: Dictionary = victim.buildings.filter(func(b): return b.kind == "power")[0]
	var yard := g.structure(victim, "shipyard", WEST)
	var bureau := g.structure(s, "bureau", Vector2(1220, 2800))
	g.structure(s, "power", Vector2(950, 2920))
	for side in g.sides:
		g.refresh(side, true)
	s.intel.remember(s, plant)
	s.declare_war()
	check(yard.working and not victim.train(yard.id, "boat"), "Begin launch with power")
	check(not s.recruit(bureau.id) and not s.hack(s.hackers.back().id, "blackout", plant.id), "Attack the supply")
	g.update(12)
	var progress: float = yard.progress[0]
	g.update(1)
	check(not yard.working and yard.progress[0] == progress and yard.why == "Low power", "A blackout halts the slip")
	s.unhack(s.hackers.back().id)
	g.update(1)
	check(yard.working and yard.progress[0] > progress, "Power restores the slip")


# A battery is its own lookout. Without radar it still meets a frigate
# before the frigate can see it, and its owner sees what it fires at.
func _lookout(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	g.structure(s, "power", Vector2(1350, 2930))
	var gun := g.structure(s, "coastal", Vector2(1630, 2800))
	var ship := g.spawn(foe, "frigate", gun.pos + Vector2(1150, 0))
	for team in g.sides:
		g.refresh(team, true)
	foe.intel.remember(foe, gun)
	s.declare_war()
	check(not s.shows(ship) and not foe.attack([ship.id], gun.id), "Send a frigate against a known battery")
	var unseen := 0
	var found := 0
	var first := 0
	while ship.hp > 0 and gun.hp > 0 and g.tick < 3600:
		g.events.clear()
		g.update(Game.TICK)
		if ship.hp <= 0:
			break
		if Terrain.distance(ship.pos, gun.pos) <= gun.stats.range and not (s.shows(ship) and s.in_reach(gun.id) == ship.id):
			unseen += 1
		if not first and g.events.any(func(e): return e.type == "shot" and e.id == gun.id):
			first = g.tick
		if not found and foe.detected(gun.pos):
			found = g.tick
	check(not unseen, "A battery sees as far as it fires")
	check(first and found - first > 180, "It opens fire seconds before the frigate has found it")
	check(ship.hp <= 0 and gun.hp > 0, "A lone frigate without a spotter loses to a battery")


func _spotting(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var ship := g.spawn(s, "frigate", Vector2(1810, 2800))
	var target := g.spawn(foe, "lander", Vector2(2450, 2800))
	g.structure(s, "power", Vector2(1350, 2930))
	var radar := g.structure(s, "radar", Vector2(1350, 2690))
	for team in g.sides:
		g.refresh(team, true)
	s.switch(radar.id)
	s.declare_war()
	g.update(Game.TICK)
	check(not s.detected(target.pos) and target.hp == target.max_hp and not s.in_reach(ship.id), "No automatic shells in black fog")
	var scout := g.spawn(s, "boat", Vector2(2300, 2900))
	g.refresh(s, true)
	check(not s.attack([ship.id], target.id), "Spot a hull for an explicit attack")
	g.remove(scout)
	g.refresh(s, true)
	g.update(Game.TICK)
	check(not s.detected(target.pos) and target.hp == target.max_hp, "A lost contact cannot guide a shell")
	s.switch(radar.id)
	check(not s.sees(target.pos) and s.in_reach(ship.id) == target.id, "Radar spots for the gun and its range display")
	g.update(Game.TICK)
	check(target.hp == target.max_hp and g.shots.any(func(m): return m.id == ship.id), "Missile airborne")
	g.update(1.2)
	check(target.hp == target.max_hp - 84, "Fire on the radar contact")


# Only radar shows the target, so nobody sees it fall.
func _echo(owner: String) -> void:
	for covered in [true, false]:
		var g := Game.new({"commander": false})
		var s := g.side(owner)
		var foe := g.enemy(owner)
		# The far shore, which nobody at home can see.
		var shore := EAST if owner == "player" else WEST
		var inland := Vector2.RIGHT if owner == "player" else Vector2.LEFT
		var ships := []
		for y in [-70, 70]:
			ships.append(g.spawn(s, "frigate", shore - inland * 565 + Vector2(0, y)))
		var target := g.structure(foe, "power", shore + inland * 120)
		g.structure(s, "power", shore + inland * 400 + Vector2(0, 900))
		var radar := g.structure(s, "radar", shore + inland * 400 + Vector2(0, 1000))
		for team in g.sides:
			g.refresh(team, true)
		s.intel.remember(s, target)
		s.declare_war()
		var ids := ships.map(func(u): return u.id)
		check(s.detected(target.pos) and not s.sees(target.pos) and not s.attack(ids, target.id), "Shell a building on radar")
		g.update(5)
		check(target.hp < target.max_hp and s.scouted.has(target.id) and ships.all(func(u): return u.order.type == "attack"),
				"Keep firing while it stands")
		if not covered:
			s.switch(radar.id)
			g.update(Game.TICK)
		Weapon.hit(g, target, target.hp, ships[0].id)
		Weapon.resolve(g)
		var copy := Save.restore(Save.capture(g))
		check(g.find(target.id).is_empty() and copy != null, "Save orders against a fallen building")
		g.update(1)
		if covered:
			check(not s.scouted.has(target.id) and ships.all(func(u): return u.order.type == "hold" and not u.moving),
					"No echo is left, so the order ends and the map forgets the building")
			check(s.attack(ids, target.id) == "Scout an enemy target first", "Nothing to attack there any more")
		else:
			check(s.scouted.has(target.id) and ships.all(func(u): return u.order.type == "attack" and (u.moving or u.why)),
					"Without radar nobody learns that it fell")
		if copy:
			copy.update(1)
			if covered:
				copy.side(owner).attack(ids, target.id)
			check(Save.capture(copy) == Save.capture(g), "The same after loading")


func _radar(owner: String, pos: Vector2) -> Game:
	var g := Game.new({"commander": false})
	g.structure(g.side(owner), "power", pos + Vector2(0, 240))
	g.structure(g.side(owner), "radar", pos)
	return g


# A frigate keeps its distance, whatever becomes of its target.
func _distance(owner: String) -> void:
	var g := _radar(owner, Vector2(1350, 2690))
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var target := g.spawn(foe, "lander", Vector2(2480, 2800))
	var ship := g.spawn(s, "frigate", Vector2(1800, 2800))
	var scout := g.spawn(s, "boat", target.pos + Vector2(-200, 150))
	for team in g.sides:
		g.refresh(team, true)
	s.declare_war()
	check(not s.attack([ship.id], target.id), "Designate a ship in sight")
	g.remove(scout)
	g.refresh(s, true)
	var post: Vector2 = ship.pos
	var shots := 0
	var near := {}
	var far := {}
	for i in 1440:
		target.hp = target.max_hp
		if i % 240 == 0:
			foe.move([target.id], Vector2(2580 if i % 480 == 0 else 2480, 2800))
		g.events.clear()
		g.update(Game.TICK)
		shots += g.events.filter(func(e): return e.type == "shot" and e.id == ship.id).size()
		(near if Terrain.distance(ship.pos, target.pos) <= ship.range else far)[ship.why] = true
		if ship.order.type != "attack":
			break
	check(ship.order.type == "attack" and ship.pos == post and shots > 2, "Wait for a ship that crosses the edge of range on radar")
	check(near.keys() == [""] and far.keys() == [Game.Movement.SPOTTER], "Say so while it is too far: %s %s" % [near, far])
	g.remove(target)
	g.update(0.5)
	check(ship.order.type == "hold" and ship.pos == post and not ship.why, "Hold when it has left the radar")
	target = g.spawn(foe, "lander", Vector2(2480, 2800))
	g.spawn(s, "drone", target.pos)
	for team in g.sides:
		g.refresh(team, true)
	check(s.sees(target.pos) and not s.attack([ship.id], target.id), "Designate the next one")
	Weapon.hit(g, target, target.hp, ship.id)
	Weapon.resolve(g)
	g.update(2)
	check(ship.order.type == "hold" and ship.pos == post, "Hold after sinking a ship in sight, far from the wreck")


# Only some of the line have room to fire. All of them hear that the target fell.
func _ranks(owner: String) -> void:
	var shore := (EAST if owner == "player" else WEST) + Vector2(0, 680)
	var inland := Vector2.RIGHT if owner == "player" else Vector2.LEFT
	var g := _radar(owner, shore + inland * 900 + Vector2(0, 600))
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var ships := []
	for x in range(700, 1700, 130):
		for y in range(-260, 261, 130):
			var p: Vector2 = shore - inland * x + Vector2(0, y)
			if ships.size() < 12 and Terrain.afloat(p, 62):
				ships.append(g.spawn(s, "frigate", p))
	var target := g.structure(foe, "power", shore + inland * 500)
	for team in g.sides:
		g.refresh(team, true)
	s.intel.remember(s, target)
	s.declare_war()
	check(ships.size() == 12 and s.detected(target.pos) and not s.sees(target.pos)
			and not s.attack(ships.map(func(u): return u.id), target.id), "Form a line")
	for i in 2400:
		target.hp = target.max_hp
		g.update(Game.TICK)
	check(ships.any(func(u): return u.why == Game.Movement.WAITING) and ships.any(func(u): return s.in_reach(u.id) == target.id), "Some fire, some wait")
	Weapon.hit(g, target, target.hp, ships[0].id)
	Weapon.resolve(g)
	g.update(0.5)
	check(ships.all(func(u): return u.order.type == "hold" and not u.moving and not u.why) and not s.scouted.has(target.id),
			"The whole line stands down together")


func _priority() -> void:
	var g := _bay()
	var s := g.player
	var rig := g.structure(g.rival, "offshore", P)
	var threat := g.spawn(g.rival, "boat", P + Vector2(0, 140))
	var guns := []
	for kind in ["boat", "submarine", "frigate"]:
		guns.append(g.spawn(s, kind, P + Vector2(160, 80)))
	# Exercise the linear and bucketed field, plus hull and spotting filters.
	for extra in [0, 80]:
		for i in extra:
			g.spawn(g.rival, "rifle", EAST + Vector2(600, i))
		for team in g.sides:
			g.refresh(team, true)
		for gun in guns:
			check(s.in_reach(gun.id) == threat.id, "%s engages the ship before the older rig" % gun.kind)
	s.declare_war()
	check(rig.armor == "ship" and not s.attack([guns[1].id], rig.id) and s.in_reach(guns[1].id) == rig.id,
			"A designated rig remains a valid hull target")


func _approach() -> void:
	for far in [660, 1200]:
		for inland in [60, 160]:
			var stage := Stage.new("kestrel-sound")
			var shore := Terrain.shore(Terrain.START[0])
			stage.middle = shore.pos
			var axis: Vector2 = shore.normal / Terrain.GROUND
			stage.put("player", "hq", 0, 4200)
			stage.put("rival", "hq", 0, -900)
			var site := stage.put("rival", "power", -axis.x * inland, -axis.y * inland)
			var ship := stage.unit("player", "frigate", axis.x * far, axis.y * far)
			stage.open(true)
			var g := stage.game
			g.player.intel.remember(g.player, site)
			check(not g.player.detected(site.pos) and not g.player.attack([ship.id], site.id), "Order a lone frigate")
			g.update(12)
			check(site.hp < site.max_hp and not ship.moving and not ship.why and g.player.in_reach(ship.id) == site.id,
					"Spot a site %d inland from %d offshore" % [inland, far])


func _spotter() -> void:
	var g := Game.new({"seed": 2, "commander": false})
	var s := g.rival
	s.researched.append("barrels")
	var hq := g.find(g.player.hq)
	var shore := Terrain.shore(hq.pos)
	var ship := g.spawn(s, "frigate", shore.pos + shore.normal * 1200 / Terrain.GROUND)
	g.refresh(s, true)
	s.intel.remember(s, hq)
	s.declare_war()
	check(not s.attack([ship.id], hq.id), "Designate a distant headquarters")
	g.update(4)
	var copy := Save.restore(Save.capture(g))
	check(ship.moving and copy != null, "Save a frigate closing for sight")
	if not copy:
		return
	g.update(16)
	copy.update(16)
	check(not ship.moving and ship.why == Game.Movement.SPOTTER and s.in_reach(ship.id) != hq.id
			and hq.hp == hq.max_hp and Save.capture(copy) == Save.capture(g), "Wait at the bank and explain the missing spotter")
	var scout := g.spawn(s, "scout", hq.pos + Vector2.UP * 420)
	g.refresh(s, true)
	g.events.clear()
	g.update(4.1)
	check(not ship.why and s.in_reach(ship.id) == hq.id and g.events.any(func(e): return e.type == "shot" and e.id == ship.id and e.target == hq.id),
			"A scout ashore starts the bombardment without another attack order")
	g.remove(scout)
	g.refresh(s, true)
	g.update(1)
	check(ship.why == Game.Movement.SPOTTER and s.in_reach(ship.id) != hq.id, "Explain a lost spotter again")


func _shore_attack(owner: String, prefix := "") -> void:
	var g := _bay()
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var shore := Vector2(WEST.x if owner == "player" else EAST.x, 2920)
	var land := Vector2.LEFT if owner == "player" else Vector2.RIGHT
	var yard := g.structure(foe, prefix + "shipyard", shore, (-land).angle())
	var infantry := g.structure(s, "barracks", shore + land * 720)
	var battery := g.structure(foe, prefix + "coastal", shore + land * 85 - Vector2(0, 290))
	var tank := g.spawn(s, "tank", shore + land * 240)
	for team in g.sides:
		g.refresh(team, true)
	g._observe()
	s.declare_war()
	check(not s.attack([tank.id], yard.id) and not tank.moving, "Attack a Shipyard from within range")
	g.update(1)
	check(yard.hp < yard.max_hp, "Fire from dry ground")
	check(not s.attack([tank.id], battery.id), "Attack a land battery at the water's edge")
	g.update(2)
	check(battery.hp < battery.max_hp, "Approach the land battery")
	var post := shore + land * 175
	check(not s.rally(infantry.id, shore + land * 450) and not s.train(infantry.id, "rifle"), "Train infantry near shore")
	g.update(10)
	var squad := s.units.filter(func(u): return u.kind == "rifle")
	if not squad:
		check(false, "Squad trained")
		return
	var rifle: Dictionary = squad.back()
	check(not s.guard([rifle.id], post), "Guard the quay")
	g.update(5)
	check(g.events.any(func(e): return e.type == "hit" and e.id == yard.id and e.from == rifle.id),
			"Guard fires at the Shipyard without a target order")
	check(not s.attack([rifle.id, tank.id], yard.id), "Redirect both guards to the Shipyard")
	g.update(2)
	check([tank, rifle].all(func(u): return not Terrain.blocked(u.pos, u.radius) \
			and Terrain.distance(u.pos, yard.pos) <= u.range and u.order.target == yard.id), "Fight from separate land positions")


func _shore_service(owner: String) -> void:
	var g := _bay()
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var shore := Vector2(WEST.x if owner == "player" else EAST.x, 2920)
	var land := Vector2.LEFT if owner == "player" else Vector2.RIGHT
	var yard := g.structure(s, "shipyard", shore, (-land).angle())
	var medic := g.spawn(s, "engineer", shore + land * 410)
	var boat := g.spawn(s, "boat", shore - land * 510)
	for team in g.sides:
		g.refresh(team, true)
	yard.hp -= 10
	boat.hp -= 20
	check(not s.mend([medic.id], yard.id) and not s.repair(boat.id), "Approach either side of the slip")
	g.update(7)
	check(yard.hp == yard.max_hp and not Terrain.blocked(medic.pos, medic.radius)
			and boat.hp == boat.max_hp and Terrain.afloat(boat.pos, boat.radius), "Repair the yard from land and the ship from water")
	g.remove(boat)
	g.remove(medic)
	var engineer := g.spawn(foe, "engineer", shore + land * 380)
	yard.hp = 500
	for team in g.sides:
		g.refresh(team, true)
	g._observe()
	foe.declare_war()
	var ai := preload("res://game/skirmish/commander/commander.gd").new()
	ai.state.limit = foe.size
	ai._support(foe)
	check(engineer.order.type != "capture", "A commander with a full base captures nothing")
	ai.state.limit = foe.size + 1
	ai._support(foe)
	check(engineer.order.type == "capture" and engineer.order.target == yard.id, "Commander orders a capture from shore")
	g.update(4)
	check(yard.owner == foe.id and not g.find(engineer.id), "Engineer reaches and captures the Shipyard")
	var raider := g.spawn(s, "tank", shore + land * 440)
	g.refresh(s, true)
	g._observe()
	check(not s.attack([raider.id], yard.id), "Attack a captured Shipyard")
	g.update(3)
	check(yard.hp < 500, "Approach the captured building from land")


func _sealed_dock(owner: String) -> void:
	var g := _bay()
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var shore := Vector2(WEST.x if owner == "player" else EAST.x, 2920)
	var land := Vector2.LEFT if owner == "player" else Vector2.RIGHT
	var yard := g.structure(foe, "shipyard", shore, (-land).angle())
	for i in range(-8, 9):
		g.structure(foe, "wall", shore + land * 416 + Vector2(0, i * 52) / Terrain.GROUND).hp = 1
	for i in range(1, 8):
		for signum in [-1, 1]:
			g.structure(foe, "wall", shore + land * (i * 52) + Vector2(0, signum * 416) / Terrain.GROUND).hp = 1
	var tank := g.spawn(s, "tank", shore + land * 870)
	for team in g.sides:
		g.refresh(team, true)
	s.intel.remember(s, yard)
	s.declare_war()
	var issue := s.attack([tank.id], yard.id)
	check(not issue and tank.breach and g.find(tank.breach).kind == "wall", "Pick a wall before closing on the Shipyard")
	if issue:
		return
	var first: int = tank.breach
	g.update(12)
	check(not g.find(first) and not tank.breach and yard.hp < yard.max_hp and not Terrain.blocked(tank.pos, tank.radius),
			"Open the wall and fire on the Shipyard from dry land")


func _splash(owner: String) -> void:
	var g := _bay()
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var target := g.spawn(foe, "boat", P)
	var other := g.spawn(foe, "boat", P + Vector2(0, 56))
	g.refresh(foe, true)
	for kind in ["frigate", "missile", "barrage", "mortar"]:
		var ship: bool = kind == "frigate"
		var gun := g.spawn(s, kind, P + Vector2(300, 0)) if ship else g.structure(s, kind, P - Vector2(420, 0))
		var stats: Dictionary = gun if ship else gun.stats
		Weapon._fire(g, gun, target, stats, ship)
		var shot: Dictionary = g.shots.front()
		check(shot.flight > 0 and target.hp == target.max_hp, "Flight before impact for " + kind)
		Weapon._impact(g, shot)
		var fraction := 0.5 if ship else 0.7
		check(target.max_hp - target.hp == Weapon.Damage.amount(stats.weapon, "ship", stats.damage)
				and other.max_hp - other.hp == Weapon.Damage.amount(stats.weapon, "ship", stats.damage * fraction),
				"Direct and splash damage for " + kind)
		target.hp = target.max_hp
		other.hp = other.max_hp
		g.shots.clear()
