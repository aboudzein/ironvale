extends RefCounted
const Buildings = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const Projects = preload("res://game/catalogs/projects.gd")


static func problem(side, lab: Dictionary, id: String) -> String:
	if not lab or not lab.jobs.has("research"):
		return "Choose a Research Lab"
	var spec := Projects.spec(id)
	if not spec:
		return "Unknown project"
	if id in side.researched:
		return "Already researched"
	if side.buildings.any(func(b): return b.id != lab.id and b.project == id):
		return "Another Lab is working on it"
	if spec.level > lab.level:
		return "Requires level %d" % spec.level
	for other in lab.finished:
		if Projects.spec(other).level == spec.level:
			return "Takes a second Lab"
	if lab.project:
		return "This Lab is busy"
	if not lab.working:
		return lab.why
	if side.credits < spec.price:
		return "Insufficient credits"
	return ""


static func begin(side, lab: Dictionary, id: String) -> String:
	var issue := problem(side, lab, id)
	if issue:
		return issue
	side.credits -= Projects.spec(id).price
	lab.project = id
	lab.research = 0.0
	return ""


static func abandon(side, lab: Dictionary) -> String:
	if not lab or not lab.project:
		return "Choose a Lab with a project in progress"
	side.credits += floori(Projects.spec(lab.project).price * (1.0 - lab.research) + 1e-8)
	lab.project = ""
	lab.research = 0.0
	return ""


static func valid(list: Array) -> bool:
	var seen := {}
	for id in list:
		if id not in Projects.TABLE or seen.has(id):
			return false
		seen[id] = true
	return true


static func valid_lab(row: Dictionary, b: Dictionary) -> bool:
	if not is_finite(row.research) or row.research < 0 or row.research >= 1 or (not row.project and row.research):
		return false
	if not row.finished and not row.project:
		return true
	if not row.ready or not b.jobs.has("research"):
		return false
	var levels := []
	for id in row.finished + ([row.project] if row.project else []):
		if id not in Projects.TABLE:
			return false
		var level: int = Projects.spec(id).level
		if level > row.level or level in levels:
			return false
		levels.append(level)
	return true


static func step(g, lab: Dictionary) -> void:
	if not lab.working:
		return
	lab.research += g.TICK / Projects.seconds(lab.project)
	if lab.research < 1.0 - 1e-10:
		return
	var side = g.side(lab.owner)
	side.researched.append(lab.project)
	apply(g, side, lab.project)
	lab.finished.append(lab.project)
	g.event(side, "project", {"id": lab.id, "project": lab.project, "pos": lab.pos})
	lab.project = ""
	lab.research = 0.0


# Always start from the installed rule. A refit, capture or a second
# project must not multiply the first project's bonus a second time.
static func building(b: Dictionary, projects: Array) -> void:
	var stats := Buildings.stats(b.kind, b.level)
	b.applied = []
	if "mining" in projects and b.jobs.has("truck"):
		b.applied.append("mining")
		stats.load = roundi(stats.load * Projects.spec("mining").factor)
		stats.alloy = roundi(stats.alloy * Projects.spec("mining").factor)
	# API 1 weapons keep their original fixed range even with a mortar sprite.
	if "barrels" in projects and b.jobs.has("weapon") and stats.minimum > 0 \
			and not Buildings.spec(b.kind).get("legacy_weapon", false):
		b.applied.append("barrels")
		stats.range = roundi(stats.range * Projects.spec("barrels").factor)
	if "loaders" in projects and b.jobs.has("weapon"):
		b.applied.append("loaders")
		stats.interval *= Projects.spec("loaders").factor
	# Fog snapshots retain the old dictionary and its observed bonuses.
	b.stats = stats
	b.cooldown = minf(b.cooldown, stats.get("reload", stats.interval))


static func vehicle(side, u: Dictionary, base: int) -> void:
	var maximum := roundi(base * side.boost("armor"))
	if u.max_hp != maximum:
		u.hp = maxi(1, roundi(float(u.hp) * maximum / u.max_hp))
		u.max_hp = maximum


static func unit(side, u: Dictionary) -> void:
	var stats := Units.stats(u.kind, u.level)
	u.damage = stats.damage
	u.range = stats.range
	if u.kind in ["siege", "frigate"]:
		u.range *= side.boost("barrels")
	u.interval = stats.interval if u.layer == "air" else stats.interval * side.boost("loaders")
	u.cooldown = minf(u.cooldown, u.interval)
	if u.layer == "ground" and u.armor in ["light", "heavy"]:
		vehicle(side, u, stats.health)
		u.health = u.max_hp


static func apply(g, side, project: String) -> void:
	if project in ["loaders", "barrels", "mining"]:
		for b in side.buildings:
			if b.jobs.has("weapon") or b.jobs.has("truck"):
				building(b, side.researched)
	if project in ["armor", "barrels", "loaders"]:
		for u in side.units:
			unit(side, u)
	if project == "armor":
		for t in side.trucks:
			vehicle(side, t, 150)
	if project in ["grid", "ghost"]:
		g.refresh(side)
