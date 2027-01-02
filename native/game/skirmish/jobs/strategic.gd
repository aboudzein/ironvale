extends RefCounted
## A launch outlives its source. Keep its numbers and sightings at launch,
## and expose only the part of each record that belongs to the observer.
const Terrain = preload("res://game/terrain.gd")
const Interception = preload("interception.gd")
const FLIGHT := 720
var launches := []
var sweeps := []
var shields := []
var scars := []
var sticks := {}
# Rebuilt with power, never serialized. Preserve the building id order.
var interceptors := {"player": [], "rival": []}
var silos := {"player": false, "rival": false}


static func running(s, b: Dictionary) -> bool:
	return b.clock > 0 and b.working and not b.spell.has("lock") and b.paid and s.game.phase == "combat"


static func countdowns(s) -> Array:
	var result := []
	for b in s.game.structures:
		if b.has("clock") and b.ready:
			var row := {"id": b.id, "side": b.owner, "left": b.clock, "runs": running(s, b)}
			if s.id == b.owner or s.scouted.has(b.id):
				row.pos = b.pos
			result.append(row)
	return result


func missiles(s) -> Array:
	var result := []
	for m in launches:
		var row := {"id": m.id, "side": m.side, "to": m.to, "left": m.left}
		if s.id == m.side or m.seen:
			row.from = m.from
		result.append(row)
	return result


func scans(s) -> Array:
	var result := []
	for sweep in sweeps:
		if sweep.side == s.id:
			var row: Dictionary = sweep.duplicate()
			row.erase("side")
			result.append(row)
	return result


func domes(s) -> Array:
	var result := []
	for shield in shields:
		if shield.side == s.id or s.sees(shield.pos):
			var row: Dictionary = shield.duplicate()
			row.erase("ids")
			result.append(row)
	return result


func craters(s) -> Array:
	var result := []
	for scar in scars:
		if not scar.seen.has(s.id):
			continue
		var row: Dictionary = scar.duplicate()
		row.erase("seen")
		row.domes = []
		for circle in scar.domes:
			if circle.seen.has(s.id):
				row.domes.append({"pos": circle.pos, "radius": circle.radius})
		result.append(row)
	return result


func discover(s) -> void:
	for scar in scars:
		if not scar.seen.has(s.id) and s.sees(scar.pos):
			scar.seen.append(s.id)
		for circle in scar.domes:
			if not circle.seen.has(s.id) and s.sees(circle.pos):
				circle.seen.append(s.id)


static func check(s, id: int, job: String, pos: Vector2, ids := []) -> String:
	var b: Dictionary = s._building(id)
	if not b or not b.jobs.has(job):
		return "Select your own %s" % {"silo": "Silo", "scan": "Satellite", "bastion": "Bastion"}[job]
	if not b.working or b.spell.has("lock"):
		return s.game.Power.reason(b, s)
	if not Terrain.inside(pos):
		return "Choose a point on the map"
	if job == "silo":
		if s.game.phase != "combat":
			return "Wait for the ceasefire to end"
		if b.clock:
			return b.why if b.why else "Missile under construction"
		return ""
	if b.ready_in:
		return "Recharging for %d seconds" % ceili(b.ready_in / 60.0)
	if job == "bastion":
		if ids:
			if ids.any(func(i): return not i is int):
				return "Select your own units"
			var group := _group(s, ids)
			if group.size() != ids.size():
				return "Select your own deployed units"
			pos = _middle(group)
		if Terrain.distance(pos, b.pos) > b.stats.away:
			return "Out of projector range"
		if not s.sees(pos):
			return "Scout the shield location first"
	return ""


static func _group(s, ids: Array) -> Array:
	var group := []
	var seen := {}
	for id in ids:
		var u: Dictionary = s.game.find(id)
		if u.get("owner") == s.id and u.has("order") and not u.inside and u.hp > 0 and not seen.has(id):
			seen[id] = true
			group.append(u)
	return group


static func _middle(group: Array) -> Vector2:
	var pos := Vector2.ZERO
	for u in group:
		pos += u.pos
	return pos / group.size()


func scan(s, b: Dictionary, pos: Vector2) -> void:
	b.ready_in = b.stats.wait * 60
	sweeps.append({"side": s.id, "id": b.id, "pos": pos, "radius": 0 if b.stats.all else b.stats.width,
			"left": b.stats.lasts * 60})
	s.intel.satellite(s)
	s.game._observe()
	s.game.event(s, "scan", {"id": b.id, "pos": pos, "lasts": b.stats.lasts})


