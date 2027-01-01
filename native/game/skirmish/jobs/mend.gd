extends RefCounted
## Service in fifths of a second. Charge the difference between cumulative
## bills, so pausing or changing repairers cannot round every pulse to zero.
const Terrain = preload("res://game/terrain.gd")
const Movement = preload("../movement.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const PULSE := 12
const BAY_REACH := 190.0


static func repair(g, side, id: int, automatic := false) -> String:
	var t: Dictionary = g.find(id)
	if g.finished() or t.get("owner") != side.id or t.has("home"):
		return "Select one of your buildings or units"
	if t.hp >= t.max_hp:
		return "Already at full health"
	if t.has("ready"):
		if not t.ready:
			return "Finish construction first"
		t.repair_requested = true
		t.auto_repair = automatic
		return ""
	return dispatch(g, side, t)


static func mend(g, side, ids: Array, id: int) -> String:
	var t: Dictionary = g.find(id)
	if t.get("owner") != side.id or t.has("home") or t.get("layer") == "sea" or t.get("inside", 0) or not t.get("ready", true):
		return "Choose a friendly building or unit in the field"
	if t.hp >= t.max_hp:
		return "Already at full health"
	return Movement.approach(g, side, ids, t, "mend", "mend")


static func _cost(price: int, hp: int, maximum: int, amount: int) -> int:
	return floori((hp + amount) * price / (2.0 * maximum)) - floori(hp * price / (2.0 * maximum))


# Quote the same pulse that will actually be charged. A fully paid job
# must still finish at the reserve even if its last pulse rounds to zero.
static func _fee(t: Dictionary, amount: int, price: int, balance: int, reserve: int) -> int:
	var due := _cost(price, t.hp, t.max_hp, amount)
	if price and (balance - due < reserve or (balance == reserve and _cost(price, t.hp, t.max_hp, t.max_hp - t.hp))):
		return -1
	return due


static func _pad_pulse(tick: int, rate: int) -> int:
	return floori(tick * rate / 60.0) - floori((tick - PULSE) * rate / 60.0)


static func pad_wait(side, u: Dictionary, b: Dictionary) -> String:
	var tick: int = side.game.tick
	var next := tick + PULSE - tick % PULSE
	var amount := mini(_pad_pulse(next, b.stats.mend), u.max_hp - u.hp)
	var spec := Units.spec(u.kind)
	if _fee(u, amount, spec.price, side.credits, side.orders.reserve) < 0:
		return "Repairs wait for credits"
	if _fee(u, amount, spec.alloy, side.alloy, side.orders.alloy) < 0:
		return "Repairs wait for alloy"
	return "Too damaged to fly"


static func _heal(g, side, t: Dictionary, amount: int, automatic: bool, free := false) -> void:
	if t.hp >= t.max_hp or t.mending:
		return
	amount = mini(amount, t.max_hp - t.hp)
	if not free:
		var cost: int = Buildings.price(t.kind) if t.has("ready") else Units.spec(t.kind).price
		var metal: int = 0 if t.has("ready") or t.armor == "soldier" else Units.spec(t.kind).alloy
		var cash := _fee(t, amount, cost, side.credits, side.orders.reserve if automatic else 0)
		var alloy := _fee(t, amount, metal, side.alloy, side.orders.alloy if automatic else 0)
		if cash < 0 or alloy < 0:
			return
		side.credits -= cash
		side.alloy -= alloy
	t.hp += amount
	t.mending = t.hp < t.max_hp
	if not t.mending:
		if t.has("ready"):
			t.repair_requested = false
			t.auto_repair = false
		g.event(side, "mended", g.describe(t))


static func _station(b: Dictionary, infantry: bool) -> bool:
	if not b.working:
		return false
	return b.jobs.has("recover") and b.stats.has("reach") if infantry else b.jobs.has("mend")


static func dispatch(g, side, u: Dictionary) -> String:
	if u.layer == "sea":
		return g.Dock.dispatch(g, side, u)
	var infantry: bool = u.armor == "soldier"
	var choices := []
	for b in side.buildings:
		if _station(b, infantry):
			choices.append(b)
	choices.sort_custom(func(a, b): return Terrain.distance(u.pos, a.pos) < Terrain.distance(u.pos, b.pos))
	for b in choices:
		if Movement.approach(g, side, [u.id], b, "repair") == "":
			return ""
	return "Requires a reachable Barracks" if infantry else "Requires a reachable Repair Depot"


static func _engineer(g, side, u: Dictionary) -> void:
	var t: Dictionary = g.find(u.order.target)
	if not t or t.owner != side.id or t.hp == t.max_hp or t.get("inside", 0):
		Movement.stop(u)
	elif Terrain.distance(u.pos, t.pos) <= t.radius + u.radius + 13:
		_heal(g, side, t, 5, false)
	elif t.pos != u.order.pos or not u.moving:
		var path := Movement.contact_path(g, u, t)
		if path:
			u.order.pos = t.pos
			Movement.follow(u, path)
		else:
			Movement.stop(u)


static func _service(g, side, b: Dictionary) -> void:
	var infantry: bool = b.jobs.has("recover") and b.stats.has("reach")
	var reach: float = b.stats.reach if infantry else BAY_REACH
	var bays: int = b.stats.get("bays", 0)
	for t in side.field.candidates(b.pos, reach):
		if not t.has("order") or t.layer != "ground" or t.hp >= t.max_hp or t.mending or t.refitting or t.moving:
			continue
		if (t.armor == "soldier") != infantry or Terrain.distance(b.pos, t.pos) > reach:
			continue
		if not infantry and bays == 0:
			break
		_heal(g, side, t, 5 if infantry else 10, side.orders.enabled, infantry)
		bays -= 1
	if not infantry and b.stats.reach > 0:
		for t in side.buildings:
			if t.ready and t.hp < t.max_hp and Terrain.distance(t.pos, b.pos) <= b.stats.reach:
				_heal(g, side, t, 5, side.orders.enabled and (not t.repair_requested or t.auto_repair))


static func step(g, side) -> void:
	for b in side.buildings:
		b.mending = false
	for u in side.units:
		u.mending = false
	for u in side.aircraft:
		if u.flight != "parked" or u.arms < 1.0 or u.hp >= u.max_hp or u.get("armed_tick") == g.tick:
			continue
		var site: Dictionary = g.find(u.home)
		if g.Pads.operating(site):
			_heal(g, side, u, _pad_pulse(g.tick, site.stats.mend), side.orders.enabled)
			u.why = g.Pads.wait_reason(side, u, site)
	for u in side.units:
		if u.order.type == "mend":
			_engineer(g, side, u)
	for b in side.buildings:
		if b.working and (b.jobs.has("mend") or (b.jobs.has("recover") and b.stats.has("reach"))):
			_service(g, side, b)
	if side.ships:
		g.Dock.pulse(g, side)
	_crew(g, side)
	_retreat(g, side)


# One paid pulse per crew. A request can remain queued while the next
# one is affordable, especially when only standing orders use a reserve.
static func _crew(g, side) -> void:
	for automatic in [false, true]:
		for b in side.buildings:
			if not b.repair_requested or b.mending or b.auto_repair != automatic:
				continue
			if automatic and not (side.orders.enabled and side.orders.repair):
				b.repair_requested = false
				b.auto_repair = false
				continue
			var before: int = b.hp
			_heal(g, side, b, 1, automatic)
			if b.hp > before:
				return


static func _retreat(g, side) -> void:
	for u in side.units:
		if u.layer != "ground" or u.inside or u.refitting:
			continue
		if u.retreating:
			var site: Dictionary = g.find(u.order.target)
			var done: bool = u.hp >= u.max_hp
			if not done and site and site.owner == side.id and site.working \
					and (u.moving or Terrain.distance(site.pos, u.pos) <= BAY_REACH):
				continue
			if not done and dispatch(g, side, u) == "":
				continue
			var post: Vector2 = u.post
			Movement.stop(u)
			if Terrain.distance(post, u.pos) > 1:
				side.guard([u.id], post)
				# Finish the return leg before another automatic retreat.
				# The order survives a save and a manual order replaces it.
				if not done:
					u.post = post
					u.order.returning = true
		elif u.moving and u.order.get("returning", false):
			continue
		elif side.orders.enabled and side.orders.retreat and u.hp * 100 < u.max_hp * side.orders.retreat:
			# Space out expensive route searches when several squads take
			# damage at once or a station has been sealed off.
			if (floori(g.tick / float(PULSE)) + u.id) % 5 == 0:
				dispatch(g, side, u)
