extends RefCounted
## Validate a detached candidate before it can become the active match.
const Sea = preload("jobs/sea.gd")
const Terrain = preload("res://game/terrain.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const Rules = preload("res://game/rules.gd")
const Routes = preload("routes.gd")
const Haul = preload("res://game/haul_routes.gd")
const Damage = preload("damage.gd")
const Research = preload("jobs/research.gd")
const Operations = preload("res://game/catalogs/operations.gd")
const Hack = preload("jobs/hack.gd")
const Trade = preload("jobs/trade.gd")
# Repeated Vector2 interpolation can move the remaining segment inside a tangent
# on a long leg. This allowance never affects live routing or hacker range.
const CLEARANCE_EPSILON := 1.0
# Whatever turns on its way adds up its turns, and a drone can circle for hours.
const SPUN := 1.0e6
const OWNERS := ["player", "rival"]
const ORDERS := ["hold", "move", "attack", "guard", "enter", "mend", "capture", "repair", "board"]


static func integer(n: Variant, low := 0, high := 2147483647) -> bool:
	return n is int and n >= low and n <= high


static func number(n: Variant, low := 0.0, high := INF) -> bool:
	return n is float and is_finite(n) and n >= low and n <= high


# The angle of something that stands. A larger one may be finite and still too coarse to
# point anywhere.
static func turn(n: Variant) -> bool:
	return number(n, -TAU, TAU)


static func point(p: Variant) -> bool:
	return p is Vector2 and Terrain.inside(p)


static func ids(list: Variant, size: int) -> bool:
	if not list is Array or list.size() > size:
		return false
	var seen := {}
	for id in list:
		if not integer(id, 0, size - 1) or seen.has(id):
			return false
		seen[id] = true
	return true


static func record(row: Variant, previous: int, limit: int) -> bool:
	return row is Dictionary and integer(row.get("id"), previous + 1, limit - 1) \
			and row.get("kind") is String and row.get("owner") in OWNERS and point(row.get("pos")) \
			and integer(row.get("level"), 1, 3) and number(row.get("angle"), -SPUN, SPUN)


static func fields(row: Dictionary, template: Dictionary, keys: Array) -> bool:
	for key in keys:
		if typeof(row.get(key)) != typeof(template[key]):
			return false
	return true


static func building(row: Dictionary, b: Dictionary) -> bool:
	if not turn(row.get("angle")):
		return false
	if b.stats.has("barrels") and not integer(row.get("second"), 0, Sea.FOLLOW_UP if b.stats.barrels == 2 else 0):
		return false
	if b.jobs.has("dock") and not ids(row.get("dock"), 2147483647):
		return false
	if not Research.valid_lab(row, b) or row.trade not in Trade.MODES:
		return false
	if (row.trade != "hold" or row.freight) and (not row.ready or not b.jobs.has("trade")):
		return false
	if not integer(row.replacements, 0, b.stats.get("trucks", 0) - row.freight.size()) or not ids(row.freight, 2147483647):
		return false
	if not integer(row.hp, 1, b.max_hp) or not number(row.work, 0, 1) or not integer(row.charge, 0, b.stats.shield):
		return false
	if not number(row.cooldown, 0, b.stats.get("reload", b.stats.interval)) or not number(row.open, 0, 1) or not integer(row.retry, 0, 15):
		return false
	if row.ready != (row.raising != 1) or (not row.ready and row.level != 1) \
			or (row.raising != 0 and row.raising != (row.level + 1 if row.ready else 1)) \
			or row.raising > 3 or (row.raising == 0) != (row.work == 1.0):
		return false
	if b.kind == "hq" and (not row.ready or not row.on):
		return false
	if row.queue.size() > 5 or row.progress.size() != (b.stats.get("lines", 0) if row.ready else 0) or row.garrison.size() > b.stats.get("slots", 0):
		return false
	if not row.ready and (row.queue or row.garrison):
		return false
	for id in row.garrison:
		if not integer(id, 1):
			return false
	for kind in row.queue:
		if kind not in b.stats.get("units", []) or Units.spec(kind).level > b.level:
			return false
	for i in row.progress.size():
		if not number(row.progress[i], 0, 1) or (i >= row.queue.size() and row.progress[i] != 0):
			return false
	return (row.rally == Rules.IDLE or point(row.rally)) and integer(row.truck) \
			and (not row.truck or b.jobs.has("truck"))


static func ship(row: Dictionary, u: Dictionary, g) -> bool:
	if row.level != 1 or row.inside or row.refitting or row.breach or not integer(row.heard_at, -1, g.tick):
		return false
	if u.has("shown") and not integer(row.shown, 0, 360):
		return false
	if u.has("hold") and (not ids(row.aboard, 2147483647) or row.aboard.size() > u.hold):
		return false
	if not point(row.order.get("pos")) or row.order.get("type") not in ["hold", "guard", "move", "attack", "patrol", "repair", "unload"]:
		return false
	if row.order.type == "repair" and not row.order.get("automatic", false) is bool:
		return false
	if row.order.type == "unload":
		if not u.has("hold"):
			return false
		var normal: Variant = row.order.get("normal")
		if not normal is Vector2 or not normal.is_normalized():
			# Older crossings stored only the shore point. The water
			# endpoint still identifies the chosen side of the corner.
			var delta: Vector2 = (row.destination - row.order.pos) * Terrain.GROUND
			row.order.normal = delta.normalized() if is_equal_approx(delta.length(), u.radius + 10) else Terrain.shore(row.order.pos).normal
	if row.order.type == "patrol" and not point(row.order.get("to")):
		return false
	# The path is derived. Preserve usable waypoints exactly. A broken
	# path will be replanned from the order before any movement.
	if row.path.size() > 4096 or not row.path.all(point) or row.moving != (not row.path.is_empty()) \
			or row.destination != (row.path.back() if row.moving else Rules.IDLE):
		row.path = []
		row.moving = row.order.type != "hold"
		row.destination = row.order.to if row.order.type == "patrol" and row.chasing else row.order.pos
		if row.order.type == "unload":
			row.destination += row.order.normal * (u.radius + 10) / Terrain.GROUND
		if row.moving:
			row.path = [row.destination]
		else:
			row.destination = Rules.IDLE
		row.route_revision = -1
	return true


static func unit(row: Dictionary, u: Dictionary, g, next_id: int) -> bool:
	if not integer(row.hp, 1, u.max_hp) or not number(row.cooldown, 0, u.interval) or not number(row.slow, 0, 0.85):
		return false
	if not number(row.aim, -INF) or not number(row.refit_progress, 0, 1) or not point(row.post):
		return false
	if row.refitting and (row.moving or row.level == 3 or u.armor == "soldier" or u.kind == "vanguard"):
		return false
	if not row.refitting and row.refit_progress != 0 or not integer(row.route_revision, -1, g.layout_revision):
		return false
	if (u.layer != "sea" and row.order.get("type") not in ORDERS) or not point(row.order.get("pos")) \
			or not integer(row.order.get("target"), 0, next_id - 1) \
			or not integer(row.breach, 0, next_id - 1) or row.retreating != (row.order.type == "repair"):
		return false
	var action: String = row.order.type
	if action in ["capture", "mend"] and action not in u.can:
		return false
	if action == "enter" and "garrison" not in u.can:
		return false
	if (action in ["attack", "capture", "enter", "mend", "repair", "board"]) != (row.order.target != 0):
		return false
	if row.moving != (not row.path.is_empty()) or row.path.size() > 4096 or not row.path.all(point):
		return false
	# Destinations and leg endpoints are copied, never interpolated.
	if row.destination != (row.path.back() if row.moving else Rules.IDLE):
		return false
	if row.inside:
		return action == "hold" and not row.moving
	return true


static func truck(t: Variant, g, last: int, next_id: int) -> bool:
	if not t is Dictionary or not integer(t.get("id"), last + 1, next_id - 1) or not integer(t.get("home"), 1):
		return false
	var b: Dictionary = g.find(t.home)
	if not b.has("truck") or b.owner != t.get("owner") or not integer(t.get("hp"), 1, roundi(150 * g.side(b.owner).boost("armor"))):
		return false
	if t.get("kind") == "freight":
		if t.id not in b.freight:
			return false
	elif t.get("kind") != "truck" or b.truck != t.id:
		return false
	if not number(t.get("slow"), 0, 0.85) or not t.get("rig") is Dictionary or not integer(t.get("level"), 1, 3):
		return false
	var r: Dictionary = t.rig
	if not fields(r, g.fleet._new_truck(b.pos), g.fleet._new_truck(b.pos).keys()) or r.home != b.pos:
		return false
	if not integer(r.deliveries) or not integer(r.work, 0, 281) or not number(r.length) or not number(r.progress, 0, 1) \
			or not number(r.angle, -SPUN, SPUN) or not number(r.cargo, 0, 1) or r.path.size() > 4096 or r.leg.size() > 4096:
		return false
	if not r.path.all(point) or not r.leg.all(point):
		return false
	for p in [r.dock, r.mine, r.ore]:
		if p != Rules.IDLE and not point(p):
			return false
	if t.kind == "freight":
		return freight(g, b, r)
	if r.state in ["idle", "blocked"]:
		return r.leg.is_empty() and r.path.is_empty() and (point(r.pos) or r.pos == Rules.IDLE)
	if r.state not in ["outbound", "loading", "returning", "unloading"] or r.ore not in Terrain.ORE:
		return false
	if not point(r.pos) or r.path.size() < 2 or r.path.front() != r.dock or r.path.back() != r.mine:
		return false
	if (r.state in ["outbound", "returning"]) != (not r.leg.is_empty()) or (r.work >= 174) != (r.state in ["returning", "unloading"]):
		return false
	if not r.leg.is_empty() and r.leg.back() != (r.mine if r.state == "outbound" else r.dock):
		return false
	return true


static func transients(g, data: Dictionary) -> bool:
	for shot in data.shots:
		if not shot is Dictionary or not point(shot.get("from")) or not point(shot.get("to")) \
				or not integer(shot.get("id"), 1, data.next_id - 1) or not integer(shot.get("target"), 0 if shot.get("kind") == "bomb" else 1, data.next_id - 1) \
				or shot.get("side") not in OWNERS or not number(shot.get("flight"), 0, 2) \
				or not shot.get("structure_kind") is String or shot.get("weapon") not in Damage.TABLE:
			return false
		if shot.weapon == "torpedo" or shot.get("kind") == "torpedo":
			if shot.get("kind") != "torpedo" or shot.weapon != "torpedo" or shot.structure_kind != "submarine" \
					or shot.has("homing") or not point(shot.get("pos")) or not Terrain.afloat(shot.pos, 1.0) \
					or not integer(shot.get("left"), 1, Sea.ENDURANCE) or not shot.get("tracking") is bool \
					or shot.get("damage") != Units.spec("submarine").damage or shot.get("splash") != 0.0:
				return false
			continue
		if shot.has("homing") or shot.get("kind") == "skyguard":
			if shot.get("kind") != "skyguard" or Buildings.spec(shot.structure_kind).get("jobs", {}).get("weapon", {}).get("look") != "skyguard" or shot.weapon != "flak" \
					or not integer(shot.get("homing"), 1) or shot.homing != shot.target or not point(shot.get("pos")) \
					or g.find(shot.homing).get("layer") != "air" or shot.get("splash") != 0.0 \
					or not [1, 2, 3].any(func(level): return Buildings.stats(shot.structure_kind, level).damage == shot.get("damage")):
				return false
			continue
		if shot.get("kind") == "bomb":
			if shot.structure_kind != "jet" or shot.weapon != "bomb" or shot.get("damage") != 100 or shot.get("splash") != 55.0:
				return false
			continue
		if shot.structure_kind == "frigate":
			var spec := Units.spec("frigate")
			if shot.weapon != spec.weapon or shot.get("kind") != spec.look or shot.flight > 1.2 \
					or shot.get("splash") != spec.splash or not [1, 2, 3].any(func(level): return Units.stats("frigate", level).damage == shot.get("damage")):
				return false
			continue
		var valid := false
		for level in [1, 2, 3]:
			var stats := Buildings.stats(shot.structure_kind, level)
			if stats.has("flight") and stats.weapon == shot.weapon and stats.look == shot.get("kind") \
					and stats.damage == shot.get("damage") and stats.splash == shot.get("splash"):
				valid = true
		if not valid:
			return false
	for a in data.alerts:
		if not a is Dictionary or not point(a.get("pos")) or not integer(a.get("until"), data.tick, data.tick + 480) \
				or a.get("kind") not in ["attack", "power", "ready", "lost", "blocked", "air", "sea", "fuel"] or a.get("owner") not in OWNERS:
			return false
	for ruin in data.ruins:
		if not record(ruin, 0, data.next_id) or not integer(ruin.get("burn"), 0, Buildings.stats(ruin.kind, ruin.level).get("burn", 0) * 60) \
				or g.find(ruin.id) or not number(ruin.get("at"), g.time - 60, g.time) \
				or not number(ruin.get("work"), 0, 1) or ruin.get("style") != ("vale" if ruin.owner == "player" else "cinder") \
				or Buildings.spec(ruin.kind).get("radius", -1) != ruin.get("radius") or not turn(ruin.get("angle")):
			return false
	return true


static func hackers(g) -> bool:
	var used := {}
	for walls in g.gate_walls.values():
		for b in walls:
			used[b.id] = true
	for s in g.sides:
		var assigned := {}
		var attacks := {}
		var last := 0
		for h in s.hackers:
			if not h is Dictionary or h.size() != 11 or not integer(h.get("id"), last + 1, g._next_id - 1) \
					or h.get("owner") != s.id or used.has(h.id) or g.find(h.id) or not _hacker(g, s, h):
				return false
			last = h.id
			used[h.id] = true
			var origin := Hack.source(g, h)
			assigned[origin.id] = assigned.get(origin.id, 0) + 1
			if assigned[origin.id] > (origin.stats.seats if h.seat else 1):
				return false
			if h.op:
				var key := [h.target, h.op]
				if attacks.has(key):
					return false
				attacks[key] = true
			if h.op == "defend":
				s.defending = true
			g.hackers.append(h)
		for id in s.orders.assigned:
			if not integer(id, 1) or not Operations.TABLE.has(s.orders.assigned[id]) or s.hacker(id).get("op") != s.orders.assigned[id]:
				return false
		for u in s.units:
			if "hack" in u.can and not assigned.has(u.id):
				return false
		for id in s.traced:
			if not integer(id, 1) or not integer(s.traced[id], g.tick + 1, g.tick + 600):
				return false
			var unit: Dictionary = g.find(id)
			if "hack" not in unit.get("can", []) or unit.owner == s.id:
				return false
	g.hackers.sort_custom(func(a, b): return a.id < b.id)
	return true


static func _hacker(g, s, h: Dictionary) -> bool:
	if not integer(h.get("seat")) or not integer(h.get("unit")) or (h.seat == 0) == (h.unit == 0) \
			or not integer(h.get("target"), 0, g._next_id - 1) or not integer(h.get("held"), 0, g.tick) \
			or not number(h.get("work"), 0, 1) or not number(h.get("trace"), 0, 1) \
			or not integer(h.get("rest"), 0, Operations.REST * 60) or not h.get("op") is String:
		return false
	var origin := Hack.source(g, h)
	if origin.get("owner") != s.id:
		return false
	if h.seat:
		if not origin.get("jobs", {}).has("hack") or not origin.ready:
			return false
	elif "hack" not in origin.get("can", []):
		return false
	if h.get("state") in ["idle", "cut"]:
		return not h.op and not h.target and not h.held and not h.work \
				and (h.rest > 0 if h.state == "cut" else h.rest <= Hack.RETRY)
	if h.get("state") not in ["breaking", "connected"] or h.rest or h.trace >= 1:
		return false
	if (h.seat and not origin.working) or (h.unit and (origin.moving or origin.inside)):
		return false
	var op := Operations.spec(h.op)
	if not op or (not op.peace and g.phase != "combat"):
		return false
	if h.op == "defend":
		return not h.target and h.work == 1.0 and h.state == "connected"
	var known: Dictionary = s.scouted.get(h.target, {})
	if not known or not Hack.accepts(known, h.op) or Terrain.distance(origin.pos, known.pos) > (origin.stats.reach if h.seat else origin.hack_reach) + 0.02:
		return false
	if h.state == "breaking":
		return h.work < 1.0 and h.held == 0
	var target: Dictionary = g.find(h.target)
	return h.work == 1.0 and target.get("owner") != s.id and target.get("powered", false) and Hack.accepts(target, h.op)


static func freight(g, b: Dictionary, r: Dictionary) -> bool:
	if not r.has("bill") and r.state == "idle":
		r.merge({"bill": {}, "resume": "", "layout": -1, "scanned": -1})
	if not r.get("bill") is Dictionary or not r.get("resume") is String or not integer(r.get("layout"), -1, g.layout_revision) \
			or not integer(r.get("scanned"), -1) or r.ore != Rules.IDLE or not point(r.pos):
		return false
	var state: String = r.resume if r.state == "blocked" else r.state
	if (r.state == "blocked") != (not r.resume.is_empty()) or state not in ["idle", "loading", "trading", "unloading", "outbound", "returning"]:
		return false
	if state == "idle":
		return not r.bill and not r.leg and not r.work and not r.cargo
	var bill: Dictionary = r.bill
	if bill.size() != 4 or bill.get("id") != b.id or bill.get("way") not in ["buy", "sell"] or bill.get("alloy") != b.stats.lot \
			or not integer(bill.get("amount")) or bill.amount not in b.jobs.trade[bill.way]:
		return false
	if not point(r.mine) or not Trade.at_edge(r.mine) or not point(r.dock):
		return false
	if r.state == "blocked":
		return not r.path and not r.leg
	var duration: int = {"loading": g.fleet.LOAD, "trading": Trade.TRADE, "unloading": g.fleet.UNLOAD}.get(state, 0)
	if duration:
		if r.work >= duration or r.leg or r.pos != (r.mine if state == "trading" else r.dock):
			return false
	elif r.work or not r.leg or r.leg.back() != (r.mine if state == "outbound" else r.dock):
		return false
	if r.path.size() < 2 or (state == "loading" and (r.path.front() != r.dock or r.path.back() != r.mine)):
		return false
	return true


# Geometry is derived. Keep the exact waypoints of usable roads, and let
# the normal layout-change handlers replace obsolete ones before moving.
# Wait for gate access, observer samples and operator links to be restored.
static func routes(g) -> void:
	var haul_pending: bool = g.fleet.dirty
	for side in g.sides:
		var layout := Routes.obstacles(g, side.id)
		var planners := {}
		var moved := false
		for u in side.units:
			if u.inside or u.layer == "air":
				continue
			var sea: bool = u.layer == "sea"
			var key: float = -u.radius if sea else u.radius
			if not planners.has(key):
				planners[key] = Routes.new(layout, u.radius - CLEARANCE_EPSILON, "", sea)
			var soft: Routes = planners[key]
			if (u.route_revision != g.layout_revision and soft._open(u.pos)) or soft.valid_path(u.pos, u.path):
				continue
			var live: Routes = g.planner(side.id, u.radius, 0, sea)
			# The first leg out of a closing gate uses the exact radius.
			if live.valid_path(u.pos, u.path):
				continue
			u.route_revision = -1
			if not soft._open(u.pos):
				u.pos = _nearest(live, u.pos)
				for id in u.get("aboard", []):
					g.find(id).pos = u.pos
				if not u.moving and u.order.type == "hold":
					u.post = u.pos
					u.order.pos = u.pos
				for h in side.hackers:
					if h.unit == u.id and h.op:
						side.unhack(h.id)
				moved = true
		var roads := Routes.new(layout, Haul.RADIUS - CLEARANCE_EPSILON)
		for t in side.trucks:
			var r: Dictionary = t.rig
			if r.pos == Rules.IDLE or (t.kind == "freight" and r.pos == r.home and r.state == "blocked"):
				continue
			# A new footprint already queued live eviction before this save.
			# Let that same planner choose the berth on the next tick.
			var pending: bool = haul_pending if t.kind == "truck" else r.layout != g.layout_revision
			if pending and not Terrain.blocked(r.pos, t.radius):
				continue
			var covered_dock: bool = r.dock != Rules.IDLE and not roads._open(r.dock)
			var covered := not roads._open(r.pos)
			if covered:
				r.pos = _nearest(g.planner(side.id, t.radius), r.pos)
				moved = true
			if t.kind == "truck":
				if covered or covered_dock or not roads.valid_path(r.pos, r.leg) \
						or (r.path and not roads.valid_path(r.dock, r.path)):
					g.fleet.dirty = true
			elif covered or covered_dock or (r.layout == g.layout_revision \
					and not roads.valid_path(r.pos, r.path if r.state == "loading" else r.leg)):
				r.layout = -1
				if covered_dock:
					var bays := Trade._berths(g, g.find(t.home), t, g.planner(side.id, t.radius))
					if bays:
						bays.sort_custom(func(a, b): return Terrain.distance(a, r.dock) < Terrain.distance(b, r.dock))
						r.dock = bays.front()
				if (covered or covered_dock) and r.state != "blocked":
					Trade._block(r, g.find(t.home), side, "Planning a road")
			g.fleet._sync(t)
		if moved:
			side.intel.advance()
			g.index_field(side)


static func _nearest(routes: Routes, origin: Vector2) -> Vector2:
	# Search in ground units as for gate eviction. A lake can cover many
	# more rings than a building, so widen the steps after the first 200.
	var distance := 4
	while distance < (Terrain.WORLD * Terrain.GROUND).length():
		for i in 32:
			var p := origin + Vector2.from_angle(i * TAU / 32) * distance / Terrain.GROUND
			if routes._open(p):
				return p
		distance += 4 if distance < 200 else 16
	return origin
