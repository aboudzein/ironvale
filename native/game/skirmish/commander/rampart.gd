extends RefCounted
## The gap belongs on a road the column can already use. Build the
## gate before either flank so there is a way through at every stage.
const Terrain = preload("res://game/terrain.gd")
const Routes = preload("ground.gd")
const Wall = preload("../jobs/wall.gd")
const Base = preload("base.gd")
const Door = preload("../jobs/door.gd")
const Units = preload("res://game/catalogs/units.gd")
const RADIUS := 30.0
const TURNS := [0.0, 0.35, -0.35, 0.7, -0.7, 1.05, -1.05, 1.35, -1.35]


static func valid(plan: Dictionary) -> bool:
	if not plan.get("wall_retry", 0) is int or not plan.get("wall_turn", 0) is int:
		return false
	if not plan.get("road", []) is Array:
		return false
	for p in plan.get("road", []):
		if not p is Vector2 or not Terrain.inside(p):
			return false
	if not plan.has("barrier"):
		return true
	var points: Variant = plan.barrier
	if not points is Array or points.size() not in [5, 7, 9, 11]:
		return false
	for p in points:
		if not p is Vector2 or not Terrain.inside(p):
			return false
	var step: Vector2 = (points[1] - points[0]) * Terrain.GROUND
	if absf(step.length() - Wall.STEP) > 0.1:
		return false
	for i in range(2, points.size()):
		if ((points[i] - points[0]) * Terrain.GROUND - i * step).length() > 0.1:
			return false
	return true


static func _road(s, plan: Dictionary, center: Vector2) -> bool:
	for truck in s.trucks:
		if Base._in_lane(truck.rig.path, center, RADIUS):
			return true
	# A future factory still needs rollout space after construction.
	for site in plan.sites:
		if Terrain.distance(site.pos, center) < site.radius + (150 if site.kind in ["factory", "barracks", "refinery", "shipyard"] else 50):
			return true
	return false


static func _safe(s, state: Dictionary, points: Array, path: Array) -> bool:
	var middle: int = points.size() / 2
	var plan: Dictionary = state.plan
	var gate := []
	var walls := []
	var sea: Dictionary = state.get("sea", {})
	var dock: Vector2 = sea.get("shipyard", Vector2.INF)
	var beach: Vector2 = sea.get("mission", {}).get("beach", Vector2.INF)
	for i in points.size():
		var p: Vector2 = points[i]
		if Terrain.distance(p, dock) < 400 or Terrain.distance(p, beach) < 400:
			return false
		if _road(s, plan, p) or Terrain.blocked(p, RADIUS):
			return false
		# The finished gate reveals its outlying posts. Check actual
		# placement again before buying each flank.
		if s.problem("wall", p) not in ["", "Scout this area first"]:
			return false
		var obstacle := {"pos": p, "radius": RADIUS}
		if absi(i - middle) <= 1:
			gate.append(obstacle)
		else:
			if Base._in_lane(path, p, RADIUS):
				return false
			walls.append(obstacle)
	# While the gate is going up it is solid. Afterward the column
	# follows the original path between the two inner posts.
	var sites: Array = s.buildings.filter(func(b): return not b.fort) + s.scouted.values()
	var across := Base.crossing(points)
	if plan.sites.any(func(b): return Base._in_lane(across, b.pos, b.radius)):
		return false
	var after := Routes.new(sites + walls, 40)
	if not after.valid_path(across.front(), [across.back()]) or not after.valid_path(path.front(), path.slice(1)):
		return false
	var detour := Routes.new(sites + gate, 40)
	if not detour.route(path.front(), path.back()):
		return false
	for b in s.buildings:
		if b.kind in ["factory", "barracks"]:
			var r: float = Units.spec("siege" if b.kind == "factory" else "rifle").radius
			var doors := Door.new(after if b.kind == "factory" else Routes.new(sites + walls, r), b, r)
			# Nearly always the front has a road. Then nobody has to divide up the land.
			if doors.open and _leads(after, doors.place(doors.open[0]), path):
				continue
			var i := doors.first()
			if i >= 0 and _leads(after, doors.place(i), path):
				continue
			if not Base.rollout_clear(sites + walls, b, path.back(), r) and Base.rollout_clear(sites, b, path.back(), r):
				return false
	return true


# The first factory exit already supplied the path. For a squad the vehicle grid will do.
static func _leads(after: Routes, exit: Vector2, path: Array) -> bool:
	return exit == path.front() or not after.route(exit, path.back()).is_empty()


