extends SceneTree
## Writes Skirmish saves with the game it runs on, for later versions to open.
## Run it once on each released commit and keep the files:
##
##   godot --headless --path native --script "$PWD/scripts/keep-saves.gd" -- "$PWD/native/tests/fixtures/skirmish-015"
##
## The releases suite opens every save in every such folder. Names after the folder keep
## only those, which helps while a scene is being written.
const Commander = preload("res://game/skirmish/commander/commander.gd")
const Fog = preload("res://game/skirmish/fog.gd")
const Game = preload("res://game/skirmish/skirmish.gd")
const Store = preload("res://app/city_store.gd")
const Terrain = preload("res://game/terrain.gd")
const Weapon = preload("res://game/skirmish/jobs/weapon.gd")
var _folder := ""
var _only := []


func _initialize() -> void:
	_folder = OS.get_cmdline_user_args()[0]
	_only = Array(OS.get_cmdline_user_args().slice(1))
	DirAccess.make_dir_recursive_absolute(_folder)
	_map("highland-reach")
	_keep("ceasefire", _ceasefire)
	_keep("jobs", _jobs)
	_keep("signals", _signals)
	_keep("wings", _wings)
	_keep("arms", _arms)
	_map("twin-lakes")
	_keep("late", _late)
	_map("kestrel-sound")
	_keep("fleet", _fleet)
	quit()


func _map(id: String) -> void:
	Terrain.use_map(Terrain.decode(load("res://maps/%s.json" % id).data))


func _keep(name: String, scene: Callable) -> void:
	if _only and name not in _only:
		return
	var game: Game = scene.call()
	var store := Store.new(_folder.path_join(name + ".iv"))
	var ok: bool = store.save(game)
	var copy = store.resume_match({}, load("res://kernel/maps.gd").new(), 0, func(_g, _s): return Commander.new())
	print("%s: %s, opens %s, %s at %.1f s, %d buildings, %d units, %d trucks, %d ruins" % [name, "saved" if ok else store.message,
		copy != null, game.phase, game.time, game.structures.size(), game.units.size(), game.trucks.size(), game.ruins.size()])


func _lot(s, kind: String, from: Vector2, planning := false) -> Vector2:
	for ring in range(3, 26):
		for i in 32:
			var at: Vector2 = (from + Vector2.from_angle(TAU * i / 32.0) * ring * 55.0 / Terrain.GROUND).round()
			if s.game.Builders.problem(s.game, s, kind, at, 0.0, [], planning) == "":
				return at
	return Vector2.INF


func _raise(s, kind: String, level := 1) -> Dictionary:
	var error: String = s.place(kind, _lot(s, kind, s.game.find(s.hq).pos))
	if error:
		print("  no %s: %s" % [kind, error])
		return {}
	var b: Dictionary = s.buildings.back()
	while b.raising:
		s.game.update(0.5)
	while b.level < level:
		error = s.upgrade(b.id)
		if error:
			print("  no better %s: %s" % [kind, error])
			break
		while b.raising:
			s.game.update(0.5)
	return b


## Early on: one site rising, one being upgraded, soldiers in training, plans.
func _ceasefire() -> Game:
	var g := Game.new({"seed": 11, "rival_size": "medium"})
	var s := g.player
	s.credits = 6000
	var hall := _raise(s, "barracks")
	_raise(s, "yard")
	s.train(hall.id, "rifle")
	s.train(hall.id, "rifle")
	s.upgrade(s.buildings[4].id)
	s.place("district", _lot(s, "district", g.find(s.hq).pos))
	s.orders.plan("factory", _lot(s, "factory", g.find(s.hq).pos, true))
	s.orders.change("auto/target/tank/4")
	s.orders.change("auto/level/power/2")
	s.move([s.vanguard], Terrain.SUPPLIES[0])
	g.update(4.3)
	return g


