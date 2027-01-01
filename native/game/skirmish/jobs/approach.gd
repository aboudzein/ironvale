extends RefCounted
## A jet joins the bombing line facing down it. In units of turn radius,
## the path is two signed arcs joined by their common straight tangent.
## The remaining three lengths fit in the order and survive a checkpoint.
const Terrain = preload("res://game/terrain.gd")


static func _sweep(start: float, end: float, hand: float) -> float:
	if absf(angle_difference(start, end)) < 0.00001:
		return 0.0
	return hand * fposmod(hand * (end - start), TAU)


static func length(path: Vector3) -> float:
	return absf(path.x) + path.y + absf(path.z)


static func heading(order: Dictionary) -> float:
	return ((order.impact - order.start) * Terrain.GROUND).angle()


# Check both tangent points and every horizontal or vertical extremum on
# a turn. Start and finish have already been checked against the map.
static func _inside(center: Vector2, end: Vector2, arc: float, bounds: Vector2) -> bool:
	var p := center + end
	if p != p.clamp(Vector2.ZERO, bounds):
		return false
	if arc == 0 or (center.x >= 1 and center.y >= 1 and center.x <= bounds.x - 1 and center.y <= bounds.y - 1):
		return true
	for axis in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		p = center + axis
		if p != p.clamp(Vector2.ZERO, bounds) and absf(_sweep(end.angle(), axis.angle(), signf(arc))) <= absf(arc):
			return false
	return true


static func plan(u: Dictionary, order: Dictionary) -> Vector3:
	var scale: Vector2 = Terrain.GROUND / u.turn
	var bounds := Terrain.WORLD * scale
	var finish := heading(order)
	var best := Vector3.ZERO
	var shortest := INF
	for first: float in [-1.0, 1.0]:
		var a: Vector2 = u.pos * scale + Vector2.from_angle(u.angle + first * PI / 2)
		for last: float in [-1.0, 1.0]:
			var b: Vector2 = order.start * scale + Vector2.from_angle(finish + last * PI / 2)
			var span := b - a
			var cross := last - first
			var squared := span.length_squared() - cross * cross
			if squared < 0:
				continue
			var straight := sqrt(squared)
			var tangent := span.angle() - atan2(cross, straight)
			var route := Vector3(_sweep(u.angle, tangent, first), straight, _sweep(tangent, finish, last))
			var cost := length(route)
			if cost >= shortest:
				continue
			# Prefer a turn entirely inside the map. A jet already facing
			# out from a boundary can have no such turn. Its first arc
			# still advances, with its position clamped to the map.
			var normal := Vector2.from_angle(tangent - PI / 2)
			if not _inside(a, normal * first, -route.x, bounds) or not _inside(b, normal * last, route.z, bounds):
				cost += TAU * 4
			if cost < shortest:
				shortest = cost
				best = route
	return best


# Work backwards from the fixed pass instead of accumulating position
# errors over hundreds of ticks. Each chord follows its arc's mid-heading.
static func position(u: Dictionary, order: Dictionary, route: Vector3) -> Vector2:
	var end := heading(order)
	var tangent := end - route.z
	var offset := Vector2.from_angle(end - route.z * 0.5) * (2 * sin(absf(route.z) * 0.5))
	offset += Vector2.from_angle(tangent) * route.y
	offset += Vector2.from_angle(tangent - route.x * 0.5) * (2 * sin(absf(route.x) * 0.5))
	var p: Vector2 = order.start - offset * u.turn / Terrain.GROUND
	return p.clamp(Vector2.ZERO, Terrain.WORLD)


static func advance(g, u: Dictionary) -> bool:
	var o: Dictionary = u.order
	if not o.has("curve"):
		o.curve = plan(u, o)
	var route: Vector3 = o.curve
	var stride: float = u.speed * g.TICK / u.turn
	# Spread the shorter approach across the same time as its wingmate.
	# Neither pilot needs to wait at the start of the run.
	var ticks := maxi(1, ceili((1.0 - u.height) * 90.0 - 0.000001) + 1)
	if o.has("depart"):
		ticks = maxi(ticks, o.depart - g.tick + 1)
	if ticks > 1:
		stride = minf(stride, length(route) / ticks)
	if ticks == 1 and length(route) < stride + 0.0001:
		route = Vector3.ZERO
	else:
		var first := minf(stride, absf(route.x))
		route.x = move_toward(route.x, 0, first)
		var straight := minf(stride - first, route.y)
		route.y -= straight
		route.z = move_toward(route.z, 0, stride - first - straight)
	o.curve = route
	u.destination = o.start
	u.pos = position(u, o, route)
	u.angle += angle_difference(u.angle, heading(o) - route.z - route.x)
	u.moving = true
	return ticks == 1 and route == Vector3.ZERO
