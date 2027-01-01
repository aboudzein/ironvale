extends SceneTree
const Union = preload("res://game/skirmish/commander/commander.gd")
const Save = preload("res://game/skirmish/save.gd")
const Game = preload("res://game/skirmish/skirmish.gd")
const Terrain = preload("res://game/terrain.gd")
const Weapon = preload("res://game/skirmish/jobs/weapon.gd")
var passed := 0
var failed := 0


class Commander:
	var decision := 0

	func tick(g, _side) -> void:
		if g.tick % 10 == 0:
			decision = g.rng.randi()

	func snapshot() -> Dictionary:
		return {"decision": decision}

	func restore(data: Dictionary) -> bool:
		if not data.get("decision") is int:
			return false
		decision = data.decision
		return true


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func make_commander(_g, _s) -> Commander:
	return Commander.new()


func _initialize() -> void:
	var g := Game.new({"seed": 765})
	g.rival.commander = Commander.new()
	check(g.rival.train(g.rival.buildings[3].id, "rifle") == "", "Train")
	g.player.orders.change("auto/toggle")
	g.player.orders.change("auto/reserve/100")
	g.player.orders.plan("barracks", Terrain.START[0] - Vector2(0, 245))
	g.update(4.173)
	_replay(g)
	_gate_crossings()
	_combat()
	_ruins()
	_gate_cancel()
	_grazing()
	print("Skirmish saves: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _replay(g) -> void:
	var raw := Save.capture(g)
	var d: Dictionary = bytes_to_var(var_to_bytes(raw))
	var copy := Save.restore(d, make_commander)
	check(copy != null, "Restore " + g.phase)
	if not copy:
		return
	check(Save.capture(copy) == raw, "Identical checkpoint")
	g.events.clear()
	for i in 600:
		g.update(Game.TICK)
		copy.update(Game.TICK)
		if g.events != copy.events:
			check(false, "Different events on tick %d" % i)
			return
		g.events.clear()
		copy.events.clear()
		if (i + 1) % 60 == 0:
			check(Save.capture(g) == Save.capture(copy), "Equal after %d ticks" % (i + 1))
	check(g.intel.coverage == copy.intel.coverage and g.rival.intel.coverage == copy.rival.intel.coverage,
			"Exact fog for each side")
	var before := Save.capture(g)
	for patch in [{"phase": "won"}, {"next_id": 1}, {"revision": -1}, {"random": 2.0},
			{"bank": NAN}, {"config": {}}, {"known": {}}, {"structures": []}, {"claimed": [-1]}]:
		var bad := d.duplicate(true)
		bad.merge(patch, true)
		check(Save.restore(bad, make_commander) == null, "Rejected " + str(patch))
	for patch in [{"hp": 10001}, {"pos": Vector2.INF}, {"kind": "uninstalled"}, {"work": 1.5},
			{"id": 0}, {"garrison": [1]}, {"queue": ["rifle"]}, {"raising": 2}]:
		var bad := d.duplicate(true)
		bad.structures[0].merge(patch, true)
		check(Save.restore(bad, make_commander) == null, "Rejected site " + str(patch))
	for patch in [{"hp": -1}, {"id": 1}, {"order": {}}, {"path": [Vector2.INF]}, {"speed": 1234}, {"inside": 777}]:
		var bad := d.duplicate(true)
		bad.units[0].merge(patch, true)
		check(Save.restore(bad, make_commander) == null, "Rejected unit " + str(patch))
	var broken := d.duplicate(true)
	broken.rival.commander.decision = "bad"
	check(Save.restore(broken, make_commander) == null, "Commander refusal")
	broken = d.duplicate(true)
	broken.trucks[0].rig.work = 999
	check(Save.restore(broken, make_commander) == null, "Bad cargo clock")
	broken = d.duplicate(true)
	broken.player.orders.cuts.clear()
	check(Save.restore(broken, make_commander) == null, "Invalid cut order")
	broken = d.duplicate(true)
	broken.rival.samples[0] = Vector2.ZERO
	check(Save.restore(broken, make_commander) == null, "Forged observer")
	if d.rival.scouted:
		broken = d.duplicate(true)
		broken.rival.scouted.values()[0].jobs = {"produce": {}}
		check(Save.restore(broken, make_commander) == null, "Reject forged scouting data")
	check(before == Save.capture(g), "Live game unaffected")


func _combat() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	var g := Game.new({"seed": 888})
	g.rival.commander = Commander.new()
	var s := g.player
	var pos := Terrain.START[0]
	var bunker := g.structure(s, "bunker", pos + Vector2(-60,-250))
	var rifle := g.spawn(s, "rifle", bunker.pos + Vector2(-115,0))
	var farm := g.structure(s, "district", pos + Vector2(-310, 200))
	var missile := g.structure(s, "missile", pos + Vector2(450, -100))
	var tank := g.spawn(g.rival, "tank", missile.pos + Vector2(355, 0))
	for user in g.sides:
		g.refresh(user, true)
	check(s.enter([rifle.id], bunker.id) == "", "Enter")
	check(s.upgrade(farm.id) == "", "Upgrade")
	Weapon.hit(g, bunker, 800, tank.id)
	s.repair(bunker.id)
	s.switch(s.buildings[3].id)
	g.update(1.15)
	s.declare_war()
	g.update(Game.TICK)
	check(s.dark.size() > 0 and farm.raising and bunker.mending and bunker.garrison.size() == 1, "Concurrent work and blackout")
	check(g.shots.size() > 0 and not g.rival.scouted.is_empty(), "Projectile and scouting")
	_replay(g)


func _ruins() -> void:
	var g := Game.new({"commander": false})
	var b := g.structure(g.rival, "barracks", Terrain.START[0] + Vector2(0, 800), 0.0, false)
	b.work = 0.375
	Weapon.hit(g, b, 5000, g.player.hq)
	Weapon.resolve(g)
	var data := Save.capture(g)
	var copy := Save.restore(data)
	check(copy != null and copy.ruins[0].style == "cinder" and copy.ruins[0].work == b.work, "Preserve unfinished ruins")
	check(copy != null and copy.rival.lost == {"barracks": 1} and copy.player.lost.is_empty(), "Restore losses by side and kind")
	data.rival.lost.barracks = -1
	check(Save.restore(data) == null, "Reject negative loss count")
	data.rival.lost.barracks = 1
	data.ruins[0].work = NAN
	check(Save.restore(data) == null, "Reject invalid collapse progress")


func _gate_crossings() -> void:
	var factory := func(_g, _s): return Union.new()
	var g := Game.new({"seed": 5})
	var s := g.player
	s.credits = 20000
	g.structure(s, "barracks", Vector2(1987, 1461))
	var bunker := g.structure(s, "bunker", Terrain.START[0] - Vector2(0, 350))
	var rifle := g.spawn(s, "rifle", bunker.pos + Vector2(110, 0))
	g.refresh(s, true)
	check(s.enter([rifle.id], bunker.id) == "", "Send squad to Bunker")
	check(s.sell(s.trucks[0].home) == "" and s.place("refinery", Vector2(2240, 1637)) == "", "Long ore road")
	g.update(40)
	var road: Array = s.trucks[0].rig.path
	var cross: Vector2 = road[0].lerp(road[1], 0.6)
	var heading: float = ((road[1] - road[0]) * Terrain.GROUND).angle()
	check(s.place("gate", cross, heading + PI / 2) == "", "Gate across ore road")
	g.update(6)
	var gate: Dictionary = s.buildings.back()
	var offset := Vector2.from_angle(heading) * 45 / Terrain.GROUND
	var tank := g.spawn(s, "tank", cross - offset)
	g.refresh(s, true)
	g.update(Game.TICK)
	check(s.move([tank.id], cross + offset) == "" and tank.path.size() == 1, "Drive through gate")
	check(gate.working and rifle.inside == bunker.id and s.trucks[0].rig.path.size() == 2 and g.rival.commander != null,
			"Working gate and occupied Bunker in commander match")
	var clock := RandomNumberGenerator.new()
	clock.seed = 1105
	s.declare_war()
	for i in 32:
		var data := Save.capture(g)
		var copy := Save.restore(bytes_to_var(var_to_bytes(data)), factory)
		check(copy != null and data == Save.capture(copy), "Gate crossing checkpoint at tick %d" % g.tick)
		g.update(clock.randi_range(1, 240) * Game.TICK)


func _gate_cancel() -> void:
	var g := Game.new({"commander": false})
	var s := g.player
	var center := Terrain.START[0] + Vector2(0, 350)
	g.structure(s, "barracks", center + Vector2(300, 0))
	var original := []
	for i in 3:
		var wall := g.structure(s, "wall", center + Vector2((i - 1) * 45, 0))
		for level in range(2, i + 2):
			wall.raising = level
			g.finish_site(wall)
		wall.hp -= 23 + i
		original.append(wall.id)
	g.refresh(s, true)
	var before: Array = s.forts.duplicate(true)
	check(s.place("gate", center) == "", "Replace upgraded walls")
	var gate: Dictionary = s.forts.back()
	g.update(1)
	var data := Save.capture(g)
	var copy := Save.restore(data)
	check(copy != null and Save.capture(copy) == data, "Save an unfinished replacement gate")
	if not copy:
		return
	for game in [g, copy]:
		var side = game.player
		check(side.cancel(gate.id) == "" and side.forts == before and original.all(func(id): return game.find(id) in side.forts),
				"Cancel restores original ids, levels, damage and links")
		check(Save.restore(Save.capture(game)) != null, "Restored walls save in id order")
	var lost := Save.restore(data)
	Weapon.hit(lost, lost.find(gate.id), 10000, lost.rival.hq)
	Weapon.resolve(lost)
	check(lost.player.forts.is_empty() and Save.restore(Save.capture(lost)) != null, "A destroyed gate consumes the walls")
	var done := Save.restore(data)
	done.update(5)
	check(done.find(gate.id).ready and Save.capture(done).gate_walls.is_empty(), "Completed gate consumes the walls")
	for patch in [{"hp": 9999}, {"id": s.hq}, {"id": s.vanguard}, {"owner": "rival"}, {"kind": "power"},
			{"pos": center + Vector2(500, 0)}]:
		var forged := data.duplicate(true)
		forged.gate_walls[gate.id][0].merge(patch, true)
		check(Save.restore(forged) == null, "Reject invalid wall under gate " + str(patch))


func _grazing() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	var g := Game.new({"commander": false})
	var site := g.structure(g.player, "factory", Vector2(8000, 3700))
	var u := g.spawn(g.player, "tank", site.pos - Vector2(300, 0))
	g.refresh(g.player, true)
	for overlap in [0.008, 0.22, 1.0, 40.0]:
		var mid: Vector2 = site.pos + Vector2(0, site.radius + u.radius - overlap) / Terrain.GROUND
		u.pos = mid - Vector2(200, 0)
		u.destination = mid + Vector2(200, 0)
		u.path = [u.destination]
		u.moving = true
		u.route_revision = g.layout_revision
		g.refresh(g.player)
		g.player.intel.reset(g.player)
		var data := Save.capture(g)
		var copy := Save.restore(data)
		check(copy != null, "Restore a route overlapping by %s" % overlap)
		if not copy:
			continue
		if overlap <= 1.0:
			check(Save.capture(copy) == data, "Ordinary interpolation drift keeps the exact path")
		else:
			var tank := copy.find(u.id)
			check(tank.route_revision != copy.layout_revision, "Queue an obstructed route for replanning")
			copy.update(Game.TICK)
			check(tank.route_revision == copy.layout_revision and tank.path != u.path
					and copy.planner(tank.owner, tank.radius).valid_path(u.pos, [tank.pos] + tank.path),
					"Detour before taking the first step")
	for invalid in [Vector2.INF, Vector2(NAN, 1), Vector2(-2, 1), "bad"]:
		var data := Save.capture(g)
		data.units.back().path.push_front(invalid)
		check(Save.restore(data) == null, "Invalid route point " + str(invalid))
	var large := Save.capture(g)
	large.units.back().path.resize(4097)
	large.units.back().path.fill(u.destination)
	check(Save.restore(large) == null, "Reject oversized route")
	u.pos = site.pos
	g.player.intel.reset(g.player)
	var cleared := Save.restore(Save.capture(g))
	check(cleared != null and cleared.planner(u.owner, u.radius)._open(cleared.find(u.id).pos),
			"Move a covered tank to free ground")
	check(cleared != null and Save.restore(Save.capture(cleared)) != null, "Resave the displaced tank before a tick")
	_ore_routes()


func _ore_routes() -> void:
	var g := Game.new({"commander": false})
	var t: Dictionary = g.player.trucks.front()
	var home: Vector2 = g.find(t.home).pos
	for field in ["pos", "dock", "path", "leg"]:
		var data := Save.capture(g)
		var r: Dictionary = data.trucks.front().rig
		if field == "dock":
			r.dock = home
			r.path[0] = home
		elif field == "pos":
			r.pos = home
		else:
			r[field].insert(1 if field == "path" else 0, home)
		var copy := Save.restore(data)
		check(copy != null and copy.fleet.dirty, "Plan a new haul after a covered " + field)
		if copy:
			copy.update(Game.TICK)
			var rig: Dictionary = copy.find(t.id).rig
			var routes := copy.planner(t.owner, t.radius)
			check(routes.valid_path(rig.dock, rig.path) and routes.valid_path(rig.pos, rig.leg),
					"Safe haul from the first tick after a covered " + field)
	g.structure(g.player, "wall", t.pos)
	g.refresh(g.player, true)
	var pending := Save.capture(g)
	var resumed := Save.restore(pending)
	check(resumed != null and Save.capture(resumed) == pending, "Keep a pending ore detour until the tick")
	if resumed:
		g.update(Game.TICK)
		resumed.update(Game.TICK)
		check(Save.capture(g) == Save.capture(resumed), "Pick the same free dock after construction")
