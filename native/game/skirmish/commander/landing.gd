extends RefCounted
## Reserve four vehicles for the crossing. The craft may load at home
## before the warning, but it cannot set out until the countdown ends.
const Siege = preload("siege.gd")
const Terrain = preload("res://game/terrain.gd")


static func valid(sea: Dictionary) -> bool:
	if not sea.get("troops", []) is Array or sea.get("troops", []).size() > 4:
		return false
	for id in sea.get("troops", []):
		if not id is int or id <= 0 or sea.troops.count(id) != 1:
			return false
	for key in ["craft", "embark", "landings", "again", "ashore", "loaded", "wait_until"]:
		if not sea.get(key, 0) is int:
			return false
	if sea.has("craft") != sea.has("troops") or ((sea.has("ashore") or sea.has("loaded")) and not sea.has("craft")):
		return false
	if sea.has("craft") and (sea.craft <= 0 or sea.troops.size() != 4 or not sea.has("embark") or not sea.has("shipyard")):
		return false
	var m: Dictionary = sea.get("mission", {})
	return not m.has("beach") or (m.beach is Vector2 and Terrain.inside(m.beach) and sea.has("craft") and m.ids.size() <= 2 and m.ids[0] == sea.craft)


# Prefer a stretch of beach beyond the HQ on the side away from the
# centre of the map. Avoid known batteries, with room to walk inland.
static func beach(s, target: Vector2) -> Vector2:
	var bank := Terrain.shore(target)
	var tangent: Vector2 = bank.normal.orthogonal()
	if tangent.dot((target - Terrain.WORLD * 0.5) * Terrain.GROUND) < 0:
		tangent = -tangent
	var guns: Array = s.hostile_guns()
	var best := INF
	var result: Vector2 = bank.pos
	for step in [1100, 1450, 800, -1100, -1450, -800, 450, -450, 0]:
		var site := Terrain.shore(bank.pos + tangent * step / Terrain.GROUND)
		if not site or Terrain.blocked(site.pos - site.normal * 65 / Terrain.GROUND, 45) \
				or not Terrain.afloat(site.pos + site.normal * 65 / Terrain.GROUND, 45):
			continue
		var score := absf(Terrain.distance(site.pos, target) - 1150) + (400 if step < 0 else 0)
		for b in guns:
			score += 4 * maxf(0, b.stats.range + 250 - Terrain.distance(site.pos, b.pos))
		if score < best:
			result = site.pos
			best = score
	return result


static func _clear(sea: Dictionary, now: int) -> void:
	sea.erase("craft")
	sea.erase("troops")
	sea.erase("embark")
	sea.erase("ashore")
	sea.erase("loaded")
	sea.again = now + 3600


static func _board(s, state: Dictionary, craft: Dictionary) -> void:
	var sea: Dictionary = state.sea
	var ids: Array = craft.aboard.duplicate()
	for kind in (["siege"] if s.game.time >= Siege.clock(state, Siege.MOBILIZE) else ["siege", "tank"]):
		for u in s.units:
			if u.kind != kind or u.inside or u.retreating or u.refitting or u.id in state.wave or u.id in state.raid:
				continue
			if Terrain.distance(u.pos, craft.pos) <= 1800 and ids.size() < craft.hold:
				ids.append(u.id)
		if ids.size() < 3:
			return
	if ids.size() != craft.hold:
		return
	var boarding := ids.filter(func(id): return id not in craft.aboard)
	if boarding and s.load(craft.id, boarding) != "":
		sea.again = s.game.tick + 900
		return
	sea.craft = craft.id
	sea.troops = ids
	sea.embark = s.game.tick


static func prepare(s, state: Dictionary) -> void:
	var sea: Dictionary = state.sea
	var now: int = s.game.tick
	if sea.has("craft"):
		var craft: Dictionary = s.game.find(sea.craft)
		if sea.has("ashore"):
			var live: Array = s.units.filter(func(u): return u.id in sea.troops and not u.retreating)
			if not live or now - sea.ashore > 10800:
				_clear(sea, now)
			return
		if not craft or craft.owner != s.id or craft.retreating:
			if sea.get("mission", {}).has("beach"):
				sea.erase("mission")
			_clear(sea, now)
			return
		var m: Dictionary = sea.get("mission", {})
		if m.has("beach") and not m["in"]:
			if not craft.aboard:
				sea.ashore = now
				# One casualty between unloading and the next review must
				# not invalidate the group's order.
				var ids: Array = sea.troops.filter(func(id): return s.units.any(func(u):
					return u.id == id and not u.retreating and not u.inside and not u.refitting))
				if ids and s.attack(ids, m.target) != "":
					s.guard(ids, m.pos)
				sea.erase("mission")
				s.move([craft.id], sea.shipyard + Terrain.shore(sea.shipyard).normal * 320 / Terrain.GROUND)
			elif craft.order.type != "unload":
				sea.erase("mission")
				sea.again = now + 1200
			return
		if craft.aboard.size() == craft.hold and s.game.time >= Siege.clock(state, Siege.MOBILIZE) and not sea.has("loaded"):
			sea.loaded = now
		if craft.aboard.size() < craft.hold and now - sea.embark > 2700:
			_clear(sea, now)
			if craft.aboard:
				s.unload(craft.id, craft.pos)
		return
	# A safe crossing is not a reason to send every replacement
	# down the same beach. Rebuild the land column between landings.
	if s.game.time < Siege.clock(state, Siege.MOBILIZE) and sea.get("landings", 0) > state.sortie:
		return
	if now < sea.get("again", 0) or state.has("countdown") or state.danger or not s.scouted.has(state.goal) \
			or s.game.phase != "combat" or not sea.has("shipyard"):
		return
	for craft in s.ships:
		if craft.kind == "lander" and not craft.retreating and craft.order.type != "repair" and craft.hp * 2 >= craft.max_hp \
				and Terrain.distance(craft.pos, sea.shipyard) < 950:
			_board(s, state, craft)
			return


static func ready(s, state: Dictionary) -> bool:
	var sea: Dictionary = state.sea
	if not sea.has("craft") or sea.has("ashore") or s.game.tick < sea.get("again", 0) or not s.scouted.has(state.goal):
		return false
	var craft: Dictionary = s.game.find(sea.craft)
	return not craft.is_empty() and craft.aboard.size() == craft.hold


# Let the craft draw the guard to the beach. Start at most one
# minute of waiting when the road column first has enough guns.
static func first(s, state: Dictionary, nearby: int) -> bool:
	var sea: Dictionary = state.sea
	var now: int = s.game.tick
	if not sea.has("shipyard") or sea.has("ashore") or now < sea.get("again", 0) or sea.get("mission", {}).has("beach"):
		return false
	if not sea.has("craft") and (state.danger or nearby < 4 or not s.ships.any(func(u):
			return u.kind == "lander" and not u.retreating and u.order.type != "repair" and u.hp * 2 >= u.max_hp and Terrain.distance(u.pos, sea.shipyard) < 950)):
		return false
	return now < sea.get_or_add("wait_until", now + 60 * 60)
