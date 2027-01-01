extends RefCounted
const Routes = preload("../routes.gd")
const Terrain = preload("res://game/terrain.gd")


static func step(side, b: Dictionary) -> void:
	var near: bool = b.spell.has("open")
	if b.working:
		for u in side.field.candidates(b.pos, 120.0):
			if u.armor != "building" and Terrain.distance(u.pos, b.pos) <= 120:
				near = true
				break
	b.open = move_toward(b.open, 1.0 if near else 0.0, 0.1)


# A closing gate becomes solid for the former users before they can replan.
# Clear the shortest unobstructed way out, starting normal to the gate.
static func close(g, side, b: Dictionary) -> void:
	for u in side.units + side.trucks:
		if u.get("inside", 0) or not _overlaps(b, u.pos, u.radius):
			continue
		var routes := Routes.new(Routes.obstacles(g, side.id, b.id), u.radius)
		u.pos = _exit(routes, b, u)
		if u.has("home"):
			u.rig.pos = u.pos
			continue
		if not u.moving and u.order.type == "hold":
			u.post = u.pos
			u.order.pos = u.pos


static func _exit(routes: Routes, b: Dictionary, u: Dictionary) -> Vector2:
	for distance in range(4, 145, 4):
		for i in 32:
			var normal := Vector2.from_angle(b.angle + PI / 2 + TAU * i / 32)
			var p: Vector2 = u.pos + normal * distance / Terrain.GROUND
			if not _overlaps(b, p, u.radius) and routes._open(p) and routes._visible(u.pos, p):
				return p
	return u.pos


static func _overlaps(b: Dictionary, pos: Vector2, radius: float) -> bool:
	for p in b.slots:
		if Terrain.distance(p, pos) < b.radius + radius:
			return true
	return false


# The owner can still use a working gate. Only evict the visitors whose
# access just ended, and invalidate both unit paths and delivery roads.
static func access(g, b: Dictionary) -> void:
	if not b.spell.has("open"):
		var visitor = g.enemy(b.owner)
		close(g, visitor, b)
		visitor.intel.reset(visitor)
		g.index_field(visitor)
	g.layout_revision += 1
	g.fleet.dirty = true
