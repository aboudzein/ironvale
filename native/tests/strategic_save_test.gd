extends "res://tests/skirmish_signals_test.gd"


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	_previous()
	for owner in ["player", "rival"]:
		_replay_strategic(owner)
		_column_replay(owner)
	print("Strategic saves: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _previous() -> void:
	var g := Game.new({"commander": false})
	var data := Save.capture(g)
	data.version = 5
	data.erase("strategic")
	for s in g.sides:
		data[s.id].orders.erase("scan")
		data[s.id].orders.erase("dome")
		for kind in ["silo", "satellite", "reactor", "bastion", "interceptor"]:
			data[s.id].orders.levels.erase(kind)
		# The old observer had less sight than its current rules file.
		data[s.id].explored.fill(244)
	var copy := Save.restore(data)
	check(copy != null and Save.capture(copy).version == 6 and not copy.player.missiles()
			and copy.rival.orders.levels.silo == 1 and copy.player.sees(copy.find(copy.player.hq).pos), "Update v5 sight and orders")
	check(data.version == 5 and not data.has("strategic"), "Original untouched")


func _replay_strategic(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var hq := g.find(foe.hq)
	g.structure(s, "reactor", CENTER)
	var silo := g.structure(s, "silo", CENTER + Vector2(250, 0))
	var satellite := g.structure(s, "satellite", CENTER + Vector2(0, 240))
	var dome := g.structure(foe, "bastion", CENTER - Vector2(260, 0))
	var battery := g.structure(foe, "interceptor", CENTER - Vector2(0, 230))
	var plant := g.structure(foe, "reactor", CENTER - Vector2(550, 0))
	for team in g.sides:
		g.refresh(team, true)
	s.declare_war()
	g.update(Game.TICK)
	silo.clock = 0
	check(not s.scan(satellite.id, hq.pos) and not foe.protect(dome.id, plant.pos) and not foe.ration(battery.id, false), "Activate systems")
	check(not s.fire_silo(silo.id, plant.pos), "Launch outside interception range")
	g.update(5.5)
	var data := Save.capture(g)
	var copy := Save.restore(bytes_to_var(var_to_bytes(data)))
	check(copy != null, "Restore live strategic match")
	if not copy:
		return
	check(data == Save.capture(copy) and s.intel.coverage == copy.side(owner).intel.coverage, "Identical strategic snapshot and fog")
	for patch in [{"left": -1}, {"kind": "hq"}, {"to": Vector2.INF}, {"id": hq.id}, {"seen": 3}]:
		var bad := data.duplicate(true)
		bad.strategic.launches[0].merge(patch, true)
		check(Save.restore(bad) == null, "Reject corrupt flight")
	for field in ["sweeps", "shields"]:
		var bad := data.duplicate(true)
		bad.strategic[field][0].radius = 99999
		check(Save.restore(bad) == null, "Reject altered circle " + field)
		bad = data.duplicate(true)
		bad.strategic[field][0].left = 6000
		check(Save.restore(bad) == null, "Reject altered duration " + field)
	g.events.clear()
	for i in 391:
		g.update(Game.TICK)
		copy.update(Game.TICK)
		if g.events != copy.events:
			check(false, "Diverged on tick %d" % i)
			return
		g.events.clear()
		copy.events.clear()
	check(s.craters().size() == 1 and not s.sees(plant.pos) and not s.craters()[0].domes
			and foe.craters()[0].domes == [{"pos": plant.pos, "radius": 350}] and plant.hp == plant.max_hp,
			"Public crater keeps the unseen shield private")
	check(Save.capture(copy) == Save.capture(g), "Continue to the same tick")
	Weapon.hit(g, plant, plant.hp, silo.id)
	Weapon.resolve(g)
	g.update(Game.TICK)
	var replay := Save.restore(Save.capture(g))
	check(replay != null and replay.enemy(owner).craters() == foe.craters() and foe.craters().size() == 2, "Restore both kinds of scorched ground")
	if replay == null:
		return
	var viewer := replay.side(owner)
	check(not viewer.craters()[0].domes, "Loading does not reveal the hidden circle")
	var bad := Save.capture(replay)
	bad.strategic.scars[0].domes[0].seen = ["unknown"]
	check(Save.restore(bad) == null, "Reject an invalid shield witness")
	replay.strategic.sweeps[0].left = 1
	replay.update(Game.TICK)
	replay.find(satellite.id).ready_in = 0
	check(not viewer.scan(satellite.id, plant.pos) and viewer.craters()[0].domes == [{"pos": plant.pos, "radius": 350}],
			"Seeing the old shield location reveals its unburnt ground")
	replay.strategic.sweeps[0].left = 1
	replay.update(Game.TICK)
	var again := Save.restore(Save.capture(replay))
	check(again != null and not again.side(owner).sees(plant.pos) and again.side(owner).craters() == foe.craters(),
			"Remember the circle after sight expires and across saves")


func _column_replay(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var enemy := g.find(g.enemy(owner).hq)
	var base := Vector2(5500, 1100)
	g.structure(s, "reactor", base - Vector2(900, 0))
	g.structure(s, "bastion", base - Vector2(490, 0))
	var ids := []
	for x in [0, 490, 620, 670]:
		var u := g.spawn(s, "tank", base + Vector2(x, 0))
		u.order = {"type": "attack", "pos": enemy.pos, "target": enemy.id}
		ids.append(u.id)
	g.refresh(s, true)
	s.declare_war()
	s.orders.enabled = true
	s.orders.dome = "army"
	Weapon.hit(g, g.find(ids[0]), 1, enemy.id)
	var raw := Save.capture(g)
	var copy := Save.restore(raw)
	check(copy != null and copy.strategic.shields.size() == 1 and copy.strategic.shields[0].ids == ids
			and copy.strategic.shields[0].has("offset"), "Save an off-center automatic shield")
	if not copy or not copy.strategic.shields:
		return
	copy.strategic.advance(copy)
	check(copy.side(owner).domes() == s.domes(), "The shield keeps its position after loading")
	raw.strategic.shields[0].offset = Vector2.INF
	check(Save.restore(raw) == null, "Reject a malformed shield offset")
