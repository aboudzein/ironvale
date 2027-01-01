extends "res://tests/skirmish_air_test.gd"
const Raids = preload("res://game/skirmish/commander/sorties.gd")


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	_orders()
	_service_on_pad()
	for owner in ["player", "rival"]:
		_launch_health(owner)
		for enabled in [true, false]:
			_strike_health(owner, enabled)
	_fields()
	_rescue()
	_take_gunship()
	_pair()
	for kind in ["", "flak", "flaktrack", "skyguard"]:
		_duel(kind)
	print("Skirmish sorties: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _parked(f: Dictionary, kind: String) -> Dictionary:
	var b: Dictionary = f.b
	var pad := Pads.available(b)
	var u: Dictionary = f.g.spawn(f.s, kind, Pads.spot(b, pad), Pads.heading(b))
	Pads.bind(u, b, pad)
	Game.Flight._park(f.g, u, b)
	return u


func _expand(f: Dictionary, level := 3) -> void:
	f.b.raising = level
	f.g.finish_site(f.b)
	f.g.refresh(f.s, true)


func _orders() -> void:
	var f := _base("player")
	var g: Game = f.g
	var s := g.player
	var o := s.orders
	_expand(f)
	var target := g.structure(g.rival, "power", AT + Vector2(1000, 0))
	g.refresh(g.rival, true)
	g.spawn(s, "scout", target.pos + Vector2(450, 0))
	for hp in [236, 96, 240, 240]:
		_parked(f, "jet").hp = hp
	g.refresh(s, true)
	g._observe()
	o.change("auto/target/drone/2")
	o.change("auto/cover/2")
	s.watch_over(AT)
	s.mark(target.id)
	s.declare_war()
	o.enabled = true
	g.update(1)
	check(s.aircraft.filter(func(u): return u.flight == "flying").size() == 2 and not s.strike_ready(), "Send two jets, hold two back")
	check(f.b.queue == ["drone"], "Watch trains from targets")
	g.update(20)
	var drones := s.aircraft.filter(func(u): return u.kind == "drone")
	check(drones.size() == 2 and drones[0].order.get("watch", false), "One drone goes on watch")
	Weapon.hit(g, drones[0], 70, g.rival.hq)
	Weapon.resolve(g)
	g.update(29)
	check(drones[1].flight == "parked", "Wait to replace a watch")
	g.update(1)
	check(drones[1].order.get("watch", false) and drones[1].flight == "flying", "Resume watch after 30 seconds")
	o.change("auto/watch_at/clear")
	check(drones[1].order.type == "hold" and not o.marks, "Recall the drone and forget a destroyed mark")
	check(o.report().notes.values().all(func(note): return note.length() <= 36), "Short notes")


func _service_on_pad() -> void:
	var f := _base("player")
	var g: Game = f.g
	var s := g.player
	_expand(f, 2)
	var u := _parked(f, "gunship")
	g.refresh(s, true)
	u.hp -= 40
	u.arms = 0.8
	var alloy := s.alloy
	var bank := s.credits - s.earned
	g.update(2)
	check(u.hp == 380 and s.armed_in(u) == 1, "Arm first")
	g.update(2)
	check(u.hp == 388 and s.credits - s.earned == bank - Game.Mend._cost(1100, 380, 420, u.hp - 380) and s.alloy <= alloy, "Repair after arming at the depot price")
	var hp: int = u.hp
	g.update(1)
	check(u.hp == hp + 8, "Eight health a second")
	s.switch(f.b.id)
	hp = u.hp
	g.update(1)
	check(u.hp == hp, "Service stops in darkness")
	s.switch(f.b.id)
	s.orders.enabled = true
	s.orders.retreat = 50
	s.patrol([u.id], AT + Vector2(500, 0), AT)
	g.update(6)
	u.hp = 200
	g.update(Game.TICK)
	check(u.retreating and u.order.type == "patrol", "Hurt aircraft heads home")
	g.update(36)
	check(u.hp in [210, 211] and u.flight == "flying" and u.order.type == "patrol", "Resume patrol at the retreat line")


func _launch_health(owner: String) -> void:
	var f := _base(owner)
	var g: Game = f.g
	var s := g.side(owner)
	_expand(f, 2)
	var scratched := _parked(f, "jet")
	var exact := _parked(f, "jet")
	var hurt := _parked(f, "jet")
	var idle := _parked(f, "jet")
	g.refresh(s, true)
	s.orders.enabled = true
	s.orders.retreat = 40
	s.credits = 200
	scratched.hp = 236
	exact.hp = 96
	hurt.hp = 95
	idle.hp = 236
	var goal := AT + Vector2(700, 0)
	s.guard([scratched.id, exact.id, hurt.id], goal)
	g.update(Game.TICK)
	check(scratched.flight == "flying" and exact.flight == "flying" and not exact.retreating, "Fly at or above the line under reserve")
	check(hurt.flight == "parked" and hurt.why == "Repairs wait for credits" and not idle.why, "Only ordered aircraft explain their wait")
	s.switch(f.b.id)
	check(hurt.why == f.b.why and hurt.why == "Switched off", "Show the Airfield's reason")
	s.switch(f.b.id)
	var copy := _twin(g, "waiting below the retreat line on " + owner)
	var u := copy.find(hurt.id)
	var side := copy.side(owner)
	check(u.why == "Repairs wait for credits" and u.order.type == "guard", "Restore the reason and order on the pad")
	side.credits = 5000
	side.alloy = 0
	copy.update(Game.TICK)
	check(u.why == "Repairs wait for alloy", "Explain a shortage of alloy")
	side.alloy = 100
	copy.update(Game.TICK)
	check(u.why == "Too damaged to fly" and u.flight == "parked", "Wait while repairs are affordable")
	copy.update(0.25)
	check(u.flight == "flying" and u.hp == 96 and not u.why and not u.mending, "Resume the saved order at the line")
	check(copy.find(idle.id).hp > 236 and copy.find(idle.id).flight == "parked", "An idle jet keeps repairing")
	var off := _base(owner)
	var jet := _parked(off, "jet")
	off.g.refresh(off.s, true)
	off.s.orders.enabled = false
	off.s.credits = 0
	jet.hp = 1
	jet.arms = 0.0
	jet.cooldown = Game.TICK * 2
	off.s.guard([jet.id], goal)
	off.g.update(Game.TICK)
	check(jet.flight == "parked" and off.s.armed_in(jet) == 1, "Arming still comes first")
	off.g.update(Game.TICK)
	check(jet.flight == "flying" and not jet.retreating and not jet.why, "Fly immediately after arming with retreat disabled")


func _strike_health(owner: String, enabled: bool) -> void:
	var f := _base(owner)
	var g: Game = f.g
	var s := g.side(owner)
	_expand(f, 2)
	var hurt := _parked(f, "jet")
	var exact := _parked(f, "jet")
	hurt.hp = 95
	exact.hp = 96
	g.refresh(s, true)
	s.declare_war()
	s.orders.enabled = enabled
	s.orders.retreat = 40
	s.credits = 200
	var goal: Vector2 = hurt.pos
	var partner := hurt
	if enabled:
		check(s.strike_ready() != "" and s.strike(goal) != "", "Refuse a pair with one jet below the line")
		check(not Raids._ready(s) and hurt.flight == "parked" and exact.flight == "parked", "Avoid announcing a partial raid")
		partner = _parked(f, "jet")
		partner.hp = 236
		g.refresh(s, true)
	var raid := Raids._ready(s)
	check(raid.size() == 2 and exact.id in raid and partner.id in raid, "Select a pair by the current retreat line")
	check(not s.strike_ready() and not s.strike(goal), "Send eligible jets even without repair funds")
	check(exact.flight == "flying" and partner.flight == "flying" and (not enabled or hurt.flight == "parked"), "Skip even the closest jet below the line")
	g.update(9)
	check(g.events.filter(func(e): return e.type == "shot" and e.kind == "bomb").size() == 12, "Both jets complete their pass")


func _fields() -> void:
	for action in ["destroy", "sell", "capture", "blackout", "lock", "off", "upgrade"]:
		for state in ["parked", "arming", "rolling", "landing", "pass", "circling"]:
			var f := _base("player")
			var g: Game = f.g
			var b: Dictionary = f.b
			var u := _parked(f, "jet")
			g.refresh(g.player, true)
			if state == "arming":
				u.arms = 0.0
				u.cooldown = 10.0
			if state == "rolling":
				u.flight = "rolling"
				u.pos = Pads.door(b)
			if state in ["landing", "pass", "circling"]:
				Pads.launch(g, u)
				u.height = 1.0
			if state == "landing":
				u.flight = "landing"
			if state == "pass":
				u.run = {"from": u.pos, "to": u.pos + Vector2(500, 0), "dropped": 0}
			if state == "circling":
				Pads.orphan(g, g.player, u, b.pos, b.id)
			var evacuated: bool = action in ["capture", "destroy", "sell"]
			match action:
				"destroy":
					Weapon.hit(g, b, b.hp, g.rival.hq)
					Weapon.resolve(g)
				"sell":
					if u.armor == "light":
						check(g.player.sell(b.id) == "Aircraft are on the pads", "Sale refused " + state)
						continue
					check(not g.player.sell(b.id), "Sell while " + state)
				"capture": _capture(g, b)
				"upgrade": _expand(f, 2)
				"off": g.player.switch(b.id)
				_:
					b.spell[action] = 1
					g.refresh(g.player)
			g.update(Game.TICK)
			var label: String = action + " during " + state
			check((u in g.player.field_records) == (u.armor == "light") and (u in g.player.sky._column) == (u.armor == "air"), "Index after " + label)
			if evacuated:
				check(not u.run and not u.home and u.flight == "circling" and u.left == 3599, label)
			else:
				check(u.home == b.id and b.pads[u.pad] == u.id and not u.left, label)
				if action == "upgrade":
					check(b.pads.size() == 4, "Two new pads")
				else:
					check(not Pads.operating(b) and b.why != "" and (state != "arming" or u.cooldown == 10), "No launch or arming " + label)


func _capture(g: Game, b: Dictionary) -> void:
	var engineer := g.spawn(g.rival, "engineer", b.pos + Vector2(155, 0))
	g.refresh(g.rival, true)
	g.rival.declare_war()
	b.hp = 1
	engineer.order = {"type": "capture", "target": b.id, "pos": b.pos}
	Game.Capture.arrive(g, engineer)
	check(b.owner == "rival", "Capture the Airfield")


func _rescue() -> void:
	var f := _base("player")
	var g: Game = f.g
	_expand(f)
	for i in 6:
		_parked(f, "jet")
	g.refresh(g.player, true)
	Weapon.hit(g, f.b, f.b.hp, g.rival.hq)
	Weapon.resolve(g)
	g.update(50)
	check(g.player.aircraft.all(func(u): return u.left == 600), "Six fuel clocks")
	var new_site := g.structure(g.player, "airfield", AT + Vector2(600, 0))
	new_site.on = false
	g.refresh(g.player, true)
	g.update(Game.TICK)
	check(new_site.pads == [g.player.aircraft[0].id, g.player.aircraft[1].id], "Last free pad goes by id")
	g.update(599 * Game.TICK - Game.TICK)
	check(g.player.aircraft.size() == 6 and g.player.aircraft[2].left == 1, "The last fuel tick")
	g.update(Game.TICK)
	check(g.player.aircraft.size() == 2 and g.player.lost.jet == 4 and g.player.aircraft.all(
		func(u): return u.flight == "parked" and u.left == 0 and u.home == new_site.id), "Two safe on dark pads, four lost together")
	_twin(g, "fuel expiry")


func _take_gunship() -> void:
	var f := _base("player")
	var g: Game = f.g
	_expand(f, 2)
	var gun := _parked(f, "gunship")
	var backup := g.structure(g.player, "airfield", AT + Vector2(620, 0))
	var enemy := g.structure(g.rival, "power", AT + Vector2(330, 0))
	for s in g.sides:
		g.refresh(s, true)
	g.player.declare_war()
	g.player.attack([gun.id], enemy.id)
	g.update(3)
	check(gun.arms < 1.0, "Fighting before capture")
	_capture(g, f.b)
	check(gun.home == backup.id and gun.retreating, "Diversion during combat")
	g.player.sell(backup.id)
	check(gun.flight == "circling" and not gun.home, "Lose a second pad on the way home")


func _pair() -> void:
	var f := _base("player")
	var g: Game = f.g
	var a := _parked(f, "jet")
	var b := _parked(f, "jet")
	g.refresh(g.player, true)
	g.player.declare_war()
	check(not g.player.strike(AT + Vector2(350, 0)), "Order a close strike")
	g.update(0.5)
	g = _twin(g, "paired turns before a close strike")
	a = g.find(a.id)
	b = g.find(b.id)
	var moving := true
	for i in 600:
		var before_a: Vector2 = a.pos
		var before_b: Vector2 = b.pos
		g.update(Game.TICK)
		if a.pos == before_a or b.pos == before_b:
			moving = false
		if a.run or b.run:
			break
	check(moving and a.run and b.run and absf(Terrain.distance(a.pos, b.pos) - 90) < 0.1, "Parallel passes start on the same tick without waiting in place")
	g.update(1.1)
	var bombs := g.events.filter(func(e): return e.type == "shot" and e.kind == "bomb")
	check(bombs.size() == 12, "Twelve bombs from two jets")
	for i in range(0, bombs.size(), 2):
		check(absf(Terrain.distance(bombs[i].to, bombs[i + 1].to) - 90) < 0.1, "Separation along the pass")


func _duel(kind: String) -> void:
	var f := _base("player")
	var g: Game = f.g
	_expand(f, 2)
	for i in 4:
		_parked(f, "jet")
	var center := AT + Vector2(2400, 0)
	var target := g.structure(g.rival, "factory", center)
	for i in 3:
		g.structure(g.rival, "power", center + Vector2(500, i * 200))
	if kind:
		var track := kind == "flaktrack"
		var price: int = Game.Units.spec(kind).price if track else Game.Buildings.price(kind)
		for i in int(3600.0 / price):
			var pos := center + Vector2(-200 - floori(i / 3.0) * 150, (i % 3 - 1) * 150) / Terrain.GROUND
			if track:
				g.spawn(g.rival, kind, pos)
			else:
				g.structure(g.rival, kind, pos)
	for s in g.sides:
		g.refresh(s, true)
	g.player.intel.remember(g.player, target)
	g.player.declare_war()
	check(not g.player.attack(f.b.pads, target.id), "Attack goal " + kind)
	for second in 120:
		g.update(1)
		if not target.hp or not g.player.aircraft:
			break
	var bombs := g.events.filter(func(e): return e.type == "shot" and e.kind == "bomb").size()
	print("Duel %s: jets %d, factory %d, bombs %d, %.1f s" % [kind, g.player.aircraft.size(), target.hp, bombs, g.time])
	check((not target.hp and bombs <= 48) if not kind else (target.hp > 0 and not g.player.aircraft), "Equal budget " + kind)
