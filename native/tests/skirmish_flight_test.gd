extends "res://tests/skirmish_sorties_test.gd"


func _initialize() -> void:
	for file in ["res://maps/twin-lakes.json", "../examples/maps/foundry-plains.json", "res://maps/highland-reach.json"]:
		var path: String = file if file.begins_with("res://") else ProjectSettings.globalize_path("res://") + file
		Terrain.use_map(Terrain.parse(FileAccess.get_file_as_string(path)))
		_edges()
	for state in ["moves", "falls", "lands", "hidden"]:
		_contact(state)
	_split()
	_close_turns()
	_impacts()
	print("Skirmish flight: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _edges() -> void:
	var g := Game.new({}, Rules.IDLE, true)
	var s := g.player
	var center := Terrain.WORLD / 2
	g.structure(s, "hq", center)
	g.structure(g.rival, "hq", center + Vector2(500, 0))
	var goals := []
	for x in [0.0, 0.5, 1.0]:
		for y in [0.0, 0.5, 1.0]:
			if x != 0.5 or y != 0.5:
				goals.append(Terrain.WORLD * Vector2(x, y))
	# More than one bucket, including cells on the inclusive WORLD boundary.
	for p in goals:
		for j in 5:
			g.spawn(s, "drone", p)
	g.refresh(s, true)
	for p in goals:
		check(s.sees(p) and s.intel.known(p) and s.sky.first(p, 1).get("pos") == p, "Visible and indexed at %s" % p)
		var u := g.spawn(s, "jet", p.lerp(center, 0.12))
		Game.Flight._plan(u, p)
		g.events.clear()
		for i in 900:
			if not u.run:
				Game.Flight._line_up(g, u)
			else:
				Game.Flight._pass(g, u)
			if not Terrain.inside(u.pos) or u.retreating:
				break
		var bombs := g.events.filter(func(e): return e.type == "shot")
		check(bombs.size() == 6 and absf(Terrain.distance(bombs[0].to, bombs[5].to) - 160) < 0.1, "Release line at " + str(p))
		check(Terrain.inside(u.pos) and u.retreating and bombs.size() == 6 and bombs.all(
			func(e): return Terrain.inside(e.to) and Terrain.inside(e.from)), "Complete pass at " + str(p))


func _contact(state: String) -> void:
	var f := _base("player")
	var g: Game = f.g
	var jet := _parked(f, "jet")
	var pos := AT + Vector2(1900, 0)
	var t: Dictionary
	if state == "lands":
		var field := g.structure(g.rival, "airfield", pos)
		t = _parked({"g": g, "s": g.rival, "b": field}, "drone")
	else:
		t = g.spawn(g.rival, "tank", pos)
	var eye := g.spawn(g.player, "drone", pos)
	for s in g.sides:
		g.refresh(s, true)
	g.player.declare_war()
	check(not g.player.attack([jet.id], t.id), "Target before it " + state)
	g.update(0.5)
	check(jet.order.has("start") and not jet.run, "Lining up")
	match state:
		"falls":
			Weapon.hit(g, t, t.hp, jet.id)
			Weapon.resolve(g)
		"hidden":
			g.remove(eye)
			g.refresh(g.player, true)
			t.pos += Vector2(850, 0)
			g.refresh(g.rival, true)
		"lands":
			# The designated aircraft takes off under fog and is on
			# final approach when the jet regains sight.
			g.remove(eye)
			g.refresh(g.player, true)
			Pads.launch(g, t)
			t.height = 1.0
			t.flight = "landing"
	for i in 900:
		if state == "moves":
			t.pos = pos + Vector2.from_angle(i * 0.018) * 125
		g.update(Game.TICK)
		if jet.flight == "parked":
			break
	var bombs := g.events.filter(func(e): return e.type == "shot" and e.kind == "bomb")
	check(jet.flight == "parked" and (not bombs or bombs.size() == 6), "Go home after target " + state)
	if state == "falls":
		check(not bombs, "Visible loss aborts the attack")
	if state == "hidden":
		check(bombs.all(func(e): return Terrain.distance(e.to, pos) < 81), "Never track a hidden target")


func _split() -> void:
	var f := _base("player")
	var g: Game = f.g
	var u := _parked(f, "jet")
	var ground := g.find(g.player.vanguard)
	g.refresh(g.player, true)
	var goal: Vector2 = ground.pos + Vector2(100, 0)
	check(not g.player.move([ground.id], goal), "Ground formation")
	var path: Array = ground.path.duplicate()
	check(not g.player.move([u.id, ground.id], goal) and ground.path == path and u.order.pos == goal, "Ground formation ignores aircraft")
	var engineer := g.spawn(g.player, "engineer", AT - Vector2(200, 0))
	u.hp -= 10
	check(g.player.mend([engineer.id], u.id) != "" and g.player.mend([u.id], ground.id) != "", "No engineer service for aircraft")
	check(g.player.refit(u.id) != "" and g.player.capture([u.id], g.rival.hq) != "", "No aircraft refits or capture")


func _impacts() -> void:
	var f := _base("player")
	var g: Game = f.g
	_expand(f)
	var jet := _parked(f, "jet")
	var drone := _parked(f, "drone")
	var guard := g.structure(g.rival, "skyguard", AT + Vector2(1000, 0))
	for s in g.sides:
		g.refresh(s, true)
	g.player.declare_war()
	Pads.launch(g, jet)
	jet.height = 1.0
	jet.pos = guard.pos - Vector2(250, 0)
	jet.order = {"type": "guard", "pos": jet.pos, "target": 0}
	Pads.launch(g, drone)
	drone.flight = "landing"
	drone.height = Game.TICK
	Weapon._fire(g, guard, jet, guard.stats, false)
	g.shots[0].pos = jet.pos
	var bomb := Weapon._shot(g, jet, "bomb", jet.pos, guard, Game.TICK).duplicate()
	bomb.merge({"weapon": "bomb", "damage": 100, "splash": 55.0})
	g.shots.append(bomb)
	g.update(Game.TICK)
	check(jet.hp == 60 and guard.hp == guard.max_hp - 100 and drone.flight == "parked", "Impacts and touchdown in one tick")
	check(not g.player.train(f.b.id, "drone"), "Book a pad on the same tick")
	_twin(g, "bomb, missile, touchdown and booking")


func _close_turns() -> void:
	var g := Game.new()
	var longest := 0
	for distance in [50, 250, 350, 499, 500]:
		for i in 16:
			var u := g.spawn(g.player, "jet", AT, i * TAU / 16)
			u.height = 0.0
			Game.Flight._plan(u, AT + Vector2(distance, 0))
			var smooth := true
			for tick in 240:
				var p: Vector2 = u.pos
				var angle: float = u.angle
				u.height = minf(1.0, u.height + 1.0 / 90)
				Game.Flight._line_up(g, u)
				var step := Terrain.distance(p, u.pos)
				var change := absf(angle_difference(angle, u.angle))
				# A chord is slightly shorter than the arc it spans.
				if step <= 0 or step > u.speed * Game.TICK + 0.01 or change * u.turn > step + 0.01:
					smooth = false
				if u.run:
					longest = maxi(longest, tick + 1)
					break
			check(smooth and u.run and absf(angle_difference(u.angle,
				((u.run.to - u.run.from) * Terrain.GROUND).angle())) < 0.001,
				"Join the pass in motion at %d from heading %d" % [distance, i])
	print("Longest close approach in 80 turns: %d ticks" % longest)
