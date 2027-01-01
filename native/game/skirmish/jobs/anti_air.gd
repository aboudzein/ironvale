extends RefCounted
const Terrain = preload("res://game/terrain.gd")
const SPEED := 1200.0
const SIREN := 2600.0
const REPEAT := 600


# There are only two sides. Each vessel or aircraft has exactly one enemy listener.
# Keep listening during the cooldown so a formation makes just one sound.
static func listen(g, side, enemy, sea := false) -> void:
	var group: Array = enemy.ships if sea else enemy.aircraft
	if not group or not g.find(side.hq):
		return
	var ready: bool = g.tick >= (side.sea_until if sea else side.siren_until)
	var reach := 1300.0 if sea else SIREN
	var closest := {}
	var best := reach
	for u in group:
		if u.hp <= 0 or (u.get("hidden", false) if sea else (u.kind == "drone" or u.armor != "air")):
			continue
		# Until the aircraft leaves this circle or the layout changes,
		# it remains either out of earshot or within reach of one site.
		if u.get("clear_layout", -1) == g.layout_revision and Terrain.distance(u.clear_pos, u.pos) <= u.clear_radius:
			if not u.audible:
				continue
			if u.heard_at == g.tick - 1:
				u.heard_at = g.tick
				continue
		var warn: bool = ready and (u.heard_at < 0 or g.tick - u.heard_at >= REPEAT)
		var nearest := INF
		var site := {}
		for b in side.buildings:
			if b.hp <= 0:
				continue
			var d := Terrain.distance(b.pos, u.pos)
			if d > reach:
				nearest = minf(nearest, d)
				continue
			site = b
			if not warn:
				break
			if d < best or (d == best and (not closest or b.id < closest.id)):
				closest = b
				best = d
		u.clear_layout = g.layout_revision
		u.audible = not site.is_empty()
		if site:
			u.heard_at = g.tick
			u.clear_pos = site.pos
			u.clear_radius = reach
		else:
			u.clear_pos = u.pos
			u.clear_radius = nearest - reach - 1.0
	if closest:
		if sea:
			side.sea_until = g.tick + REPEAT
		else:
			side.siren_until = g.tick + REPEAT
		g.event(side, "alert", {"kind": "sea" if sea else "air", "id": closest.id, "pos": closest.pos})


static func choose(side, foe, u: Dictionary, stats: Dictionary, committed: Dictionary) -> Dictionary:
	var drone := {}
	for t in foe.sky.candidates(u.pos, stats.range):
		if t.hp <= 0 or Terrain.distance(u.pos, t.pos) > stats.range:
			continue
		if stats.has("rounds") and (committed.get(t.id, 0) >= t.hp or not side.detected(t.pos)):
			continue
		if t.damage:
			return t
		if not drone:
			drone = t
	return drone


static func fire(g, u: Dictionary, t: Dictionary, stats: Dictionary, committed: Dictionary) -> void:
	if stats.has("rounds"):
		var flight := Terrain.distance(u.pos, t.pos) / SPEED
		var launch: Dictionary = g.Weapon._shot(g, u, "skyguard", u.pos, t, flight)
		launch.homing = t.id
		var shot := launch.duplicate()
		shot.merge({"pos": u.pos, "damage": stats.damage, "weapon": stats.weapon, "splash": 0.0})
		g.shots.append(shot)
		committed[t.id] = committed.get(t.id, 0) + stats.damage
		u.rounds -= 1
		if not u.rounds:
			u.cooldown = float(stats.reload)
		return
	var burst: Dictionary = g.Weapon._shot(g, u, "flak", u.pos, t)
	burst.height = t.height
	if t.speed > 500:
		u.bursts += 1
		if u.bursts % 2 == 0:
			burst.wide = true
			burst.to = (t.pos - Vector2.from_angle(t.angle) * (stats.splash + 10) / Terrain.GROUND).clamp(Vector2.ZERO, Terrain.WORLD)
			return
	var foe = g.enemy(burst.side)
	for other in foe.sky.candidates(t.pos, stats.splash):
		if Terrain.distance(other.pos, t.pos) <= stats.splash:
			g.Weapon.hit(g, other, stats.damage, u.id, burst.side)


static func advance(g, shot: Dictionary, committed: Dictionary) -> bool:
	var t: Dictionary = g.find(shot.homing)
	if t.get("armor") != "air" or t.hp <= 0:
		return false
	shot.to = t.pos
	var delta: Vector2 = (t.pos - shot.pos) * Terrain.GROUND
	if delta.length() <= SPEED * g.TICK:
		g.Weapon.hit(g, t, shot.damage, shot.id, shot.side)
		return false
	shot.pos += delta.normalized() * SPEED * g.TICK / Terrain.GROUND
	shot.flight = Terrain.distance(shot.pos, t.pos) / SPEED
	committed[t.id] = committed.get(t.id, 0) + shot.damage
	return true
