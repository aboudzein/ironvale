extends SceneTree
const Game = preload("res://game/skirmish/skirmish.gd")
const Save = preload("res://game/skirmish/save.gd")
const Routes = preload("res://game/skirmish/routes.gd")
const Regions = preload("res://game/skirmish/regions.gd")
const Terrain = preload("res://game/terrain.gd")
var passed := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	_connections()
	_openings()
	_masks()
	_formation()
	_gate_range()
	_assaults()
	_covered_goal()
	_gate_exit()
	_truck_roads()
	_changing_base()
	_pockets()
	print("Skirmish route cache: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _connections() -> void:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, 10, 8)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var regions := Regions.new(grid)
	for x in [4, 5]:
		for y in 8:
			grid.set_point_solid(Vector2i(x, y))
			regions.changed(y)
	for gap in [Vector2i(4, 4), Vector2i(5, 3), Vector2i(5, 4), Vector2i(4, 4)]:
		grid.set_point_solid(gap, not grid.is_point_solid(gap))
		regions.changed(gap.y)
		for y in 8:
			for x in 10:
				var cell := Vector2i(x, y)
				if not grid.is_point_solid(cell):
					_check(regions.connected(grid, Vector2i.ZERO, cell) == \
							not grid.get_id_path(Vector2i.ZERO, cell).is_empty(), "Reachability at " + str(cell))


func _masks() -> void:
	var g := Game.new({"commander": false})
	var gate := g.structure(g.player, "gate", Terrain.TANK_START)
	var wall := g.structure(g.rival, "wall", gate.pos + Vector2(75, 0))
	g.refresh(g.player, true)
	for ignored in [0, wall.id, gate.id, 0]:
		for s in g.sides:
			var cache := g.planner(s.id, 40, ignored)
			var fresh := Routes.new(Routes.obstacles(g, s.id, ignored), 40)
			fresh._prepare_grid()
			_check(cache._obstacles == fresh._obstacles, "Owner and focus filter")
			for y in cache._bounds.size.y:
				for x in cache._bounds.size.x:
					var cell := Vector2i(x, y)
					if cache._grid.is_point_solid(cell) != fresh._grid.is_point_solid(cell):
						_check(false, "Overlapping footprints at " + str(cell))
						return
		if ignored == gate.id:
			g.remove(wall)
			g.remove(gate)
			g.refresh(g.player, true)


func _formation() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	var g := Game.new({"commander": false})
	var p := g.player
	var planner := g.planner(p.id, 40)
	var ids := []
	for y in range(-6, 7):
		for x in range(-6, 7):
			var pos := Terrain.TANK_START + Vector2(x, y) * 92 / Terrain.GROUND
			if ids.size() < 16 and planner._open(pos):
				ids.append(g.spawn(p, "tank", pos).id)
	g.refresh(p, true)
	var apron: Vector2 = g.find(g.rival.vanguard).pos
	_check(ids.size() == 16 and p.move(ids, apron) == "", "Long group order")
	_check(p.units.slice(1).all(func(u): return u.moving and planner.valid_path(u.pos, u.path)),
			"Joined first and last legs clear obstacles")
	var next: Array = g.find(ids[1]).path
	var original := next.duplicate()
	g.find(ids[0]).path.pop_front()
	_check(next == original, "Vehicles consume independent waypoint lists")
	p.declare_war()
	p.scouted[g.rival.hq] = g.find(g.rival.hq)
	_check(p.attack(ids, g.rival.hq) == "", "Long group assault")
	_check(p.units.slice(1).all(func(u): return u.moving and planner.valid_path(u.pos, u.path)),
			"Assault routes reach a firing position")


func _gate_range() -> void:
	var g := Game.new({"commander": false})
	var center := Vector2(8000, 3700)
	var gate := g.structure(g.rival, "gate", center)
	# A nearly broken gate makes the straight route through the end
	# slot cheaper than walking around, even on an open test field.
	gate.hp = 1
	for kind in ["rifle", "rocket"]:
		var u := g.spawn(g.player, kind, center - Vector2(450, 0))
		var planner := Routes.new(Routes.obstacles(g, u.owner), u.radius, u.owner)
		var plan := planner.breach(u.pos, center + Vector2(250, 0), u.range - 2)
		_check(plan.get("breach") == gate.id and plan.path and Terrain.distance(plan.path.back(), center) <= u.range,
				kind + " can fire on the middle of a gate after a breach approach")


func _covered_goal() -> void:
	var goal := Vector2(8000, 3700)
	for action in ["move", "guard", "sealed"]:
		var g := Game.new({"commander": false})
		var s := g.player
		var u := g.spawn(s, "tank", goal - Vector2(900, 0))
		g.refresh(s, true)
		_check(s.call("move" if action == "sealed" else action, [u.id], goal) == "", "Open destination")
		g.update(0.5)
		var site := g.structure(s, "district", goal)
		if action == "sealed":
			for i in 12:
				g.structure(s, "wall", u.pos + Vector2.from_angle(i * TAU / 12) * 110 / Terrain.GROUND)
		g.refresh(s, true)
		g.update(8)
		if action == "sealed":
			_check(not u.moving and u.order.type == "hold" and g.events.any(
					func(e): return e.type == "alert" and e.kind == "blocked" and e.id == u.id),
					"Hold and report an isolated vehicle")
		else:
			var d := Terrain.distance(u.pos, goal)
			_check(d >= site.radius + u.radius and d < site.radius + u.radius + 45 and u.post == u.pos \
					and u.order.type == ("guard" if action == "guard" else "hold"),
					"Find the closest open ground for a covered " + action)


func _gate_exit() -> void:
	for capture in [false, true]:
		var g := Game.new({"commander": false})
		var s := g.player
		var gate := g.structure(s, "gate", Vector2(8000, 3700), 0.3)
		var u := g.spawn(s, "tank", gate.pos)
		g.refresh(s, true)
		var normal := Vector2.from_angle(gate.angle + PI / 2) / Terrain.GROUND
		if capture:
			var e := g.spawn(g.rival, "engineer", gate.pos - normal * 65)
			g.refresh(g.rival, true)
			g._observe()
			s.declare_war()
			gate.hp = 200
			_check(g.rival.capture([e.id], gate.id) == "", "Approach a disabled gate")
			g.update(1)
			_check(gate.owner == g.rival.id, "Enemy takes the gate")
		else:
			s.switch(gate.id)
		var planner := g.planner(s.id, u.radius)
		var goal: Vector2 = gate.pos + normal * (180 if capture else -180)
		_check(not planner.route(goal, gate.pos), "Closed gate forbids new entry")
		_check(s.move([u.id], goal) == "", "Parked tank may leave a closed gate")
		g.update(0.1)
		var copy := Save.restore(Save.capture(g))
		_check(copy != null and u.moving, "Restore a tank partway out of a closed gate")
		g.update(3)
		_check(u.pos == goal and not planner.route(u.pos, gate.pos), "Exit without opening a route back in")


func _assaults() -> void:
	var g := Game.new({"commander": false})
	var center := Vector2(8000, 3700)
	var target := g.structure(g.rival, "factory", center)
	var u := g.spawn(g.player, "tank", center - Vector2(900, 0))
	var walls := []
	for i in 36:
		walls.append(g.structure(g.rival, "wall", center + Vector2.from_angle(TAU * i / 36) * 360 / Terrain.GROUND))
	g.refresh(g.rival, true)
	var previous: AStarGrid2D
	for i in [18, 17, 19, 18]:
		walls[i].hp = 1
		var planners := {}
		var result := Game.Movement.assault(g, u, target, planners)
		var fresh := Routes.new(Routes.obstacles(g, u.owner, target.id), u.radius, u.owner)
		_check(result.has("breach") and result == fresh.breach(u.pos, target.pos, u.range - 2),
				"Damage and overlapping wall weights match a fresh assault")
		var grid: AStarGrid2D = planners.values()[0]._grid
		_check(not previous or grid == previous, "Separate attacks reuse the weighted grid")
		previous = grid
		walls[i].hp = walls[i].max_hp


# A parked rig can probe the same points for many layout revisions.
# Compare cached and cold geometry after a new obstacle and its removal.
func _truck_roads() -> void:
	var g := Game.new({"commander": false})
	var s := g.player
	var center := Vector2(8000, 3700)
	var site := g.structure(s, "refinery", center)
	var seam := center + Vector2(650, 0)
	var dock := center + Vector2(site.radius + 42, 0)
	var gate := g.structure(s, "gate", center + Vector2(300, 0), PI / 2)
	g.refresh(s, true)
	var shuttle := Game.Truck.Shuttle.new([])
	for i in 6:
		if i == 2:
			g.structure(s, "wall", dock)
			g.refresh(s, true)
		if i == 4:
			g.remove(s.buildings.back())
			g.refresh(s, true)
		s.switch(gate.id)
		shuttle.configure(g, s.id)
		var cold := Routes.new(Routes.obstacles(g, s.id), 30)
		var expected := cold.route(dock, seam)
		var path := shuttle.route(dock, seam)
		_check(path == expected, "Gate and berth changes match a new road search")
		path.clear()
		_check(shuttle.route(dock, seam) == expected, "A truck cannot consume another's waypoints")
		var original := Game.Truck.Planner.new(Routes.obstacles(g, s.id))
		_check(shuttle._approaches(center, dock) == original._approaches(center, dock), "Invalidate affected loading arcs")


# A collapse can merge several chambers from either side of a row.
# Verify membership and the largest component after each new opening.
func _openings() -> void:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, 23, 17)
	grid.update()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1414
	var regions := Regions.new(grid)
	for round_index in 4:
		for i in 340:
			var p := Vector2i(rng.randi_range(0, 22), rng.randi_range(0, 16))
			grid.set_point_solid(p)
			regions.changed(p.y)
		for batch in 32:
			for i in 13:
				var p := Vector2i(rng.randi_range(0, 22), rng.randi_range(0, 16))
				grid.set_point_solid(p, false)
				regions.changed(p.y, true)
			var fresh := Regions.new(grid)
			var labels := {}
			var reverse := {}
			for y in 17:
				for x in 23:
					var p := Vector2i(x, y)
					if grid.is_point_solid(p):
						continue
					var same := regions.largest(grid, p) == fresh.largest(grid, p)
					var a := regions._component(p)
					var b := fresh._component(p)
					if not same or labels.get_or_add(a, b) != b or reverse.get_or_add(b, a) != a:
						_check(false, "Joined regions after opening %s, %s" % [batch, p])
						return
			var runs := 0
			for row: PackedInt32Array in regions._runs:
				runs += row.size() / 2
			for land: int in labels:
				var spread := regions._spread(land)
				runs -= spread.size()
				if not spread.all(func(run: Array) -> bool: return regions._root(run[0]) == land):
					runs += 1000
			_check(runs == 0, "A walk from one cell finds the whole component and nothing else")