func protect(s, b: Dictionary, pos: Vector2, ids: Array) -> void:
	if ids:
		pos = _middle(_group(s, ids))
	b.ready_in = (b.stats.lasts + b.stats.wait) * 60
	shields.append({"side": s.id, "id": b.id, "pos": pos, "radius": b.stats.reach,
			"left": b.stats.lasts * 60, "ids": ids.duplicate()})
	for viewer in s.game.sides:
		if viewer == s or viewer.sees(pos):
			s.game.event(viewer, "dome", {"id": b.id, "pos": pos, "lasts": b.stats.lasts})


func holds(g, target: Dictionary) -> bool:
	for dome in shields:
		if dome.side == target.owner and Terrain.distance(target.pos, dome.pos) <= dome.radius:
			g.event(g.side(target.owner), "held", {"id": target.id, "pos": target.pos, "dome": dome.id})
			return true
	return false


func fire(s, b: Dictionary, pos: Vector2) -> void:
	var g = s.game
	var id: int = g._next_id
	g._next_id += 1
	launches.append({"side": s.id, "id": id, "to": pos, "from": b.pos, "left": FLIGHT,
			"seen": g.enemy(s.id).sees(b.pos), "kind": b.kind, "level": b.level})
	for viewer in g.sides:
		g.event(viewer, "fired", {"id": id, "to": pos, "in": 12})
	g.event(g.enemy(s.id), "alert", {"kind": "fired", "id": id, "pos": pos})
	b.clock = b.stats.build * 60
	b.paid = false
	b.started = false
	_start(s, b)


static func _start(s, b: Dictionary) -> void:
	if s.game.phase == "combat" and b.working and not b.spell.has("lock"):
		if not b.paid and s.credits >= b.stats.price and s.alloy >= b.stats.alloy:
			s.credits -= b.stats.price
			s.alloy -= b.stats.alloy
			b.paid = true
		if b.paid and not b.started:
			b.started = true
			_notice(s.game, b, true)
	b.why = s.game.Power.reason(b, s)


static func _notice(g, b: Dictionary, start := false) -> void:
	for s in g.sides:
		var row := {"id": b.id, "left": ceili(b.clock / 60.0)}
		if s.id == b.owner or s.scouted.has(b.id):
			row.pos = b.pos
		if not start:
			g.event(s, "silo", row.duplicate())
		if s.id != b.owner and (start or not b.clock):
			row.kind = "silo"
			g.event(s, "alert", row)


static func building(s, b: Dictionary) -> void:
	if b.has("clock") and b.ready:
		if not b.started:
			_start(s, b)
		if running(s, b):
			b.clock -= 1
			if b.clock in [7200, 3600, 1800, 600, 0]:
				_notice(s.game, b)
	if not b.working or b.spell.has("lock"):
		return
	if b.get("ready_in", 0):
		b.ready_in -= 1
	if b.has("ration"):
		Interception.replenish(s.game.TICK, b)


func advance(g) -> void:
	for dome in shields:
		if dome.ids:
			var group := _group(g.side(dome.side), dome.ids)
			if group:
				dome.pos = _middle(group)
	if g.phase != "combat":
		return
	if launches:
		for s in g.sides:
			if s.orders.enabled and s.orders.dome in ["hq", "both"]:
				dome_order(s, true)
	if sticks or ((launches or g.shots) and (interceptors.player or interceptors.rival)):
		Interception.step(g, self)
	if not launches:
		return
	for m in launches.duplicate():
		m.left -= 1
		if not m.left:
			launches.erase(m)
			for s in g.sides:
				g.event(s, "impact", {"pos": m.to, "by": m.side})
			var stats: Dictionary = g.Buildings.stats(m.kind, m.level)
			_blast(g, m.id, m.side, "missile", m.to, stats.reach, stats.damage, stats.edge)


func expire(g) -> void:
	if not shields and not sweeps:
		return
	for dome in shields.duplicate():
		dome.left -= 1
		if not dome.left:
			shields.erase(dome)
	for sweep in sweeps.duplicate():
		sweep.left -= 1
		if not sweep.left:
			sweeps.erase(sweep)
			var s = g.side(sweep.side)
			s.intel.satellite(s)


# Follow the death queue to its end before removing anything. Damage can
# append another reactor, but hit() never queues a dead record twice.
func meltdowns(g) -> void:
	var i := 0
	while i < g.dead.size():
		var b: Dictionary = g.dead[i]
		i += 1
		if not b.get("ready", false) or not b.stats.has("blast"):
			continue
		for s in g.sides:
			if s.shows(b):
				g.event(s, "meltdown", {"id": b.id, "pos": b.pos, "reach": b.stats.blast_reach})
		_blast(g, b.id, b.owner, "reactor", b.pos, b.stats.blast_reach, b.stats.blast, b.stats.blast / 2.0)


