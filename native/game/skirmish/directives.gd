extends RefCounted
const Rules = preload("res://game/rules.gd")
## The ledger runs the same search as the one-second command pass. Only
## assignments made here are released when a condition stops applying.
const Terrain = preload("res://game/terrain.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Operations = preload("res://game/catalogs/operations.gd")
const Projects = preload("res://game/catalogs/projects.gd")
const Hack = preload("jobs/hack.gd")
const SUPPORT := ["blackout", "open", "takeover", "lock"]


static func _hire(o, execute: bool) -> String:
	var s = o.side
	var count := 0
	for h in s.hackers:
		if h.seat:
			count += 1
	var why := "Build a Signals Bureau"
	for b in s.buildings:
		if not b.jobs.has("hack"):
			continue
		if not b.working:
			why = b.why
			continue
		var seats: int = b.stats.seats - s.hackers.filter(func(h): return h.seat == b.id).size()
		why = "No free seats"
		while count < o.hackers and seats:
			if s.credits < Operations.PRICE + o.reserve:
				return "Saving for a hacker"
			if s.crew_used >= s.crew_total:
				return "Waiting for crew"
			if not execute:
				return "Hire a hacker"
			var issue: String = s.recruit(b.id)
			if issue:
				return issue
			seats -= 1
			count += 1
			o._record("Hire a hacker")
	return "%d of %d seats filled" % [count, o.hackers] if count >= o.hackers else why


static func _project(o, execute: bool) -> String:
	var s = o.side
	for id in o.projects:
		if id in s.researched:
			continue
		var spec := Projects.spec(id)
		if s.buildings.any(func(b): return b.project == id):
			return "Researching " + spec.name
		var why := "Build a Research Lab"
		for b in s.buildings:
			if not b.jobs.has("research"):
				continue
			why = s.researchable(b.id, id)
			if why:
				continue
			if s.credits < spec.price + o.reserve:
				return "Saving for " + spec.name
			if execute and not s.research(b.id, id):
				o._record("Research " + spec.name)
			return "Next is " + spec.name
		return why
	return ""


static func _attack(s) -> Vector2:
	for u in s.units:
		if u.order.type == "attack" and Terrain.distance(u.pos, u.order.pos) <= 1500:
			return u.order.pos
	return Vector2.INF


static func _targets(s, op: String, center: Vector2) -> Array:
	if op == "defend":
		return [0]
	var sites := []
	for b in s.scouted.values():
		if op == "investigate" and b.kind != "hq" and Buildings.spec(b.kind).tab != "military":
			continue
		if op in ["open", "takeover", "lock"] and Terrain.distance(b.pos, center) > 1500:
			continue
		if Hack.accepts(b, op):
			sites.append(b)
	sites.sort_custom(func(a, b):
		if op == "investigate" and (a.kind == "hq") != (b.kind == "hq"):
			return a.kind == "hq"
		var delta := Terrain.distance(a.pos, center) - Terrain.distance(b.pos, center)
		return a.id < b.id if delta == 0 else delta < 0)
	return sites.map(func(b): return b.id)


static func _assign(o, op: String, center: Vector2, execute: bool) -> String:
	var s = o.side
	var title: String = Operations.spec(op).name
	for h in s.hackers:
		if h.op == op:
			return title + (" · Breaking in" if h.state == "breaking" else " · Connected")
	var free := []
	var why := "Waiting for a hacker"
	for h in s.hackers:
		if h.op:
			continue
		if h.trace > 0 and op != "defend":
			why = "Waiting for the trace to drain"
			continue
		why = s.hackable(h.id, op)
		if not why:
			free.append(h.id)
	if not free:
		return why
	var sites := _targets(s, op, center)
	if not sites:
		return "Scout a target for " + title
	for id in sites:
		for hacker in free:
			why = s.hackable(hacker, op, id)
			if why:
				continue
			if execute and not s.hack(hacker, op, id):
				o.assigned[hacker] = op
				o._record(title)
			return "Ready to " + title.to_lower()
	return why


static func _stock(o) -> String:
	for b in o.side.buildings:
		if b.trade != "auto":
			continue
		if b.why:
			return b.why
		for id in b.freight:
			var t: Dictionary = o.side.game.find(id)
			if t.rig.bill:
				return "%s · %s" % [t.rig.bill.way.capitalize(), t.state]
		return "Keep %d to %d alloy" % o.stock
	return ""


static func _watch(o, execute: bool) -> String:
	var s = o.side
	if o.watch_after > s.game.tick:
		return "Next watch in %d s" % ceili((o.watch_after - s.game.tick) / 60.0)
	var available := {}
	for u in s.aircraft:
		if u.kind != "drone":
			continue
		if u.order.get("watch", false):
			return "Watching" if u.flight == "flying" else "Returning to watch"
		if not available and u.order.type in ["hold", "home"] and u.flight == "parked" and s.Pads.operating(s.game.find(u.home)):
			available = u
	if not available:
		return "Waiting for a free drone" if o.targets.drone else "Set a drone target"
	if execute and not s.guard([available.id], o.watch_at):
		available.order.watch = true
		o._record("Send a drone to watch")
	return "Drone ready to watch"


static func _marks(o, execute: bool) -> String:
	var s = o.side
	if s.game.phase != "combat":
		return "Declare war first"
	var ready := []
	for u in s.aircraft:
		if u.kind == "jet" and u.order.type == "hold" and u.hp == u.max_hp \
				and s.armed_in(u) == 0 and s.Pads.operating(s.game.find(u.home)):
			ready.append(u.id)
	if ready.size() < o.cover + 2:
		return "Waiting for two spare jets"
	var id: int = o.marks.front()
	if execute and not s.attack(ready.slice(0, 2), id):
		for jet in ready.slice(0, 2):
			s.game.find(jet).order.mark = true
		o._record("Send two jets to a mark")
	return "%d marked, two jets ready" % o.marks.size()


static func run(o, execute: bool) -> Dictionary:
	var s = o.side
	var notes := {"hackers": "", "watch": "", "guard": "", "strike": "", "siphon": "", "stock": "", "projects": ""}
	notes.air_watch = _watch(o, execute) if o.watch_at != Rules.IDLE else ""
	notes.marks = _marks(o, execute) if o.marks else ""
	notes.cover = "Keep %d jets ready" % o.cover if o.cover else ""
	var attack := _attack(s) if o.strike else Vector2.INF
	var shortfall: bool = o.siphon > s.credits
	var active := {"investigate": o.watch, "defend": o.guard, "siphon": shortfall}
	for op in SUPPORT:
		active[op] = attack.is_finite()
	if execute:
		for id in o.assigned.keys():
			var h: Dictionary = s.hacker(id)
			if not o.enabled or not active[o.assigned[id]] or (h.target and h.trace >= 0.85):
				s.unhack(id)
	if o.hackers:
		notes.hackers = _hire(o, execute)
	if o.projects:
		notes.projects = _project(o, execute)
	notes.stock = _stock(o)
	if o.guard:
		notes.guard = _assign(o, "defend", Vector2.ZERO, execute)
	if o.watch or o.siphon:
		var home: Vector2 = s.game.find(s.hq).get("pos", Vector2.ZERO)
		if o.watch:
			notes.watch = _assign(o, "investigate", home, execute)
		if o.siphon:
			notes.siphon = _assign(o, "siphon", home, execute) if shortfall else "Bank above threshold"
	if o.strike:
		notes.strike = "Waiting for an attack"
		if attack.is_finite():
			for op in SUPPORT:
				var note := _assign(o, op, attack, execute)
				if op == SUPPORT.front() or (" · " in note and " · " not in notes.strike):
					notes.strike = note
	for key in notes:
		if key != "stock" and notes[key] and not o.enabled:
			notes[key] = "Standing orders paused"
		notes[key] = notes[key].left(36)
	return notes
