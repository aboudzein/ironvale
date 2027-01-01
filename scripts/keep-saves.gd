extends SceneTree
## Writes Skirmish saves with the game it runs on, for later versions to open.
## Run it once on each released commit and keep the files:
##
##   godot --headless --path native --script "$PWD/scripts/keep-saves.gd" -- "$PWD/native/tests/fixtures/skirmish-011"
##
## The releases suite opens every save in every such folder.
const Commander = preload("res://game/skirmish/commander/commander.gd")
const Game = preload("res://game/skirmish/skirmish.gd")
const Store = preload("res://app/city_store.gd")
const Terrain = preload("res://game/terrain.gd")
const Weapon = preload("res://game/skirmish/jobs/weapon.gd")
var _folder := ""


func _initialize() -> void:
	_folder = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_folder)
	_map("highland-reach")
	_keep("ceasefire", _ceasefire())
	_keep("jobs", _jobs())
	_map("twin-lakes")
	_keep("late", _late())
	quit()


func _map(id: String) -> void:
	Terrain.use_map(Terrain.decode(load("res://maps/%s.json" % id).data))


func _keep(name: String, game: Game) -> void:
	var store := Store.new(_folder.path_join(name + ".iv"))
	var ok: bool = store.save(game)
	var copy = store.resume_match({}, load("res://kernel/maps.gd").new(), 0, func(_g, _s): return Commander.new())
	print("%s: %s, opens %s, %s at %.1f s, %d buildings, %d units, %d trucks, %d ruins" % [name, "saved" if ok else store.message,
		copy != null, game.phase, game.time, game.structures.size(), game.units.size(), game.trucks.size(), game.ruins.size()])


func _lot(s, kind: String, from: Vector2, planning := false) -> Vector2:
	for ring in range(3, 16):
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


## Two commanders, twenty-four minutes in.
func _late() -> Game:
	var g := Game.new({"seed": 64, "rival_size": "large", "style": "armor"})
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
	return g
