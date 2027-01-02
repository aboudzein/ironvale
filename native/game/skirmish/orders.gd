extends RefCounted
## Once per second, spend through the same commands as a human. The report
## runs the same checks without issuing orders or changing any counters.
const Pads = preload("jobs/pads.gd")
const Rules = preload("res://game/rules.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const Terrain = preload("res://game/terrain.gd")
const Builders = preload("jobs/builders.gd")
const Wall = preload("jobs/wall.gd")
const Projects = preload("res://game/catalogs/projects.gd")
const Directives = preload("directives.gd")
const Research = preload("jobs/research.gd")
const FLAGS := ["enabled", "repair", "rebuild", "replace", "fill"]
const FIELDS := ["enabled", "reserve", "alloy", "priority", "targets", "levels", "plans",
	"rally", "rebuild", "repair", "retreat", "replace", "fill", "cuts", "last", "ticks",
	"hackers", "watch", "guard", "strike", "siphon", "stock", "projects", "assigned",
	"watch_at", "marks", "cover", "watch_after", "scan", "dome"]
var _owner: WeakRef
var side:
	get: return _owner.get_ref()
var enabled := false
var reserve := 300
var alloy := 0
var priority := "city"
var targets := {}
var levels := {}
var plans := []
var rally := Rules.IDLE
var rebuild := false
var repair := false
var retreat := 40
var replace := true
var fill := false
var cuts := Rules.CUTS.duplicate()
var last := ""
var ticks := 0
var hackers := 0
var watch := false
var guard := false
var strike := false
var siphon := 0
var stock := [10, 30]
var projects := []
var assigned := {}
var watch_at := Rules.IDLE
var watch_after := 0
var marks := []
var cover := 0
var rigs := 0
var scan := "off"
var dome := "off"


func _init(owner) -> void:
	_owner = weakref(owner)
	for id in Buildings.ids():
		if Terrain.coastal or not Buildings.spec(id).has("site"):
			levels[id] = 1
	for id in Units.ids():
		if Units.spec(id).price > 0 and (Terrain.coastal or Units.spec(id).layer != "sea"):
			targets[id] = 0


func _release_watch() -> void:
	for u in side.aircraft:
		if u.order.get("watch", false):
			side.hold([u.id])


func watch_over(pos: Vector2) -> String:
	if side.game.finished() or not Terrain.inside(pos):
		return "Choose a place on the map"
	_release_watch()
	watch_at = pos
	return ""


func change(command: String) -> String:
	var parts := command.split("/")
	var bad := "Unknown standing order"
	if parts.size() < 2 or parts[0] != "auto" or side.game.finished():
		return bad
	var action := parts[1]
	var key := parts[2] if parts.size() >= 3 else ""
	if action == "toggle":
		action = "enabled" if key == "" else key
		key = ""
	if action == "bunkers":
		action = "fill"
	if action == "scan" and parts.size() == 3 and key in ["off", "hq", "attack"]:
		scan = key
	elif action == "dome" and parts.size() == 3 and key in ["off", "hq", "army", "both"]:
		dome = key
	elif action == "watch_at" and parts.size() == 3 and key == "clear":
		_release_watch()
		watch_at = Rules.IDLE
	elif action == "rigs" and Terrain.coastal and parts.size() == 3 and key.is_valid_int():
		rigs = clampi(int(key), 0, Terrain.DEPOSITS.size())
	elif action == "cover" and parts.size() == 3 and key.is_valid_int():
		cover = clampi(int(key), 0, 6)
	elif action == "mark" and parts.size() == 3 and key.is_valid_int():
		var id := int(key)
		return side.unmark(id) if id in marks else side.mark(id)
	elif action == "hack" and parts.size() == 3 and key in ["watch", "guard", "strike"]:
		set(key, not get(key))
	elif action == "hack" and parts.size() == 4 and key in ["count", "siphon"] and parts[3].is_valid_int():
		if key == "count":
			hackers = clampi(int(parts[3]), 0, 12)
		else:
			siphon = clampi(int(parts[3]), 0, 5000)
	elif action == "stock" and parts.size() == 4 and key in ["low", "high"] and parts[3].is_valid_int():
		var n := clampi(int(parts[3]), 0, 500)
		if (key == "low" and n + 10 > stock[1]) or (key == "high" and n < stock[0] + 10):
			return "Leave room for a load of 10 alloy"
		stock[0 if key == "low" else 1] = n
	elif action == "project" and parts.size() == 3 and Projects.spec(key):
		if key in projects:
			projects.erase(key)
		else:
			projects.append(key)
	elif action in FLAGS and key in ["", "on", "off"]:
		set(action, not get(action) if key == "" else key == "on")
		if action == "enabled" and not enabled:
			for id in assigned.keys():
				side.unhack(id)
	elif action == "undo":
		if plans.is_empty():
			return "No marked sites"
		plans.pop_back()
	elif action == "clear_rally":
		rally = Rules.IDLE
	elif action == "priority" and key in ["city", "army"]:
		priority = key
	elif action in ["tier", "level"] and parts.size() == 4 and levels.has(key) and parts[3] in ["1", "2", "3"]:
		levels[key] = int(parts[3])
	elif action == "target" and parts.size() == 4 and targets.has(key) and parts[3].is_valid_int():
		targets[key] = clampi(int(parts[3]), 0, 99)
	elif action in ["reserve", "alloy", "retreat"] and key.is_valid_int():
		set(action, clampi(int(key), 0, {"reserve": 10000, "alloy": 500, "retreat": 80}[action]))
	elif action in ["more", "less"]:
		var delta := 1 if action == "more" else -1
		if targets.has(key):
			targets[key] = clampi(targets[key] + delta, 0, 99)
		elif key in ["reserve", "alloy", "retreat"]:
			return change("auto/%s/%d" % [key, get(key) + delta * (100 if key == "reserve" else 5)])
		else:
			return bad
	elif action in ["cut", "cuts", "power"] and key in cuts:
		var i := cuts.find(key)
		var j := 0
		if parts.size() == 4:
			if parts[3] not in ["up", "down"]:
				return bad
			j = clampi(i + (-1 if parts[3] == "up" else 1), 0, cuts.size() - 1)
		cuts.remove_at(i)
		cuts.insert(j, key)
		side.game.refresh(side)
	elif action == "preset" and key in ["industry", "army", "defense"]:
		enabled = true
		priority = "army" if key == "army" else "city"
		for id in targets:
			targets[id] = {"scout": 2, "tank": 3, "siege": 1}.get(id, 0) if key == "army" else 0
		for id in levels:
			var tab: String = Buildings.spec(id).tab
			levels[id] = 3 if tab == {"industry": "city", "army": "military", "defense": "defense"}[key] else 1
	else:
		return bad
	return ""


func plan(kind: String, pos: Vector2, angle := 0.0) -> String:
	if plans.size() >= 128:
		return "Too many marked sites"
	var issue := Builders.problem(side.game, side, kind, pos, angle, [], true)
	if issue != "":
		return issue
	if Buildings.spec(kind).has("site"):
		var snapped := Builders.Harbor.snap(side, kind, pos, angle)
		pos = snapped.pos
		angle = snapped.angle
	for p in Wall.slots(kind, pos, angle):
		for other in plans:
			for q in Wall.slots(other.kind, other.pos, other.angle):
				var gap: float = Buildings.spec(kind).radius + Buildings.spec(other.kind).radius + 8
				if kind in ["wall", "gate"] and other.kind in ["wall", "gate"]:
					gap = 40
				if Terrain.distance(p, q) < gap:
					return "Overlaps another marked site"
	plans.append({"kind": kind, "pos": pos, "angle": angle})
	return ""


func mark(kind: String, pos: Vector2, angle := 0.0) -> String:
	return plan(kind, pos, angle)


func cancel_plan(pos: Vector2) -> String:
	for site in plans:
		if Terrain.distance(pos, site.pos) <= Buildings.spec(site.kind).radius:
			plans.erase(site)
			return ""
	return "Select a marked site"


func set_rally(pos: Vector2) -> String:
	if pos != Rules.IDLE and (not side.intel.known(pos) or Terrain.blocked(pos, 40)):
		return "Choose open, explored ground"
	rally = pos
	return ""


func lost(record: Dictionary) -> void:
	if record.get("order", {}).get("watch", false):
		watch_after = side.game.tick + 1800
	if record.has("ready") and rebuild and record.kind != "hq":
		var site := {"kind": record.kind, "pos": record.pos, "angle": record.angle, "ruin": record.id}
		# A dark base can't wait behind sites that were marked earlier.
		if record.stats.power < 0:
			plans.push_front(site)
		else:
			plans.append(site)
	elif not replace and targets.has(record.kind):
		targets[record.kind] = maxi(0, targets[record.kind] - 1)


func built(b: Dictionary) -> void:
	for site in plans.duplicate():
		if Terrain.distance(site.pos, b.pos) < 1.0:
			plans.erase(site)


func _record(note: String) -> void:
	last = note
	side.game.event(side, "automatic", {"text": note})


func _funds(cost: int, title: String, metal := 0) -> String:
	if side.credits < cost + reserve:
		return "Saving %d more credits for %s" % [cost + reserve - side.credits, title]
	if metal and side.alloy < metal + alloy:
		return "Waiting for %d more alloy for %s" % [metal + alloy - side.alloy, title]
	return ""


func _issue(site: Dictionary) -> String:
	var missing: Array = side.missing(site.kind)
	if missing:
		return "Requires " + Buildings.spec(missing[0]).name
	if site.has("ruin") and not side.can_rebuild():
		return "Requires an Engineering Yard"
	var spec := Buildings.spec(site.kind)
	var issue := _funds(spec.price, spec.name)
	return issue if issue else side.problem(site.kind, site.pos, site.angle, true)


func _city(execute: bool) -> String:
	var waiting := ""
	for site in plans:
		if site.has("ruin") and not rebuild:
			continue
		var issue := _issue(site)
		if not issue:
			var text := "Build " + str(Buildings.spec(site.kind).name)
			if not execute:
				return text
			if site.has("ruin") and side.game.ruins.any(func(r): return r.id == site.ruin):
				issue = side.rebuild(site.ruin)
			else:
				issue = side.place(site.kind, site.pos, site.angle)
			if not issue:
				_record(text)
				return ""
		if not waiting:
			waiting = issue
	for b in side.buildings:
		if b.raising or levels[b.kind] <= b.level:
			continue
		var title: String = Buildings.spec(b.kind).name
		var issue := _funds(Buildings.price(b.kind, b.level + 1), title)
		if side.builders_used >= side.builders_total:
			issue = "Waiting for a construction crew"
		var needs: Array = side.missing(b.kind)
		if needs:
			issue = "Requires " + Buildings.spec(needs[0]).name
		if not issue:
			var text := "Upgrade %s to level %d" % [title, b.level + 1]
			if not execute:
				return text
			issue = side.upgrade(b.id)
			if not issue:
				_record(text)
				return ""
		if not waiting:
			waiting = issue
	return waiting


func _counts() -> Dictionary:
	var active := {}
	var queued := {}
	var sites := {}
	for kind in targets:
		active[kind] = 0
		queued[kind] = 0
	for kind in levels:
		sites[kind] = {"count": 0, "ready": 0}
	for u in side.units:
		if active.has(u.kind):
			active[u.kind] += 1
	for b in side.buildings:
		sites[b.kind].count += 1
		if b.ready and b.level >= levels[b.kind]:
			sites[b.kind].ready += 1
		for kind in b.queue:
			queued[kind] += 1
	return {"active": active, "queued": queued, "sites": sites}


func _army(counts: Dictionary, execute: bool) -> String:
	var waiting := ""
	for kind in targets:
		if counts.active[kind] + counts.queued[kind] >= targets[kind]:
			continue
		var spec := Units.spec(kind)
		var issue := "Requires " + str(Buildings.spec(spec.from).name)
		for b in side.buildings:
			if kind not in b.stats.get("units", []):
				continue
			if not b.working or b.wait:
				issue = b.why
				continue
			if b.level < spec.level:
				issue = "Requires level %d %s" % [spec.level, Buildings.spec(b.kind).name]
				continue
			if b.has("pads") and Pads.available(b) < 0:
				issue = "Every pad is taken"
				continue
			if b.queue.size() >= b.progress.size():
				issue = "Waiting for a free production line"
				continue
			issue = _funds(spec.price, spec.name, spec.alloy)
			if side.crew_total - side.crew_used < spec.crew:
				issue = "Build or upgrade Housing for more crew"
			if issue:
				continue
			var text := "Train " + str(spec.name)
			if not execute:
				return text
			issue = side.train(b.id, kind)
			if not issue:
				_record(text)
				return ""
		if not waiting:
			waiting = issue
	return waiting


func _rigs(execute: bool) -> String:
	if not rigs:
		return "No rigs ordered"
	var yards := []
	var count := 0
	for b in side.buildings:
		if b.has("dock") and b.ready:
			yards.append(b.pos)
		if b.jobs.has("rig"):
			count += 1
	if count >= rigs:
		return "Rig target met"
	if not yards:
		return "Requires a Shipyard"
	var issue := _funds(Buildings.price("offshore"), "Offshore Rig")
	if issue:
		return issue.left(36)
	var choices := []
	var waiting := "Scout a free offshore deposit"
	for i in side.offshore_deposits():
		var p := Terrain.DEPOSITS[i]
		var problem: String = side.problem("offshore", p)
		if problem:
			waiting = problem
			continue
		var best := INF
		for yard in yards:
			best = minf(best, Terrain.distance(yard, p))
		choices.append([best, i])
	choices.sort()
	for choice in choices:
		if not execute:
			return "Build Offshore Rig"
		var marked := plans.size()
		waiting = side.place("offshore", Terrain.DEPOSITS[choice[1]])
		if not waiting:
			# built() consumes any plan at this deposit. When the old site
			# is still burning, the new rig replaces one lost elsewhere.
			if rebuild and plans.size() == marked:
				for site in plans:
					if site.kind == "offshore" and site.has("ruin"):
						plans.erase(site)
						break
			_record("Build Offshore Rig")
			return "Build Offshore Rig"
	return waiting.left(36)


func step() -> void:
	if not enabled:
		return
	ticks = (ticks + 1) % 60
	if ticks:
		return
	if scan != "off":
		side.game.strategic.scan_order(side, true)
	if hackers or watch or guard or strike or siphon or projects or assigned or marks or watch_at != Rules.IDLE:
		Directives.run(self, true)
	if priority == "army":
		_army(_counts(), true)
	_city(true)
	if Terrain.coastal and rigs:
		_rigs(true)
	if priority == "city":
		_army(_counts(), true)
	for b in side.buildings:
		if repair and b.ready and b.hp < b.max_hp and not b.mending and not b.repair_requested:
			side.repair(b.id, true)
		if fill and b.working and b.jobs.has("garrison") and b.garrison.size() < b.stats.slots:
			for u in side.units:
				if u.damage > 0 and not u.inside and u.order.type == "hold" and "garrison" in u.can:
					if side.enter([u.id], b.id) == "":
						break


func snapshot() -> Dictionary:
	var data := {}
	for key in FIELDS:
		data[key] = get(key)
	if Terrain.coastal:
		data.rigs = rigs
	return data.duplicate(true)


func report() -> Dictionary:
	var result := snapshot()
	var counts := _counts()
	result.merge(counts)
	var city := _city(false)
	var army := _army(counts, false)
	var reason := army if priority == "army" and army else city
	if not reason:
		reason = army if army else ("Paid orders in progress" if side.builders_used or counts.queued.values().any(func(n): return n > 0) else "Targets met")
	if not enabled:
		reason = "Standing orders paused"
	result.reason = reason
	result.why = reason
	result.notes = Directives.run(self, false)
	result.notes.scan = side.game.strategic.scan_order(side, false)
	result.notes.dome = side.game.strategic.dome_order(side, false)
	if Terrain.coastal:
		result.notes.rigs = _rigs(false)
	result.bunkers = fill
	result.marked = result.plans
	for site in result.marked:
		site.why = _issue(site)
	result.plans = plans.size()
	return result


func restore(data: Variant) -> bool:
	if data is Dictionary:
		data = data.duplicate()
		if Terrain.coastal:
			if not data.get("rigs", 0) is int or data.get("rigs", 0) < 0 or data.get("rigs", 0) > Terrain.DEPOSITS.size():
				return false
			rigs = data.get("rigs", 0)
			data.erase("rigs")
		data.get_or_add("assigned", {})
		data.get_or_add("watch_after", 0)
	if not data is Dictionary or data.size() != FIELDS.size():
		return false
	for key in FIELDS:
		if typeof(get(key)) != typeof(data.get(key)):
			return false
	for key in ["reserve", "alloy", "retreat", "ticks"]:
		if data[key] < 0 or data[key] > {"reserve": 10000, "alloy": 500, "retreat": 80, "ticks": 59}[key]:
			return false
	if data.scan not in ["off", "hq", "attack"] or data.dome not in ["off", "hq", "army", "both"]:
		return false
	if data.watch_after < 0 or data.watch_after > side.game.tick + 1800 or data.cover < 0 or data.cover > 6 or (data.watch_at != Rules.IDLE and not Terrain.inside(data.watch_at)):
		return false
	if data.marks.size() > 16384 or not data.marks.all(func(id): return id is int and id > 0):
		return false
	if data.hackers < 0 or data.hackers > 12 or data.siphon < 0 or data.siphon > 5000 or not Research.valid(data.projects):
		return false
	if data.stock.size() != 2 or not data.stock[0] is int or not data.stock[1] is int \
			or data.stock[0] < 0 or data.stock[1] > 500 or data.stock[1] < data.stock[0] + 10:
		return false
	if data.priority not in ["army", "city"] or data.cuts.size() != Rules.CUTS.size():
		return false
	for group in Rules.CUTS:
		if group not in data.cuts:
			return false
	for field in ["levels", "targets"]:
		for id in data[field]:
			var n: Variant = data[field][id]
			if not get(field).has(id) or not n is int or n < 0 or n > 99 or (field == "levels" and n not in [1, 2, 3]):
				return false
	if data.rally != Rules.IDLE and not Terrain.inside(data.rally):
		return false
	for p in data.plans:
		if not p is Dictionary or not levels.has(p.get("kind")) or not p.get("pos") is Vector2 \
				or not Terrain.inside(p.pos) or not p.get("angle") is float or absf(p.angle) > TAU or is_nan(p.angle) \
				or (p.has("ruin") and not p.ruin is int):
			return false
	for key in FIELDS:
		if key in ["levels", "targets"]:
			get(key).merge(data[key], true)
		else:
			set(key, data[key])
	return true