## One of every job in the middle of its work, under fire.
func _jobs() -> Game:
	var g := Game.new({"seed": 12, "rival_size": "large"})
	var s := g.player
	s.credits = 60000
	s.alloy = 400
	for kind in ["power", "power", "yard", "district", "district", "district"]:
		_raise(s, kind, 3 if kind in ["power", "district"] else 1)
	var hall := _raise(s, "barracks", 3)
	var works := _raise(s, "factory", 3)
	_raise(s, "radar")
	_raise(s, "depot", 3)
	_raise(s, "shield")
	_raise(s, "mortar")
	var bunker := _raise(s, "bunker", 2)
	for kind in ["rifle", "rocket", "engineer", "rifle"]:
		s.train(hall.id, kind)
	for kind in ["tank", "siege", "scout"]:
		s.train(works.id, kind)
	g.update(150)
	var of := func(kind: String) -> Array: return s.units.filter(func(u): return u.kind == kind)
	s.enter([of.call("rifle")[0].id, of.call("rocket")[0].id], bunker.id)
	g.update(15)
	# A wall line half built, with a gate going into a finished stretch.
	var from: Vector2 = g.find(s.hq).pos + Vector2(-700, 420)
	s.place_wall(from, from + Vector2(420, 0))
	g.update(20)
	var line: Array = s.forts.filter(func(b): return b.kind == "wall" and b.ready)
	if line.size() > 4:
		s.place("gate", line[2].pos, line[2].angle)
	s.place_wall(from + Vector2(0, 160), from + Vector2(420, 160))
	for kind in ["rifle", "rocket", "engineer"]:
		s.train(hall.id, kind)
	for kind in ["tank", "tank"]:
		s.train(works.id, kind)
	var tank: Dictionary = of.call("tank")[0]
	tank.hp = 90
	s.repair(tank.id)
	s.refit(of.call("scout")[0].id)
	var hurt: Dictionary = g.find(hall.id)
	hurt.hp = int(hurt.max_hp * 0.4)
	s.mend([of.call("engineer")[0].id], hurt.id)
	s.orders.change("auto/rebuild/on")
	s.orders.change("auto/repair/on")
	s.orders.change("auto/toggle")
	s.declare_war()
	# A lost truck, a lost house and a short grid.
	Weapon.hit(g, s.trucks[0], 999, g.rival.hq)
	Weapon.hit(g, s.buildings.filter(func(b): return b.kind == "district")[0], 99999, g.rival.hq)
	Weapon.hit(g, s.buildings.filter(func(b): return b.kind == "power")[1], 99999, g.rival.hq)
	Weapon.resolve(g)
	g.update(1.4)
	# A Union column at the door keeps shells in the air.
	for i in 4:
		g.spawn(g.rival, ["tank", "siege", "rocket", "tank"][i], g.find(s.hq).pos + Vector2(430 + i * 60, -60 + i * 50), PI)
	g.refresh(g.rival, true)
	g.rival.attack(g.rival.units.slice(-4).map(func(u): return u.id), s.hq)
	g.update(1.1)
	s.strike(g.rival.units.back().pos)
	g.update(0.3)
	return g


