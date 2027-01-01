extends RefCounted
## Hackers share the match counter but have no footprint. Only the Bureau
## or the operator appears in the field index and can be attacked.
const RETRY := 60
const Gate = preload("gate.gd")
const Veil = preload("veil.gd")
const Operations = preload("res://game/catalogs/operations.gd")
const Terrain = preload("res://game/terrain.gd")
const Fog = preload("../fog.gd")
const Income = preload("income.gd")
const Crew = preload("crew.gd")


static func create(g, s, seat: int, unit: int) -> void:
	var h := {"id": g._next_id, "owner": s.id, "seat": seat, "unit": unit,
		"op": "", "target": 0, "state": "idle", "work": 0.0, "trace": 0.0, "rest": 0, "held": 0}
	g._next_id += 1
	s.hackers.append(h)
	g.hackers.append(h)


static func recruit(g, s, b: Dictionary) -> String:
	if not b or not b.jobs.has("hack"):
		return "Choose a Signals Bureau"
	if not b.working:
		return b.why
	if s.hackers.filter(func(h): return h.seat == b.id).size() >= b.stats.seats:
		return "No free seats"
	if s.crew_used >= s.crew_total:
		return "Build or upgrade Housing for more crew"
	if s.credits < Operations.PRICE:
		return "Insufficient credits"
	s.credits -= Operations.PRICE
	create(g, s, b.id, 0)
	Crew.count(s)
	return ""


static func dismiss(g, s, h: Dictionary) -> String:
	if not h or g.finished():
		return "Choose one of your hackers"
	if h.unit:
		return "A Field Operator keeps its hacker"
	_leave(g, h, "")
	g.hackers.erase(h)
	s.hackers.erase(h)
	Crew.count(s)
	sync(g)
	return ""


static func accepts(b: Dictionary, op: String) -> bool:
	if op in ["blackout", "lock"] and b.kind == "hq":
		return false
	if op == "takeover" and b.stats.power <= 0:
		return false
	var jobs: Array = Operations.spec(op).on
	return not jobs or jobs.any(func(job): return b.jobs.has(job))


static func source(g, h: Dictionary) -> Dictionary:
	return g.find(h.seat if h.seat else h.unit)


static func problem(g, s, h: Dictionary, op: String, id: int) -> String:
	if g.finished():
		return "Match complete"
	if not h:
		return "Choose one of your hackers"
	var spec := Operations.spec(op)
	if not spec:
		return "Unknown operation"
	if h.rest:
		if h.state == "idle":
			return "Wait a second before another break-in"
		return "Cut off for %d more seconds" % ceili(h.rest / 60.0)
	if not spec.peace and g.phase != "combat":
		return "Only after war is declared"
	var origin := source(g, h)
	if h.seat and not origin.working:
		return "The Bureau has no power"
	if h.unit and (origin.moving or origin.inside):
		return "Stand still to connect"
	if h.op:
		return "Already connected there" if h.op == op and h.target == id else "Leave the current operation first"
	if op == "defend":
		if id:
			return "Defend your own base"
		return "Already defending the base" if s.defending else ""
	if not id:
		return ""
	var b: Dictionary = s.scouted.get(id, {})
	if not b or b.owner == s.id:
		return "Scout this building first"
	if not accepts(b, op):
		return spec.text
	if Terrain.distance(origin.pos, b.pos) > (origin.stats.reach if h.seat else origin.hack_reach):
		return "Out of reach"
	if s.hackers.any(func(other): return other.op == op and other.target == id):
		return "Already connected there"
	# A stale sighting must give exactly the same answer as a live site.
	if s.sees(b.pos) and not g.find(id).get("powered", false):
		return "Choose a working building"
	return ""


static func start(g, s, h: Dictionary, op: String, id: int) -> String:
	var issue := problem(g, s, h, op, id)
	if issue:
		return issue
	if not id and op != "defend":
		return "Choose a target building"
	h.op = op
	if op == "defend":
		s.defending = true
	h.target = id
	h.state = "breaking" if id else "connected"
	h.work = 0.0 if id else 1.0
	_event(g, h, h.state, "")
	sync(g)
	return ""


static func stop(g, h: Dictionary) -> String:
	if not h or g.finished() or not h.op:
		return "Choose an active hacker"
	var cancelled: bool = h.state == "breaking"
	_leave(g, h, "")
	if cancelled:
		h.rest = RETRY
	sync(g)
	return ""


