extends SceneTree
## Round-trip a live simulation through the same Variant codec as a save slot.
const City = preload("res://game/city.gd")
const Mission = preload("res://game/mission.gd")
const Terrain = preload("res://game/terrain.gd")
const WaveSave = preload("res://game/wave_save.gd")
const FORWARD := Vector2(1010.25, 1240.5)
const EXTRAS := {"test.barrage": {"sprite": "missile", "damage": 40, "range": 500, "interval": 1.5}}
var passed := 0
var failed := 0


func _check(ok: bool, reason: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(reason)


func _initialize() -> void:
	for peaceful in [false, true]:
		_reinforcements(peaceful)
		_rockets(peaceful)
	_weapon_timing()
	_multi_front()
	_corruption()
	print("Wave saves: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _copy(g: Mission, extras := {}) -> Mission:
	var raw: Dictionary = bytes_to_var(var_to_bytes(City.capture(g)))
	var saved := City.restore(raw, extras)
	_check(saved != null, "Could not resume %s during %s" % ["No Rush" if g.no_rush else "Classic", g.phase])
	if saved:
		_check(saved.remaining == g.remaining and saved.enemies == g.enemies, "Changed enemy stats, order or wave count")
		_check(WaveSave.capture(saved) == WaveSave.capture(g), "Changed wave timing or weapon state")
	return saved


func _replay(g: Mission, saved: Mission, steps: Array) -> void:
	if not saved:
		return
	g.events.clear()
	for dt in steps:
		g.update(dt)
		saved.update(dt)
		_check(WaveSave.capture(g) == WaveSave.capture(saved) and g.events == saved.events, "Replay diverged after %s seconds" % dt)
		_check(g.credits == saved.credits and g.kills == saved.kills and g.hp == saved.hp and g.wave == saved.wave, "Rewards or damage changed")


func _reinforcements(peaceful: bool) -> void:
	var g := Mission.new({}, Mission.IDLE, peaceful)
	_copy(g)
	g.start_wave()
	g.strike(g.enemies[1].pos)
	g.update(0.402)
	_check(g.enemies.is_empty() and g.remaining == 6 and g._bank > 0, "Expected a gap between columns")
	var saved := _copy(g)
	if saved:
		_check(not saved.strike_ready and saved.strike(Terrain.START[0]) != "", "A spent strike came back")
	_replay(g, saved, [0.05, 0.7, 1.25, 3.75, 120.0])
	_check(g.wave == 2, "Expected the next convoy")
	_copy(g)


func _rockets(peaceful: bool) -> void:
	var g := Mission.new(EXTRAS, Mission.IDLE, peaceful)
	_check(g.build("test.barrage", FORWARD) == "" and g.upgrade(5) == "", "Prepare an upgraded extension launcher")
	g.start_wave()
	g.update(0.153)
	_check(g._combat._missiles.size() == 1 and g.buildings[5].cooldown > 0, "No pending rocket")
	_copy(g, EXTRAS)
	_check(g.sell(5) == "", "Sell the launcher in flight")
	_check(City.restore(City.capture(g), {}) == null, "Uninstalled launcher damage was trusted")
	var saved := _copy(g, EXTRAS)
	_replay(g, saved, [0.1, 0.11])
	_check(g.enemies[0].hp == 12 and g.enemies[1].hp == 32, "Rocket lost direct or splash damage")
	_replay(g, _copy(g, EXTRAS), [0.5, 6.25, 90.0])


func _weapon_timing() -> void:
	var g := Mission.new()
	g.build("tesla", FORWARD)
	g.start_wave()
	g.update(0.041)
	_check(g.enemies[0].slow > 0 and g.buildings[5].cooldown > 0, "Expected a live Tesla slowdown")
	_replay(g, _copy(g), [0.52, 0.41, 1.12])
	g = Mission.new()
	g.start_wave()
	g.update(5.1)
	_check(g._combat._tank_reload > 0, "Expected Vanguard to be reloading")
	_replay(g, _copy(g), [0.75, 0.05, 2.75])
	g = Mission.new()
	g.build("missile", FORWARD)
	g.start_wave()
	g.update(0.05)
	g.strike(g.enemies[1].pos)
	_check(g.enemies.is_empty() and g._combat._missiles.size() == 1, "Strike removed the incoming rocket")
	_replay(g, _copy(g), [0.3, 0.215])


func _multi_front() -> void:
	var g := Mission.new({}, Mission.IDLE, true)
	g.wave = 12
	g._stage()
	g.start_wave()
	g.update(4.205)
	_check(g.build("cannon", Vector2(1500, 1300)) == "", "Reroute a live attack")
	_replay(g, _copy(g), [0.012, 1.125, 2.25, 15.0])


func _corruption() -> void:
	var g := Mission.new()
	g.build("missile", FORWARD)
	g.start_wave()
	g.update(0.05)
	var checkpoint := WaveSave.capture(g)
	var target := Mission.new()
	target.build("missile", FORWARD)
	var before := WaveSave.capture(target)
	for patch in [{"phase": "lost"}, {"strike_ready": 1}, {"bank": NAN}, {"bank": Mission.TICK},
			{"bank": -1e-5}, {"deployed": 2}, {"deployed": 99}, {"next_id": 0},
			{"next_id": 200}, {"spawn_delay": 0.75}, {"cooldowns": []}, {"tank_reload": 1.0}]:
		var bad := checkpoint.duplicate(true)
		bad.merge(patch, true)
		_check(not WaveSave.restore(target, bad), "Invalid wave accepted %s" % patch)
	for patch in [{"id": checkpoint.enemies[1].id}, {"hp": 0}, {"hp": 81}, {"angle": INF},
			{"slow": 1.1}, {"distance": 1.0}, {"path": []}, {"path": [false]},
			{"path": [Terrain.ORE[0], Terrain.START[0]]}, {"pos": Terrain.START[0]}]:
		var bad := checkpoint.duplicate(true)
		bad.enemies[0].merge(patch, true)
		_check(not WaveSave.restore(target, bad), "Invalid attacker accepted %s" % patch)
	for patch in [{"pos": Vector2.INF}, {"damage": 1}, {"target": 0}, {"flight": 0.0}, {"flight": 4.0}]:
		var bad := checkpoint.duplicate(true)
		bad.missiles[0].merge(patch, true)
		_check(not WaveSave.restore(target, bad), "Invalid missile accepted %s" % patch)
	var delayed := checkpoint.duplicate(true)
	delayed.cooldowns[5] = 10.0
	_check(not WaveSave.restore(target, delayed), "Invalid cooldown accepted")
	_check(WaveSave.capture(target) == before, "Failed restore changed staged state")
	checkpoint.enemies[0].merge({"speed": 0, "damage": 5000, "bounty": 999})
	_check(WaveSave.restore(target, checkpoint) and target.enemies == g.enemies, "Stats did not come from the wave catalog")
	checkpoint.enemies[0].path.clear()
	_check(not target.enemies[0].path.is_empty() and not g.enemies[0].path.is_empty(), "Checkpoint aliases an active path")
