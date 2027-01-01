extends RefCounted
const Units = preload("res://game/catalogs/units.gd")
const Research = preload("jobs/research.gd")
const Movement = preload("movement.gd")
const DURATION := [4, 6]


static func cost(u: Dictionary) -> Dictionary:
	if not u.has("order") or u.layer != "ground" or u.inside or u.level >= 3 or u.armor == "soldier" or u.kind == "vanguard":
		return {}
	var spec := Units.spec(u.kind)
	var scale := 0.5 if u.level == 1 else 1.0
	return {"credits": ceili(spec.price * scale), "alloy": ceili(spec.alloy * scale),
		"seconds": DURATION[u.level - 1]}


static func begin(g, side, u: Dictionary) -> String:
	if u.get("inside", 0):
		return "Unload the vehicle before refitting"
	var bill := cost(u)
	if g.finished() or bill.is_empty() or u.owner != side.id:
		return "Choose a trained vehicle below level 3"
	if u.refitting or u.retreating:
		return "Vehicle already in service"
	if side.credits < bill.credits or side.alloy < bill.alloy:
		return "Need %d credits and %d alloy" % [bill.credits, bill.alloy]
	side.credits -= bill.credits
	side.alloy -= bill.alloy
	Movement.stop(u)
	u.refitting = true
	u.mending = false
	g.event(side, "refit", g.describe(u))
	return ""


static func step(g, u: Dictionary) -> void:
	u.refit_progress += g.TICK / DURATION[u.level - 1]
	if u.refit_progress >= 1.0 - 1e-10:
		finish(g, u)


static func finish(g, u: Dictionary) -> void:
	u.level += 1
	Research.unit(g.side(u.owner), u)
	u.refit_progress = 0.0
	u.refitting = false
	g.event(g.side(u.owner), "refitted", g.describe(u))