static func _event(g, h: Dictionary, state: String, why: String) -> void:
	var s = g.side(h.owner)
	var b: Dictionary = s.scouted.get(h.target, source(g, h))
	g.event(s, "hack", {"id": h.id, "op": h.op, "target": h.target, "pos": b.pos, "state": state, "why": why})


static func _leave(g, h: Dictionary, why: String, cut := false) -> void:
	if not h.op:
		return
	_event(g, h, "cut" if cut else "left", why)
	if h.op == "defend":
		g.side(h.owner).defending = false
	g.side(h.owner).orders.assigned.erase(h.id)
	h.op = ""
	h.target = 0
	h.work = 0.0
	h.held = 0
	h.state = "cut" if cut else "idle"
	h.rest = Operations.REST * 60 if cut else 0


# Called before unregistering or transferring a record, while the origin
# and the old owner's last sighting are still available for the event.
static func removed(g, record: Dictionary, why: String) -> void:
	for h in g.hackers.duplicate():
		if record.id == h.seat or record.id == h.unit:
			_leave(g, h, why)
			g.hackers.erase(h)
			g.side(h.owner).hackers.erase(h)
		elif h.target == record.id:
			_leave(g, h, why)
	g.enemy(record.owner).traced.erase(record.id)
	sync(g)


# The scout has personally confirmed that a remembered target is gone.
# Use the last known position before the sighting leaves the map.
static func forgotten(s, id: int) -> void:
	for h in s.hackers:
		if h.target == id:
			_leave(s.game, h, "Nothing answers there")


static func _seconds(g, h: Dictionary) -> float:
	var protected: bool = g.enemy(h.owner).defending
	var spec := Operations.spec(h.op)
	if h.state == "breaking":
		var seen: Dictionary = g.side(h.owner).scouted.get(h.target, {})
		var covered := not seen.is_empty() and Veil.covers(g.enemy(h.owner), seen.pos)
		return spec.break_in * (2.0 if protected else 1.0) * (2.0 if covered else 1.0)
	return spec.trace / ((2.0 if protected else 1.0) * g.side(h.owner).boost("ghost"))


static func due(g, h: Dictionary) -> int:
	if not h or not h.target:
		return -1
	var fraction: float = h.work if h.state == "breaking" else h.trace
	return ceili((1.0 - fraction) * _seconds(g, h) - 1e-8)


static func _cut(g, h: Dictionary) -> void:
	var origin := source(g, h)
	var victim = g.enemy(h.owner)
	if h.seat:
		Fog.remember(victim, origin, true)
	else:
		victim.traced[origin.id] = g.tick + 600
	for s in g.sides:
		g.event(s, "alert", {"kind": "traced", "id": origin.id, "pos": origin.pos})
	h.trace = 1.0
	_leave(g, h, "Connection traced", true)


static func _siphon(g, h: Dictionary, b: Dictionary) -> void:
	var s = g.side(h.owner)
	var victim = g.side(b.owner)
	var amount := mini(victim.credits, Operations.TABLE.siphon.amount)
	if amount:
		victim.credits -= amount
		victim.flows.stolen += amount
		s.flows.siphoned += amount
		Income.pay(g, s, "siphon", amount, 0, {"target": b.id, "pos": b.pos})


static func step(g) -> void:
	for s in g.sides:
		for id in s.traced.keys():
			if s.traced[id] <= g.tick:
				s.traced.erase(id)
	for h in g.hackers:
		if not h.target:
			h.trace = maxf(0.0, h.trace - g.TICK / Operations.DRAIN)
			if h.rest:
				h.rest -= 1
				if not h.rest:
					h.state = "idle"
			elif h.op:
				h.held += 1
			continue
		var b: Dictionary = g.find(h.target)
		var seconds: float = g.periods[h.id]
		if h.state == "breaking":
			h.work += g.TICK / seconds
			if h.work < 1.0 - 1e-10:
				_progress(g, h, h.work, seconds)
				continue
			if not b or b.owner == h.owner or not b.powered:
				_leave(g, h, "Nothing answers there")
				continue
			h.work = 1.0
			h.state = "connected"
			_event(g, h, "connected", "")
			sync(g)
			continue
		h.held += 1
		h.trace += g.TICK / seconds
		if h.op == "investigate" and h.held % (Operations.TABLE.investigate.period * 60) == 0:
			_reveal(g, h, b)
		if h.op == "siphon" and h.held % (Operations.TABLE.siphon.period * 60) == 0:
			_siphon(g, h, b)
		if h.trace >= 1.0 - 1e-10:
			_cut(g, h)
			sync(g)
		else:
			_progress(g, h, h.trace, seconds)


