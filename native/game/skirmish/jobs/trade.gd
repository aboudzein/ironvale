extends RefCounted
const Research = preload("research.gd")
const Income = preload("income.gd")
const Terrain = preload("res://game/terrain.gd")
const Routes = preload("../routes.gd")
const Power = preload("power.gd")
const Haul = preload("res://game/haul_routes.gd")
const TRADE := 180
const EDGE := Vector2(24.1, 24.1) + Vector2.ONE * Haul.RADIUS / Terrain.GROUND
const MODES := ["hold", "sell", "buy", "auto"]


static func change(b: Dictionary, mode: String) -> String:
	if not b or not b.jobs.has("trade") or not b.ready:
		return "Choose a finished Freight Terminal"
	if mode not in MODES:
		return "Choose Hold, Sell, Buy or Auto"
	if not b.working and mode != "hold":
		return b.why
	b.trade = mode
	return ""


# The first truck and the second bay come with the building. The terminal
# keeps the ids, while the trucks share the same field index as ore trucks.
static func provision(g, b: Dictionary) -> void:
	var s = g.side(b.owner)
	while b.freight.size() < b.stats.trucks:
		var rig: Dictionary = g.fleet._new_truck(b.pos)
		rig.merge({"bill": {}, "resume": "", "layout": -1, "scanned": -1})
		rig.pos = b.pos
		var t := {"kind": "freight", "home": b.id, "level": b.level, "rig": rig, "hp": 150,
			"max_hp": 150, "radius": 30.0, "armor": "light", "slow": 0.0}
		if b.freight.size() + b.replacements >= b.stats.trucks:
			if not b.working or _way(s, b) == "hold":
				_wait(b, s, "Truck replacement on hold")
				return
			if s.credits < g.fleet.REPLACEMENT + s.orders.reserve:
				_wait(b, s, "Need 250 credits above the reserve for a truck")
				return
			# Price the actual journey before purchasing the truck or its cargo.
			t.id = 0
			t.owner = s.id
			_plan(g, s, b, t)
			if not rig.path:
				return
			if g.fleet._danger(g, s.id, [b.pos] + rig.path):
				_wait(b, s, "Truck replacement held: route under fire")
				return
			s.credits -= g.fleet.REPLACEMENT
			b.replacements -= 1
			b.lost = b.replacements > 0
			_load(g, s, b, t, _way(s, b))
		g.fleet._sync(t)
		Research.vehicle(s, t, 150)
		g.register(s, t, g.trucks, s.trucks)
		b.freight.append(t.id)


# Debit at loading, pay only at the delivery point. The manifest keeps
# the agreed price even if the Terminal upgrades while a truck is away.
static func load_goods(g, t: Dictionary, way: String) -> Dictionary:
	var b: Dictionary = g.find(t.home)
	var s = g.side(t.owner)
	if way == "sell" and s.alloy >= b.stats.lot:
		s.alloy -= b.stats.lot
	elif way == "buy" and s.credits >= b.stats.buy:
		s.credits -= b.stats.buy
		s.flows.bought += b.stats.buy
	else:
		return {}
	return {"id": b.id, "way": way, "amount": b.stats[way], "alloy": b.stats.lot}


static func deliver(g, t: Dictionary, manifest: Dictionary) -> void:
	var s = g.side(t.owner)
	var data := manifest.duplicate()
	data.pos = t.rig.pos
	if data.way == "sell":
		s.flows.sold += data.amount
		Income.deposit(s, data.amount, 0)
	else:
		Income.deposit(s, 0, data.alloy)
	g.event(s, "trade", data)


# Sample each fog cell along the outermost legal lane, including the
# perpendicular projection of the Terminal on all four boundaries.
static func _markets(s, home: Vector2) -> Array:
	var cache: Dictionary = s.game.fleet.markets
	if cache.has(home):
		return cache[home]
	var far := Terrain.WORLD - EDGE
	var points: Array = Terrain.FRONTS.duplicate()
	for axis in 2:
		for bound in [EDGE[axis], far[axis]]:
			var p := home.clamp(EDGE, far)
			p[axis] = bound
			points.append(p)
			for i in range(10, int(Terrain.WORLD[1 - axis]), 20):
				p[1 - axis] = clampf(i, EDGE[1 - axis], far[1 - axis])
				points.append(p)
	var ranked := []
	for i in points.size():
		ranked.append([Terrain.distance(home, points[i]), i])
	ranked.sort()
	var ordered := []
	for pair in ranked:
		ordered.append(points[pair[1]])
	cache[home] = ordered
	return ordered


