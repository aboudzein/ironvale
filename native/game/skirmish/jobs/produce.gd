extends RefCounted
const Units = preload("res://game/catalogs/units.gd")
const Terrain = preload("res://game/terrain.gd")
const Rules = preload("res://game/rules.gd")
const Routes = preload("../routes.gd")
const Power = preload("power.gd")
const QUEUE := 5


static func train(side, b: Dictionary, kind: String) -> String:
	var spec := Units.spec(kind)
	if not b or not b.jobs.has("produce") or kind not in b.stats.units:
		return "Select a producer for this unit"
	if not b.working:
		return b.why
	if b.level < spec.level:
		return "Upgrade to level %d" % spec.level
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
	return ""


static func cancel(side, b: Dictionary) -> String:
	if not b or b.queue.is_empty():
		return "Nothing queued"
	var spec := Units.spec(b.queue.pop_back())
	side.credits += spec.price
	side.alloy += spec.alloy
	side.crew_used -= spec.crew
	if b.queue.size() < b.progress.size():
		b.progress[b.queue.size()] = 0.0
		b.retry = 0
		b.wait = ""
		b.why = Power.reason(b)
	return ""


static func rally(b: Dictionary, pos: Vector2) -> String:
	if not b or not b.jobs.has("produce"):
		return "Select a producer"
	if pos != Rules.IDLE and not Terrain.inside(pos):
		return "Outside the map"
	b.rally = pos
	return ""


static func rollout(g, side, b: Dictionary, kind: String) -> bool:
	var radius: float = Units.spec(kind).radius
	var planner := Routes.new(Routes.obstacles(g, side.id), radius)
	for i in 30:
		var turn := ceili(i / 2.0) * (-1 if i % 2 else 1)
		var angle := PI * 0.5 + 0.47 + turn * TAU / 30
		var p: Vector2 = b.pos + Vector2.from_angle(angle) * (b.radius + radius + 27) / Terrain.GROUND
		if not planner._open(p) or _occupied(g, p, radius):
			continue
		var u: Dictionary = g.spawn(side, kind, p, angle)
		side.intel.reset(side)
		g.index_field(side)
		var data: Dictionary = g.describe(u)
		data.site = b.id
		g.event(side, "trained", data)
		var point: Vector2 = b.rally if b.rally != Rules.IDLE else side.orders.rally
		if point != Rules.IDLE and side.move([u.id], point) != "":
			g.event(side, "blocked", g.describe(b))
			g.alert("blocked", b)
		return true
	return false


static func _occupied(g, p: Vector2, radius: float) -> bool:
	for u in g.units:
		if not u.inside and (Terrain.distance(u.pos, p) < radius + u.radius + 8 \
				or (u.moving and Terrain.distance(u.destination, p) < radius + u.radius + 8)):
			return true
	for i in Terrain.SUPPLIES.size():
		if i not in g.claimed and Terrain.distance(p, Terrain.SUPPLIES[i]) < radius + 38:
			return true
	return false


static func step(g, b: Dictionary) -> void:
	if not b.working or b.queue.is_empty():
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
	b.why = Power.reason(b)