## Aircraft of both sides in every state: on their pads, being armed, on patrol, in
## the middle of a bombing pass, in a fight and circling without a pad, with bombs in
## the air.
func _wings() -> Game:
	var g := Game.new({"seed": 21, "rival_size": "medium", "style": "air"})
	var s := g.player
	var v := g.rival
	var mind = v.commander
	v.commander = null
	for side in g.sides:
		_supply(g, side)
		for kind in ["power", "power", "power", "district", "district", "district", "radar", "barracks", "factory"]:
			_raise(side, kind, 3 if kind in ["power", "district"] else 1)
	var ours := _raise(s, "airfield", 3)
	var theirs := _raise(v, "airfield", 2)
	_raise(v, "flak")
	_raise(s, "flak")
	_raise(s, "skyguard", 2)
	for kind in ["jet", "jet", "jet", "jet", "gunship"]:
		s.train(ours.id, kind)
	for kind in ["jet", "jet", "gunship", "drone"]:
		v.train(theirs.id, kind)
	g.update(170)
	s.train(ours.id, "drone")
	g.update(15)
	for pair in [[s, v], [v, s]]:
		for b in pair[1].buildings:
			if b.id not in pair[0].scouted:
				Fog.remember(pair[0], b)
	s.declare_war()
	var of := func(side, kind: String) -> Array: return side.units.filter(func(u): return u.kind == kind).map(func(u): return u.id)
	var site := func(side, kind: String) -> Dictionary: return side.buildings.filter(func(b): return b.kind == kind and b.ready)[0]
	var jets: Array = of.call(s, "jet")
	var home: Vector2 = g.find(s.hq).pos
	var say := func(what: String, error: String) -> void:
		if error:
			print("  no %s: %s" % [what, error])
	say.call("raid", v.attack(of.call(v, "jet") + of.call(v, "gunship"), site.call(s, "power").id))
	say.call("watch", v.guard(of.call(v, "drone"), home))
	say.call("patrol", s.patrol(of.call(s, "drone"), home + Vector2(700, 0), home + Vector2(0, 700)))
	say.call("first pair", s.attack([jets[0], jets[1]], site.call(v, "refinery").id))
	say.call("gunship", s.guard(of.call(s, "gunship"), home + Vector2(900, 200)))
	s.orders.change("auto/cover/2")
	s.mark(site.call(v, "power").id)
	# One of the pair has dropped half its bombs, and the Union has just lost its pads.
	for i in 3600:
		g.update(Game.TICK)
		if jets.any(func(id): return g.find(id) and g.find(id).run.get("dropped", 0) >= 3):
			break
	Weapon.hit(g, theirs, 999999, s.hq)
	Weapon.resolve(g)
	g.update(Game.TICK * 2)
	v.commander = mind
	var states := {}
	for u in g.units:
		if u.layer == "air":
			var key := "%s %s%s" % [u.owner, u.flight, " in its pass" if u.run else ""]
			states[key] = states.get(key, 0) + 1
	print("  ", states, ", shots ", g.shots.map(func(shot): return shot.weapon))
	return g


