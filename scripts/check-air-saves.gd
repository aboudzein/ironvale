extends "res://tests/skirmish_air_test.gd"
## godot --headless --path native --script "$PWD/scripts/check-air-saves.gd" -- [first seed] [number of matches]
## Open a binary checkpoint every second. Vary pad losses, timing, destinations
## and orders across runs, and retain the original match after each checkpoint.


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	var args := OS.get_cmdline_user_args()
	var first := int(args[0]) if args else 1
	var count := int(args[1]) if args.size() > 1 else 200
	var seen := {}
	var opened := 0
	for seed_value in range(first, first + count):
		var f := _base("player" if seed_value % 2 else "rival")
		var g: Game = f.g
		var s = f.s
		var b: Dictionary = f.b
		g.rng.seed = seed_value
		b.raising = 3
		g.finish_site(b)
		var foe := g.enemy(s.id)
		var target := g.structure(foe, "factory", AT + Vector2(1000, 0))
		g.spawn(s, "scout", target.pos + Vector2(450, 0))
		for kind in ["jet", "jet", "gunship", "drone"]:
			b.booked.append(Pads.available(b))
			Pads.roll(g, s, b, kind)
		g.refresh(s, true)
		g.refresh(foe, true)
		g._observe()
		s.declare_war()
		s.train(b.id, "drone")
		var loss := g.rng.randi_range(8, 66)
		for second in 70:
			if second == 4:
				s.strike(target.pos)
				s.attack([b.pads[2]], target.id)
				s.patrol([b.pads[3]], AT, target.pos)
			if second == loss:
				Weapon.hit(g, b, b.max_hp, foe.hq)
				Weapon.resolve(g)
			elif second > 8 and second % 4 == 0 and s.aircraft:
				var u: Dictionary = s.aircraft[g.rng.randi_range(0, s.aircraft.size() - 1)]
				var goal := Terrain.WORLD * Vector2(g.rng.randf(), g.rng.randf())
				match g.rng.randi_range(0, 5):
					0: s.move([u.id], goal)
					1: s.patrol([u.id], goal, AT)
					2: s.home([u.id])
					3: s.attack([u.id], target.id)
					4: s.switch(b.id)
					5: s.guard([u.id], goal)
			g.update(1)
			g.events.clear()
			for u in s.aircraft:
				seen[u.flight] = true
				if u.run:
					seen["pass"] = true
			var data := Save.capture(g)
			var copy := Save.restore(bytes_to_var(var_to_bytes(data)))
			if not copy or Save.capture(copy) != data:
				push_error("Checkpoint failed at seed %d, second %d" % [seed_value, second + 1])
				quit(1)
				return
			opened += 1
	print("Seeds %d through %d. Opened %d checkpoints. States %s" % [first, first + count - 1, opened, seen.keys()])
	quit()
