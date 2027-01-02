extends RefCounted
## The shore is public terrain. A building lot still needs reconnaissance,
## a free footprint and the same placement checks as a player's preview.
const Escort = preload("escort.gd")
const Harbor = preload("../jobs/harbor.gd")
const Terrain = preload("res://game/terrain.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const SITES := ["shipyard", "coastal", "offshore"]
const HULLS := ["boat", "lander", "frigate", "submarine"]


static func valid(sea: Variant) -> bool:
	if not sea is Dictionary:
		return false
	for kind in SITES:
		if sea.has(kind) and (not sea[kind] is Vector2 or not Terrain.inside(sea[kind])):
			return false
	return sea.get("sighted", false) is bool and sea.get("survey", 0) is int and sea.get("joint", false) is bool


static func _site(s, state: Dictionary, kind: String) -> Vector2:
	var shore := Terrain.shore(state.plan.sites[0].pos)
	var spec := Buildings.spec(kind)
	for i in 17:
		var offset := ceili(i / 2.0) * (165 if i % 2 else -165)
		var bank := Terrain.shore(shore.pos + shore.normal.orthogonal() * offset / Terrain.GROUND)
		if not bank:
			continue
		var p: Vector2 = bank.pos
		if kind == "coastal":
			p -= bank.normal * 120 / Terrain.GROUND
		if not s.intel.known(p) or not Harbor.fits(spec, p, bank.normal.angle()):
			continue
		if Terrain.distance(p, state.plan.apron) < spec.radius + 100 or state.plan.sites.any(
				func(b): return Terrain.distance(p, b.pos) < spec.radius + b.radius + 60):
			continue
		if state.plan.get("barrier", []).any(func(q): return Terrain.distance(p, q) < (400 if kind == "shipyard" else spec.radius + 85)):
			continue
		if kind == "shipyard" and not Harbor.exit_clear(s.game, s, p, bank.normal.angle()):
			continue
		return p
	return Vector2.INF


static func observe(s, state: Dictionary, contacts: Array, fleet: bool) -> bool:
	var sea: Dictionary = state.sea
	var changed := false
	if not sea.get("sighted") and contacts.any(func(c): return c.kind in HULLS):
		sea.sighted = true
		sea.survey = 0
	if s.game.tick < sea.get("survey", 0):
		return false
	sea.survey = s.game.tick + 600
	var shore := Terrain.shore(state.plan.sites[0].pos)
	if shore.distance > 1450:
		return false
	var small: bool = state.limit == 8
	# Shadow opens early. Air can answer a sighting or a failed attack.
	# At minute 18 even Armor wants a second front on a viable shore.
	if fleet and not small and s.game.time >= 1080 and not sea.get("joint"):
		sea.joint = true
		changed = sea.has("shipyard")
	var early: bool = state.style != "armor" and state.air.get("tank") and (state.style == "shadow" or
			(not small and (sea.get("sighted") or state.failed or (state.air.has("ready") and s.game.time >= 1200))))
	if fleet and not sea.has("shipyard") and (sea.get("joint") or early):
		var p := _site(s, state, "shipyard")
		if p != Vector2.INF:
			sea.shipyard = p
			changed = true
	if sea.get("sighted") and not sea.has("coastal"):
		var p := _site(s, state, "coastal")
		if p != Vector2.INF and (not changed or Terrain.distance(p, sea.shipyard) > 235):
			sea.coastal = p
			changed = true
	if sea.has("shipyard") and not sea.has("offshore"):
		for i in s.offshore_deposits():
			var p: Vector2 = Terrain.DEPOSITS[i]
			if Terrain.distance(p, sea.shipyard) > 1450:
				continue
			if s.ships.any(func(u): return u.kind == "boat" and not u.retreating and Terrain.distance(p, u.pos) <= 480):
				sea.offshore = p
				changed = true
				break
	return changed


# Reserve physical shore sites before the land search spends the last
# lots. On eight lots a battery takes priority over income from the rig.
# A Bureau that has not read anything yet keeps its lot.
static func reserve(state: Dictionary, kinds: Array, unread := false) -> void:
	var sea: Dictionary = state.sea
	if not sea.has("shipyard") and not sea.has("coastal"):
		return
	if state.limit == 8:
		kinds.assign(["hq", "power", "refinery", "factory", "district", "radar"])
		if unread:
			kinds.append("bureau")
		for kind in ["shipyard", "airfield", "coastal", "skyguard", "offshore", "bureau"]:
			if kinds.size() == state.limit:
				break
			if kind in kinds:
				continue
			if sea.has(kind) or (kind == "airfield" and state.air.get("field")) \
					or (kind == "skyguard" and state.air.get("flak")) or (kind == "bureau" and state.offensive):
				kinds.append(kind)
		return
	for kind in SITES:
		if not sea.has(kind):
			continue
		for old in ["cannon", "gatling", "bunker", "shield", "lab", "veil", "freight", "depot", "yard", "bureau"]:
			if old in kinds and not (old == "bureau" and unread):
				kinds.erase(old)
				kinds.append(kind)
				break


static func place(state: Dictionary, kinds: Array, kept: Array) -> void:
	for kind in SITES:
		if kind in kinds:
			kinds.erase(kind)
			kept.append({"kind": kind, "pos": state.sea[kind], "radius": Buildings.spec(kind).radius})


static func train(s, by_kind: Dictionary, counts: Dictionary, state: Dictionary) -> int:
	var sea: Dictionary = state.sea
	if not sea.has("shipyard"):
		return 0
	if not by_kind.has("shipyard"):
		return Buildings.price("shipyard") if by_kind.has("radar") and by_kind.has("district") else 0
	var dock: Dictionary = by_kind.shipyard[0]
	if not dock.working or dock.queue:
		return 0
	var goals := {"boat": 1}
	if sea.get("joint") or (state.limit > 8 and state.goal and (state.style == "shadow" or state.failed or state.counter)):
		goals.lander = 1
	if sea.get("sighted") or s.scouted.values().any(func(b): return b.jobs.has("rig")):
		# After losing a submarine, save for shore bombardment while
		# a known battery still covers the enemy coast.
		if not s.lost.get("submarine", 0) or not s.hostile_guns().any(func(b): return "hull" in b.stats.aims):
			goals.submarine = 1
	# Air can follow a failed bombardment with sorties. Replacing the
	# heavy ship repeatedly starves the runway and the ground column.
	if state.limit > 8 and (state.style != "air" or not s.lost.get("frigate", 0)):
		goals.frigate = 1
	for kind in goals:
		if counts.get(kind, 0) >= goals[kind] or (kind != "lander" and s.lost.get(kind, 0) >= 3):
			continue
		var spec := Units.spec(kind)
		if spec.level > dock.level:
			if counts.get("siege", 0) >= 2 and not state.danger:
				return Buildings.price("shipyard", dock.level + 1)
			continue
		if s.crew_used + spec.crew > s.crew_total or s.alloy < spec.alloy:
			continue
		if s.credits < spec.price + 250:
			return spec.price
		s.train(dock.id, kind)
		break
	return 0


# Screen the approaches to our own shore. The first circuit charts the
# water in front of the slip without consulting unrevealed deposits.
static func patrol(s, state: Dictionary) -> void:
	var sea: Dictionary = state.sea
	if not sea.has("shipyard"):
		return
	var bank := Terrain.shore(sea.shipyard)
	for u in s.ships:
		if u.retreating or u.kind == "lander":
			continue
		var frigate: bool = u.kind == "frigate"
		# Automatic repairs return the ship to guard its old post.
		# A ship promised to an attack or a crossing keeps that order.
		if u.id == sea.get("escort", {}).get("id") or u.id in sea.get("mission", {}).get("ids", []):
			continue
		if u.order.type != "hold" and not ((frigate or u.kind == "boat") and u.order.type == "guard"):
			continue
		var reach := 1050 if u.kind == "boat" else 1450
		var start: Vector2 = bank.pos + bank.normal * 390 / Terrain.GROUND
		var end: Vector2 = bank.pos + bank.normal * reach / Terrain.GROUND
		if u.kind == "boat" and sea.has("offshore"):
			end = sea.offshore + bank.normal * 195 / Terrain.GROUND
		var guns := Escort.batteries(s) if frigate else []
		for i in 5:
			if Terrain.afloat(end, u.radius) and Escort.safe(end, guns) and s.patrol([u.id], start, end) == "":
				break
			end = end.lerp(start, 0.3)