# Use the original Haul planner for berths and the same Skirmish detour
# rules, with fresh obstacles, no spatial buckets and no remembered probes.
class ColdShuttle extends Game.Truck.Planner:
	var roads: Routes

	func _init(layout: Array) -> void:
		super(layout)
		roads = Routes.new(layout, RADIUS)

	func route(origin: Vector2, goal: Vector2) -> Array[Vector2]:
		return roads.route(origin, goal)


func _compare(g: Game, step: int) -> void:
	for s in g.sides:
		var cached: Game.Truck.Shuttle = g.fleet._shuttles[s.id]
		cached.configure(g, s.id)
		var cold := ColdShuttle.new(Routes.obstacles(g, s.id))
		for truck in s.trucks:
			var t: Dictionary = truck.rig
			var deposits: Array = s.deposits.slice(0, 3)
			var plan := cached.plan(t.home, deposits, t.pos)
			_check(plan == cold.plan(t.home, deposits, t.pos), "Full haul plan at change %d, truck %d" % [step, truck.id])
			for ore in deposits:
				var dock := cold._dock_side(t.home, ore)
				var mine := cold._mine_side(ore, dock)
				_check(cached._approaches(t.home, dock) == cold._approaches(t.home, dock)
						and cached._approaches(ore, mine) == cold._approaches(ore, mine), "Berth arcs at change %d" % step)
				_check(cached.route(dock, mine) == cold.route(dock, mine), "Detour at change %d" % step)
		for endpoints: Vector4 in cached._roads:
			var a := Vector2(endpoints.x, endpoints.y)
			var b := Vector2(endpoints.z, endpoints.w)
			_check(cached._roads[endpoints] == cold.route(a, b), "Every cached road at change %d" % step)
		for center in cached._rims:
			var arcs: Dictionary = cached._rims[center].options
			for point in arcs:
				_check(arcs[point] == cold._approaches(center, point), "Every cached arc at change %d" % step)
		for line: Vector4 in cached.routes._lines:
			var a := Vector2(line.x, line.y)
			var b := Vector2(line.z, line.w)
			_check(cached.routes._lines[line] == cold.roads._visible(a, b), "Sight line at change %d" % step)
		if cached.routes._anchors:
			if not cold.roads._grid:
				cold.roads._prepare_grid()
			for point in cached.routes._anchors:
				_check(cached.routes._anchors[point] == cold.roads._anchor(point), "Grid anchor at change %d" % step)


