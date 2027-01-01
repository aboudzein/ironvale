extends "res://tests/skirmish_signals_test.gd"
const THIRD := {
	"reactor": [2000, -400, "power", "lab"],
	"satellite": [2000, 60, "scan", "lab"],
	"silo": [5000, 80, "silo", "satellite"],
	"bastion": [3000, 70, "bastion", "lab"],
	"interceptor": [1500, 35, "intercept", "lab"],
}


func _initialize() -> void:
	for kind in Game.Buildings.ids():
		var spec := Game.Buildings.spec(kind)
		check(spec.name and spec.text and spec.facts and spec.adds.size() == 3, "Card for " + kind)
		if kind in THIRD:
			var expected: Array = THIRD[kind]
			check(spec.price == expected[0] and spec.power == expected[1] and spec.jobs.has(expected[2])
					and spec.needs == [expected[3]], "Rules for " + kind)
	var g := Game.new({"commander": false})
	for s in g.sides:
		check(not s.countdowns() and not s.missiles() and not s.scans() and not s.domes() and not s.craters(), "Quiet start")
	for s in g.sides:
		_third(g, s)
	Terrain.use_map(Terrain.decode(preload("res://tests/fixtures/bay.json").data))
	for owner in ["player", "rival"]:
		_catalog(owner)
	print("Every building: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _third(g: Game, s) -> void:
	var home: Vector2 = g.find(s.hq).pos
	for kind in THIRD:
		check(s.missing(kind) == [THIRD[kind][3]], "Prerequisite for " + kind)
	s.credits = 50000
	g.structure(s, "lab", home + Vector2(0, 200))
	g.refresh(s, true)
	for kind in THIRD:
		var site := Vector2.INF
		for i in 240:
			var p := home + Vector2.from_angle(i * TAU / 48) * (580 - floori(i / 48.0) * 75) / Terrain.GROUND
			if not s.problem(kind, p):
				site = p
				break
		check(site.is_finite() and not s.place(kind, site), "Place %s for %s" % [kind, s.id])
		if not site.is_finite():
			continue
		var b: Dictionary = s.buildings.back()
		check(b.id in s.caught(site, 0) and not b.ready and b not in g.shooters, "Site for " + kind)
		b.work = 1.0
		Game.Builders.step(g, s)
		check(b.ready and b not in g.shooters, "Finish " + kind)


# The catalog drives the same command sequence for new jobs and pack
# buildings. Only headquarters (already standing) and site geometry differ.
func _catalog(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	s.credits = 1000000
	s.alloy = 10000
	for i in s.intel.coverage.size():
		s.intel._remembered[i] = s.intel.MEMORY
		s.intel.coverage[i] = mini(s.intel.coverage[i], s.intel.MEMORY)
	s.intel.revision += 1
	s.orders.rebuild = true
	s.orders.enabled = true
	var needed := ["reactor", "yard", "district"]
	for kind in Game.Buildings.ids():
		for need in Game.Buildings.spec(kind).needs:
			if need not in needed and need != "hq":
				needed.append(need)
	# Build a support base, leaving the southern end for the test site.
	var used := 0
	for kind in needed:
		var p := Vector2(260 + used % 5 * 270, 240 + floori(used / 5.0) * 260)
		if kind == "shipyard":
			p = Vector2(1740, 2100)
		else:
			used += 1
		var fixture := g.structure(s, kind, p)
		fixture.raising = 2
		g.finish_site(fixture)
		fixture.raising = 3
		g.finish_site(fixture)
	g.refresh(s, true)
	for kind in Game.Buildings.ids():
		if kind != "hq":
			_lifetime(g, s, kind)
	var hq := g.find(s.hq)
	_levels(g, s, hq)
	Weapon.hit(g, hq, hq.hp, g.enemy(owner).hq)
	Weapon.resolve(g)
	check(g.finished() and (g.phase == "won") == (owner == "rival"), "HQ decides victory for " + owner)


func _finish(g: Game, s, b: Dictionary, label: String) -> void:
	var ticks := ceili(Game.Buildings.seconds(b.kind, b.raising) * 60 / s.rate - 1e-8)
	for i in ticks - 1:
		Game.Builders.step(g, s)
	check(b.raising != 0 and b.work < 1, "Still building " + label)
	Game.Builders.step(g, s)
	check(b.ready and b.working and not b.raising, "Working on schedule " + label)


func _lifetime(g: Game, s, kind: String) -> void:
	var spec := Game.Buildings.spec(kind)
	var label: String = s.id + " " + kind
	var pos: Vector2 = {"shore": Vector2(1740, 2900), "deposit": Terrain.DEPOSITS[2],
			"coast": Vector2(1600, 2920)}.get(spec.get("site", ""), Vector2(710, 3090))
	var before: int = s.credits
	var problem: String = s.place(kind, pos)
	check(not problem, "Place %s %s" % [label, problem])
	if problem:
		return
	var site: Dictionary = s.buildings.back()
	check(s.credits == before - spec.price and not site.ready, "Price " + label)
	for i in 4:
		Game.Builders.step(g, s)
	Weapon.hit(g, site, 10, g.enemy(s.id).hq)
	check(site.hp == site.max_hp - 10 and not s.cancel(site.id) and not g.find(site.id)
			and s.credits < before and s.credits > before - spec.price, "Attack and cancel " + label)
	check(not s.orders.plan(kind, pos), "Plan " + label)
	s.orders._city(true)
	var b: Dictionary = s.buildings.back()
	check(b.kind == kind and b.raising == 1, "Build by standing order " + label)
	if b.kind != kind or not b.raising:
		return
	_finish(g, s, b, label)
	_levels(g, s, b)
	check(not s.switch(b.id) and not b.working and b.why != "", "Off " + label)
	check(not s.switch(b.id) and b.working, "Back on " + label)
	if b.jobs.has("shield"):
		b.charge = 0
	Weapon.hit(g, b, floori(b.hp * 0.8), g.enemy(s.id).hq)
	var hurt: int = b.hp
	check(hurt < b.max_hp / 4 and not s.repair(b.id), "Burn and request repair " + label)
	Game.Mend.step(g, s)
	check(b.hp > hurt, "Crew repairs " + label)
	Weapon.hit(g, b, b.hp, g.enemy(s.id).hq)
	Weapon.resolve(g)
	check(not g.find(b.id) and s.orders.plans.any(func(p): return p.get("ruin") == b.id), "Fall and mark " + label)
	for ruin in g.ruins:
		ruin.burn = 0
	s.orders._city(true)
	var replacement: Dictionary = s.buildings.back()
	check(replacement.kind == kind and replacement.pos == b.pos and replacement.raising == 1, "Rebuild " + label)
	if replacement.raising:
		s.cancel(replacement.id)


func _levels(g: Game, s, b: Dictionary) -> void:
	var label: String = s.id + " " + b.kind
	var spec := Game.Buildings.spec(b.kind)
	for level in [2, 3]:
		var old: Dictionary = b.stats
		# The starting base may already contain an older copy. Upgrade
		# those first, in the order a standing order actually uses.
		s.orders.levels[b.kind] = level
		for i in s.buildings.size():
			if b.raising:
				break
			s.orders._city(true)
			while not b.raising and s.active:
				Game.Builders.step(g, s)
		check(b.raising == level, "Upgrade by standing order " + label)
		if not b.raising:
			return
		Game.Builders.step(g, s)
		check(b.working and b.level == level - 1 and b.stats == old, "Keep working " + label)
		if level == 2:
			var copy := Save.restore(Save.capture(g))
			check(copy != null and copy.find(b.id).work == b.work and copy.find(b.id).raising == level, "Resume " + label)
		while b.raising:
			Game.Builders.step(g, s)
		check(b.level == level and b.stats == Game.Buildings.stats(b.kind, level) and b.max_hp > old.health
				and not spec.adds[level - 1].is_empty(), "Level %d %s" % [level, label])
	s.orders.levels[b.kind] = 1
	check(s.upgrade(b.id) != "", "Maximum " + label)
	if b.jobs.has("weapon"):
		check(b in g.shooters and b.stats.damage > 0 and b.stats.range > 0, "Gun " + label)
	if b.jobs.has("produce"):
		var kind: String = b.stats.units[0]
		check(not s.train(b.id, kind), "Queue " + label)
		Game.Produce.step(g, b)
		_resume_job(g, b, "progress")
		check(b.progress[0] > 0 and not s.untrain(b.id), "Production " + label)
	if b.jobs.has("power"):
		check(s.supply >= -b.stats.power, "Supply " + label)
	if b.jobs.has("income"):
		check(s.tax >= b.stats.income, "Income " + label)
	if b.jobs.has("crew"):
		check(s.crew_total >= b.stats.crew, "Housing " + label)
	if b.jobs.has("shield"):
		check(b in s.shields and b.charge == b.stats.shield, "Shield " + label)
	if b.jobs.has("radar"):
		check(b in s.radars, "Radar " + label)
	if b.jobs.has("veil"):
		check(b in s.veils, "Veil " + label)
	if b.jobs.has("research"):
		var project: String = b.stats.projects[0]
		check(not s.research(b.id, project), "Begin project " + label)
		Game.Research.step(g, b)
		_resume_job(g, b, "research")
		check(b.research > 0 and not s.abandon(b.id), "Research " + label)
	if b.jobs.has("hack"):
		check(not s.recruit(b.id) and s.hackers.back().seat == b.id, "Staff " + label)
		check(not s.dismiss(s.hackers.back().id), "Dismiss " + label)
	if b.jobs.has("truck") or b.jobs.has("trade"):
		g.fleet.discover(g)
		g.fleet.plan(g)
		if b.jobs.has("truck"):
			check(g.find(b.truck).get("home") == b.id, "Hauler " + label)
			_resume_job(g, b, "truck")
		else:
			check(not s.trade(b.id, "sell") and b.freight.size() == b.stats.trucks, "Trade " + label)
			_resume_job(g, b, "freight")
	if b.jobs.has("builders"):
		check(s.builders_total >= b.stats.builders and s.rate >= b.stats.get("rate", 1), "Crew " + label)
	if b.jobs.has("garrison"):
		var u := g.spawn(s, "rifle", b.pos + Vector2(b.radius + 28, 0))
		g.refresh(s, true)
		check(not s.enter([u.id], b.id), "Enter " + label)
		Game.Movement.step(g, u, {})
		Game.Garrison.arrive(g, u)
		_resume_job(g, b, "garrison")
		check(u.inside == b.id and not s.leave(b.id), "Leave " + label)
		g.remove(u)
		g.refresh(s, true)
	if b.jobs.has("mend") and not b.jobs.has("pads"):
		var u := g.spawn(s, "tank", b.pos + Vector2(b.radius + 70, 0))
		g.refresh(s, true)
		u.hp -= 10
		Game.Mend.step(g, s)
		check(u.hp > u.max_hp - 10, "Service " + label)
		g.remove(u)
		g.refresh(s, true)


func _resume_job(g: Game, b: Dictionary, key: String) -> void:
	var copy := Save.restore(Save.capture(g))
	check(copy != null and copy.find(b.id)[key] == b[key], "Resume %s for %s" % [key, b.kind])
