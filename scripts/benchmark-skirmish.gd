extends SceneTree
## Run with godot --headless --path native --script "$PWD/scripts/benchmark-skirmish.gd"
## Synthetic close combat. Give targets enough health to hold the population
## constant throughout the sample. Setup, deployment and event draining excluded.
const Game = preload("res://game/skirmish/skirmish.gd")
const Terrain = preload("res://game/terrain.gd")


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	var g := Game.new()
	for s in g.sides:
		var sign_x := 1 if s == g.player else -1
		var home: Vector2 = g.find(s.hq).pos
		for i in 60 - s.buildings.size():
			var offset := Vector2(i % 10 - 5, 2 + floori(i / 10.0)) * 220 / Terrain.GROUND
			g.structure(s, "power" if i % 5 == 0 else "cannon", home + offset)
		for i in 299:
			var offset := Vector2(sign_x * (55 + (i % 5) * 30), (floori(i / 5.0) - 30) * 66)
			var u := g.spawn(s, ["scout", "tank", "siege"][i % 3],
					Vector2(8060, 3660) + offset / Terrain.GROUND)
			u.hp = 100000
			u.max_hp = u.hp
			u.cooldown = (i % 30) * g.TICK
		g.refresh(s, true)
	g.player.declare_war()
	var samples := PackedInt64Array()
	for i in 660:
		var start := Time.get_ticks_usec()
		g.update(Game.TICK)
		var elapsed := Time.get_ticks_usec() - start
		if i >= 60:
			samples.append(elapsed)
		g.events.clear()
	samples.sort()
	print("Skirmish: %d units, %d buildings, %d ticks. Median %.3f ms, p95 %.3f ms, max %.3f ms" % [
		g.units.size(), g.structures.size(), samples.size(), samples[299] / 1000.0,
		samples[569] / 1000.0, samples[-1] / 1000.0])
	quit(0 if g.units.size() == 600 and g.structures.size() == 120 else 1)
