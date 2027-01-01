extends SceneTree
const Game = preload("res://game/skirmish/skirmish.gd")
const Base = preload("res://game/skirmish/commander/base.gd")
const Terrain = preload("res://game/terrain.gd")
const Routes = preload("res://game/navigation.gd")
const Units = preload("res://game/catalogs/units.gd")
const Rules = preload("res://game/rules.gd")
var passed := 0
var failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(message)


func _initialize() -> void:
	_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	_map(Terrain.decode(Terrain.DEFAULT.data))
	for path in OS.get_cmdline_user_args():
		_map(Terrain.parse(FileAccess.get_file_as_string(path)))
	print("Union deployment: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _map(map: Dictionary) -> void:
	Terrain.use_map(map)
	if map.id in ["highland-reach", "twin-lakes", "foundry-plains"]:
		_flanks()
	var homes: Array = [Rules.IDLE] + map.starts
	if map.id == Terrain.DEFAULT_ID:
		homes.append_array([Terrain.WORLD * Vector2(0.5, 0.4),
			Terrain.FRONTS[0].move_toward(Terrain.WORLD / 2.0, 234), Vector2(2150, 1620)])
	for home in homes:
		var g := Game.new({"commander": false}, home)
		var label := "%s from %s " % [map.id, home]
		_check(g.deployment_error == "", label + g.deployment_error)
		if g.deployment_error:
			continue
		var s := g.rival
		var apron: Vector2 = g.find(s.vanguard).pos
		var plan := Base.begin(s.buildings, Base.OPENING + Base.GROWTH, apron, s.deposits)
		while plan.pending:
			Base.advance(plan)
		_check(plan.sites.size() == 22, label + "plan size " + str(plan.sites.size()))
		s.credits = 10000
		for i in range(7, plan.sites.size()):
			var b: Dictionary = plan.sites[i]
			if i >= s.size:
				_check(s.problem(b.kind, b.pos) == "", label + "unavailable " + str(b))
				g.structure(s, b.kind, b.pos)
				g.refresh(s, true)
			if s.size not in Base.LIMIT.values():
				continue
			var routes := Routes.new(g.structures, 40)
			_check(not routes.route(apron, g.find(g.player.vanguard).pos).is_empty(), label + "blocked column")
			for site in s.buildings:
				_check(Base.clear(site.pos, site.radius, g.structures.filter(func(other): return other != site)),
					label + "overlap " + site.kind)
				if site.jobs.has("produce"):
					var radius: float = Units.spec("siege" if site.kind == "factory" else "rifle").radius
					_check(Base.rollout_clear(g.structures, site, apron, radius), label + "blocked " + site.kind)
			g.fleet.discover(g)
			g.fleet.plan(g)
			for t in s.trucks:
				_check(t.ore in Terrain.ORE, label + "stranded truck")


func _flanks() -> void:
	var seen := {}
	for seed in [1, 2, 1]:
		var g := Game.new({"seed": seed, "commander": false})
		var hq: Vector2 = g.find(g.rival.hq).pos
		if seen.has(seed):
			_check(hq == seen[seed], "Same seed preserves starting site")
		seen[seed] = hq
		var p: Dictionary = g.player.trucks.front()
		var r: Dictionary = g.rival.trucks.front()
		var distance := Routes.length_from(p.dock, p.rig.path)
		_check(absf(Routes.length_from(r.dock, r.rig.path) - distance) <= distance * 0.35,
				"Comparable ore routes on " + Terrain.current.id)
	_check(seen[1] != seen[2], "Both mining flanks in use on " + Terrain.current.id)