# Reserve the route before the first District can close the only pass
# between the factory and the front. A different gun line may stand by
# the time the gate is ordered, so survey it again before building.
static func route(s, plan: Dictionary, direction: Vector2, turn_index: int) -> Array:
	var home: Vector2 = plan.sites[0].pos
	var routes := Routes.new(s.buildings + s.scouted.values(), 40)
	var start: Vector2 = plan.apron
	for b in s.buildings:
		if b.kind == "factory":
			var exit := Base.rollout(routes, b, 40)
			if exit.is_finite():
				start = exit
				break
	var path := []
	for i in TURNS.size():
		var turn: float = TURNS[posmod(turn_index + i, TURNS.size())]
		for reach in [1300, 950, 760]:
			var goal: Vector2 = home + direction.rotated(turn) * reach / Terrain.GROUND
			if Terrain.inside(goal) and routes._open(goal):
				path = routes.route(start, goal)
				if path:
					break
		if path:
			break
	if not path:
		return []
	path.push_front(start)
	return path


static func _site(s, state: Dictionary) -> Array:
	var plan: Dictionary = state.plan
	var home: Vector2 = plan.sites[0].pos
	var guns: Array = s.buildings.filter(func(b): return b.working and b.jobs.has("weapon") and "ground" in b.stats.aims)
	if not guns:
		return []
	var direction: Vector2 = plan.front
	var target: Vector2 = s.scouted.get(state.goal, {}).get("pos", Vector2.INF)
	if target.is_finite():
		direction = ((target - home) * Terrain.GROUND).normalized()
	var path := route(s, plan, direction, plan.get("wall_turn", 0))
	for i in range(1, path.size()):
		var origin: Vector2 = path[i - 1]
		var segment: Vector2 = (path[i] - origin) * Terrain.GROUND
		var forward := segment.normalized()
		var across := forward.orthogonal() * Wall.STEP
		for d in range(56, int(segment.length()) - 48, 36):
			var pos := origin + forward * d / Terrain.GROUND
			if Terrain.distance(pos, home) < 390 or not guns.any(func(b):
					var diff: Vector2 = (pos - b.pos) * Terrain.GROUND
					return diff.dot(forward) > 40 and diff.length() < b.stats.range - 20):
				continue
			if _road(s, plan, pos) or s.problem("wall", pos):
				continue
			for tilt in [0.0, 0.45, -0.45]:
				var step := across.rotated(tilt) / Terrain.GROUND
				if s.problem("gate", pos, across.angle() + tilt):
					continue
				for width in [5, 4, 3, 2]:
					if width == 2 and plan.get("wall_turn", 0) < 3:
						continue
					var points := []
					for k in range(-width, width + 1):
						points.append(pos + step * k)
					if _safe(s, state, points, path):
						return points
	return []


static func step(s, state: Dictionary) -> bool:
	var plan: Dictionary = state.plan
	if state.limit == 8 or not state.get("line", {}).get("ready") or s.game.tick < plan.get("wall_retry", 0) \
			or s.missing("gate") or state.danger or plan.pending or s.credits < (500 if plan.has("barrier") else 1100):
		return false
	if not plan.has("barrier"):
		var points := _site(s, state)
		if not points:
			plan.wall_turn = (plan.get("wall_turn", 0) + 1) % TURNS.size()
			# Try alternate approaches before converting the Barracks.
			# Once all approaches fail, let other work proceed for a minute.
			plan.wall_retry = s.game.tick + (60 if plan.wall_turn else 3600)
			return plan.wall_turn != 0
		plan.barrier = points
	var line: Array = plan.barrier
	var mid: int = line.size() / 2
	var gate: Vector2 = line[mid]
	for b in s.forts:
		if b.kind == "gate" and b.pos == gate:
			if not b.working:
				return true
			for flank in [line.slice(0, mid - 1), line.slice(mid + 2)]:
				var gaps: Array = s.wall_line(flank.front(), flank.back())
				if gaps and not gaps.any(func(p): return _road(s, plan, p)) and not s.place_wall(flank.front(), flank.back()):
					return true
			plan.wall_retry = s.game.tick + 900
			return false
	var across: Vector2 = (line.back() - line.front()) * Terrain.GROUND
	# A new ore road may now cross a breach. Let it stay open.
	plan.wall_retry = s.game.tick + 900
	for p in Wall.slots("gate", gate, across.angle()):
		if _road(s, plan, p):
			return false
	if s.forts and plan.get("road"):
		var sites: Array = s.buildings + s.scouted.values()
		for p in Wall.slots("gate", gate, across.angle()):
			sites.append({"pos": p, "radius": RADIUS})
		if not Routes.new(sites, 40).route(plan.road.front(), plan.road.back()):
			return false
	if not s.place("gate", gate, across.angle()):
		plan.erase("wall_retry")
		return true
	return false
