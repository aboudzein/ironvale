extends RefCounted
const Terrain = preload("res://game/terrain.gd")
const SPEED := 1200.0
const SIREN := 2600.0


# While the siren is sounding one contact suffices to restart its quiet
# period. Only the first warning needs the nearest building of all.
static func listen(g, side, enemy) -> void:
	if not enemy.aircraft or not g.find(side.hq):
		return
	var quiet: bool = g.tick >= side.quiet_until
	var closest := {}
	var best := SIREN
	for u in enemy.aircraft:
		if u.armor != "air" or u.hp <= 0:
			continue
		# A circle of empty space remains safe until the aircraft
		# crosses its boundary or a building changes. Derived only.
		if u.get("clear_layout", -1) == g.layout_revision and Terrain.distance(u.clear_pos, u.pos) < u.clear_radius:
			continue
		var nearest := INF
		for b in side.buildings:
			var d := Terrain.distance(b.pos, u.pos)
			nearest = minf(nearest, d)
			if d > best or b.hp <= 0:
				continue
			side.quiet_until = g.tick + 1801
			if not quiet:
				return
			if not closest or d < best or b.id < closest.id:
				closest = b
				best = d
		if nearest > SIREN:
			u.clear_layout = g.layout_revision
			u.clear_pos = u.pos
			u.clear_radius = nearest - SIREN - 1.0
	if closest:
		g.event(side, "alert", {"kind": "air", "id": closest.id, "pos": closest.pos})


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