## Both navies in every state: a Landing Craft half way across with four units on board
## and another one waiting for its soldiers, submarines under water and just seen, a
## torpedo and shells on their way, ships at the quay and one on the slip, a rig that
## burns and a Coastal Battery between its two shots.
func _fleet() -> Game:
	var g := Game.new({"seed": 31, "rival_size": "medium", "style": "shadow"})
	var s := g.player
	var v := g.rival
	var mind = v.commander
	v.commander = null
	var yards := {}
	var guns := {}
	for side in g.sides:
		_supply(g, side)
		for kind in ["power", "power", "power", "district", "district", "district", "radar", "barracks", "factory"]:
			_raise(side, kind, {"power": 3, "district": 3, "factory": 2}.get(kind, 1))
		yards[side.id] = _raise(side, "shipyard", 3)
		guns[side.id] = _raise(side, "coastal", 3)
	var say := func(what: String, error: String) -> void:
		if error:
			print("  no %s: %s" % [what, error])
	# Each side pumps from the two deposits closest to its yard.
	var wells := {}
	for side in g.sides:
		var near: Vector2 = yards[side.id].pos
		var all := Terrain.DEPOSITS.duplicate()
		all.sort_custom(func(a, b): return Terrain.distance(a, near) < Terrain.distance(b, near))
		wells[side.id] = all.slice(0, 2)
		for at: Vector2 in wells[side.id]:
			g.spawn(side, "boat", at + Vector2(0, 150))
		g.refresh(side, true)
		for at: Vector2 in wells[side.id]:
			say.call("rig", side.place("offshore", at))
			g.update(60)
	for side in g.sides:
		for kind in ["lander", "lander", "submarine", "submarine", "frigate"]:
			say.call(kind, side.train(yards[side.id].id, kind))
		g.update(170)
	var of := func(side, kind: String) -> Array: return side.units.filter(func(u): return u.kind == kind).map(func(u): return u.id)
	for kind in ["rifle", "rifle", "rifle", "rifle"]:
		s.train(s.buildings.filter(func(b): return b.kind == "barracks")[0].id, kind)
	for kind in ["tank", "tank"]:
		s.train(s.buildings.filter(func(b): return b.kind == "factory")[0].id, kind)
	g.update(60)
	for pair in [[s, v], [v, s]]:
		for b in pair[1].buildings:
			if b.id not in pair[0].scouted:
				Fog.remember(pair[0], b)
	s.declare_war()
	var ours: Array = of.call(s, "lander")
	var squads: Array = of.call(s, "rifle")
	var tanks: Array = of.call(s, "tank")
	say.call("first boarding", s.load(ours[0], [squads[0], squads[1], tanks[0], tanks[1]]))
	for i in 240:
		g.update(0.5)
		if g.find(ours[0]).aboard.size() == 4:
			break
	var beach: Dictionary = Terrain.shore(yards[v.id].pos + Vector2(700, 0))
	say.call("landing", s.unload(ours[0], beach.pos))
	# Each navy goes for the other one's rig, and a Frigate for the shore.
	var rig := func(side) -> int: return side.buildings.filter(func(b): return b.kind == "offshore" and b.ready)[0].id
	say.call("submarines", s.attack(of.call(s, "submarine"), rig.call(v)))
	say.call("their submarines", v.attack(of.call(v, "submarine"), rig.call(s)))
	say.call("frigate", s.attack(of.call(s, "frigate"), yards[v.id].id))
	var boats: Array = of.call(s, "boat")
	say.call("patrol", s.patrol([boats[0]], wells[s.id][0] + Vector2(0, 200), wells[s.id][1] + Vector2(0, 200)))
	for i in 7200:
		g.update(Game.TICK)
		if g.shots.any(func(shot): return shot.weapon == "torpedo"):
			break
	var hurt: Dictionary = g.find(boats[1])
	hurt.hp = int(hurt.max_hp * 0.3)
	say.call("repairs", s.repair(hurt.id))
	say.call("second boarding", s.load(ours[1], [squads[2], squads[3]]))
	say.call("hull", s.train(yards[s.id].id, "frigate"))
	s.orders.change("auto/rigs/3")
	# Their second rig has just been lost, and ours are still being shot at.
	var lost: Array = v.buildings.filter(func(b): return b.kind == "offshore")
	Weapon.hit(g, lost[-1], 999999, s.hq)
	Weapon.resolve(g)
	g.spawn(v, "boat", guns[s.id].pos + Terrain.shore(guns[s.id].pos).normal * 420 / Terrain.GROUND)
	g.refresh(v, true)
	for i in 600:
		g.update(Game.TICK)
		if guns[s.id].get("second", 0) and g.shots.any(func(shot): return shot.weapon == "torpedo"):
			break
	v.commander = mind
	var states := []
	for u in g.units:
		if u.layer == "sea":
			states.append("%s %s %s%s%s" % [u.owner, u.kind, u.order.type, " hidden" if u.get("hidden", false) else "", " with %d" % u.aboard.size() if u.get("aboard") else ""])
	print("  ", ", ".join(states))
	print("  boarding %d, dock %s, slip %s, burning %s, second shot in %d, shots %s" % [g.units.filter(func(u): return u.order.type == "board").size(),
		yards[s.id].dock, yards[s.id].queue, g.ruins.map(func(r): return r.get("burn", 0)), guns[s.id].get("second", 0), g.shots.map(func(shot): return shot.weapon)])
	return g


