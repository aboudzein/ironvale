extends RefCounted
## Source buildings can be sold, upgraded or destroyed in flight. A missile
## keeps its launch level and reads damage from the installed rules.
const Check = preload("save_checks.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Strategic = preload("jobs/strategic.gd")


static func keys(b: Dictionary) -> Array:
	var fields := []
	if b.jobs.has("silo"):
		fields.append_array(["clock", "paid", "started"])
	if b.jobs.has("bastion") or b.jobs.has("scan"):
		fields.append("ready_in")
	if b.jobs.has("intercept"):
		fields.append_array(["ration", "manual"])
	return fields


static func site(row: Dictionary, b: Dictionary) -> bool:
	if b.jobs.has("silo"):
		var limit: int = b.stats.build * 60
		if not Check.integer(row.get("clock"), 0, limit) or not row.get("paid") is bool or not row.get("started") is bool:
			return false
		if not row.paid and (row.started or row.clock != limit):
			return false
	if b.jobs.has("bastion") or b.jobs.has("scan"):
		# An upgrade can leave time on a previous level's longer wait.
		var limit := 0
		for level in range(1, b.level + 1):
			var stats := Buildings.stats(b.kind, level)
			limit = maxi(limit, stats.wait + (stats.lasts if b.jobs.has("bastion") else 0))
		if not Check.integer(row.get("ready_in"), 0, limit * 60):
			return false
	if b.jobs.has("intercept") and (not row.get("ration") is bool or not row.get("manual") is bool):
		return false
	return true


static func _viewers(seen: Variant) -> bool:
	return seen is Array and (seen == ["player"] or seen == ["rival"] or seen == ["player", "rival"] or seen == ["rival", "player"])


static func _circle(row: Variant) -> bool:
	return row is Dictionary and Check.point(row.get("pos")) and Check.integer(row.get("radius"), 0, 100000)


# A source may have been destroyed or upgraded since it was used.
# Check the shape and duration against the installed levels, including packs.
static func _effect(g, row: Dictionary, job: String) -> bool:
	var source: Dictionary = g.find(row.id)
	var kinds: Array
	if row.has("kind"):
		if not row.kind is String or (source and source.kind != row.kind):
			return false
		kinds = [row.kind]
	else:
		kinds = [source.kind] if source else Buildings.ids()
	for kind in kinds:
		if not Buildings.spec(kind).get("jobs", {}).has(job):
			continue
		for level in [1, 2, 3]:
			var stats := Buildings.stats(kind, level)
			var radius: int = stats.reach if job == "bastion" else (0 if stats.all else stats.width)
			if row.radius == radius and row.left <= stats.lasts * 60:
				return true
	return false


static func restore(g, data: Variant) -> bool:
	if not data is Dictionary or not data.get("sticks") is Dictionary:
		return false
	# A reactor's crater shares its building id with any outstanding
	# scan or shield. Only duplicates of the same effect are invalid.
	for key in ["launches", "sweeps", "shields", "scars"]:
		var ids := {}
		if not data.get(key) is Array or data[key].size() >= g._next_id:
			return false
		for r in data[key]:
			if not r is Dictionary or not Check.integer(r.get("id"), 1, g._next_id - 1) or ids.has(r.id):
				return false
			ids[r.id] = true
			if key == "scars":
				continue
			if r.get("side") not in Check.OWNERS or not Check.integer(r.get("left"), 1, 360000):
				return false
			if key != "launches" and (not _circle(r) or not _effect(g, r, "scan" if key == "sweeps" else "bastion")):
				return false
	if g.phase != "combat" and (data.launches or data.sticks):
		return false
	for m in data.launches:
		if g.find(m.id) or not m.get("kind") is String or not Buildings.spec(m.kind).get("jobs", {}).has("silo") \
				or not Check.integer(m.get("level"), 1, 3) or m.left > Strategic.FLIGHT or not m.get("seen") is bool \
				or not Check.point(m.get("from")) or not Check.point(m.get("to")):
			return false
	for dome in data.shields:
		if not Check.ids(dome.get("ids"), g._next_id) or not dome.radius:
			return false
		var offset: Variant = dome.get("offset", Vector2.ZERO)
		if not offset is Vector2 or not offset.is_finite() or offset.length() > dome.radius + 0.01:
			return false
		for id in dome.ids:
			var u: Dictionary = g.find(id)
			if not id or (u and (u.owner != dome.side or not u.has("order"))):
				return false
	var last := 0.0
	for scar in data.scars:
		if not Check.point(scar.get("pos")) or not Check.number(scar.get("at"), last, g.time) or g.find(scar.id) \
				or scar.get("kind") not in ["reactor", "missile"] or not Check.number(scar.get("reach"), 1, 100000) \
				or not _viewers(scar.get("seen")) or not scar.get("domes") is Array:
			return false
		for circle in scar.domes:
			if not _circle(circle) or not circle.radius or not _viewers(circle.get("seen")):
				return false
		last = scar.at
	for id in data.sticks:
		if not Check.integer(id, 1, g._next_id - 1) or not Check.integer(data.sticks[id], g.tick, g.tick + 60):
			return false
	for key in ["launches", "sweeps", "shields", "scars", "sticks"]:
		g.strategic.set(key, data[key])
	for s in g.sides:
		var revision: int = s.intel.revision
		s.intel.satellite(s)
		s.intel.revision = revision
	return true
