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