## The strategic weapons of both sides: a missile each in the air, one that has just been
## shot down and the rounds for the next on their way up, ground that is burnt and a Reactor
## that went with it, clocks that run, a scan, a shield over a base and one on the move.
func _arms() -> Game:
	var g := Game.new({"seed": 41, "rival_size": "large", "style": "armor"})
	var s := g.player
	var v := g.rival
	var mind = v.commander
	v.commander = null
	var tier := {}
	for side in g.sides:
		_supply(g, side)
		for kind in ["power", "power", "power", "power", "district", "district", "district", "radar", "barracks", "factory", "lab"]:
			_raise(side, kind, {"power": 3, "district": 3, "factory": 2}.get(kind, 1))
		tier[side.id] = {}
		for kind in ["reactor", "satellite", "silo", "bastion", "interceptor"]:
			tier[side.id][kind] = _raise(side, kind, 3 if kind == "silo" else 1)
	var spare := _raise(v, "silo", 3)
	for pair in [[s, v], [v, s]]:
		for b in pair[1].buildings:
			if b.id not in pair[0].scouted:
				Fog.remember(pair[0], b)
	s.orders.change("auto/scan/attack")
	s.orders.change("auto/dome/both")
	s.declare_war()
	var say := func(what: String, error: String) -> void:
		if error:
			print("  no %s: %s" % [what, error])
	var wait := func(b: Dictionary) -> void:
		for i in 400:
			if not b.clock:
				break
			g.update(1.0)
	# The first missile finds their Reactor while their Interceptors are switched off.
	v.switch(tier.rival.interceptor.id)
	wait.call(tier.player.silo)
	say.call("first missile", s.fire_silo(tier.player.silo.id, tier.rival.reactor.pos))
	g.update(13.0)
	v.switch(tier.rival.interceptor.id)
	for b in [tier.player.silo, tier.rival.silo, spare]:
		wait.call(b)
	say.call("their missile", v.fire_silo(spare.id, tier.player.interceptor.pos))
	g.update(6.0)
	say.call("second missile", s.fire_silo(tier.player.silo.id, g.find(v.hq).pos))
	g.update(1.0)
	say.call("their second missile", v.fire_silo(tier.rival.silo.id, g.find(s.hq).pos))
	var meadow: Vector2 = g.find(v.hq).pos + Vector2(700, 300)
	var tanks := range(4).map(func(_i): return g.spawn(v, "tank", _clear(g, meadow)).id)
	g.refresh(v, true)
	say.call("column", v.move(tanks, meadow + Vector2(500, 0)))
	g.update(1.0)
	say.call("scan", s.scan(tier.player.satellite.id, g.find(v.hq).pos))
	say.call("moving shield", v.protect(tier.rival.bastion.id, g.find(tanks[0]).pos, tanks))
	g.update(3.0)
	say.call("shield", s.protect(tier.player.bastion.id, g.find(s.hq).pos))
	s.ration(tier.player.interceptor.id, true)
	g.update(0.6)
	v.commander = mind
	print("  in the air %s, clocks %s, rounds %d and %.1f s, scans %d, shields %d, burnt %s" % [
		g.strategic.launches.map(func(m): return [m.side, m.left]), s.countdowns().map(func(row): return [row.side, row.left]),
		tier.player.interceptor.rounds, tier.player.interceptor.cooldown, g.strategic.sweeps.size(), g.strategic.shields.size(),
		g.strategic.scars.map(func(scar): return scar.kind)])
	return g