static func _edges(s, home: Vector2) -> Array:
	return _markets(s, home).filter(s.intel.known)


static func at_edge(p: Vector2) -> bool:
	var d := p.min(Terrain.WORLD - p)
	return p in Terrain.FRONTS or is_equal_approx(d.x, EDGE.x) or is_equal_approx(d.y, EDGE.y)


static func _berths(g, b: Dictionary, t: Dictionary, planner: Routes) -> Array:
	var berths := []
	var docks := []
	for other in g.trucks:
		if other.id != t.id and other.dock != Haul.NEW_TRUCK:
			docks.append(other.dock)
	for i in 16:
		var p: Vector2 = b.pos + Vector2.from_angle(TAU * i / 16) * (b.radius + Haul.DOCK_OFFSET) / Terrain.GROUND
		if planner._open(p) and not docks.any(func(q): return Terrain.distance(p, q) < 2 * Haul.RADIUS):
			berths.append(p)
	return berths


# A scout can see an exit from inland even when its larger footprint
# cannot stand on the truck lane itself. Never dispatch by reading UI text.
static func lead(s, b: Dictionary, scout := {}) -> Vector2:
	if not b.jobs.has("trade") or not b.working or _way(s, b) == "hold":
		return Vector2.INF
	var g = s.game
	var waiting := {}
	for id in b.freight:
		var t: Dictionary = g.find(id)
		if t.state == "blocked" and t.rig.resume in ["idle", "loading", "outbound"]:
			waiting = t
			break
	if not waiting and not b.replacements:
		return Vector2.INF
	var planner: Routes = g.planner(s.id, Haul.RADIUS)
	var docks := _berths(g, b, waiting if waiting else {"id": 0}, planner)
	if waiting and waiting.rig.resume == "outbound":
		docks = [waiting.pos]
	if not docks or planner.road(docks, _edges(s, b.pos)):
		return Vector2.INF
	var road := planner.road(docks, _markets(s, b.pos))
	if not road:
		return Vector2.INF
	var exit: Vector2 = road[1]
	var vehicle: Routes = g.planner(s.id, scout.get("radius", 40.0))
	for distance in [0, 100, 240, 400]:
		for i in (16 if distance else 1):
			var p: Vector2 = exit + Vector2.from_angle(TAU * i / 16) * distance / Terrain.GROUND
			if vehicle._open(p) and (not scout or vehicle.road([scout.pos], [p])):
				return p
	return Vector2.INF


static func _way(s, b: Dictionary) -> String:
	if b.trade != "auto":
		return b.trade
	var stock: int = s.alloy
	for other in s.trucks:
		if other.kind == "freight" and other.rig.bill.get("way") == "buy":
			stock += other.rig.bill.alloy
	if stock > s.orders.stock[1]:
		return "sell"
	return "buy" if stock < s.orders.stock[0] else "hold"


static func _wait(b: Dictionary, s, text: String) -> void:
	b.wait = text
	b.why = Power.reason(b, s)


static func _block(r: Dictionary, b: Dictionary, s, message: String) -> void:
	r.resume = r.state
	r.state = "blocked"
	r.path = []
	r.leg = []
	_wait(b, s, message)


static func _go(r: Dictionary, state: String, path: Array) -> void:
	r.state = state
	r.leg = path
	r.length = Routes.length_from(r.pos, path)
	r.work = 0
	r.progress = 0.0
	r.path = [r.pos] + path
	if state == "returning":
		r.path.reverse()


