extends RefCounted
const Harbor = preload("harbor.gd")
const Pads = preload("pads.gd")
const Units = preload("res://game/catalogs/units.gd")
const Terrain = preload("res://game/terrain.gd")
const Rules = preload("res://game/rules.gd")
const Routes = preload("../routes.gd")
const Power = preload("power.gd")
const QUEUE := 5
## Where the front of every building looks at angle 0: to the south and a little to the west.
const FRONT := PI * 0.5 + 0.47


static func train(side, b: Dictionary, kind: String) -> String:
	var spec := Units.spec(kind)
	if not b or not b.jobs.has("produce") or kind not in b.stats.units:
		return "Select a producer for this unit"
	if not b.working or b.spell.has("lock"):
		return b.why
	if b.level < spec.level:
		return "Upgrade to level %d" % spec.level
	if b.jobs.has("pads") and Pads.available(b) < 0:
		return "Every pad is taken"
	if b.queue.size() >= QUEUE:
		return "Production queue full"
	if side.credits < spec.price:
		return "Insufficient credits"
	if side.alloy < spec.alloy:
		return "Need more alloy"
	if side.crew_used + spec.crew > side.crew_total:
		return "Build or upgrade Housing for more crew"
	side.credits -= spec.price
	side.alloy -= spec.alloy
	side.crew_used += spec.crew
	b.queue.append(kind)
	if b.jobs.has("pads"):
		b.booked.append(Pads.available(b))
	return ""


static func cancel(side, b: Dictionary) -> String:
	if not b or b.queue.is_empty():
		return "Nothing queued"
	var spec := Units.spec(b.queue.pop_back())
	if b.jobs.has("pads"):
		b.booked.pop_back()
	side.credits += spec.price
	side.alloy += spec.alloy
	side.crew_used -= spec.crew
	if b.queue.size() < b.progress.size():
		b.progress[b.queue.size()] = 0.0
		b.retry = 0
		b.wait = ""
		b.why = Power.reason(b, side)
	return ""


static func rally(b: Dictionary, pos: Vector2) -> String:
	if not b or not b.jobs.has("produce"):
		return "Select a producer"
	if pos != Rules.IDLE and not Terrain.inside(pos):
		return "Outside the map"
	if b.has("dock") and pos != Rules.IDLE and not Terrain.water(pos):
		return "Choose open water"
	b.rally = pos
	return ""


## Where ground units come out first. Its model has its doors on that side.
static func front(b: Dictionary) -> float:
	return FRONT + b.get("angle", 0.0)


static func rollout(g, side, b: Dictionary, kind: String) -> bool:
	if b.jobs.has("pads"):
		return Pads.roll(g, side, b, kind)
	var radius: float = Units.spec(kind).radius
	var sea: bool = b.has("dock")
	var planner: Routes = g.planner(side.id, radius, 0, sea)
	var doors := []
	for i in (9 if sea else 30):
		var turn := ceili(i / 2.0) * (-1 if i % 2 else 1)
		var angle: float = (b.angle if sea else front(b)) + turn * TAU / 30
		var p: Vector2 = b.pos + Vector2.from_angle(angle) * (Harbor.SLIP if sea else b.radius + radius + 27) / Terrain.GROUND
		if not planner._open(p) or (sea and not planner.open_sea(p)):
			continue
		if _occupied(g, p, radius, side if sea else null):
			doors.append(p)
			continue
		var heading := (Vector2.from_angle(angle) / Terrain.GROUND).angle() if sea else angle
		var u: Dictionary = g.spawn(side, kind, p, heading)
		side.intel.reset(side)
		g.index_field(side)
		var data: Dictionary = g.describe(u)
		data.site = b.id
		g.event(side, "trained", data)
		if sea:
			g.event(side, "launched", data.duplicate())
		var point: Vector2 = b.rally if sea or b.rally != Rules.IDLE else side.orders.rally
		if point != Rules.IDLE and not _rally(side, u, point):
			g.event(side, "blocked", g.describe(b))
			g.alert("blocked", b)
		return true
	_clear_door(g, side, b, doors, radius)
	return false


# A large rally can fill all three rings around the flag. Try the near
# edge of the gathering instead of stranding the next vehicle at the door.
static func _rally(side, u: Dictionary, point: Vector2) -> bool:
	if side.move([u.id], point) == "":
		return true
	var delta: Vector2 = (u.pos - point) * Terrain.GROUND
	var near := point + delta.normalized() * 400 / Terrain.GROUND
	return side.move([u.id], near) == ""


# Only move an idle friendly, and only when no free rollout remains.
# Leave guards, refits and any units with pending orders alone.
static func _clear_door(g, side, b: Dictionary, doors: Array, radius: float) -> void:
	for u in side.units:
		if u.layer != ("sea" if b.has("dock") else "ground") or u.inside or u.moving or u.refitting or u.retreating or u.order.type != "hold":
			continue
		if not doors.any(func(p): return Terrain.distance(u.pos, p) < radius + u.radius + 8):
			continue
		var delta: Vector2 = (u.pos - b.pos) * Terrain.GROUND
		var distance: float = b.radius + 2 * radius + u.radius + 80
		for ring in (4 if b.has("dock") else 1):
			for turn in [0, 1, -1, 2, -2]:
				var goal: Vector2 = b.pos + delta.normalized().rotated(turn * PI / 6) * distance / Terrain.GROUND
				if not _occupied(g, goal, u.radius, side if b.has("dock") else null) and side.move([u.id], goal) == "":
					return
			distance += 130


static func _occupied(g, p: Vector2, radius: float, launching = null) -> bool:
	for u in g.units:
		if u.layer != ("sea" if launching else "ground") or u.inside:
			continue
		# Enemy sailing orders are private even when the hull itself is visible.
		if launching and not launching.shows(u):
			continue
		if Terrain.distance(u.pos, p) < radius + u.radius + 8 or (u.moving and (not launching or u.owner == launching.id)
				and Terrain.distance(u.destination, p) < radius + u.radius + 8):
			return true
	for i in Terrain.SUPPLIES.size():
		if i not in g.claimed and Terrain.distance(p, Terrain.SUPPLIES[i]) < radius + 38:
			return true
	return false


static func step(g, b: Dictionary) -> void:
	if not b.working or b.spell.has("lock") or b.queue.is_empty():
		return
	var side = g.side(b.owner)
	var blocked := false
	b.retry = maxi(0, b.retry - 1)
	var done := []
	for i in mini(b.queue.size(), b.progress.size()):
		var kind: String = b.queue[i]
		b.progress[i] = minf(1.0, b.progress[i] + g.TICK / Units.seconds(kind))
		if b.progress[i] < 1.0 - 1e-10:
			continue
		if b.retry > 0 or not rollout(g, side, b, kind):
			blocked = true
			if not b.retry:
				b.retry = 15
			continue
		done.append(i)
	for i in range(done.size() - 1, -1, -1):
		b.queue.remove_at(done[i])
		b.progress.remove_at(done[i])
		b.progress.append(0.0)
	if blocked and not b.wait:
		g.event(side, "blocked", g.describe(b))
		g.alert("blocked", b)
	b.wait = "Exit blocked" if blocked else ""
	b.why = Power.reason(b, side)