## Hackers of both sides in each other's bases, one of them about to be traced,
## while a Lab works, freight is on the road and a veil hides part of the base.
func _signals() -> Game:
	var g := Game.new({"seed": 13, "rival_size": "medium", "style": "shadow"})
	var s := g.player
	var v := g.rival
	# The Union's commander waits until the scene is set.
	var mind = v.commander
	v.commander = null
	for side in g.sides:
		_supply(g, side)
		for kind in ["power", "power", "district", "district", "radar", "barracks", "factory"]:
			_raise(side, kind, 3 if kind in ["power", "district"] else 1)
	var lab := _raise(s, "lab")
	var terminal := _raise(s, "freight", 2)
	_raise(s, "veil")
	_raise(v, "freight")
	_raise(v, "veil")
	var wall := _stretch(v, g.find(v.hq).pos)
	v.place_wall(wall, wall + Vector2(320, 0))
	g.update(30)
	var line: Array = v.forts.filter(func(b): return b.kind == "wall" and b.ready)
	v.place("gate", line[3].pos, line[3].angle)
	g.update(10)
	# Each side hacks from a Bureau that stands halfway, within reach.
	var home: Vector2 = g.find(s.hq).pos
	var away: Vector2 = g.find(v.hq).pos
	var bureaus := []
	for pair in [[s, away, home], [v, home, away]]:
		var at: Vector2 = pair[1] + ((pair[2] - pair[1]) * Terrain.GROUND).limit_length(1700) / Terrain.GROUND
		g.spawn(pair[0], "scout", _clear(g, at))
		g.refresh(pair[0], true)
		var b := g.structure(pair[0], "bureau", _lot(pair[0], "bureau", at))
		g.refresh(pair[0], true)
		for i in 2:
			pair[0].upgrade(b.id)
			g.update(60)
		for i in b.stats.seats:
			pair[0].recruit(b.id)
		bureaus.append(b)
	for pair in [[s, v], [v, s]]:
		for b in pair[1].buildings:
			if b.id not in pair[0].scouted:
				Fog.remember(pair[0], b)
	var first := func(side, kind: String) -> int: return side.buildings.filter(func(b): return b.kind == kind and b.ready)[0].id
	var near := func(side, kind: String, from: Vector2) -> int:
		var found: Array = side.buildings.filter(func(b): return b.kind == kind and b.working)
		found.sort_custom(func(a, b): return Terrain.distance(a.pos, from) < Terrain.distance(b.pos, from))
		return found[0].id
	var gate: Dictionary = g.find(first.call(v, "gate"))
	var operator := g.spawn(s, "operator", _clear(g, gate.pos))
	g.refresh(s, true)
	g.update(1.0)
	s.declare_war()
	var order := func(side, seat: int, op: String, target: int) -> void:
		var h: Dictionary = side.hackers[seat]
		var error: String = side.hack(h.id, op, target)
		if error:
			print("  no %s: %s" % [op, error])
	s.research(lab.id, "armor")
	s.trade(terminal.id, "sell")
	v.trade(first.call(v, "freight"), "buy")
	order.call(s, 0, "siphon", near.call(v, "refinery", bureaus[0].pos))
	order.call(s, 1, "lock", near.call(v, "factory", bureaus[0].pos))
	order.call(v, 0, "investigate", near.call(s, "radar", bureaus[1].pos))
	order.call(v, 1, "blackout", near.call(s, "power", bureaus[1].pos))
	g.update(2.0)
	order.call(s, 2, "blackout", near.call(v, "power", bureaus[0].pos))
	g.update(18.0)
	order.call(s, 3, "takeover", near.call(v, "cannon", bureaus[0].pos))
	for h in s.hackers:
		if h.unit == operator.id:
			var error: String = s.hack(h.id, "open", gate.id)
			if error:
				print("  no open: " + error)
	g.update(11.5)
	for side in g.sides:
		for h in side.hackers:
			print("  %s %d: %s %s, work %.2f, trace %.2f" % [side.id, h.id, h.op, h.state, h.work, h.trace])
	v.commander = mind
	return g


## Money for everything, and somebody who looks at the ground before anything can
## stand on it.
func _supply(g: Game, side) -> void:
	side.credits = 90000
	side.alloy = 400
	for i in 4:
		g.spawn(side, "scout", _clear(g, g.find(side.hq).pos + Vector2.from_angle(TAU * i / 4.0) * 700.0 / Terrain.GROUND))
	g.refresh(side, true)
	g.update(0.1)


## Where a straight wall fits.
func _stretch(s, from: Vector2) -> Vector2:
	for ring in range(4, 26):
		for i in 32:
			var at: Vector2 = (from + Vector2.from_angle(TAU * i / 32.0) * ring * 55.0 / Terrain.GROUND).round()
			if s.wall_line(at, at + Vector2(320, 0)).all(func(p): return s.game.Builders.problem(s.game, s, "wall", p, 0.0, []) == ""):
				return at
	return Vector2.INF


## Open ground for a squad next to `from`.
func _clear(g: Game, from: Vector2) -> Vector2:
	var routes = g.planner("player", 26.0)
	for ring in range(0, 14):
		for i in maxi(1, ring * 6):
			var at: Vector2 = from + Vector2.from_angle(TAU * i / maxi(1, ring * 6)) * ring * 60.0 / Terrain.GROUND
			if routes._open(at) and g.units.all(func(u): return Terrain.distance(u.pos, at) > 100):
				return at
	return from


## Two commanders, twenty-four minutes in: the first match that is still going
## on by then with somebody in the other's base.
func _late() -> Game:
	var g: Game
	for number in range(64, 84):
		g = Game.new({"seed": number, "rival_size": "large", "style": ["armor", "air"][number % 2]})
		g.player.commander = Commander.new("shadow", "large")
		for second in 1440:
			if second == 540:
				g.player.declare_war()
			g.update(1.0)
			g.events.clear()
			if g.finished():
				break
		g.player.commander = null
		g.update(0.4)
		if not g.finished() and g.intrusions:
			print("  seed %d" % number)
			break
	return g
