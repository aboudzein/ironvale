extends SceneTree
## Run with godot --headless --path native --script "$PWD/scripts/benchmark-skirmish.gd"
## Synthetic close combat. Give targets enough health to hold the population
## constant throughout the sample. Setup, deployment and event draining excluded.
const Load = preload("skirmish-load.gd")
const Game = preload("res://game/skirmish/skirmish.gd")
const Terrain = preload("res://game/terrain.gd")


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	var g := Game.new({"commander": false})
	if not Load.deploy(g):
		quit(1)
		return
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
	quit(0 if Load.valid(g) else 1)