func _changing_base() -> void:
	var g := Game.new({"commander": false})
	var home: Vector2 = g.player.trucks[0].rig.home
	g.player.credits = 50000
	g.structure(g.player, "barracks", home + Vector2(455, -200))
	g.refresh(g.player, true)
	g.update(1)
	var walls := []
	for i in 16:
		var point := home + Vector2.from_angle(TAU * i / 16) * 145 / Terrain.GROUND
		var issue := g.player.place("wall", point)
		_check(not issue, "Build ring %d at %s: %s" % [i, point, issue])
		if issue:
			return
		var wall: Dictionary = g.player.buildings.back()
		walls.append(wall.id)
		g.update(0.75)
		_compare(g, i)
	_check(g.player.trucks[0].state == "blocked", "Truck sealed in by the ring")
	var copy := Save.restore(Save.capture(g))
	_check(copy != null, "Load the sealed refinery")
	if not copy:
		return
	g = copy
	g.fleet.dirty = true
	g.update(Game.TICK)
	_compare(g, 16)
	for i in walls.size():
		var id: int = walls[(i * 5) % walls.size()]
		if i % 2:
			_check(not g.player.sell(id), "Sell wall %d" % id)
		else:
			var wall := g.find(id)
			Game.Weapon.hit(g, wall, wall.hp, g.rival.hq)
			Game.Weapon.resolve(g)
		g.update(0.25)
		_compare(g, i + 17)
	_check(g.player.trucks[0].state != "blocked", "Hauling resumes after demolition")


