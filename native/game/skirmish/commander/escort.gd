extends RefCounted
## The Frigate sails with the announced crossing. Its fire orders after
## the ramp drops belong to that landing, just like the troops' orders.
const Terrain = preload("res://game/terrain.gd")
const Pads = preload("../jobs/pads.gd")


static func valid(sea: Dictionary) -> bool:
	var seen: Variant = sea.get("batteries", [])
	if not seen is Array:
		return false
	for id in seen:
		if not id is int or id <= 0 or seen.count(id) != 1:
			return false
	if not sea.has("escort"):
		return true
	var e: Variant = sea.escort
	if not e is Dictionary or not e.get("id") is int or e.id <= 0 or not sea.has("craft"):
		return false
	if not sea.has("ashore"):
		var m: Dictionary = sea.get("mission", {})
		if not m.has("beach") or m["in"] or m.ids != [sea.craft, e.id] or m.beach != e.get("beach"):
			return false
	return e.get("beach") is Vector2 \
			and Terrain.inside(e.beach) and e.get("post") is Vector2 and Terrain.inside(e.post) \
			and (not e.has("battery") or e.battery in seen)


static func ready(s, ship: Dictionary) -> bool:
	return not ship.retreating and ship.order.type != "repair" and not Pads.below_line(s, ship)


static func batteries(s) -> Array:
	return s.hostile_guns().filter(func(b): return "hull" in b.stats.aims)


static func safe(pos: Vector2, guns: Array) -> bool:
	return not guns.any(func(b): return Terrain.distance(pos, b.pos) < b.stats.range + 110)


# The waiting position faces the beach. Leave room for the transport
# and stay beyond the range of every known battery until it unloads.
static func station(beach: Vector2, ship: Dictionary, guns: Array) -> Vector2:
	var bank := Terrain.shore(beach)
	if bank:
		for reach in [385, 620, 1050, 1350]:
			for turn in [0.0, 0.65, -0.65]:
				var p: Vector2 = beach + bank.normal.rotated(turn) * reach / Terrain.GROUND
				if Terrain.afloat(p, ship.radius) and safe(p, guns):
					return p
	return Vector2.INF


# A craft makes 130 to a Frigate's 90. Muster at the outer end of the
# home patrol while loading, so both hulls can arrive on the same tide.
static func muster(s, sea: Dictionary, ship: Dictionary, beach: Vector2) -> void:
	var leg: Vector2 = (beach - sea.shipyard) * Terrain.GROUND
	if leg.length() < 3000:
		return
	var post: Vector2 = sea.shipyard + leg.limit_length(minf(1450, leg.length() * 0.32)) / Terrain.GROUND
	if Terrain.afloat(post, ship.radius) and safe(post, batteries(s)):
		s.guard([ship.id], post)


static func home(s, sea: Dictionary, ship: Dictionary) -> void:
	if ship.retreating or ship.order.type == "repair":
		return
	if sea.has("shipyard"):
		var bank := Terrain.shore(sea.shipyard)
		if bank and s.move([ship.id], bank.pos + bank.normal * 420 / Terrain.GROUND) == "":
			return
	s.hold([ship.id])


static func depart(s, sea: Dictionary, mission: Dictionary) -> String:
	var escort := {}
	if mission.ids.size() > 1:
		var ship: Dictionary = s.game.find(mission.ids[1])
		if ship.get("kind") != "frigate" or ship.owner != s.id:
			return "Missing escort"
		var post := station(mission.beach, ship, batteries(s))
		if not post.is_finite() or s.guard([ship.id], post) != "":
			return "No safe escort route"
		escort = {"id": ship.id, "post": post, "beach": mission.beach}
	var issue: String = s.unload(sea.craft, mission.beach)
	if escort:
		if issue:
			home(s, sea, s.game.find(escort.id))
		else:
			sea.escort = escort
	return issue


static func reachable(ship: Dictionary, pos: Vector2) -> bool:
	return Terrain.water(pos) or Terrain.shore(pos).distance + ship.radius <= ship.range - 2


# Once ashore, the force can spot for us. Give the guns threatening the
# landing priority over production, then cover the advance inland.
static func _target(s, sea: Dictionary, ship: Dictionary, guns: Array) -> Dictionary:
	var e: Dictionary = sea.escort
	var best := INF
	var chosen := {}
	for b in s.scouted.values():
		var cost := Terrain.distance(b.pos, e.beach)
		if cost > 1600 or b.fort or not s.detected(b.pos) or not reachable(ship, b.pos):
			continue
		if b.jobs.has("weapon") and s.weapon_owner(b) == s.id:
			continue
		if b.jobs.has("weapon") and "hull" in b.stats.aims and b.working:
			if b.id in sea.get("batteries", []) and e.get("battery") != b.id:
				continue
			cost -= 6000
		elif not safe(b.pos, guns):
			continue
		elif b.working and (b.jobs.has("garrison") or (b.jobs.has("weapon") and "ground" in b.stats.aims)):
			cost -= 4000
		elif b.kind == "hq":
			cost -= 1500
		if cost < best:
			chosen = b
			best = cost
	for c in s.contacts():
		if not c.id or c.kind not in ["siege", "tank", "rocket", "rifle", "vanguard", "scout", "frigate", "boat"]:
			continue
		var cost := Terrain.distance(c.pos, e.beach)
		if cost <= 1250 and cost - 3000 < best and reachable(ship, c.pos) and safe(c.pos, guns):
			chosen = c
			best = cost - 3000
	return chosen


static func step(s, sea: Dictionary) -> bool:
	if not sea.has("escort"):
		return false
	var e: Dictionary = sea.escort
	var ship: Dictionary = s.game.find(e.id)
	if ship.get("owner") != s.id or ship.kind != "frigate":
		sea.erase("escort")
		return false
	var guns := batteries(s)
	var landed: bool = sea.has("ashore")
	var crossing: bool = sea.get("mission", {}).has("beach") and not sea.mission["in"]
	if not ready(s, ship) or (not crossing and not landed) or (landed and s.game.tick - sea.ashore > 3600):
		home(s, sea, ship)
		sea.erase("escort")
		return false
	if not safe(e.post, guns):
		var post := station(e.beach, ship, guns)
		if not post.is_finite():
			home(s, sea, ship)
			sea.erase("escort")
			return false
		e.post = post
	var target := _target(s, sea, ship, guns) if landed else {}
	if target:
		if ship.order.type == "attack" and ship.order.target == target.id:
			return true
		if s.attack([ship.id], target.id) == "":
			e.erase("battery")
			if target.get("jobs", {}).has("weapon") and "hull" in target.stats.aims:
				e.battery = target.id
				if target.id not in sea.get_or_add("batteries", []):
					sea.batteries.append(target.id)
			return true
	# Drop an old attack the instant its spotter is gone. Do not
	# follow a disappearing defender through the battery's arc.
	e.erase("battery")
	if ship.order.type != "guard" or ship.order.pos != e.post:
		if s.guard([ship.id], e.post) != "":
			home(s, sea, ship)
			sea.erase("escort")
			return false
	return true
