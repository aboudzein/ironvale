extends RefCounted
const Pads = preload("jobs/pads.gd")
## The squad is consumed only if the target still qualifies on arrival.
const Research = preload("jobs/research.gd")
const Movement = preload("movement.gd")
const Garrison = preload("jobs/garrison.gd")
const Hack = preload("jobs/hack.gd")
const Gate = preload("jobs/gate.gd")
const Terrain = preload("res://game/terrain.gd")
const Rules = preload("res://game/rules.gd")


static func problem(g, side, b: Dictionary) -> String:
	if g.phase != "combat":
		return "Declare war first"
	if not b.get("ready", false) or b.owner == side.id or not side.sees(b.pos):
		return "Choose a visible enemy building"
	if b.kind == "hq":
		return "Headquarters cannot be captured"
	if b.hp * 4 >= b.max_hp:
		return "Damage the building below 25% health"
	return ""


static func order(g, side, ids: Array, b: Dictionary) -> String:
	var issue := problem(g, side, b)
	if issue:
		return issue
	return Movement.approach(g, side, ids, b, "capture", "capture")


static func arrive(g, u: Dictionary) -> void:
	var b: Dictionary = g.find(u.order.target)
	var s = g.side(u.owner)
	if problem(g, s, b) or Terrain.distance(u.pos, b.pos) > b.radius + u.radius + 13:
		Movement.stop(u)
		return
	var old = g.side(b.owner)
	if g.hackers:
		Hack.removed(g, b, "It changed hands")
	if b.garrison:
		Garrison.leave(g, old, b, true)
	if b.raising:
		old.projects.erase([b.id])
		b.raising = 0
		b.work = 1.0
	if b.has("dock"):
		g.Dock.close(g, b)
	if b.jobs.has("pads"):
		Pads.evacuate(g, b)
	b.project = ""
	b.research = 0.0
	b.trade = "hold"
	b.queue.clear()
	b.progress.fill(0.0)
	b.rally = Rules.IDLE
	b.retry = 0
	b.wait = ""
	b.repair_requested = false
	b.auto_repair = false
	b.mending = false
	b.on = true
	old.buildings.erase(b)
	s.buildings.append(b)
	s.buildings.sort_custom(_by_id)
	if b.fort:
		old.forts.erase(b)
		s.forts.append(b)
		s.forts.sort_custom(_by_id)
	else:
		old.size -= 1
		s.size += 1
	for id in [b.truck] if b.truck else b.freight:
		var t: Dictionary = g.find(id)
		old.trucks.erase(t)
		s.trucks.append(t)
		s.trucks.sort_custom(_by_id)
		t.owner = s.id
		Research.vehicle(s, t, 150)
	b.owner = s.id
	Research.building(b, s.researched)
	b.style = "vale" if s == g.player else "cinder"
	s.scouted.erase(b.id)
	s.orders.marks.erase(b.id)
	g.remove(u)
	for other in s.units:
		if other.layer == "ground" and (other.order.target == b.id or other.breach == b.id):
			Movement.stop(other)
	if b.jobs.has("gate"):
		Gate.close(g, old, b)
	g.refresh(old, true)
	g.refresh(s, true)
	# An unfinished missile keeps its clock across capture. Its new
	# opponent never heard the original start alert.
	if b.get("started", false) and b.clock:
		g.strategic._notice(g, b, true)
	g.event(s, "taken", {"id": b.id, "from": old.id, "pos": b.pos, "kind": b.kind, "unit": u.id})


static func _by_id(a: Dictionary, b: Dictionary) -> bool:
	return a.id < b.id
