extends RefCounted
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
	lab.finished.append(lab.project)
	g.event(side, "project", {"id": lab.id, "project": lab.project, "pos": lab.pos})
	lab.project = ""
	lab.research = 0.0
