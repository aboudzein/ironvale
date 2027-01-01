extends RefCounted
const Hack = preload("hack.gd")
const Movement = preload("../movement.gd")
const Routes = preload("../routes.gd")
const Terrain = preload("res://game/terrain.gd")


static func enter(g, side, ids: Array, b: Dictionary) -> String:
	if not b or not b.jobs.has("garrison") or not b.working:
		return "Choose a working Bunker"
	var reserved := {}
	for u in side.units:
		if u.order.type == "enter" and u.order.target == b.id:
			reserved[u.id] = true
	for id in ids:
		reserved[id] = true
	if b.garrison.size() + reserved.size() > b.stats.slots:
		return "Not enough free seats"
	return Movement.approach(g, side, ids, b, "enter", "garrison")


static func arrive(g, u: Dictionary) -> void:
	var b: Dictionary = g.find(u.order.target)
	if not b or b.owner != u.owner or not b.working or b.garrison.size() >= b.stats.slots:
		Movement.stop(u)
		return
	if u.moving:
		return
	if Terrain.distance(u.pos, b.pos) > b.radius + u.radius + 13:
		Movement.stop(u)
		return
	u.inside = b.id
	if "hack" in u.can:
		Hack.sync(g)
	u.pos = b.pos
	Movement.stop(u)
	b.garrison.append(u.id)
	b.garrison.sort()
	var side = g.side(b.owner)
	side.intel.reset(side)
	g.index_field(side)
	g.event(side, "entered", {"id": u.id, "bunker": b.id, "pos": b.pos})


static func leave(g, side, b: Dictionary, collapsed := false) -> String:
	if not b or not b.jobs.has("garrison") or b.garrison.is_empty():
		return "Choose an occupied Bunker"
	var exits := {}
	for id in b.garrison:
		var u: Dictionary = g.find(id)
		var planner := Routes.new(Routes.obstacles(g, side.id, b.id if collapsed else 0), u.radius)
		for i in 24:
			var p: Vector2 = b.pos + Vector2.from_angle(i * TAU / 24) * (b.radius + u.radius + 14) / Terrain.GROUND
			if not planner._open(p) or exits.values().any(func(q): return Terrain.distance(q, p) < u.radius * 2):
				continue
			exits[id] = p
			break
		if not exits.has(id):
			if not collapsed:
				return "Bunker exits blocked"
			exits[id] = b.pos
	for id in b.garrison:
		var u: Dictionary = g.find(id)
		u.inside = 0
		u.pos = exits[id]
		Movement.stop(u)
		g.event(side, "left", {"id": id, "bunker": b.id, "pos": u.pos})
	b.garrison.clear()
	side.intel.reset(side)
	g.index_field(side)
	return ""
