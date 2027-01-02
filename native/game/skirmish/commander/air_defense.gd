extends RefCounted
## Infer repeated bombing from our own losses and visible passes. A
## replacement plant on the same lot should inherit its predecessor's cover.
const Terrain = preload("res://game/terrain.gd")
const Base = preload("base.gd")
const Buildings = preload("res://game/catalogs/structures.gd")


static func valid(a: Dictionary) -> bool:
	if not a.get("protection", Vector2.ZERO) is Vector2 or not Terrain.inside(a.get("protection", Vector2.ZERO)):
		return false
	if not a.get("reinforce", false) is bool or (a.get("reinforce") and not a.has("protection")) \
			or not a.get("passes", []) is Array:
		return false
	for pos in a.get("passes", []):
		if not pos is Vector2 or not Terrain.inside(pos):
			return false
	for key in ["health", "hits"]:
		if not a.get(key, {}) is Dictionary:
			return false
		for pos in a.get(key, {}):
			if not pos is Vector2 or not Terrain.inside(pos) or not a[key][pos] is int:
				return false
	return true


static func observe(s, state: Dictionary, contacts: Array) -> bool:
	var a: Dictionary = state.air
	if a.has("protection") or not a.get("flak"):
		return false
	var passes: Array = contacts.filter(func(c): return c.kind == "jet").map(func(c): return c.pos)
	var recent: Array = passes + a.get("passes", [])
	a.passes = passes
	var health := {}
	for b in s.buildings:
		if not b.fort:
			health[b.pos] = b.hp
	var last: Dictionary = a.get("health", {})
	a.health = health
	if not recent:
		return false
	var hits: Dictionary = a.get("hits", {})
	for p in last:
		if health.get(p, 0) >= last[p] or not recent.any(func(pos): return Terrain.distance(p, pos) < 720):
			continue
		if not hits.has(p):
			hits[p] = s.game.tick
			a.hits = hits
		elif s.game.tick - hits[p] > 900:
			a.protection = p
			a.erase("health")
			a.erase("passes")
			a.erase("hits")
			var covered: bool = s.buildings.any(func(b): return b.kind == "skyguard" and Terrain.distance(b.pos, p) < 800)
			a.reinforce = not covered and state.limit > 8 and a.get("skyguard", false)
			return a.reinforce
	return false


# A spare lot is not a free defence. Pay to move the existing short
# range battery, then give the new Skyguard the first available crew.
static func move_flak(s, state: Dictionary) -> bool:
	var air: Dictionary = state.get("air", {})
	if not air.has("protection") or state.limit == 8 or s.credits < Buildings.price("flak") or s.missing("flak"):
		return false
	for b in s.buildings:
		if b.kind != "flak" or b.raising or b.pos in state.plan.retire or Terrain.distance(b.pos, air.protection) <= 350:
			continue
		for site in state.plan.sites:
			if site.pos != b.pos:
				continue
			for i in 16:
				var p: Vector2 = air.protection + Vector2.from_angle(i * TAU / 16.0) * 290 / Terrain.GROUND
				if Base.exposed_lot(s, state.plan, p) or not Base.clear(p, site.radius, state.plan.sites, 45) or Terrain.distance(p, state.plan.apron) < 155 or s.problem("flak", p):
					continue
				if not Base.may_sell(s, state.plan, b) or s.sell(b.id) != "":
					return false
				state.started.erase(site.pos)
				site.pos = p
				if s.place("flak", p) == "":
					state.started.append(p)
				return true
	return false
