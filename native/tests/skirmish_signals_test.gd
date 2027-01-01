extends SceneTree
const Game = preload("res://game/skirmish/skirmish.gd")
const Save = preload("res://game/skirmish/save.gd")
const Terrain = preload("res://game/terrain.gd")
const Weapon = preload("res://game/skirmish/jobs/weapon.gd")
const AT := Vector2(8000, 3700)
var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	_specialties()
	print("Skirmish signals: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _specialties() -> void:
	var g := Game.new({"commander": false})
	var s := g.player
	s.credits = 10000
	g.structure(s, "power", AT - Vector2(250, 0))
	var lab := g.structure(s, "lab", AT)
	var dock := g.structure(s, "freight", AT + Vector2(0, 250))
	dock.raising = 2
	g.finish_site(dock)
	g.refresh(s, true)
	var o := s.orders
	for key in ["hack/count/15", "hack/watch", "hack/guard", "hack/strike", "hack/siphon/450",
			"stock/low/20", "stock/high/80", "project/ghost", "project/grid"]:
		check(o.change("auto/" + key) == "", "Standing order " + key)
	var report := o.report()
	check(report.notes.size() == 7 and report.notes.values().all(func(text): return text.length() <= 36), "Short ledger notes")
	check(o.change("auto/stock/high/29") != "" and o.stock == [20, 80], "Keep a load between the two thresholds")
	check(o.change("auto/hack/siphon/6000") == "" and o.siphon == 5000, "Siphon ceiling")
	check(o.change("auto/project/grid") == "" and o.projects == ["ghost"], "Remove a queued project")
	check(report.hackers == 12 and report.watch and report.guard and report.strike and report.siphon == 450
			and report.stock == [20, 80] and report.projects == ["ghost", "grid"], "Signal directives")
	check(o.change("auto/project/unknown") != "" and o.change("auto/stock/other/10") != "", "Invalid directives")
	check(s.researchable(lab.id, "mining") == "" and s.researchable(lab.id, "ghost") == s.research(lab.id, "ghost"), "Preview uses the same checks")
	check(s.research(dock.id, "armor") != "" and s.research(lab.id, "ghost") != "", "Wrong Lab or level")
	check(s.research(lab.id, "armor") == "" and s.credits == 9000 and s.research(lab.id, "mining") != "", "Pay for a single project")
	check(s.trade(lab.id, "sell") != "" and s.trade(dock.id, "swap") != "" and s.trade(dock.id, "auto") == "", "Trade modes")
	g.update(5)
	check(dock.freight.size() == 2 and dock.freight.all(func(id):
		var t := g.find(id)
		return t.kind == "freight" and t.state == "idle" and t.progress == 0 and t.cargo == 0 and t in s.trucks),
		"Two empty freight trucks")
	var raw := Save.capture(g)
	var copy := Save.restore(raw)
	check(raw.version == 3 and copy != null and Save.capture(copy) == raw, "Save the project, trucks and orders")
	var before := s.credits
	check(s.abandon(lab.id) == "" and s.credits == before + 850 and not lab.project, "Refund only unfinished research")
	if copy:
		copy.update(29)
		check(copy.player.researched == ["armor"] and copy.find(lab.id).finished == ["armor"]
				and copy.player.research(lab.id, "mining") != "", "One choice per Lab level")
		check(copy.events.any(func(e): return e.type == "project" and e.id == lab.id and e.project == "armor"), "Completion event")
	for patch in [{"stock": [20, 5]}, {"projects": ["armor", "armor"]}, {"hackers": 13}]:
		var bad := raw.duplicate(true)
		bad.player.orders.merge(patch, true)
		check(Save.restore(bad) == null, "Reject bad directives")