func _pockets() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/twin-lakes.json").data))
	var g := Game.new({"commander": false})
	var s := g.rival
	for b in s.buildings.duplicate():
		if b.id != s.hq:
			g.remove(b)
	for p in [Vector2(1019.141, 944.451), Vector2(700.707, 1076.821), Vector2(542.833, 989.6), Vector2(516.859, 847.549)]:
		g.structure(s, "power", p)
	var group := []
	for p in [Vector2(933.2, 872.046), Vector2(883.2, 804.8), Vector2(1073.726, 855.2), Vector2(814.587, 770.816)]:
		group.append(g.spawn(s, "tank", p))
	var hq := g.find(g.player.hq)
	s.intel.remember(s, hq)
	g.refresh(s, true)
	s.declare_war()
	var issue := s.attack(group.map(func(u): return u.id), hq.id)
	_check(not issue, "Leave the narrow gaps beside the Twin Lakes power plant")
	if not issue:
		for u in group:
			_check(u.moving and g.planner(s.id, u.radius).valid_path(u.pos, u.path)
					and Terrain.distance(u.destination, hq.pos) <= u.range, "Every leg clears the plant and rocks")
		g.update(13)
		_check(group.all(func(u): return Terrain.distance(u.pos, hq.pos) <= u.range), "The column can fire at headquarters")
	var box := Game.new({"commander": false})
	var spot := Vector2(2790, 1190)
	for i in 20:
		box.structure(box.rival, "wall", spot + Vector2.from_angle(TAU * i / 20) * 170 / Terrain.GROUND)
	box.refresh(box.rival, true)
	var planner := box.planner("rival", 40, box.player.hq)
	var blocked := true
	for i in 40:
		var here := spot + Vector2.from_angle(TAU * i / 40) * 25
		if planner.squeeze(here, box.find(box.player.hq).pos):
			blocked = false
	_check(blocked and planner._regions._tight.size() == 1, "Forty trapped tanks share a single failed escape search")
