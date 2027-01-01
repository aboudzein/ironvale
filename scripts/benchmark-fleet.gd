extends "benchmark-air.gd"
## Run with scripts/benchmark-sea.sh fleet for a tick-by-tick comparison
## of the same 60-aircraft battle as benchmark-frames.gd.
const Stage = preload("res://tests/support/stage.gd")


func _initialize() -> void:
	var games := []
	for source in [load("res://released/stage.gd"), Stage]:
		var stage = source.new("highland-reach", Vector2(2140, 1450))
		stage.battlefield()
		stage.explore("player")
		stage.scramble(60, Vector2(-900, 0))
		stage.open(true)
		games.append(stage.game)
	var times := [[], []]
	var cpu := [[], []]
	var plans := [[], []]
	var plan_cpu := [[], []]
	for tick in 1800:
		for offset in 2:
			var k := (tick + offset) % 2
			var g = games[k]
			var dirty: bool = g.fleet.dirty
			var used := _cpu()
			var start := Time.get_ticks_usec()
			g.update(g.TICK)
			var elapsed := Time.get_ticks_usec() - start
			var work := _cpu() - used
			times[k].append(elapsed)
			cpu[k].append(work)
			if dirty:
				plans[k].append(elapsed)
				plan_cpu[k].append(work)
		if not _same(games[0], games[1]):
			push_error("Battle diverged at tick %d" % (tick + 1))
			quit(1)
			return
		for g in games:
			g.events.clear()
	print("Matched 1800 ticks, ", games[0].units.size(), " units, ", games[0].structures.size(), " sites left")
	for i in 2:
		var label := "0.13" if i == 0 else "0.14"
		_summary(label, times[i])
		_summary(label + " dirty at tick start", plans[i])
		if cpu[i].max() > 0:
			_summary(label + " CPU", cpu[i])
			_summary(label + " dirty at tick start CPU", plan_cpu[i])
	quit()


func _same(a, b) -> bool:
	if a.trucks != b.trucks or a.events != b.events or a.phase != b.phase or a.fleet.dirty != b.fleet.dirty:
		return false
	for side in a.sides:
		var other = b.side(side.id)
		if side.deposits != other.deposits or side.credits != other.credits or side.alloy != other.alloy:
			return false
	return true
