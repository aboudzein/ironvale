extends SceneTree
const Game = preload("res://game/skirmish/skirmish.gd")
const Terrain = preload("res://game/terrain.gd")
const Weapon = preload("res://game/skirmish/jobs/weapon.gd")
var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	var g := Game.new({"commander": false})
	var s := g.player
	var o := s.orders
	var p := Terrain.START[0] - Vector2(0, 245)
	check(o.plan("bunker", p) == "" and o.change("auto/toggle") == "", "Mark a locked site")
	check(o.report().marked[0].why.contains("Barracks"), "Identify missing prerequisite")
	check(o.mark("barracks", p + Vector2(215, 0)) == "", "Add a later prerequisite")
	o.change("auto/reserve/600")
	g.update(1)
	check(s.size == 5 and o.plans.size() == 2, "Hold cash back")
	o.change("auto/reserve/0")
	g.update(1)
	check(s.size == 6 and o.plans.size() == 1, "Build prerequisite first")
	g.update(27)
	check(s.buildings.back().kind == "bunker" and s.buildings.back().ready and not o.plans, "Resume blocked site")
	check(o.change("auto/tier/barracks/2") == "" and o.change("auto/target/rifle/2") == "", "Set targets")
	s.credits = 1000
	o.change("auto/priority/army")
	check(o.set_rally(Terrain.SUPPLIES[0]) == "", "Set global rally")
	g.update(13)
	check(s.units.size() == 3 and s.buildings[5].level == 2, "Upgrade and train")
	check(s.units.back().order.pos == o.rally, "Automatic rally")
	var lost: Dictionary = s.units.back()
	Weapon.hit(g, lost, 500, g.rival.hq)
	Weapon.resolve(g)
	g.update(7)
	check(s.units.size() == 3 and s.units.back().id > lost.id, "Replace losses")
	o.change("auto/replace/off")
	Weapon.hit(g, s.units.back(), 500, g.rival.hq)
	Weapon.resolve(g)
	g.update(7)
	check(s.units.size() == 2 and o.targets.rifle == 1, "Allow attrition")
	check(o.change("auto/cut/guns") == "" and o.cuts.front() == "guns", "Reorder grid")
	check(o.change("auto/retreat/81") == "" and o.retreat == 80, "Bound retreat setting")
	o.change("auto/rebuild")
	Weapon.hit(g, s.buildings.back(), 5000, g.rival.hq)
	Weapon.resolve(g)
	check(o.plans.size() == 1 and o.report().marked[0].why.contains("Yard"), "Remember lost sites")
	_recover()
	_fill()
	check(o.change("auto/bunkers") == "" and o.report().bunkers, "Console bunker switch")
	check(o.report().sites.barracks == {"count": 1, "ready": 1}, "Console level progress")
	var state := o.snapshot()
	o.report()
	check(state == o.snapshot() and o.change("auto/unknown") != "", "Read-only report")
	print("Skirmish orders: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


# Losing the only plant darkens the Yard. Automation still has to bring it back.
func _recover() -> void:
	var g := Game.new({"commander": false})
	var s = g.player
	s.credits = 20000
	s.place("yard", Terrain.START[0] - Vector2(0, 245))
	g.update(40)
	var yard: Dictionary = s.buildings.back()
	check(yard.working, "Yard stands")
	s.orders.change("auto/rebuild/on")
	s.orders.change("auto/toggle")
	s.orders.plans = [{"kind": "district", "pos": Terrain.START[0] + Vector2(0, 245), "angle": 0.0}]
	var plant: Dictionary = s.buildings.filter(func(b): return b.kind == "power")[0]
	Weapon.hit(g, plant, plant.hp, g.rival.hq)
	Weapon.resolve(g)
	check(yard.id in s.dark and not yard.working and s.builders_total == 1, "The Yard goes dark with the plant")
	check(s.orders.plans[0].kind == "power", "Power comes back before new sites")
	g.update(30)
	check(s.dark.is_empty() and yard.working and s.buildings.any(func(b): return b.kind == "power" and b.working), "Automation restores the grid")


func _fill() -> void:
	var g := Game.new({"commander": false})
	var s := g.player
	var b := g.structure(s, "bunker", Terrain.START[0] - Vector2(0, 350))
	var engineer := g.spawn(s, "engineer", b.pos + Vector2(105, 0))
	var rifle := g.spawn(s, "rifle", b.pos - Vector2(105, 0))
	var rocket := g.spawn(s, "rocket", b.pos - Vector2(0, 105))
	g.refresh(s, true)
	s.orders.change("auto/toggle")
	s.orders.change("auto/fill")
	g.update(5)
	check(b.garrison == [rifle.id, rocket.id] and not engineer.inside, "Reserve automatic seats for armed squads")
