extends "res://tests/skirmish_sea_test.gd"
const Commander = preload("res://game/skirmish/commander/commander.gd")
const Sound = preload("res://maps/kestrel-sound.json")


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(Sound.data))
	_starts()
	_ports()
	print("Union sea: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _starts() -> void:
	var first := Vector2.ZERO
	for value in [1, 2, 1]:
		var g := Game.new({"seed": value})
		var home: Vector2 = g.find(g.rival.hq).pos
		check(Terrain.shore(home).distance <= 900, "Break near ties in favour of a shore")
		if value == 1:
			check(first == Vector2.ZERO or home == first, "Repeat the same deployment")
			first = home


func _ports() -> void:
	for map in [Sound, Bay]:
		Terrain.use_map(Terrain.decode(map.data))
		var g := Game.new({"style": "shadow"})
		var s = g.rival
		var ai: Commander = s.commander
		g.spawn(s, "tank", ai.state.plan.apron)
		ai._observe(g, s)
		var sea: Dictionary = ai.state.sea
		check(sea.has("shipyard"), "Reserve a surveyed shore on " + Terrain.current.id)
		if not sea.has("shipyard"):
			continue
		var bank := Terrain.shore(sea.shipyard)
		var slip := Harbor.slip(sea.shipyard, bank.normal.angle())
		var sub := g.spawn(g.player, "submarine", slip)
		g.spawn(s, "scout", bank.pos - bank.normal * 90 / Terrain.GROUND)
		g.refresh(s, true)
		check(s.sees(slip) and not s.shows(sub), "Submerged in clear sight")
		ai._observe(g, s)
		check(not sea.get("sighted") and not sea.has("coastal"), "No response to an unseen hull")
		sub.hidden = false
		ai._observe(g, s)
		check(sea.get("sighted") and sea.has("coastal"), "Respond only after surfacing")
		check(ai.state.plan.sites.size() + ai.state.plan.pending.size() <= ai.state.limit, "Keep the size limit")
		check(not sea.has("offshore"), "No unprotected rig")
		check(ai.restore(ai.snapshot()), "Restore the shore plan")