# Keep cargo, payment, and work when construction changes a road. A
# truck already on the road must find a path from its actual position.
static func _plan(g, s, b: Dictionary, t: Dictionary) -> void:
	var r: Dictionary = t.rig
	var planner: Routes = g.planner(s.id, t.radius)
	var berths := _berths(g, b, t, planner)
	var new_bay: bool = r.pos == b.pos
	r.layout = g.layout_revision
	r.scanned = -1
	if r.state == "blocked":
		r.state = r.resume
		r.resume = ""
	if not planner._open(r.pos) and not new_bay:
		var layout := Routes.obstacles(g, s.id)
		var free: Vector2 = g.fleet._clear_site(r.pos, Haul.new(layout), layout)
		if free != Haul.NEW_TRUCK:
			r.pos = free
	if new_bay or r.state in ["idle", "loading", "unloading"]:
		if not berths:
			_block(r, b, s, "Terminal exit blocked")
			return
		if r.dock not in berths:
			r.dock = berths.front()
		r.pos = r.dock
	if r.state == "trading" and r.pos != r.mine:
		# A new footprint can cover the market stop while goods are being
		# exchanged. Finish the transaction at the nearest free edge.
		var alternate := Vector2.INF
		for p in _edges(s, r.mine):
			if Terrain.distance(p, r.mine) <= 200 and planner._open(p) and planner._visible(r.pos, p):
				alternate = p
				break
		if not alternate.is_finite():
			_block(r, b, s, "Trade stop blocked")
			return
		r.mine = alternate
		r.pos = alternate
	if r.state in ["trading", "unloading"]:
		_wait(b, s, "")
		return
	var returning: bool = r.state == "returning"
	var way := _way(s, b)
	if r.state == "idle" and (not b.working or way == "hold"):
		_wait(b, s, "")
		return
	if g.fleet.freight_tick == g.tick:
		r.layout = -1
		_block(r, b, s, "Planning a road")
		return
	var points: Array
	if returning:
		berths.sort_custom(func(a, c): return Terrain.distance(a, r.pos) < Terrain.distance(c, r.pos))
		points = berths
	else:
		points = _edges(s, b.pos)
		# Exploration is permanent. The count changes exactly when a
		# previously unknown exit becomes available, including after load.
		r.scanned = points.size()
	var road := planner.road([r.pos] if returning or r.state == "outbound" else berths, points)
	if road:
		g.fleet.freight_tick = g.tick
		var leg := planner.route(road[0], road[1])
		if leg:
			_wait(b, s, "")
			if returning:
				r.dock = road[1]
				_go(r, "returning", leg)
				return
			r.mine = road[1]
			if r.state == "outbound":
				_go(r, "outbound", leg)
			else:
				r.dock = road[0]
				r.pos = r.dock
				r.path = [r.dock] + leg
				if r.state == "idle" and t.id:
					_load(g, s, b, t, way)
			return
	if returning:
		_block(r, b, s, "Road back to Terminal blocked")
	else:
		_block(r, b, s, "Scout a way to the edge of the map" if not points else "Road to the edge blocked")


static func _load(g, s, b: Dictionary, t: Dictionary, way: String) -> void:
	var r: Dictionary = t.rig
	r.bill = load_goods(g, t, way)
	if not r.bill:
		r.path = []
		_wait(b, s, "Need more alloy" if way == "sell" else "Need more credits")
		return
	r.state = "loading"
	_wait(b, s, "")


static func step(g, t: Dictionary) -> void:
	var b: Dictionary = g.find(t.home)
	var s = g.side(t.owner)
	var r: Dictionary = t.rig
	t.level = b.level
	if r.layout != g.layout_revision or (r.state == "blocked" and g.tick % 60 == 0 and r.scanned >= 0 \
			and r.scanned != _edges(s, b.pos).size()):
		_plan(g, s, b, t)
	elif r.state == "idle" and b.working and b.trade != "hold" and g.tick % 60 == 0 and _way(s, b) != "hold":
		_plan(g, s, b, t)
	if b.working:
		_advance(g, t, r)
	s.field.moved(t.pos, r.pos)
	g.fleet._sync(t)
	t.slow = maxf(0.0, t.slow - g.TICK)


static func _advance(g, t: Dictionary, r: Dictionary) -> void:
	match r.state:
		"loading":
			r.work += 1
			r.progress = float(r.work) / g.fleet.LOAD
			if r.bill.way == "sell":
				r.cargo = r.progress
			if r.work == g.fleet.LOAD:
				_go(r, "outbound", r.path.slice(1))
		"outbound", "returning":
			var outward: bool = r.state == "outbound"
			g.fleet._drive(r, g.TICK * (0.6 if t.slow > 0 else 1.0))
			if not r.leg:
				r.work = 0
				r.progress = 0.0
				r.state = "trading" if outward else "unloading"
				if outward and r.bill.way == "sell":
					r.cargo = 0.0
					deliver(g, t, r.bill)
		"trading":
			r.work += 1
			r.progress = float(r.work) / TRADE
			if r.bill.way == "buy":
				r.cargo = r.progress
			if r.work == TRADE:
				r.state = "returning"
				_plan(g, g.side(t.owner), g.find(t.home), t)
		"unloading":
			r.work += 1
			r.progress = float(r.work) / g.fleet.UNLOAD
			if r.bill.way == "buy":
				r.cargo = 1.0 - r.progress
			if r.work == g.fleet.UNLOAD:
				if r.bill.way == "buy":
					deliver(g, t, r.bill)
				r.deliveries += 1
				r.state = "idle"
				r.work = 0
				r.progress = 0.0
				r.bill = {}
				r.path = []
