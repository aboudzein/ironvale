extends "res://tests/skirmish_signals_test.gd"
const Projects = preload("res://game/catalogs/projects.gd")
const Sight = preload("res://game/skirmish/fog.gd")


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for owner in ["player", "rival"]:
		_projects(owner)
	print("Skirmish projects: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _projects(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	s.credits = 30000
	s.alloy = 100
	var plants := []
	for i in 4:
		plants.append(g.structure(s, "power", CENTER + Vector2((i - 2) * 245, -400)))
	var lab := g.structure(s, "lab", CENTER)
	var second := g.structure(s, "lab", CENTER + Vector2(245, 0))
	var gun := g.structure(s, "mortar", CENTER - Vector2(245, 0))
	var mine := g.structure(s, "refinery", CENTER - Vector2(490, 0))
	var siege := g.spawn(s, "siege", CENTER + Vector2(490, 200))
	var rifle := g.spawn(s, "rifle", CENTER + Vector2(490, 400))
	var hp: int = rifle.hp
	siege.hp = 180
	for b in [lab, second]:
		for i in [2, 3]:
			b.raising = i
			g.finish_site(b)
	g.refresh(s, true)
	g.update(Game.TICK)
	Sight.remember(foe, gun)
	for pair in [["mining", "armor"], ["loaders", "ghost"], ["grid", "barrels"]]:
		check(s.research(lab.id, pair[0]) == "" and s.research(second.id, pair[0]) != "", "No duplicate project")
		check(s.research(second.id, pair[1]) == "", "Second Lab unlocks the other choice")
		for b in [lab, second]:
			b.research = 1.0 - Game.TICK / Projects.seconds(b.project)
		g.update(Game.TICK)
		check(pair[0] in s.researched and pair[1] in s.researched, "Both finish")
	check(siege.max_hp == 432 and siege.hp == 216 and rifle.hp == hp, "Armor preserves health ratio on vehicles alone")
	check(mine.stats.load == 113 and mine.stats.alloy == 4 and g.find(mine.truck).max_hp == 180, "Ore load and truck armor")
	check(is_equal_approx(gun.stats.interval, 3.3 * 0.85) and is_equal_approx(siege.interval, 1.9 * 0.85), "Autoloaders")
	check(gun.stats.range == 874 and is_equal_approx(siege.range, 517.5), "Long Barrels")
	check(foe.scouted[gun.id].stats.range == 760 and foe.scouted[gun.id].stats.interval == 3.3, "Research hidden under fog")
	check(g.spawn(s, "tank", CENTER - Vector2(490, 200)).hp == 342, "Armor for reinforcements")
	g.refresh(s, true)
	s.refit(siege.id)
	g.update(4)
	check(is_equal_approx(siege.range, 450 * 1.1 * 1.15), "Refit preserves project bonuses")
	Sight.remember(foe, gun)
	for b in plants:
		s.switch(b.id)
	var extra := g.structure(s, "tesla", CENTER - Vector2(245, 200))
	g.refresh(s, true)
	check(extra.working and gun.working and s.supply < s.demand and s.dark, "Guns stay on after power cuts")
	check(s.sell(lab.id) == "" and s.researched.size() == 6, "Finished projects outlive the Lab")
	g.update(Game.TICK)
	var site := g.structure(s, "mortar", CENTER + Vector2(490, 0), 0.0, false)
	s.projects.append([site.id])
	g.refresh(s, true)
	var raw := Save.capture(g)
	var saved := Save.restore(raw)
	check(saved != null and Save.capture(saved) == raw, "Project save round trip")
	if saved:
		check(site.stats.range == 874 and saved.find(site.id).stats == site.stats
				and saved.find(site.id).applied == site.applied, "Unfinished guns keep research on load")
		check(saved.enemy(owner).scouted[gun.id].stats.range == 874 and saved.find(siege.id).max_hp == 432
				and saved.find(siege.id).range == siege.range, "Observed stats and refits survive")