# Stable connections update their existing rows in place. Rebuild the
# lists only on a change of state, power, position or ownership.
static func _progress(g, h: Dictionary, fraction: float, seconds: float) -> void:
	var row: Dictionary = g.breach_rows.get(h.id, {})
	if row:
		row.work = h.work
		row.trace = h.trace
		row.left = ceili((1.0 - fraction) * seconds - 1e-8)


# Rebuild only the sites that have intruders. A blackout can cut power
# to another Bureau, whose own blackout must then end in this same tick.
static func sync(g) -> void:
	if g.syncing or (not g.hackers and not g.intrusions):
		return
	g.syncing = true
	while _publish(g):
		pass
	g.syncing = false


static func _publish(g) -> bool:
	var old: Dictionary = g.intrusions
	g.intrusions = {}
	g.breach_rows.clear()
	g.periods.clear()
	var before := {}
	var republish := false
	for id in old:
		var b: Dictionary = old[id]
		before[id] = [b.spell.has("blackout"), b.spell.has("lock"), b.spell.has("open")]
		b.spell.clear()
		b.breaches.clear()
	for h in g.hackers:
		if not h.op:
			continue
		var origin := source(g, h)
		if h.seat and not origin.working:
			republish = republish or h.op == "defend"
			_leave(g, h, "The Bureau has no power")
			continue
		if h.unit and (origin.moving or origin.inside):
			republish = republish or h.op == "defend"
			_leave(g, h, "The operator moved")
			continue
		if not h.target:
			continue
		# The duration changes only on a connection, defense, research
		# or power change, all of which republish the affected rows.
		g.periods[h.id] = _seconds(g, h)
		var b: Dictionary = g.find(h.target)
		if not b or b.owner == h.owner or not b.powered:
			if h.state == "connected" or old.has(h.target):
				_leave(g, h, "It went dark")
			continue
		# A dark target can come online midway through a break-in.
		if not old.has(b.id) and not g.intrusions.has(b.id):
			g.event(g.side(b.owner), "alert", {"kind": "breach", "id": b.id, "pos": b.pos})
		g.intrusions[b.id] = b
		var op: String = h.op if h.state == "connected" else ""
		if op:
			b.spell[op] = h.id
		var row := {"hacker": h.id, "op": op, "work": h.work, "state": h.state,
			"trace": h.trace, "left": due(g, h)}
		b.breaches.append(row)
		g.breach_rows[h.id] = row
	var changed := {}
	old.merge(g.intrusions)
	for id in old:
		var b: Dictionary = old[id]
		var was: Array = before.get(id, [false, false, false])
		if was[2] != b.spell.has("open"):
			# An expelled operator may have been holding another gate open.
			if Gate.access(g, b):
				republish = true
		if was[0] != b.spell.has("blackout") or was[1] != b.spell.has("lock"):
			changed[b.owner] = true
	for owner in changed:
		g.refresh(g.side(owner))
	return republish or not changed.is_empty()


static func reading(g, h: Dictionary) -> Dictionary:
	if not h or h.op != "investigate" or h.state != "connected":
		return {}
	var b: Dictionary = g.find(h.target)
	var s = g.side(b.owner)
	var attack := {}
	if s.commander and s.commander.has_method("next_attack"):
		var plan: Dictionary = s.commander.next_attack()
		if plan.has_all(["size", "target", "pos", "in"]):
			attack = plan.duplicate(true)
			attack.get_or_add("by", "ground")
	return {"kind": b.kind, "level": b.level, "hp": b.hp, "max_hp": b.max_hp,
		"working": b.working, "why": b.why, "queue": b.queue.duplicate(), "progress": b.progress.duplicate(),
		"credits": s.credits, "alloy": s.alloy, "supply": s.supply, "demand": s.demand, "attack": attack}


static func _reveal(g, h: Dictionary, b: Dictionary) -> void:
	var s = g.side(h.owner)
	var nearest := {}
	var best := INF
	for site in g.side(b.owner).buildings:
		if s.scouted.has(site.id):
			continue
		var distance := Terrain.distance(b.pos, site.pos)
		if distance < best:
			best = distance
			nearest = site
	if nearest:
		Fog.remember(s, nearest, true)
