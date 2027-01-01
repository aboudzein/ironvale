extends "res://tests/skirmish_signals_test.gd"
const Bay = preload("res://tests/fixtures/bay.json")
const Harbor = preload("res://game/skirmish/jobs/harbor.gd")
const WEST := Vector2(1740, 1820)
const EAST := Vector2(3410, 1820)


func _initialize() -> void:
	var dry := Game.new({"commander": false})
	check(dry.player.patrol([dry.player.vanguard], WEST, EAST) == "Only aircraft can patrol", "No ships in inland patrol advice")
	check(not dry.player.orders.targets.has("boat") and not dry.player.orders.levels.has("coastal"), "No maritime orders inland")
	check(dry.player.problem("shipyard", Terrain.START[0]) == "Build it on the shore", "No shipyard inland")
	Terrain.use_map(Terrain.decode(Bay.data))
	_sites()
	_hidden()
	_rigs()
	_replacement()
	_routes()
	_hulls()
	_warning()
	for owner in ["player", "rival"]:
		_launch(owner)
		_battle(owner)
		_crossing(owner)
		_refit_aboard(owner)
	print("Skirmish sea: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _bay() -> Game:
	var g := Game.new({"commander": false})
	for s in g.sides:
		s.credits = 50000
		s.alloy = 1000
		var west: bool = s == g.player
		var origin := WEST if west else EAST
		for i in 3:
			g.structure(s, "power", origin + Vector2(-900 if west else 900, -950 + i * 160))
		g.structure(s, "factory", origin + Vector2(-440 if west else 440, 600))
		g.structure(s, "radar", origin + Vector2(-300 if west else 220, 0 if west else 800))
		g.structure(s, "district", origin + Vector2(-420 if west else 420, -480))
		g.refresh(s, true)
	return g


func _sites() -> void:
	var g := _bay()
	for s in g.sides:
		var west: bool = s == g.player
		var p := WEST if west else EAST
		var near := p + Vector2(119, 0)
		check(s.problem("shipyard", p + Vector2(121, 0)) == "Build it on the shore", "Snap distance")
		check(s.problem("coastal", p + Vector2(245, 0)) == "Too far from the shore", "Battery needs the coast")
		check(s.problem("offshore", p) == "Build it on an offshore deposit", "Rig needs a deposit")
		var issue: String = s.place("shipyard", near, 1.5)
		check(issue == "", "Build a Shipyard for %s: %s" % [s.id, issue])
		if issue:
			continue
		var b: Dictionary = s.buildings.back()
		check(b.pos.distance_to(p) < 0.01 and is_equal_approx(cos(b.angle), 1.0 if west else -1.0), "Snap and follow the normal")
		check(not g.planner(s.id, 40)._open(p - Vector2.from_angle(b.angle) * 90) and not g.planner(s.id, 40, 0, true)._open(p + Vector2.from_angle(b.angle) * 90), "Yard blocks both grids")
	g.update(47)
	for s in g.sides:
		var i := 0 if s == g.player else 1
		var deposit := Terrain.DEPOSITS[i]
		check(i in s.offshore_deposits(), "Shipyard sees a deposit")
		var issue: String = s.place("offshore", deposit + Vector2(100, 0))
		check(issue == "" and s.buildings.back().pos == deposit and i not in s.offshore_deposits(), "Snap rig once: " + issue)


func _routes() -> void:
	var g := _bay()
	var a := Vector2(2150, 1850)
	var b := Vector2(3000, 1850)
	for radius in [36, 44, 40, 56]:
		var sea := g.planner("player", radius, 0, true)
		var road := sea.route(a, b)
		check(road.size() > 1 and sea.valid_path(a, road), "Detour around island")
		check(not sea.valid_path(a, [b]) and not sea.route(a, WEST - Vector2(110, 0)), "No land shortcut")
		check(not sea.route(a, Vector2(2150, 2580)), "No landing on a reef")
	var land := g.planner("player", 40)
	var start := WEST - Vector2(110, 0)
	var end := EAST + Vector2(110, 0)
	var path := land.route(start, end)
	check(path.size() > 1 and land.valid_path(start, path) and not land.valid_path(start, [end]), "Wheels detour around the bay")


func _launch(owner: String) -> void:
	var g := _bay()
	var s := g.side(owner)
	var west := owner == "player"
	var b := g.structure(s, "shipyard", WEST if west else EAST, 0.0 if west else PI)
	b.raising = 3
	g.finish_site(b)
	g.refresh(s, true)
	var goal := Vector2(2220 if west else 3000, 2200)
	check(s.rally(b.id, Terrain.START[0]) != "" and not s.rally(b.id, goal), "Rally at sea")
	for kind in Game.Units.ids("shipyard"):
		check(not s.train(b.id, kind), "Build " + kind)
	g.update(110)
	check(s.ships.size() == 4 and not b.queue, "All four ships left the slip")
	check(g.events.filter(func(e): return e.type == "launched" and e.site == b.id).size() == 4, "Four launches")
	for u in s.ships:
		check(Terrain.afloat(u.pos, u.radius) and u.layer == "sea", "Launch in clear water")
	if s.ships.size() < 4:
		return
	var group := s.ships.map(func(u): return u.id)
	check(not s.move(group, Vector2(2570, 2900)), "Four hulls in formation")
	g.update(2)
	var boat: Dictionary = s.ships[0]
	check(not s.patrol([boat.id], Vector2(2080, 2970), Vector2(3010, 2990)), "Set a sea patrol")
	check(s.home(group) != "" and s.refit(boat.id) != "", "No air or vehicle work on ships")
	check(s.patrol([s.vanguard], WEST, EAST) != "", "No land patrol")
	var raw := Save.capture(g)
	var copy := Save.restore(bytes_to_var(var_to_bytes(raw)))
	check(copy != null and raw == Save.capture(copy), "Save on a patrol")
	if not copy:
		return
	g.events.clear()
	for tick in 900:
		g.update(Game.TICK)
		copy.update(Game.TICK)
	check(g.events == copy.events and Save.capture(g) == Save.capture(copy) and boat.moving, "Patrol replays after load")
	var row: Dictionary = raw.units.filter(func(u): return u.id == boat.id)[0]
	row.pos = Terrain.START[0]
	row.path = [Vector2.INF]
	var fixed := Save.restore(raw)
	check(fixed != null and Terrain.afloat(fixed.find(boat.id).pos, boat.radius), "Restore a misplaced ship on water")


func _battle(owner: String) -> void:
	var g := _bay()
	var s := g.side(owner)
	var other := g.enemy(owner)
	var frigate := g.spawn(s, "frigate", Vector2(2240, 2180))
	var boat := g.spawn(s, "boat", Vector2(2200, 2290))
	var battery := g.structure(other, "coastal", Vector2(1630, 2200))
	var rig := g.structure(other, "offshore", Terrain.DEPOSITS[2])
	var sub := g.spawn(other, "submarine", Vector2(2650, 2260))
	var tank := g.spawn(s, "tank", Vector2(1650, 2360))
	g.spawn(other, "drone", tank.pos)
	g.spawn(s, "drone", sub.pos)
	g.spawn(s, "drone", battery.pos)
	for team in g.sides:
		g.refresh(team, true)
	g._observe()
	s.declare_war()
	check(s.sees(sub.pos) and not s.shows(sub) and sub not in other.field_records, "Hidden submarine stays out of sight and weapons")
	check(s.attack([boat.id], sub.id) != "", "Cannot target a hidden submarine")
	var inland := g.structure(other, "power", Vector2(1100, 2600))
	s.intel.remember(s, inland)
	check(s.attack([boat.id], inland.id) == "Out of reach from the water", "No firing point inland")
	var issue := s.attack([boat.id], battery.id)
	check(not issue and boat.moving, "Approach from the water " + issue)
	check(other.in_reach(battery.id) == frigate.id and Weapon._choose(g, battery, battery.stats, false).armor == "ship", "Battery targets hulls")
	check(not s.attack([frigate.id], rig.id) and s.in_reach(frigate.id) == rig.id, "Aim at a rig")
	g.update(Game.TICK)
	check(frigate.hp == 700 - 154 and g.shots.any(func(m): return m.id == frigate.id and m.flight == 1.2), "Coastal shell hits before Frigate missile")
	g.update(1.2)
	check(rig.hp <= rig.max_hp - 84, "Frigate missiles use ship armor")
	check(g.events.any(func(e): return e.type == "alert" and e.kind == "sea" and e.side == other.id and e.id == rig.id and e.pos == rig.pos), "Sea alert at our nearest building")
	check(other.attack([sub.id], tank.id) == "Weapon cannot target that layer", "Torpedoes require an enemy hull")
	Weapon.hit(g, boat, 1000, battery.id)
	Weapon.resolve(g)
	check(boat not in s.ships and g.events.any(func(e): return e.type == "destroy" and e.id == boat.id and e.layer == "sea" and e.why == "sunk"), "Sink and release crew")


func _hulls() -> void:
	var g := Game.new({"commander": false})
	var pos := Terrain.DEPOSITS[2]
	var guns := []
	for kind in Game.Buildings.ids():
		var stats := Game.Buildings.stats(kind, 1)
		if "hull" in stats.get("aims", []):
			guns.append(g.structure(g.player, kind, pos - Vector2(180, 0)))
	for kind in Game.Units.ids():
		if "hull" in Game.Units.spec(kind).get("aims", []):
			guns.append(g.spawn(g.player, kind, pos - Vector2(180, 0)))
	check(guns.size() >= 2, "Battery and submarine have hull weapons")
	g.spawn(g.rival, "tank", pos)
	g.structure(g.rival, "radar", pos)
	g.spawn(g.rival, "submarine", pos)
	g.spawn(g.rival, "jet", pos)
	var parked := g.spawn(g.rival, "gunship", pos)
	parked.armor = "light"
	parked.flight = "parked"
	for kind in ["", "offshore", "boat", "submarine"]:
		var target := {}
		if kind == "offshore":
			target = g.structure(g.rival, kind, pos)
		elif kind:
			target = g.spawn(g.rival, kind, pos)
			if kind == "submarine":
				Game.Sea.reveal(g, target)
		g.refresh(g.rival, true)
		g.refresh(g.player, true)
		for gun in guns:
			var mobile: bool = gun.has("order")
			var stats: Dictionary = gun if mobile else gun.stats
			check(Weapon._choose(g, gun, stats, mobile) == target, "%s selects only a visible hull (%s)" % [gun.kind, kind])
		if target:
			g.remove(target)


func _warning() -> void:
	var g := Game.new({"commander": false})
	var point := Vector2(1800, 2590)
	var site := g.structure(g.player, "coastal", point - Vector2(170, 0))
	var sub := g.spawn(g.rival, "submarine", point)
	var boat := g.spawn(g.rival, "boat", site.pos + Vector2(1301, 0))
	g.refresh(g.rival, true)
	g.events.clear()
	g.update(Game.TICK)
	check(not g.events, "No warning for a hidden sub or a ship beyond 1300")
	boat.pos.x -= 1
	g.update(Game.TICK)
	check(g.events.size() == 1 and g.events[0] == {"type": "alert", "kind": "sea", "side": "player",
			"pos": site.pos, "id": site.id}, "1300 includes the boundary and discloses only the nearest site")
	g.spawn(g.rival, "lander", point)
	g.events.clear()
	g.update(11)
	check(not g.events.any(func(e): return e.get("kind") == "sea"), "No repeat for a lingering fleet or arrival during cooldown")
	Game.Sea.reveal(g, sub)
	g.update(Game.TICK)
	check(g.events.any(func(e): return e.get("kind") == "sea" and e.id == site.id), "A newly surfaced submarine sounds over lingering ships")


func _crossing(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var ids := []
	var west := owner == "player"
	for kind in ["tank", "rifle", "rocket", "engineer"]:
		ids.append(g.spawn(s, kind, Vector2(1400 if west else 3800, 2800 + ids.size() * 90)).id)
	var craft := g.spawn(s, "lander", Vector2(1900 if west else 3250, 2870))
	g.refresh(s, true)
	check(s.unload(craft.id, craft.pos) == "Nobody is on board", "Empty Landing Craft")
	check(s.load(craft.id, [craft.id]) == "Only ground units can board", "No ships inside ships")
	check(s.load(craft.id, ids + [s.vanguard]) == "Not enough room", "Four places")
	var issue := s.load(craft.id, ids)
	check(not issue, "Board at the nearest shore " + issue)
	if issue:
		return
	g.update(0.5)
	check(Save.restore(Save.capture(g)) != null, "Save while boarding")
	g.update(9)
	check(craft.aboard.size() == 4 and ids.all(func(id): return g.find(id).inside == craft.id and g.find(id) not in s.field_records), "Crew out of sight aboard")
	check(g.events.filter(func(e): return e.type == "boarded").size() == 4, "Boarding events")
	issue = s.unload(craft.id, Vector2(3450 if west else 1700, 2870))
	check(not issue, "Cross for a landing " + issue)
	if issue:
		return
	g.update(5)
	check(s.unload(craft.id, craft.pos) == "No beach here", "No unloading in open water")
	var raw := Save.capture(g)
	var copy := Save.restore(raw)
	check(copy != null and Save.capture(copy) == raw, "Save a crossing with four aboard")
	if not copy:
		return
	var sunk := Save.restore(raw)
	var ship := sunk.find(craft.id)
	var kinds: Array = ship.aboard.map(func(id): return sunk.find(id).kind)
	sunk.alert("lost", ship)
	Weapon.hit(sunk, ship, ship.hp, sunk.enemy(owner).hq)
	Weapon.resolve(sunk)
	check(ids.all(func(id): return not sunk.find(id)) and not sunk.find(craft.id), "All four lost with their craft")
	check(sunk.events.any(func(e): return e.get("kind") == "lost" and e.get("aboard") == kinds)
			and sunk.events.any(func(e): return e.type == "destroy" and e.get("aboard") == kinds), "A lost craft always names the passengers")
	g.events.clear()
	g.update(15)
	copy.update(15)
	check(g.events == copy.events and Save.capture(g) == Save.capture(copy), "The same landing after restore")
	check(not craft.aboard and ids.all(func(id):
		var u := g.find(id)
		return not u.inside and not Terrain.blocked(u.pos, u.radius) and (u.pos.x > 3410 if west else u.pos.x < 1740)), "Four units on the far bank")
	check(g.events.any(func(e): return e.type == "ashore" and e.craft == craft.id and e.ids.size() == 4), "All land together")


func _rigs() -> void:
	var g := _bay()
	var s := g.player
	var yard := g.structure(s, "shipyard", WEST)
	g.refresh(s, true)
	check(not s.orders.change("auto/rigs/99") and s.orders.report().rigs == Terrain.DEPOSITS.size()
			and s.orders.report().notes.rigs.length() <= 36, "Bound the rig order by this sea")
	s.orders.change("auto/rigs/1")
	s.orders.enabled = true
	var tax := s.tax
	g.update(1)
	var rig: Dictionary = s.buildings.back()
	check(rig.kind == "offshore" and rig.pos == Terrain.DEPOSITS[0], "Build at the nearest free deposit")
	if rig.kind != "offshore":
		return
	rig.work = 1.0
	g.update(Game.TICK)
	check(s.tax == tax + 400 and not rig.truck, "Rig income goes straight to tax")
	Weapon.hit(g, rig, rig.hp, g.rival.hq)
	Weapon.resolve(g)
	check(g.ruins.back().burn == 2400 and 0 not in s.offshore_deposits(), "Keep the burning site clear")
	var copy := Save.restore(Save.capture(g))
	check(copy != null and copy.player.orders.rigs == 1 and copy.ruins.back().burn == 2400, "Save a burning rig and its standing order")
	s.orders.enabled = false
	g.update(40)
	check(0 in s.offshore_deposits(), "Reopen the deposit after 40 seconds")
	var craft := g.spawn(s, "lander", Harbor.slip(yard.pos, yard.angle))
	g.refresh(s, true)
	check(not s.load(craft.id, [s.vanguard]), "Board beside a busy Shipyard")
	g.update(15)
	check(craft.aboard == [s.vanguard] and not s.unload(craft.id, craft.pos), "Unload immediately at the same beach")


func _refit_aboard(owner: String) -> void:
	var g := _bay()
	var s := g.side(owner)
	var craft := g.spawn(s, "lander", Vector2(1900, 2870))
	var tank := g.spawn(s, "tank", Vector2(1450, 2870))
	g.refresh(s, true)
	check(not s.load(craft.id, [tank.id]), "Order a tank aboard")
	g.update(8)
	var cash := s.credits
	var metal := s.alloy
	check(tank.inside == craft.id and s.refit(tank.id) and not s.refit_cost(tank.id)
			and not tank.refitting and s.credits == cash and s.alloy == metal, "No refits on board")
	var raw := Save.capture(g)
	var row: Dictionary = raw.units.filter(func(u): return u.id == tank.id).front()
	row.refitting = true
	row.refit_progress = 0.5
	var copy := Save.restore(raw)
	check(copy != null and copy.find(tank.id).level == 2 and not copy.find(tank.id).refitting
			and copy.side(owner).credits == cash and copy.side(owner).alloy == metal
			and copy.find(tank.id).inside == craft.id and Save.restore(Save.capture(copy)) != null,
			"Honor an already paid refit from a crossing save exactly once")


func _hidden() -> void:
	var g := _bay()
	var s := g.player
	var yard := g.structure(s, "shipyard", WEST)
	yard.raising = 3
	g.finish_site(yard)
	var slip := Harbor.slip(yard.pos, yard.angle)
	for offset in [0, 90, -90]:
		g.spawn(g.rival, "submarine", slip + Vector2(0, offset) / Terrain.GROUND)
	for team in g.sides:
		g.refresh(team, true)
	check(not s.train(yard.id, "frigate"), "Order a frigate")
	yard.progress[0] = 1.0
	g.update(Game.TICK)
	check(not yard.queue and s.ships.front().pos == slip and not yard.wait,
			"Hidden submarines cannot move or block a launch")
	g.spawn(g.rival, "submarine", Terrain.DEPOSITS[0])
	g.spawn(s, "lander", Terrain.DEPOSITS[2] + Vector2(160, 0))
	for team in g.sides:
		g.refresh(team, true)
	check(not s.problem("offshore", Terrain.DEPOSITS[0]) and s.place("offshore", Terrain.DEPOSITS[0]) == "Cannot build here",
			"Manual placement gives nothing away")
	s.orders.change("auto/rigs/1")
	s.orders.enabled = true
	g.update(1)
	check(s.buildings.back().kind == "offshore" and s.buildings.back().pos == Terrain.DEPOSITS[2],
			"A refused rig order tries the next known deposit")


func _replacement() -> void:
	var g := _bay()
	var s := g.player
	g.structure(s, "yard", WEST - Vector2(400, 200))
	g.structure(s, "shipyard", WEST)
	var rig := g.structure(s, "offshore", Terrain.DEPOSITS[0])
	g.spawn(s, "lander", Terrain.DEPOSITS[2] + Vector2(160, 0))
	g.refresh(s, true)
	s.orders.change("auto/rigs/1")
	s.orders.rebuild = true
	s.orders.enabled = true
	Weapon.hit(g, rig, rig.hp, g.rival.hq)
	Weapon.resolve(g)
	check(s.can_rebuild() and s.orders.plans.size() == 1, "Mark the lost rig for rebuilding")
	g.update(1)
	check(s.buildings.back().pos == Terrain.DEPOSITS[2] and not s.orders.plans,
			"A replacement at another deposit fulfills the rebuild order")
	g.update(90)
	check(s.buildings.filter(func(b): return b.kind == "offshore").size() == 1,
			"No extra rig when the old site reopens")
