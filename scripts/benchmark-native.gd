extends SceneTree
## Headless component timings. Run against the same script and editor build
## when comparing game revisions. These workloads do not measure frame rate.
const Army = preload("res://game/army.gd")
const Mission = preload("res://game/mission.gd")
const Nav = preload("res://game/navigation.gd")
const Recon = preload("res://game/recon.gd")
const Terrain = preload("res://game/terrain.gd")
const Waves = preload("res://game/waves.gd")
const Map = preload("res://maps/highland-reach.json")
const DT := Mission.TICK
const WARMUP := 2
const SAMPLES := 15


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(Map.data))
	print("Godot ", Engine.get_version_info().string, " / ", OS.get_processor_name())
	_wave()
	print("N,march_us,scout_us,distant_us,engaged_us,all_scout_us,rebuild_us")
	for n in [22, 100, 250, 500, 1000]:
		_measure(n)
	quit()


func _wave() -> void:
	var game := Mission.new({}, Mission.IDLE, true)
	game.wave = 12
	game._stage()
	game.start_wave()
	var samples := []
	var peak := 0
	for i in 3600:
		if game.phase != "combat":
			break
		peak = maxi(peak, game.enemies.size())
		var start := Time.get_ticks_usec()
		game.update(DT)
		samples.append(Time.get_ticks_usec() - start)
		game.events.clear()
	samples.sort()
	print("Stock wave 12, no orders, ticks=%d peak=%d median_us=%d p95_us=%d" % [
		samples.size(), peak, samples[samples.size() / 2], samples[floori(0.95 * samples.size())]])


func _median(samples: Array) -> int:
	samples.sort()
	return samples[samples.size() / 2]


func _measure(n: int) -> void:
	var column := []
	var distant := Army.new()
	var engaged := Army.new()
	for i in n:
		var unit: Dictionary = Waves.UNITS[["S", "T", "H"][i % 3]].duplicate()
		var p := Vector2(320 + (i % 40) * 81, 530 + (i / 40) * 55)
		var goal := p + Vector2(2800, (i % 7 - 3) * 200)
		unit.merge({
			"id": i + 1, "pos": p, "path": [goal], "distance": Terrain.distance(p, goal),
			"angle": 0.0, "slow": 0.3 if i % 11 == 0 else 0.0, "hp": 100,
			"action": "deploy" if i % 17 == 0 else "advance",
		})
		column.append(unit)
		var kind: String = ["scout", "tank", "siege"][i % 3]
		distant.units.append(Army._make(kind, i, p + Vector2(7180, 1870), 0.0))
		engaged.units.append(Army._make(kind, i, p + Vector2(80, 35), 0.0))
	var intel := Recon.new()
	intel.rebuild([], [], Terrain.TANK_START, distant.units)
	var moving := distant.units.duplicate(true)
	var group_sight := Recon.new()
	group_sight.rebuild([], [], Terrain.TANK_START, moving)
	var all_scout := []
	var rebuild := []
	var march := []
	var scout := []
	var misses := []
	var hits := []
	for sample in WARMUP + SAMPLES:
		# Reset the close fight outside the timer so every weapon is ready.
		var targets := column.duplicate(true)
		for unit in engaged.units:
			unit.cooldown = 0.0
		distant.units[0].pos.x += Recon.CELL
		var start := Time.get_ticks_usec()
		Nav.march(column, DT)
		var moved := Time.get_ticks_usec()
		intel.scout(Terrain.TANK_START, distant.units)
		var revealed := Time.get_ticks_usec()
		distant.step(DT, true, column, [])
		var searched := Time.get_ticks_usec()
		engaged.step(DT, true, targets, [])
		var fired := Time.get_ticks_usec()
		# Stress the opposite case. Every observer crosses a cell together.
		for unit in moving:
			unit.pos.x += Recon.CELL
		var crossing := Time.get_ticks_usec()
		group_sight.scout(Terrain.TANK_START, moving)
		var refreshed := Time.get_ticks_usec()
		group_sight.rebuild([], [], Terrain.TANK_START, moving)
		var rebuilt := Time.get_ticks_usec()
		if sample < WARMUP:
			continue
		march.append(moved - start)
		scout.append(revealed - moved)
		misses.append(searched - revealed)
		hits.append(fired - searched)
		all_scout.append(refreshed - crossing)
		rebuild.append(rebuilt - refreshed)
	print("%d,%d,%d,%d,%d,%d,%d" % [
		n, _median(march), _median(scout), _median(misses), _median(hits), _median(all_scout), _median(rebuild)])
