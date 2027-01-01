extends RefCounted
const Terrain = preload("res://game/terrain.gd")


static func initialize(s, u: Dictionary) -> void:
	s.ships.append(u)
	u.why = ""
	u.heard_at = -1
	if u.has("hold"):
		u.aboard = []
	if u.kind == "submarine":
		u.hidden = true
		u.shown = 0
		u.heard = false


static func _heard(s, pos: Vector2) -> bool:
	for u in s.ships:
		if u.has("sonar") and u.hp > 0 and Terrain.distance(pos, u.pos) <= u.sonar:
			return true
	for b in s.buildings:
		if b.working and b.stats.get("sonar", 0) > 0 and Terrain.distance(pos, b.pos) <= b.stats.sonar:
			return true
	return false


static func scan(g, s, advance := true) -> void:
	var changed := false
	for u in s.ships:
		if not u.has("shown"):
			continue
		if advance and u.shown:
			u.shown -= 1
		u.heard = _heard(g.enemy(s.id), u.pos)
		var hidden: bool = not u.shown and not u.heard
		if u.hidden != hidden:
			u.hidden = hidden
			changed = true
			if advance and not hidden:
				g.event(s, "surfaced", {"id": u.id, "pos": u.pos, "why": "sonar"})
	if changed:
		g.index_field(s)


static func reveal(g, u: Dictionary) -> void:
	u.shown = 360
	if u.hidden:
		u.hidden = false
		var side = g.side(u.owner)
		g.index_field(side)
		g.event(side, "surfaced", {"id": u.id, "pos": u.pos, "why": "shot"})


static func site_keys(b: Dictionary) -> Array:
	return ["dock"] if b.jobs.has("dock") else []


static func keys(u: Dictionary) -> Array:
	if u.layer != "sea":
		return []
	var fields := ["why", "heard_at"]
	if u.has("hold"):
		fields.append("aboard")
	if u.has("shown"):
		fields.append("shown")
	return fields
