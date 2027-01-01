extends "res://tests/skirmish_signals_test.gd"
const Fog = preload("res://game/skirmish/fog.gd")
const Radar = preload("res://game/skirmish/jobs/radar.gd")
const Gate = preload("res://game/skirmish/jobs/gate.gd")


class Dispatch:
	var plan := {}
	var ids := []

	func next_attack() -> Dictionary:
		return plan

	func tick(_game, side) -> void:
		if plan:
			side.attack(ids, plan.target)
			plan = {}


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for owner in ["player", "rival"]:
		_veil(owner)
		_read(owner)
		_gate(owner)
		_gun(owner)
		_take_air_defense(owner)
		_friendly_gun(owner)
		_rocket(owner)
		_chain(owner)
		_interrupt(owner)
		_bureau(owner)
		_blackout_save(owner)
		_power_alert(owner)
		_headquarters(owner)
	print("Skirmish intrusions: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _seat(f: Dictionary) -> int:
	check(f.s.recruit(f.bureau.id) == "", "Hire a hacker")
	return f.s.hackers.back().id


func _veil(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var s = f.s
	var v = f.victim
	var veil := g.structure(v, "veil", CENTER + Vector2(490, 0))
	var guard := g.structure(v, "bureau", CENTER + Vector2(490, 400))
	g.structure(v, "power", CENTER + Vector2(245, 400))
	g.structure(s, "radar", CENTER - Vector2(490, 200))
	var u := g.spawn(v, "operator", CENTER + Vector2(390, 0))
	g.refresh(v, true)
	g.refresh(s, true)
	var h := _seat(f)
	check(not s.sees(u.pos) and not Radar.contact(s, u.pos), "Veil hides a radar contact")
	check(v.recruit(guard.id) == "" and v.hack(v.hackers[0].id, "defend") == "", "Guarded tower")
	check(s.hack(h, "investigate", f.plant.id) == "" and s.due(h) == 32, "Veil and guard stack")
	g.update(8)
	check(v.switch(veil.id) == "" and s.due(h) == 12 and Radar.contact(s, u.pos), "Power loss removes both effects immediately")
	v.switch(veil.id)
	g.spawn(s, "scout", CENTER)
	g.refresh(s, true)
	check(s.sees(u.pos) and s.contacts().any(func(c): return c.id == u.id), "Sight penetrates the veil")
	s.unhack(h)
	g.update(1)
	s.researched.append("ghost")
	s.hack(h, "investigate", f.plant.id)
	g.update(32)
	check(s.due(h) == 65, "Ghost slows a doubled trace")


func _read(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var s = f.s
	var v = f.victim
	var h := _seat(f)
	var extra := g.structure(v, "district", CENTER + Vector2(490, 200))
	g.refresh(v, true)
	check(s.hack(h, "investigate", f.factory.id) == "" and not s.reading(h), "No reading before connection")
	g.update(8)
	v.train(f.factory.id, "scout")
	var reading: Dictionary = s.reading(h)
	check(reading.queue == ["scout"] and reading.credits == v.credits and reading.alloy == v.alloy
			and reading.supply == v.supply and reading.demand == v.demand and not reading.attack, "Live reading")
	reading.queue.clear()
	check(f.factory.queue == ["scout"], "Reading cannot issue orders")
	v.untrain(f.factory.id)
	g.update(10)
	check(s.scouted.has(extra.id) and not s.sees(extra.pos), "Discover nearest unknown building")
	var plan := Dispatch.new()
	v.commander = plan
	var units := []
	for i in 3:
		units.append(g.spawn(v, "rifle", f.bureau.pos + Vector2(140, i * 30)))
	g.refresh(v, true)
	g._observe()
	s.declare_war()
	for i in 10:
		plan.ids.clear()
		for u in units:
			v.hold([u.id])
			u.cooldown = 0.0 if plan.ids.size() <= i % 3 else 1.0
			if plan.ids.size() <= i % 3:
				plan.ids.append(u.id)
		plan.plan = {"size": plan.ids.size(), "target": f.bureau.id, "pos": f.bureau.pos, "in": 0}
		var attack: Dictionary = s.reading(h).attack
		g.events.clear()
		g.update(Game.TICK)
		check(attack.by == "ground" and attack.size == g.events.filter(func(e): return e.type == "shot" and e.target == attack.target).size()
				and attack.pos == f.bureau.pos and not s.reading(h).attack, "Announced squad arrives on target")
	plan.plan = {"by": "air", "size": 2, "target": f.bureau.id, "pos": f.bureau.pos, "in": 60}
	check(s.reading(h).attack.by == "air", "Air investigation preserves the means of attack")
	check(s.unhack(h) == "" and not s.reading(h), "Close the reading on departure")


func _gate(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var s = f.s
	var v = f.victim
	var gate := g.structure(v, "gate", CENTER)
	g.refresh(v, true)
	Fog.remember(s, gate)
	var h := _seat(f)
	s.declare_war()
	check(not g.planner(owner, 30)._open(CENTER) and s.hack(h, "open", gate.id) == "", "Gate closed to attackers")
	g.update(10.2)
	check(g.planner(owner, 30)._open(CENTER) and g.planner(v.id, 30)._open(CENTER) and gate.open == 1.0, "Both planners use the gate")
	var visitor := g.spawn(s, "operator", CENTER - Vector2(0, 160))
	g.refresh(s, true)
	check(s.move([visitor.id], CENTER + Vector2(0, 160)) == "" and visitor.path.size() == 1, "Direct route through the gate")
	var saved := Save.restore(Save.capture(g))
	check(saved != null and saved.layout_revision == g.layout_revision and saved.find(gate.id).spell.has("open"), "Restore an open passage")
	visitor.pos = CENTER
	s.hold([visitor.id])
	g.refresh(s, true)
	var field: Dictionary = s.hackers.back()
	check(s.hack(field.id, "investigate", f.plant.id) == "", "Connect from inside an open gate")
	var truck := g.find(f.mine.truck)
	truck.rig.pos = CENTER
	g.fleet._sync(truck)
	s.unhack(h)
	check(truck.pos == CENTER and not Gate._overlaps(gate, visitor.pos, visitor.radius) and not g.planner(owner, 30)._open(CENTER),
			"End access without ejecting the owner's truck")
	check(not field.op and not f.plant.breaches, "Expulsion ends even an in-range break-in")
	check(Save.restore(Save.capture(g)) != null, "Save immediately after expulsion")


func _turn(f: Dictionary, gun: Dictionary) -> int:
	var h := _seat(f)
	f.g.refresh(f.victim, true)
	Fog.remember(f.s, gun)
	f.s.declare_war()
	check(f.s.hack(h, "takeover", gun.id) == "", "Start takeover")
	return h


func _gun(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var v = f.victim
	var s = f.s
	var gun := g.structure(v, "cannon", CENTER)
	var wall := g.structure(v, "wall", CENTER + Vector2(0, 100))
	g.structure(v, "bunker", CENTER - Vector2(0, 120))
	var shield := g.structure(v, "shield", CENTER + Vector2(0, 190))
	var h := _turn(f, gun)
	var second := _seat(f)
	check(s.hack(second, "investigate", gun.id) == "", "Two operations on one gun")
	g.update(15)
	check(gun.spell.size() == 2 and gun.owner == v.id and s.weapon_owner(gun) == s.id
			and v.hostile_guns().has(gun) and not s.hostile_guns().has(s.scouted[gun.id]), "Firing side and threat list")
	check(s.reading(second).kind == "cannon" and shield.charge == 1 and wall.hp == wall.max_hp, "Victim's shield protects the gun line")
	check(g.events.any(func(e): return e.type == "shot" and e.id == gun.id and e.side == owner), "Credit for firing")
	var road := [CENTER, CENTER + Vector2(0, 80)]
	check(not g.fleet._danger(g, owner, road) and g.fleet._danger(g, v.id, road), "Road safety follows fire control")
	var saved := Save.restore(Save.capture(g))
	check(saved != null and saved.weapon_owner(saved.find(gun.id)) == owner, "Restore both intruders")
	s.unhack(h)
	check(v.weapon_owner(gun) == v.id and gun.spell.size() == 1 and s.reading(second).kind == "cannon", "Only one connection ends")


func _rocket(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var gun := g.structure(f.victim, "barrage", CENTER + Vector2(0, 400))
	var h := _turn(f, gun)
	var target := g.spawn(f.victim, "tank", gun.pos + Vector2(160, 0))
	var splash := g.spawn(f.victim, "operator", gun.pos + Vector2(215, 0))
	g.refresh(f.victim, true)
	target.hp = 1
	g.update(15)
	check(g.shots.size() >= 3 and g.shots.back().side == owner, "Salvo carries firing side")
	f.s.unhack(h)
	g.update(1)
	check(f.s.kills.get("tank") == 1 and f.victim.lost.get("tank") == 1 and splash.hp < splash.max_hp, "Splash and credit survive disconnection")


func _chain(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var gun := g.structure(f.victim, "tesla", CENTER - Vector2(0, 400))
	_turn(f, gun)
	var group := []
	for i in 3:
		group.append(g.spawn(f.victim, "operator", gun.pos + Vector2(120 + 75 * i, 0)))
	g.refresh(f.victim, true)
	g.update(15)
	check(group.all(func(u): return u.slow > 0 and u.hp < u.max_hp) and gun.hp == gun.max_hp, "Chain strikes the builder's troops")


func _interrupt(owner: String) -> void:
	for action in ["sell", "switch", "destroy", "capture", "cut"]:
		var f := _field(owner)
		var g: Game = f.g
		var s = f.s
		var v = f.victim
		var h := _seat(f)
		s.declare_war()
		s.hack(h, "lock", f.factory.id)
		g.update(12)
		check(f.factory.spell.has("lock"), "Connect on the interruption tick")
		match action:
			"sell": v.sell(f.factory.id)
			"switch": v.switch(f.factory.id)
			"destroy":
				Weapon.hit(g, f.factory, f.factory.hp, s.hq)
				Weapon.resolve(g)
			"capture":
				var u := g.spawn(s, "engineer", f.factory.pos + Vector2(125, 0))
				g.refresh(s, true)
				f.factory.hp = 1
				u.order.target = f.factory.id
				Game.Capture.arrive(g, u)
			"cut":
				for b in v.buildings:
					if b.kind == "power":
						v.switch(b.id)
		check(not s.hacker(h).op and not f.factory.breaches and not f.factory.spell, "Drop on " + action)

func _headquarters(owner: String) -> void:
	var g := Game.new({}, Vector2(-1, -1), true)
	var s := g.side(owner)
	var v := g.enemy(owner)
	g.structure(s, "hq", CENTER - Vector2(1200, 0))
	var hq := g.structure(v, "hq", CENTER + Vector2(200, 0))
	var gun := g.structure(v, "cannon", CENTER)
	var bureau := g.structure(s, "bureau", CENTER - Vector2(950, 0))
	g.refresh(s, true)
	g.refresh(v, true)
	Fog.remember(s, gun)
	s.declare_war()
	s.recruit(bureau.id)
	s.hack(s.hackers[0].id, "takeover", gun.id)
	g.update(15)
	check(hq.hp < hq.max_hp and gun.hp == gun.max_hp, "A controlled gun can hit its own HQ but never itself")


func _bureau(owner: String) -> void:
	for action in ["capture", "off", "destroy"]:
		var f := _field(owner)
		var g: Game = f.g
		var s = f.s
		var v = f.victim
		var a := _seat(f)
		var b := _seat(f)
		s.declare_war()
		s.hack(a, "lock", f.factory.id)
		s.hack(b, "blackout", f.plant.id)
		g.update(12)
		check(f.factory.spell and f.plant.spell, "Both seats active before " + action)
		match action:
			"capture":
				var u := g.spawn(v, "engineer", f.bureau.pos + Vector2(115, 0))
				g.refresh(v, true)
				f.bureau.hp = 1
				u.order.target = f.bureau.id
				Game.Capture.arrive(g, u)
			"off": s.switch(f.bureau.id)
			"destroy":
				Weapon.hit(g, f.bureau, f.bureau.hp, v.hq)
				Weapon.resolve(g)
		check(not f.factory.spell and not f.plant.spell and s.crew_used == (2 if action == "off" else 0)
				and not v.hackers, "Free every target on Bureau " + action)


func _blackout_save(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var s = f.s
	for b in f.victim.buildings:
		if b.kind == "power" and b.id != f.plant.id:
			f.victim.switch(b.id)
	g.structure(f.victim, "factory", CENTER + Vector2(490, 200))
	g.refresh(f.victim, true)
	var first := _seat(f)
	var second := _seat(f)
	s.declare_war()
	check(f.factory.powered and s.hack(first, "blackout", f.plant.id) == "", "Last spare plant")
	g.update(12)
	check(not f.factory.powered and s.hack(second, "lock", f.factory.id) == "", "Break into a dark factory under fog")
	g.update(0.5)
	var raw := Save.capture(g)
	var copy := Save.restore(raw)
	check(copy != null and Save.capture(copy) == raw and copy.side(owner).due(second) == s.due(second),
			"Restore blackout before checking the second break-in")


func _friendly_gun(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var gun := g.structure(f.victim, "cannon", CENTER - Vector2(0, 400))
	_turn(f, gun)
	g.update(15)
	var tank := g.spawn(f.s, "tank", gun.pos - Vector2(175, 0))
	g.refresh(f.s, true)
	var hp: int = gun.hp
	g.update(5)
	check(gun.hp == hp and gun.spell.has("takeover"), "Leave a friendly gun alone")
	check(f.s.attack([tank.id], gun.id) == "" and Weapon._choose(g, tank, tank, true).get("id") == gun.id,
			"An explicit target still overrides fire control")


func _power_alert(owner: String) -> void:
	var f := _field(owner)
	var g: Game = f.g
	var h := _seat(f)
	f.victim.switch(f.factory.id)
	g.events.clear()
	f.s.hack(h, "investigate", f.factory.id)
	check(not f.factory.breaches, "No alert from a dark site")
	f.victim.switch(f.factory.id)
	g.update(9)
	check(g.events.filter(func(e): return e.type == "alert" and e.kind == "breach" and e.id == f.factory.id).size() == 1,
			"Announce the break-in when power returns")


func _take_air_defense(owner: String) -> void:
	for kind in ["flak", "skyguard"]:
		var f := _field(owner)
		var g: Game = f.g
		var gun := g.structure(f.victim, kind, CENTER)
		_turn(f, gun)
		g.update(15)
		var drone := g.spawn(f.victim, "drone", CENTER - Vector2(220, 0))
		g.refresh(f.victim, true)
		g.update(0.3)
		check(g.weapon_owner(gun) == owner and drone.hp < drone.max_hp and g.events.any(
			func(e): return e.type == "shot" and e.id == gun.id and e.side == owner and e.target == drone.id),
			"Turn " + kind + " against the owner's aircraft")
