extends RefCounted
## Each line of wall sections or buildings shares one crew. If a Yard falls the
## oldest jobs continue and the others keep their paid progress.
const Buildings = preload("res://game/catalogs/structures.gd")
const Power = preload("power.gd")
const Rules = preload("res://game/rules.gd")
const Terrain = preload("res://game/terrain.gd")
const Harbor = preload("harbor.gd")
const Wall = preload("wall.gd")
## Clear ground between two buildings of a line. Two more than the rules ask for, so
## that rounding never keeps one of them from being rebuilt.
const CLEARANCE := 10.0
## Buildings in one line.
const LONGEST := 32


static func missing(side, kind: String) -> Array:
	var result: Array = Buildings.spec(kind).get("needs", []).duplicate()
	for b in side.buildings:
		if b.ready:
			result.erase(b.kind)
	return result


static func problem(g, side, kind: String, pos: Vector2, angle: float, replace: Array,
		planning := false, placing := false, preview := false) -> String:
	var spec := Buildings.spec(kind)
	if g.finished():
		return "Match complete"
	if spec.is_empty() or kind == "hq" or not Rules.stands(angle):
		return "Invalid structure"
	if side == g.rival and spec.has("pack"):
		return "Only the player can build from extensions"
	if spec.has("site"):
		var point := Harbor.snap(side, kind, pos, angle)
		if point.has("error"):
			return point.error
		pos = point.pos
		angle = point.angle
	if not side.intel.known(pos):
		return "Scout this area first"
	var needs := missing(side, kind)
	if not planning and not needs.is_empty():
		return "Requires " + Buildings.spec(needs[0]).name
	if not planning and side.builders_used >= side.builders_total:
		return "All construction crews are busy"
	if not planning and side.credits < spec.price:
		return "Insufficient credits"
	var hidden := false
	var fort := kind in ["wall", "gate"]
	for p in Wall.slots(kind, pos, angle):
		if not Harbor.fits(spec, p, angle):
			return "Build it on the shore" if spec.get("site") == "shore" else "Terrain obstructed"
		if spec.get("site") == "shore":
			var charted: bool = side == g.player and (planning or preview or placing)
			if charted and not g.charted_sea().open_sea(Harbor.slip(p, angle)):
				return "No way out to sea"
			if (placing or not charted) and not Harbor.exit_clear(g, side, p, angle):
				return "Cannot build here" if charted else "No way out to sea"
		if placing and spec.get("site") == "deposit" and g.ruins.any(func(r): return r.pos == p and r.get("burn", 0) > 0):
			return "Cannot build here"
		for i in Terrain.SUPPLIES.size():
			if i not in g.claimed and Terrain.distance(p, Terrain.SUPPLIES[i]) < spec.radius + 40:
				return "Collect supplies first"
		for b in g.structures:
			for q in b.slots:
				var distance := Terrain.distance(p, q)
				if kind == "gate" and b.kind == "wall" and b.owner == side.id and distance <= Wall.ALIGNMENT and b.raising == 0:
					replace.append(b)
					continue
				var spacing: float = Wall.MIN_STEP if fort and b.fort and b.owner == side.id else spec.radius + b.radius + 8
				if distance < spacing:
					if b.owner == side.id or side.sees(b.pos):
						return "Site occupied"
					hidden = true
		# A remembered building remains an obstacle until the site is scouted
		# again, even if it has been sold since the last sighting.
		for b in side.scouted.values():
			for q in b.slots:
				if Terrain.distance(p, q) < spec.radius + b.radius + 8 and not side.sees(b.pos):
					return "Site occupied"
		if planning:
			continue
		for u in g.units:
			if u.layer != "air" and not u.inside and Terrain.distance(u.pos, p) < spec.radius + u.radius:
				if side.shows(u):
					return "Unit in the way"
				hidden = true
	if placing and hidden:
		return "Cannot build here"
	if not replace.is_empty() and replace.size() != 3:
		return "Align the gate with three finished wall sections"
	return ""


## Its owner says which way it stands. Walls and gates follow their line, and a Shipyard
## the shore.
static func turns(kind: String) -> bool:
	return kind not in ["", "wall", "gate"] and Buildings.spec(kind).get("site", "") != "shore"


## It can stand in a line with others. A deposit has room for one.
static func lines_up(kind: String) -> bool:
	return turns(kind) and kind != "hq" and Buildings.spec(kind).get("site", "") != "deposit"