func _blast(g, id: int, owner: String, kind: String, pos: Vector2, reach: float, damage: float, edge: float) -> void:
	# One blast has one set of shields. A column reacting to the blast
	# must cover bystanders too, even if they have lower ids.
	for s in g.sides:
		if s.orders.enabled and s.orders.dome in ["army", "both"]:
			for u in s.units:
				if u.order.type == "attack" and not u.inside and u.hp > 0 and Terrain.distance(pos, u.pos) <= reach:
					if dome_order(s, true, u):
						break
	var scar := {"id": id, "kind": kind, "pos": pos, "reach": reach, "at": g.time, "domes": [], "seen": []}
	for dome in shields:
		if Terrain.distance(pos, dome.pos) <= reach + dome.radius:
			# Public impacts can overlap private shields. Remember the ground
			# they protected, independently of where the column moves next.
			var seen := [dome.side]
			var other = g.enemy(dome.side)
			if other.sees(dome.pos):
				seen.append(other.id)
			scar.domes.append({"pos": dome.pos, "radius": dome.radius, "seen": seen})
	scars.append(scar)
	for s in g.sides:
		if kind == "missile" or s.id == owner or s.sees(pos):
			scar.seen.append(s.id)
		# Neither radar nor the target index includes every possible victim.
		# Passengers share the fate of their transport or garrison.
		for t in s.buildings + s.units + s.trucks:
			if t.hp <= 0 or t.get("inside", 0):
				continue
			var distance := Terrain.distance(pos, t.pos)
			if distance <= reach:
				g.Weapon.hit(g, t, roundi(lerpf(damage, edge, distance / reach)), id, owner, true)


# Standing orders use the same readiness and targeting checks as a click.
# Never look up a live enemy HQ to find a place for a scan.
func scan_order(s, execute: bool) -> String:
	var mode: String = s.orders.scan
	if mode == "off":
		return "Off"
	var target := Vector2.INF
	if mode == "hq":
		for b in s.scouted.values():
			if b.kind == "hq":
				target = b.pos
				break
		if not target.is_finite():
			return "Find the enemy HQ first"
	else:
		for u in s.units:
			if u.order.type != "attack" or u.inside or u.retreating:
				continue
			var far: float = Terrain.distance(u.pos, u.order.pos) - u.range
			if far <= 10 * u.speed:
				target = u.order.pos
				break
		if not target.is_finite():
			return "Waiting for an attack"
	for sweep in sweeps:
		if sweep.side == s.id and (not sweep.radius or Terrain.distance(target, sweep.pos) <= sweep.radius):
			return "Scan in progress"
	var note := "Build a Satellite Station"
	for station in s.buildings:
		if not station.jobs.has("scan"):
			continue
		note = s.scannable(station.id, target)
		if not note:
			if execute:
				s.scan(station.id, target)
			return "Scanning the enemy HQ" if mode == "hq" else "Scanning ahead"
	return note.left(36)


func dome_order(s, execute: bool, struck := {}) -> String:
	var mode: String = s.orders.dome
	if mode == "off":
		return "Off"
	var target := Vector2.INF
	var ids := []
	if struck:
		if mode == "hq" or struck.get("order", {}).get("type") != "attack":
			return ""
		var groups := {}
		for u in s.units:
			if u.order.type == "attack" and not u.inside and not u.retreating and u.hp > 0:
				groups.get_or_add(u.order.target, []).append(u)
		var largest := []
		for group in groups.values():
			if group.size() > largest.size():
				largest = group
		if struck not in largest:
			return ""
		target = _middle(largest)
		ids = largest.map(func(u): return u.id)
	elif mode != "army":
		var hq: Dictionary = s.game.find(s.hq)
		for m in launches:
			if hq and m.side != s.id and Terrain.distance(hq.pos, m.to) <= s.game.Buildings.stats(m.kind, m.level).reach:
				target = hq.pos
				break
	var note := "Build a Bastion Projector"
	for b in s.buildings:
		if not b.jobs.has("bastion"):
			continue
		if not target.is_finite():
			return "Waiting for incoming fire"
		for dome in shields:
			if dome.side == s.id and Terrain.distance(dome.pos, target) <= dome.radius:
				return "Shield active"
		note = s.protectable(b.id, target, ids)
		if not note:
			if execute:
				s.protect(b.id, target, ids)
				# Automatic shields start after this tick's recharge pass.
				b.ready_in -= 1
			return "Shielding the attack" if ids else "Shielding the HQ"
	return note.left(36)
