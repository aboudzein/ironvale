extends RefCounted
## Resolve both banks before giving a single order. Boarding reserves a
## place until the walker arrives, dies, or receives a different order.
const Terrain = preload("res://game/terrain.gd")
const Movement = preload("../movement.gd")
const Hack = preload("hack.gd")
const RAMP := 120.0


static func embark(g, s, craft: Dictionary, ids: Array) -> String:
	if g.finished() or craft.get("owner") != s.id or not craft.has("aboard") or craft.hp <= 0:
		return "Choose a Landing Craft"
	if craft.retreating and g.Pads.below_line(s, craft):
		return craft.why if craft.why else "Below the retreat line"
	if not ids:
		return "Select ground units"
	var reserved := {}
	for u in s.units:
		if u.order.type == "board" and u.order.target == craft.id:
			reserved[u.id] = true
	for id in ids:
		var u: Dictionary = g.find(id) if id is int else {}
		if u.get("owner") != s.id or u.get("layer") != "ground" or u.inside or u.refitting:
			return "Only ground units can board"
		reserved[id] = true
	if reserved.size() + craft.aboard.size() > craft.hold:
		return "Not enough room"
	# A new hull may still be on the slip. Look to either side of
	# the Shipyard if the nearest stretch of beach is obstructed.
	var sea = g.planner(s.id, craft.radius, 0, true)
	var starts := {}
	var issue := "No beach here"
	for beach in Terrain._coast.beaches(craft.pos):
		var point: Vector2 = beach.pos + beach.normal * (craft.radius + 10) / Terrain.GROUND
		if not sea._open(point):
			continue
		var paths := {}
		for id in reserved:
			var u: Dictionary = g.find(id)
			var foot: Vector2 = beach.pos - beach.normal * (u.radius + 10) / Terrain.GROUND
			var land = g.planner(s.id, u.radius)
			if not land.same_bank(u.pos, foot, starts.get_or_add(u.radius, {})):
				issue = "Cannot reach the beach"
				break
			paths[id] = foot
		if paths.size() != reserved.size():
			continue
		var sail: Array = sea.route(craft.pos, point)
		if not sail:
			continue
		var guides := {}
		var reached := true
		for id in paths:
			var u: Dictionary = g.find(id)
			paths[id] = g.planner(s.id, u.radius).formation(u.pos, paths[id], guides)
			if not paths[id]:
				issue = "Cannot reach the beach"
				reached = false
				break
		if not reached:
			continue
		_order(g, craft, "move", point, sail)
		for id in paths:
			_order(g, g.find(id), "board", beach.pos, paths[id], craft.id)
		if s.hackers:
			Hack.sync(g)
		return ""
	return issue


static func _order(g, u: Dictionary, action: String, p: Vector2, path: Array, target := 0) -> void:
	if u.layer == "sea" and u.retreating:
		g.Dock.leave(g, u)
	Movement.stop(u)
	u.route_revision = g.layout_revision
	u.order = {"type": action, "target": target, "pos": p}
	if u.layer == "sea":
		u.why = ""
	Movement.follow(u, path)


static func board(g, u: Dictionary) -> void:
	var craft: Dictionary = g.find(u.order.target)
	if u.hp <= 0 or craft.get("owner") != u.owner or craft.hp <= 0 or not craft.has("aboard") or craft.aboard.size() >= craft.hold \
			or Terrain.distance(craft.destination if craft.moving else craft.pos, u.order.pos) > RAMP:
		Movement.stop(u)
		return
	if u.moving or craft.moving:
		return
	if Terrain.distance(u.pos, craft.pos) > RAMP:
		Movement.stop(u)
		return
	if u.refitting:
		g.Refit.finish(g, u)
	u.inside = craft.id
	u.pos = craft.pos
	Movement.stop(u)
	craft.aboard.append(u.id)
	var s = g.side(u.owner)
	s.intel.reset(s)
	g.index_field(s)
	if s.hackers:
		Hack.sync(g)
	g.event(s, "boarded", {"craft": craft.id, "id": u.id, "ids": [u.id], "pos": craft.pos})


static func _exits(g, craft: Dictionary, shore: Dictionary) -> Dictionary:
	var exits := {}
	for id in craft.aboard:
		var u: Dictionary = g.find(id)
		var land = g.planner(u.owner, u.radius)
		for i in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5]:
			var offset: Vector2 = shore.normal.orthogonal() * 90 * i - shore.normal * (u.radius + 12)
			var p: Vector2 = shore.pos + offset / Terrain.GROUND
			if not land._open(p) or Movement._taken(g.side(u.owner), u, p):
				continue
			# Mixed passenger radii give different coordinates even in
			# the same lane. Reserve a whole footprint for each one.
			if exits.keys().any(func(other): return Terrain.distance(exits[other], p) < u.radius + g.find(other).radius):
				continue
			exits[id] = p
			break
		if not exits.has(id):
			return {}
	return exits


static func unload(g, s, craft: Dictionary, pos: Vector2) -> String:
	if g.finished() or craft.get("owner") != s.id or not craft.has("aboard") or craft.hp <= 0:
		return "Choose a Landing Craft"
	if craft.retreating and g.Pads.below_line(s, craft):
		return craft.why if craft.why else "Below the retreat line"
	if not craft.aboard:
		return "Nobody is on board"
	if not Terrain.inside(pos):
		return "Outside the map"
	if pos == craft.pos:
		for beach in Terrain._coast.beaches(pos):
			if beach.distance > RAMP * RAMP:
				break
			if not _land(g, s, craft, beach):
				return ""
		return "No beach here"
	var sea = g.planner(s.id, craft.radius, 0, true)
	for beach in Terrain._coast.beaches(pos):
		var point: Vector2 = beach.pos + beach.normal * (craft.radius + 10) / Terrain.GROUND
		if not sea._open(point) or not _exits(g, craft, beach):
			continue
		var path: Array = sea.route(craft.pos, point)
		if path:
			_order(g, craft, "unload", beach.pos, path)
			# At a vertex two different banks share this point. Retain
			# the exact normal used to test the ramp and all four exits.
			craft.order.normal = beach.normal
			return ""
	return "No beach here"


static func arrive(g, craft: Dictionary) -> void:
	if craft.moving or craft.hp <= 0:
		return
	var result := _land(g, g.side(craft.owner), craft, craft.order)
	if result:
		Movement.stop(craft)
		craft.why = result


static func _land(g, s, craft: Dictionary, shore: Dictionary) -> String:
	if Terrain.distance(craft.pos, shore.pos) > RAMP:
		return "No beach here"
	var exits := _exits(g, craft, shore)
	if not exits:
		return "No beach here"
	var ids: Array = craft.aboard.duplicate()
	for id in ids:
		var u: Dictionary = g.find(id)
		u.inside = 0
		u.pos = exits[id]
		Movement.stop(u)
	craft.aboard.clear()
	g.Dock.leave(g, craft)
	Movement.stop(craft)
	craft.why = ""
	s.intel.reset(s)
	g.index_field(s)
	g.event(s, "ashore", {"id": craft.id, "kind": craft.kind, "craft": craft.id, "ids": ids, "pos": shore.pos})
	return ""
