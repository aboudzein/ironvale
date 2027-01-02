extends "res://tests/skirmish_signals_test.gd"


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	_previous()
	for owner in ["player", "rival"]:
		_replay_strategic(owner)
		_column_replay(owner)
		_pack_effects(owner)
		_world_picture(owner)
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
	# Keep the visible Projector outside the shield so no protected target is in sight.
	var plant := g.structure(foe, "reactor", CENTER - Vector2(700, 0))
	for team in g.sides:
		g.refresh(team, true)
	s.declare_war()
	g.update(Game.TICK)
	silo.clock = 0
	check(not s.scan(satellite.id, hq.pos) and not foe.protect(dome.id, plant.pos) and not foe.ration(battery.id, false), "Activate systems")
	check(s.sees(dome.pos) and not s.domes(), "Seeing the Projector alone does not reveal its distant shield")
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
	for x in [0, 490, 620, 640]:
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


# Flat job stats permit scan + silo. Bastion conflicts with scan on
# lasts/wait and with silo on reach. All four can include reactor power.
func _pack_effects(owner: String) -> void:
	var manifest := preload("res://kernel/manifest.gd")
	var entries := []
	for name in ["scan", "bastion", "silo", "combined"]:
		var jobs := {"power": Game.Buildings.spec("reactor").jobs.power}
		if name in ["scan", "combined"]:
			jobs.scan = Game.Buildings.spec("satellite").jobs.scan
		if name in ["silo", "combined"]:
			jobs.silo = Game.Buildings.spec("silo").jobs.silo.duplicate()
			jobs.silo.reach = [900, 700, 500]
		if name == "bastion":
			jobs.bastion = Game.Buildings.spec("bastion").jobs.bastion
		entries.append({"id": name, "name": name, "tab": "city", "order": 1, "class": "city",
			"price": 900, "power": -400, "needs": [], "radius": 80, "sight": 450,
			"model": "reactor", "color": "ffffff", "text": "Test plant", "adds": ["a", "b", "c"],
			"facts": [], "jobs": jobs})
	var pack := manifest.parse(JSON.stringify({"api": 2, "id": "fusion", "version": "1.0.0",
			"name": "Fusion", "description": "Strategic plants", "buildings": entries}))
	check(not pack.has("error"), "Accept every compatible strategic power plant")
	if pack.has("error"):
		return
	var previous := Game.Buildings.use_packs(pack.structures)
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var plants := []
	for kind in pack.structures:
		plants.append(g.structure(s, kind, CENTER - Vector2(1100 * plants.size(), 0)))
	g.refresh(s, true)
	s.declare_war()
	g.update(Game.TICK)
	for b in plants:
		if b.jobs.has("scan"):
			check(not s.scan(b.id, g.find(g.enemy(owner).hq).pos), "Scan from " + b.kind)
		if b.jobs.has("bastion"):
			check(not s.protect(b.id, b.pos + Vector2(400, 0)), "Project beyond the plant")
		if b.jobs.has("silo"):
			b.clock = 0
			check(not s.fire_silo(b.id, AT), "Launch from " + b.kind)
	check(g.events.filter(func(e): return e.type == "fired" and e.get("reach") == 900).size() == 4,
			"Both sides hear the pack launch radius")
	g.update(0.5)
	for b in plants:
		Weapon.hit(g, b, b.hp, 0)
	Weapon.resolve(g)
	g.update(Game.TICK)
	g.ruins.clear()
	var data := Save.capture(g)
	check(s.craters().size() == 4 and s.scans().size() == 2 and s.domes().size() == 1 and s.missiles().size() == 2,
			"All active effects survive the plants")
	check(data.get("packs", {}).size() == 4 and not s.scans()[0].has("kind") and not s.domes()[0].has("kind"),
			"Keep source packs for effects alone without exposing them to viewers")
	var copy := Save.restore(bytes_to_var(var_to_bytes(data)))
	check(copy != null and Save.capture(copy) == data, "Open a save with a crater and effect from the same building")
	if copy:
		for viewer in copy.sides:
			check(viewer.missiles().size() == 2 and viewer.missiles().all(func(m): return m.get("reach") == 900),
					"Both sides see the launch radius after the Silo falls")
		for key in ["launches", "sweeps", "shields", "scars"]:
			var bad := data.duplicate(true)
			bad.strategic[key].append(bad.strategic[key][0].duplicate(true))
			check(not Save.restore(bad), "Reject a duplicate id within " + key)
		g.events.clear()
		g.update(12)
		copy.update(12)
		check(copy.events.filter(func(e): return e.type == "impact" and e.get("reach") == 900).size() == 4,
				"Both impacts use the launch radius")
		check(copy.events == g.events and Save.capture(copy) == Save.capture(g) and not s.missiles()
				and not s.domes() and s.scans().size() == 2, "Replay through both impacts and shield expiry")
	var missing: Dictionary = pack.structures.duplicate()
	missing.erase("fusion.bastion")
	Game.Buildings.use_packs(missing)
	check(not Save.restore(data), "Do not substitute a built-in shield for a missing pack source")
	Game.Buildings.use_packs(previous)


func _world_picture(owner: String) -> void:
	var g := Game.new({"commander": false})
	var s := g.side(owner)
	var foe := g.enemy(owner)
	var station := g.structure(s, "satellite", CENTER)
	station.raising = 3
	g.finish_site(station)
	g.structure(s, "reactor", CENTER + Vector2(700, 0))
	var tower := g.structure(foe, "veil", AT)
	g.structure(foe, "reactor", AT + Vector2(720, 0))
	for team in g.sides:
		g.refresh(team, true)
	var fog := s.intel
	var slow := preload("res://game/recon.gd").new()
	slow.restore(fog.explored())
	for b: Vector3 in fog._stations.values():
		slow._change(Vector2(b.x, b.y), b.z)
	for i in fog.mobiles.size():
		slow._change(fog._positions[i], fog._radii[i])
	var local := slow._observers.duplicate()
	var spans := []
	var mid: Vector2 = tower.pos / slow.CELL - Vector2(0.5, 0.5)
	var r: float = float(tower.stats.cover) / slow.CELL
	for y in slow.height:
		var first := y * slow.width
		var end := first + slow.width
		if absf(mid.y - y) <= r * Terrain.ASPECT:
			var gap := slow._span(mid, r, y)
			spans.append(Vector2i(first, gap.x))
			first = gap.y
		spans.append(Vector2i(first, end))
	for span in spans:
		slow._add(span.x, span.y)
	check(not s.scan(station.id, AT) and fog._observers == local, "World sight leaves local observer counts alone")
	check(fog.coverage == slow.coverage and fog.explored() == slow.explored() and not s.scouted.has(tower.id)
			and s.scouted.has(foe.hq) and s.sees(AT) == slow.visible(AT), "Same world picture and sightings as individual cells")
	var raw := Save.capture(g)
	var copy := Save.restore(raw)
	check(copy != null and Save.capture(copy) == raw and copy.side(owner).intel.coverage == slow.coverage,
			"Open the same world picture under a Veil")
	for span in spans:
		slow._remove(span.x, span.y)
	for model in [g, copy]:
		if model:
			model.strategic.sweeps[0].left = 1
			model.strategic.expire(model)
			var viewer = model.side(owner)
			check(viewer.intel.coverage == slow.coverage and viewer.intel.explored() == slow.explored()
					and viewer.scouted.has(foe.hq), "Restore every cell and remember discoveries at scan expiry")