## Where buildings of one kind stand between two points, the first one at the start.
static func line(kind: String, start: Vector2, end: Vector2, gap := 0.0) -> Array:
	if not lines_up(kind) or not Terrain.inside(start) or not Terrain.inside(end):
		return []
	var pitch: float = Buildings.spec(kind).radius * 2.0 + CLEARANCE + maxf(0.0, gap)
	var way := (end - start) * Terrain.GROUND
	var points := [start]
	for i in range(1, mini(LONGEST, floori(way.length() / pitch) + 1)):
		points.append(start + way.normalized() * pitch * i / Terrain.GROUND)
	return points


## Pay for every building of a line that fits, and give them to one crew. Something the
## player couldn't see may still be in the way of some.
static func place_line(g, side, kind: String, points: Array, angle: float) -> String:
	if points.is_empty() or points.size() > LONGEST or not lines_up(kind):
		return "Choose clear ground for the line"
	var spots := []
	var first := ""
	for p: Vector2 in points:
		var issue := problem(g, side, kind, p, angle, [], false, true)
		if issue == "" and spots.any(func(q): return Terrain.distance(p, q) < Buildings.spec(kind).radius * 2.0 + 8):
			issue = "Site occupied"
		if issue == "":
			spots.append(p)
		elif first == "":
			first = issue
	return place(g, side, kind, spots, angle) if spots else first


static func place(g, side, kind: String, points: Array, angle: float, retire := 0) -> String:
	if points.is_empty():
		return "Choose an empty section"
	var replace := []
	for p in points:
		var error := problem(g, side, kind, p, angle, replace, false, true)
		if error != "":
			return error
	if Buildings.spec(kind).has("site") and points.size() == 1:
		var snapped := Harbor.snap(side, kind, points[0], angle)
		points = [snapped.pos]
		angle = snapped.angle
	var cost := Buildings.price(kind) * points.size()
	if side.credits < cost:
		return "Insufficient credits"
	if retire:
		var reason: String = side.sell(retire)
		if reason:
			return reason
	for old in replace:
		g.remove(old)
	side.credits -= cost
	var line := []
	for p in points:
		var b: Dictionary = g.structure(side, kind, p, angle, false)
		if replace:
			g.reserve_walls(b, replace)
		line.append(b.id)
		side.orders.built(b)
		g.event(side, "build", g.describe(b))
	side.projects.append(line)
	g.refresh(side, true)
	return ""


static func upgrade(g, side, b: Dictionary) -> String:
	if b.raising:
		return "Already under construction"
	if b.level == 3:
		return "Maximum level"
	if side.builders_used >= side.builders_total:
		return "All construction crews are busy"
	var needs := missing(side, b.kind)
	if not needs.is_empty():
		return "Requires " + Buildings.spec(needs[0]).name
	var cost := Buildings.price(b.kind, b.level + 1)
	if side.credits < cost:
		return "Insufficient credits"
	side.credits -= cost
	b.raising = b.level + 1
	b.work = 0.0
	side.projects.append([b.id])
	assign(g, side)
	g.event(side, "upgrade", g.describe(b))
	return ""


static func cancel(g, side, b: Dictionary) -> String:
	if not b.raising:
		return "Nothing under construction"
	for line in side.projects.duplicate():
		if b.id not in line:
			continue
		for id in line.duplicate():
			var site: Dictionary = g.find(id)
			side.credits += floori(Buildings.price(site.kind, site.raising) * (1.0 - site.work) + 1e-8)
			if not site.ready:
				var walls: Array = g.gate_walls.get(site.id, [])
				g.remove(site)
				if walls:
					g.restore_walls(side, walls)
			else:
				site.raising = 0
				site.work = 1.0
				side.projects.erase(line)
	g.refresh(side, true)
	return ""


static func assign(g, side) -> void:
	side.builders_used = mini(side.projects.size(), side.builders_total)
	side.active.clear()
	for i in side.projects.size():
		var line: Array = side.projects[i]
		var b: Dictionary = g.find(line[0])
		if i < side.builders_used:
			side.active.append(b)
			b.why = Power.reason(b, side)
		else:
			b.why = Power.reason(b, side) if b.spell else "Waiting for a construction crew"
		if line.size() > 1 and not b.fort:
			for id in line.slice(1):
				g.find(id).why = "Next in the line" if i < side.builders_used else b.why
	side.active.sort_custom(func(a, b): return a.id < b.id)


static func step(g, side) -> void:
	if side.active.is_empty():
		return
	var changed := false
	for b in side.active:
		b.work += side.rate / (Buildings.price(b.kind, b.raising) * 2.0)
		if b.work < 1.0 - 1e-10:
			continue
		for line in side.projects:
			if line.front() == b.id:
				line.pop_front()
				if line.is_empty():
					side.projects.erase(line)
				break
		g.finish_site(b)
		g.event(side, "built", g.describe(b))
		g.alert("ready", b)
		changed = true
	if changed:
		g.refresh(side, true)
