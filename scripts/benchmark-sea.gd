extends "benchmark-air.gd"
## Measure the same 600 ground units and 120 buildings in both games.
## Prime the grids before timing a long shared detour around the islands.


func _initialize() -> void:
	var previous = load("res://released/skirmish/skirmish.gd")
	var land = load("res://released/terrain.gd")
	var map := Terrain.decode(preload("res://maps/highland-reach.json").data)
	Terrain.use_map(map)
	land.use_map(map)
	var samples := [[], []]
	var cpu := [[], []]
	for run in 3:
		var games := [previous.new({"commander": false}), Game.new({"commander": false})]
		for g in games:
			if not Load.deploy(g):
				quit(1)
				return
		for tick in 660:
			for offset in 2:
				var k := (run + offset + tick) % 2
				var used := _cpu()
				var start := Time.get_ticks_usec()
				games[k].update(Game.TICK)
				var elapsed := Time.get_ticks_usec() - start
				if tick >= 60:
					samples[k].append(elapsed)
					cpu[k].append(_cpu() - used)
				games[k].events.clear()
		for g in games:
			if not Load.valid(g):
				quit(1)
				return
	for i in 2:
		var label := "0.13" if i == 0 else "0.14"
		_summary(label, samples[i])
		if cpu[i].max() > 0:
			_summary(label + " CPU", cpu[i])
	_sound()
	quit()


func _sound() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/kestrel-sound.json").data))
	var g := Game.new({"commander": false})
	var group := []
	for i in 20:
		var p := Vector2(3500, 3500) + Vector2(i % 4, i / 4) * 85 / Terrain.GROUND
		group.append(g.spawn(g.player, "boat", p).id)
	g.refresh(g.player, true)
	var samples := []
	var cpu := []
	for i in 61:
		var used := _cpu()
		var start := Time.get_ticks_usec()
		var issue := g.player.move(group, Vector2(9200, 4100))
		var elapsed := Time.get_ticks_usec() - start
		if issue:
			push_error(issue)
			quit(1)
			return
		if i:
			samples.append(elapsed)
			cpu.append(_cpu() - used)
	_summary("Kestrel, 20 boats", samples)
	if cpu.max() > 0:
		_summary("Kestrel, 20 boats CPU", cpu)
