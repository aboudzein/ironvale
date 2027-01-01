extends RefCounted
const SPEED := 240.0
const ENDURANCE := 150
const FOLLOW_UP := 15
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
			# A later shot can reveal it again in this same tick.
			# Torpedoes already in flight have still lost contact.
			if hidden:
				for shot in g.shots:
					if shot.weapon == "torpedo" and shot.target == u.id:
						shot.tracking = false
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
		g.Weapon.Air.listen(g, g.enemy(u.owner), side, true)


static func site_keys(b: Dictionary) -> Array:
	if b.stats.has("barrels"):
		return ["second"]
	return ["dock"] if b.jobs.has("dock") else []


static func keys(u: Dictionary) -> Array:
	if u.layer != "sea":
		return ["why"] if u.layer == "ground" else []
	var fields := ["why", "heard_at"]
	if u.has("hold"):
		fields.append("aboard")
	if u.has("shown"):
		fields.append("shown")
	return fields


# Keep the last aim point when contact is lost. A torpedo can run out
# harmlessly, but it cannot follow an unseen hull or acquire a new one.
static func launch(g, u: Dictionary, target: Dictionary) -> void:
	reveal(g, u)
	var flight := Terrain.distance(u.pos, target.pos) / SPEED
	var event: Dictionary = g.Weapon._shot(g, u, "torpedo", u.pos, target, flight)
	event.pos = u.pos
	var shot := event.duplicate()
	shot.merge({"weapon": "torpedo", "damage": u.damage, "splash": 0.0, "left": ENDURANCE, "tracking": true})
	g.shots.append(shot)


static func advance(g, shot: Dictionary) -> bool:
	var t: Dictionary = g.find(shot.target) if shot.tracking else {}
	if t.get("armor") == "ship" and t.hp > 0 and not t.get("hidden", false) and t.owner != shot.side:
		shot.to = t.pos
	else:
		shot.tracking = false
	var start: Vector2 = shot.pos * Terrain.GROUND
	var goal: Vector2 = shot.to * Terrain.GROUND
	var next := start.move_toward(goal, SPEED * g.TICK)
	var p := next / Terrain.GROUND
	if not Terrain.afloat(p, 1.0) or not Terrain._coast.clear(start, next, 1.0):
		return false
	shot.pos = p
	shot.left -= 1
	shot.flight = next.distance_to(goal) / SPEED
	if next == goal:
		if shot.tracking:
			g.Weapon.hit(g, t, shot.damage, shot.id, shot.side)
		return false
	return shot.left > 0
