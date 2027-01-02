extends RefCounted
## The first eight sites are deployed at match creation. The same search
## continues a few grid points at a time for the paid part of the base.
const Ports = preload("ports.gd")
const GunLine = preload("gun_line.gd")
const Strategy = preload("strategy.gd")
const Rules = preload("res://game/rules.gd")
const Units = preload("res://game/catalogs/units.gd")
const Routes = preload("res://game/navigation.gd")
const Terrain = preload("res://game/terrain.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const OPENING := ["hq", "power", "refinery", "barracks", "factory", "cannon", "gatling", "cannon"]
const GROWTH := ["district", "refinery", "power", "yard", "bunker", "district",
	"radar", "depot", "power", "district", "factory", "shield", "bunker", "district"]
const LIMIT := Rules.LIMITS
const WIDTH := 13
const POINTS := WIDTH * WIDTH


# Count only seconds on the grid. A newly finished building may
# still be dark, and an upgrade retains the original service record.
static func service(s, plan: Dictionary) -> void:
	var previous: Dictionary = plan.get("service", {})
	var current := {}
	for b in s.buildings:
		if not b.fort:
			current[b.id] = mini(120, previous.get(b.id, 0) + int(b.working))
	plan.service = current


static func may_sell(s, plan: Dictionary, b: Dictionary) -> bool:
	return s.credits == 0 or not plan.has("service") or plan.service.get(b.id, 0) >= 120


# Ruins live for one minute. Keep the last loss per footprint for
# five, including construction sites destroyed before completion.
static func watch(s, plan: Dictionary) -> void:
	var now: int = s.game.tick
	var losses: Dictionary = plan.get("losses", {})
	for ruin in s.game.ruins:
		if ruin.owner != s.id:
			continue
		var at := roundi(ruin.at * 60)
		var mark: Dictionary = losses.get(ruin.pos, {})
		if not mark:
			losses[ruin.pos] = {"last": at, "until": 0}
		elif at > mark.last:
			if at <= mark.last + 300 * 60:
				mark.until = at + 120 * 60
				# A gun that watched both attempts fail cannot by itself
				# justify another. Wait for fresh cover or a quiet road.
				mark.failed = []
				for b in s.buildings:
					if _covers(b, ruin.pos):
						mark.failed.append(b.id)
			mark.last = at
	if not losses:
		return
	var contacts: Array = s.contacts()
	for pos in losses.keys():
		var mark: Dictionary = losses[pos]
		if mark.until and (contacts.any(func(c): return Terrain.distance(c.pos, pos) <= 700) or
				s.scouted.values().any(func(b): return s.sees(b.pos) and Terrain.distance(b.pos, pos) <= 700)):
			mark.until = now + 120 * 60
		if now >= mark.until:
			mark.until = 0
		if now > mark.last + 300 * 60 and not mark.until:
			losses.erase(pos)
	plan.losses = losses


static func _covers(b: Dictionary, pos: Vector2) -> bool:
	if not b.working or not b.jobs.has("weapon") or "ground" not in b.stats.aims:
		return false
	var d := Terrain.distance(pos, b.pos)
	return d >= b.stats.get("minimum", 0) and d <= b.stats.range


static func exposed_lot(s, plan: Dictionary, pos: Vector2) -> bool:
	var mark: Dictionary = plan.get("losses", {}).get(pos, {})
	if not mark or s.game.tick >= mark.until:
		return false
	for b in s.buildings:
		if _covers(b, pos) and b.id not in mark.get("failed", []):
			return false
	return true


static func valid_losses(plan: Dictionary) -> bool:
	if not plan.get("losses", {}) is Dictionary or not plan.get("income", 0) is int or not plan.get("lean", 0) is int:
		return false
	if not plan.get("service", {}) is Dictionary:
		return false
	for id in plan.get("service", {}):
		if not id is int or id <= 0 or not plan.service[id] is int or plan.service[id] < 0 or plan.service[id] > 120:
			return false
	for pos in plan.get("losses", {}):
		if not pos is Vector2 or not Terrain.inside(pos):
			return false
		var mark: Variant = plan.losses[pos]
		if not mark is Dictionary or not mark.get("last") is int or not mark.get("until") is int:
			return false
		if not mark.get("failed", []) is Array or mark.get("failed", []).any(func(id): return not id is int):
			return false
	return true


static func ground_guns(s) -> Array:
	return s.hostile_guns().filter(func(b): return "ground" in b.stats.aims)


static func heading(origin: Vector2) -> Vector2:
	var aim := (Terrain.WORLD * 0.5 - origin) * Terrain.GROUND
	return aim.normalized() if aim.length() > 10 else Vector2.RIGHT


static func assembly(home: Vector2, sites: Array, units: Array) -> Vector2:
	for radius in [230, 350, 490]:
		for i in 16:
			var turn := ceili(i / 2.0) * (-1 if i % 2 else 1)
			var p: Vector2 = home + heading(home).rotated(turn * TAU / 16) * radius / Terrain.GROUND
			if clear(p, 55, sites):
				return p
	return units[0].pos if units else home


static func escape_route(apron: Vector2, sites: Array) -> Array:
	var routes := Routes.new(sites, 40)
	return [apron] + routes.route(apron, Terrain.TANK_START)


static func _in_lane(lane: Array, pos: Vector2, radius: float) -> bool:
	for i in range(1, lane.size()):
		var point := Geometry2D.get_closest_point_to_segment(pos * Terrain.GROUND,
				lane[i - 1] * Terrain.GROUND, lane[i] * Terrain.GROUND)
		if point.distance_to(pos * Terrain.GROUND) < radius + 58:
			return true
	return false


static func crossing(line: Array) -> Array:
	var gate: Vector2 = line[line.size() / 2]
	var normal: Vector2 = ((line.back() - line.front()) * Terrain.GROUND).normalized().orthogonal()
	var offset := normal * 90 / Terrain.GROUND
	return [gate - offset, gate + offset]


static func obstructs(plan: Dictionary, p: Vector2, radius: float) -> bool:
	if _in_lane(plan.get("road", []), p, radius):
		return true
	return plan.has("barrier") and (_in_lane(plan.barrier, p, radius) or _in_lane(crossing(plan.barrier), p, radius))


static func local_ore(origin: Vector2) -> Array:
	var reach := 700 + 295 * (Terrain.regional_scale() - 1)
	return Terrain.ORE.filter(func(p): return Terrain.distance(origin, p) <= reach)


static func clear(p: Vector2, r: float, sites: Array, gap := 12.0) -> bool:
	if Terrain.blocked(p, r):
		return false
	for crate in Terrain.SUPPLIES:
		if Terrain.distance(p, crate) < r + 40:
			return false
	for b in sites:
		if Terrain.distance(p, b.pos) < r + b.radius + (minf(gap, 64) if b.get("kind") == "hq" else gap):
			return false
	return true


static func begin(existing: Array, kinds: Array, apron: Vector2, ore: Array) -> Dictionary:
	var sites := []
	var pending := kinds.duplicate()
	for b in existing:
		sites.append({"kind": b.kind, "pos": b.pos, "radius": b.radius})
		pending.erase(b.kind)
	return {"opening": sites.size(), "sites": sites, "pending": pending, "apron": apron, "ore": ore.duplicate(),
		"front": heading(sites[0].pos), "index": 0, "best": 1e9, "point": Vector2.ZERO}


# A tight ore field next to the authored outpost deserves an equally
# short first trip. Keep the standard spacing for ordinary expansion.
static func _ore_distance() -> float:
	var target := 245.0
	for field in Terrain.ORE:
		target = minf(target, Terrain.distance(Terrain.START[4], field))
	return target


# If the scout finds guns close to home, orient future housing and works
# behind the HQ. Leave all paid footprints and the muster area untouched.
static func shelter(plan: Dictionary, enemy: Vector2) -> void:
	var paid: int = plan.opening
	var future: Array = plan.sites.slice(paid).map(func(b): return b.kind) + plan.pending
	plan.sites.resize(paid)
	plan.pending = future
	plan.index = 0
	plan.best = 1e9
	plan.threat = enemy


static func _score(plan: Dictionary, kind: String, p: Vector2) -> float:
	var delta: Vector2 = (p - plan.sites[0].pos) * Terrain.GROUND
	var d := delta.length()
	var forward := delta.dot(plan.front)
	var spec := Buildings.spec(kind)
	if kind == "reactor":
		return absf(d - 520) + delta.dot(plan.front) * 0.3
	if kind == "interceptor":
		return d + forward * 0.2
	if kind == "skyguard" and plan.has("protection"):
		return Terrain.distance(plan.protection, p) + d * 0.1
	if kind == "airfield":
		# The apron faces the battle. A runway belongs behind the HQ,
		# outside a forward battery's range even on a short approach.
		var toward: Vector2 = ((plan.threat - plan.sites[0].pos) * Terrain.GROUND).normalized() if plan.has("threat") else plan.front
		return absf(d - 480) + delta.dot(toward) * 0.85 + maxf(0, d - 640)
	if plan.has("threat"):
		var danger: Vector2 = ((plan.threat - plan.sites[0].pos) * Terrain.GROUND).normalized()
		var exposed := delta.dot(danger)
		if kind in ["district", "power", "radar"] or spec.jobs.has("produce"):
			return d + exposed * 0.72 + maxf(0, 1080 - Terrain.distance(p, plan.threat))
		if spec.jobs.has("weapon") or spec.jobs.has("garrison"):
			return absf(d - 340) - exposed * 0.5
	if kind == "bureau":
		return d + forward * 0.45
	if spec.jobs.has("truck"):
		var best := 2000.0
		var target := _ore_distance() if plan.sites.size() < OPENING.size() else 245.0
		for deposit in plan.ore:
			best = minf(best, absf(Terrain.distance(p, deposit) - target))
		return best + d * 0.12
	if spec.jobs.has("weapon") or spec.jobs.has("garrison"):
		return absf(d - 380) - forward * 0.55
	if spec.jobs.has("produce"):
		return Terrain.distance(plan.apron, p)
	if spec.power < 0:
		return d + forward * 0.7
	return d + absf(forward) * 0.15


static func advance(plan: Dictionary, budget := 16, rejected := []) -> void:
	if plan.pending.is_empty():
		return
	var kind: String = plan.pending.front()
	var radius: float = Buildings.spec(kind).radius
	var inherited := plan.has("lane") or plan.has("retry")
	var gap := 45 if plan.has("strategic") else (90 if inherited else 97)
	var pitch := 145 if inherited else 277
	if plan.has("strategic"):
		pitch = 230 if plan.has("retry") else 125
	var origin: Vector2 = plan.sites[0].pos
	var near_outpost := Terrain.distance(origin, Terrain.START[0]) <= 1000
	for i in range(plan.index, mini(plan.index + budget, POINTS)):
		var x := i % WIDTH - 6
		var y := floori(float(i) / WIDTH) - 6
		var offset := Vector2(x * 0.8660254, y + (0.5 if x % 2 else 0.0))
		var p: Vector2 = (origin + offset.rotated(plan.front.angle()) * pitch / Terrain.GROUND).round()
		plan.index += 1
		# A 40-radius vehicle needs room to turn and find a grid anchor.
		if Terrain.distance(p, plan.apron) < radius + 91 or not clear(p, radius, plan.sites, gap):
			continue
		if (kind in Strategy.SITES or plan.get("strategic")) and not Strategy.safe(plan, kind, p):
			continue
		if obstructs(plan, p, radius):
			continue
		if plan.has("lane") and _in_lane(plan.lane, p, radius):
			continue
		# Reserve the public outpost and its approaches even if the
		# opposition actually deployed somewhere else under fog.
		if not near_outpost:
			if Terrain.distance(p, Terrain.START[0]) < (600 if plan.sites.size() < 8 else 440):
				continue
			if Terrain.START.any(func(q): return Terrain.distance(p, q) < radius + 110):
				continue
		if plan.ore.any(func(o): return Terrain.distance(p, o) < radius + 38):
			continue
		# Expansion beyond Medium can cross a second lane on crowded shores.
		var reach := 500 if plan.sites.size() >= LIMIT.medium else 425
		if Terrain.distance(p, origin) > 695 and not plan.sites.any(
				func(b): return Terrain.distance(p, b.pos) < reach):
			continue
		if p in rejected:
			continue
		var score := _score(plan, kind, p)
		if score < plan.best:
			plan.best = score
			plan.point = p
	if plan.index == POINTS:
		# When converting a full outpost the opening grid can run out
		# of anchors. Try the finer grid used for inherited footprints.
		if plan.best == 1e9 and plan.has("retire") and not inherited:
			plan.retry = true
			plan.index = 0
			return
		plan.erase("retry")
		if plan.best < 1e9:
			plan.sites.append({"kind": kind, "pos": plan.point, "radius": radius})
		plan.pending.pop_front()
		plan.index = 0
		plan.best = 1e9


# Production takes the first free rollout slot, so a reachable exit on
# the far side of a factory is no help if its near side is a dead end.
static func rollout_clear(sites: Array, b: Dictionary, apron: Vector2, radius: float) -> bool:
	var routes := Routes.new(sites, radius)
	var exit := rollout(routes, b, radius)
	return exit.is_finite() and not routes.route(exit, apron).is_empty()


static func rollout(routes: Routes, b: Dictionary, radius: float) -> Vector2:
	for i in 30:
		var turn := ceili(i / 2.0) * (-1 if i % 2 else 1)
		var angle := PI * 0.5 + 0.47 + turn * TAU / 30
		var p: Vector2 = b.pos + Vector2.from_angle(angle) * (b.radius + radius + 27) / Terrain.GROUND
		if routes._open(p):
			return p
	return Vector2.INF


static func opening(origin: Vector2, obstacles: Array) -> Dictionary:
	var apron := origin + heading(origin) * 230 / Terrain.GROUND
	if not clear(apron, 40, obstacles):
		return {}
	var hq := {"kind": "hq", "pos": origin, "radius": Buildings.spec("hq").radius}
	var plan := begin([hq], OPENING, apron, local_ore(origin))
	while plan.pending:
		var kind: String = plan.pending[0]
		var rejected := []
		for attempt in 5:
			advance(plan, POINTS, rejected)
			var site: Dictionary = plan.sites.back()
			if site.kind == "refinery" and kind == site.kind:
				_align_dock(plan, site)
			if site.kind != kind or kind not in ["factory", "barracks"]:
				break
			var radius: float = Units.spec("siege" if kind == "factory" else "rifle").radius
			if rollout_clear(plan.sites, site, apron, radius):
				break
			rejected.append(site.pos)
			plan.sites.pop_back()
			if attempt < 4:
				plan.pending.push_front(kind)
	if plan.sites.size() == OPENING.size():
		_cover_road(plan, obstacles)
	for b in plan.sites:
		if not clear(b.pos, b.radius, obstacles):
			return {}
	return plan


# When the field is beyond the home guard, put the forward Cannon by
# the haul road. Leave the mine, the apron and the public outpost clear.
static func _cover_road(plan: Dictionary, obstacles: Array) -> void:
	var refinery: Vector2 = plan.sites[2].pos
	if not plan.ore or Terrain.distance(plan.sites[0].pos, refinery) < 450 or Terrain.distance(refinery, Terrain.START[0]) > 1000:
		return
	var field: Vector2 = plan.ore[0]
	for ore in plan.ore:
		if Terrain.distance(ore, refinery) < Terrain.distance(field, refinery):
			field = ore
	# Keep the rear gun in place and leave the front lot for housing.
	# Otherwise later expansion can seal the Vehicle Works exit.
	var gun: Dictionary = plan.sites[OPENING.find("cannon")]
	var sites: Array = plan.sites.duplicate()
	sites.erase(gun)
	var post: Vector2 = refinery.lerp(field, 0.5) + plan.front * 110 / Terrain.GROUND
	var best := minf(210, Terrain.distance(gun.pos, post))
	for i in 24:
		var p: Vector2 = (refinery + Vector2.from_angle(i * TAU / 24) * 245 / Terrain.GROUND).round()
		var d := Terrain.distance(p, post)
		if d >= best or Terrain.distance(plan.apron, p) < gun.radius + 91 or Terrain.distance(p, Terrain.START[0]) < 600:
			continue
		if Terrain.START.any(func(q): return Terrain.distance(p, q) < gun.radius + 110):
			continue
		if plan.ore.any(func(o): return Terrain.distance(p, o) < gun.radius + 38):
			continue
		if clear(p, gun.radius, sites, 97) and clear(p, gun.radius, obstacles):
			best = d
			gun.pos = p


static func _align_dock(plan: Dictionary, site: Dictionary) -> void:
	var target := _ore_distance()
	if target >= 245.0:
		return
	for field in plan.ore:
		var delta: Vector2 = (site.pos - field) * Terrain.GROUND
		if absf(delta.length() - target) > 32:
			continue
		var p: Vector2 = (field + delta.normalized() * target / Terrain.GROUND).round()
		if clear(p, site.radius, plan.sites.slice(0, -1), 97) and Terrain.distance(p, plan.apron) >= site.radius + 91:
			site.pos = p
			return


# Keep the original eight until there is money and a free crew to convert
# a site. A Small signals outpost trades its barracks and gun line for
# housing, radar, a Bureau and a veil. It still needs its Vehicle Works.
static func modernize(state: Dictionary, offensive: bool) -> void:
	var plan: Dictionary = state.plan
	var small: bool = state.limit == LIMIT.small
	var signals: bool = offensive or state.get("breached", false)
	var kinds := OPENING.duplicate()
	if small and signals:
		kinds = ["hq", "power", "refinery", "factory", "district", "radar", "bureau", "veil"]
	elif not small:
		kinds.append_array(["district", "power", "radar"])
		kinds.append_array(["bureau", "veil"] if signals else ["lab", "freight"])
		kinds.append("district")
		if state.limit == LIMIT.large:
			kinds.append_array(["refinery", "yard", "depot", "power", "district", "bunker"])
			kinds.append_array(["lab", "freight"] if signals else ["factory", "shield"])
	var air: Dictionary = state.get("air", {})
	if small and (air.get("field") or air.get("skyguard") or (signals and air.get("flak"))):
		# Eight lots. A signals outpost has already traded its barracks
		# away, so use a radar battery and cover the column with a Track.
		kinds = ["hq", "power", "refinery", "factory", "district", "radar"]
		if air.get("field"):
			kinds.append("airfield")
		if air.get("flak"):
			kinds.append("skyguard")
		if kinds.size() < LIMIT.small:
			kinds.append("bureau" if signals else "cannon")
	else:
		for kind in ["flak", "skyguard", "airfield"]:
			if air.get("field" if kind == "airfield" else kind):
				kinds.erase("cannon" if "cannon" in kinds else "gatling")
				kinds.append(kind)
	if air.get("reinforce") and not small:
		plan.protection = air.protection
		for retired in ["cannon", "gatling", "bunker", "lab", "veil"]:
			if retired in kinds:
				kinds.erase(retired)
				kinds.append("skyguard")
				break
	state.offensive = offensive
	if state.has("sea"):
		Ports.reserve(state, kinds)
	if state.limit == LIMIT.large and (state.get("line", {}).get("wanted") or state.has("strategy")):
		GunLine.large(state, kinds)
	else:
		Strategy.fit(state, kinds)
		GunLine.fit(state, kinds)
	if state.has("strategy"):
		plan.strategic = true
	# This also upgrades 0.11 plans. Keep built sites and their original
	# footprints wherever possible, including the old player's Tesla.
	var kept := []
	if not plan.has("retire"):
		plan.retire = []
	for b in plan.sites:
		if b.pos not in state.started:
			continue
		var kind: String = "cannon" if b.kind == "tesla" and "tesla" not in kinds else b.kind
		if kind in kinds:
			kinds.erase(kind)
			kept.append(b)
		else:
			plan.retire.append(b.pos)
			state.started.erase(b.pos)
	plan.erase("retry")
	if state.has("sea"):
		Ports.place(state, kinds, kept)
	plan.sites = kept
	plan.opening = kept.size()
	# Reserve a close footprint before placing the larger buildings. The
	# construction queue still waits for the Bureau before buying the veil.
	if "bureau" in kinds and small:
		kinds.erase("bureau")
		kinds.push_front("bureau")
	if "veil" in kinds:
		kinds.erase("veil")
		kinds.push_front("veil")
	for kind in ["airfield", "skyguard", "radar", "flak"]:
		if kind in kinds and (air.get("flak") or air.get("field")):
			kinds.erase(kind)
			kinds.push_front(kind)
	if state.has("strategy"):
		for kind in ["bastion", "silo", "satellite", "lab", "radar", "district", "interceptor", "reactor"]:
			if kind in kinds:
				kinds.erase(kind)
				kinds.push_front(kind)
	for gun in state.get("line", {}).get("wanted", []):
		if gun in kinds:
			kinds.erase(gun)
			kinds.push_front(gun)
	plan.pending = kinds
	plan.index = 0
	plan.best = 1e9
