extends "res://tests/skirmish_match_test.gd"
## Both sides spend through the public commands. The same defender
## faces ground armor in one match, a fleet in the next. Both headquarters lie just out
## of a Frigate's reach, so the fleet has to develop Long Barrels first.
const Sound = preload("res://maps/kestrel-sound.json")


class Fleet extends Scripted:
	var issue := ""
	var armed := false

	func _init(home: Vector2) -> void:
		super(home, false)
		plan = ["power", "radar", "district", "district", "district"]

	func tick(g, s) -> void:
		ticks += 1
		if g.tick % 60 != 1:
			return
		var home: Vector2 = g.find(s.hq).pos
		if ticks == 1:
			apron = g.find(s.vanguard).pos
			s.move([s.vanguard], objective)
		if not goal:
			for b in s.scouted.values():
				if b.kind == "hq":
					goal = b.id
		if goal and not returned and s.vanguard:
			returned = not s.move([s.vanguard], home)
		var yard := {}
		var lab := {}
		for b in s.buildings:
			if b.kind == "shipyard":
				yard = b
			elif b.kind == "lab":
				lab = b
		if not s.builders_used:
			# The returning scout charted a radar site covering the
			# headquarters. Long-range fire needs a current contact.
			if goal and not s.detected(objective) and s.credits >= Buildings.price("radar"):
				for i in 32:
					var p := objective + Vector2.from_angle(TAU * i / 32) * 1750 / Terrain.GROUND
					if not s.place("radar", p):
						return
			if plan:
				_build(s, home)
			elif not yard:
				for p in [Vector2(6300, 5920), Vector2(6550, 5900), Vector2(6070, 5900)]:
					issue = s.place("shipyard", p)
					if not issue:
						break
			elif yard.level < 3:
				issue = s.upgrade(yard.id)
			elif not lab:
				if s.credits >= Buildings.price("power") + Buildings.price("lab"):
					plan = ["power", "lab"]
			elif lab.level < 3:
				issue = s.upgrade(lab.id)
		if lab and lab.working and lab.level == 3 and s.boost("barrels") == 1.0:
			s.research(lab.id, "barrels")
		if not yard or not yard.working or yard.level < 3:
			return
		if s.ships.size() < 6 and not yard.queue:
			s.rally(yard.id, Vector2(6150, 5050))
			issue = s.train(yard.id, "frigate")
		if s.ships.size() < 6 or not goal or armed or s.boost("barrels") == 1.0:
			return
		s.declare_war()
		issue = s.attack(s.ships.map(func(u): return u.id), goal)
		armed = not issue


func _initialize() -> void:
	var map := Terrain.decode(Sound.data)
	Terrain.use_map(map)
	_sea()
	_play(map)
	print("Kestrel matches: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _sea() -> void:
	var g := Game.new({"seed": 2, "rival_size": "large"})
	var fleet := Fleet.new(g.find(g.player.hq).pos)
	g.rival.commander = fleet
	g.player.commander = Scripted.new(g.find(g.rival.hq).pos, false)
	var launches := 0
	var last_hit := 0
	for minute in 40:
		g.update(60)
		for e in g.events:
			if e.type == "launched":
				launches += 1
			if e.type == "hit" and e.id == g.player.hq:
				last_hit = e.from
		g.events.clear()
		if g.finished():
			break
	if g.phase == "lost" and launches >= 6 and g.find(last_hit).get("kind") == "frigate":
		passed += 1
	else:
		failed += 1
		push_error("Unresolved sea match: " + fleet.issue)
	print("Kestrel sea %s after %.2fs, %d launches" % [g.phase, g.time, launches])
