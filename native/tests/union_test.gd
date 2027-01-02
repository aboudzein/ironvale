extends SceneTree
const Fog = preload("res://game/skirmish/fog.gd")
const Game = preload("res://game/skirmish/skirmish.gd")
const Legacy = preload("res://game/skirmish/legacy.gd")
const Routes = preload("res://game/navigation.gd")
const Save = preload("res://game/skirmish/save.gd")
const Commander = preload("res://game/skirmish/commander/commander.gd")
const Siege = preload("res://game/skirmish/commander/siege.gd")
const Industry = preload("res://game/skirmish/commander/industry.gd")
const Weapon = preload("res://game/skirmish/jobs/weapon.gd")
const Terrain = preload("res://game/terrain.gd")
var failed := 0
var passed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(message)


func _initialize() -> void:
	_check(Game.new({"commander": false}).rival.commander == null, "Manual control")
	_rebuild()
	_exposed()
	_raids()
	_fog()
	_replay()
	_recall()
	_column()
	_small_battery()
	for style in Commander.STYLES:
		_repeat_attacks(style)
	_checkpoint()
	_inherited()
	_wings()
	_lakeside()
	_standoff()
	_counterattack(false)
	_counterattack(true)
	_services()
	_lost_target()
	_change_flank()
	print("Union command: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _rebuild() -> void:
	for cash in [999, 1000]:
		var g := Game.new({"rival_size": "small"})
		var s := g.rival
		g.update(Game.TICK)
		s.cancel(s.hq)
		var works: Dictionary = s.buildings[4]
		Weapon.hit(g, works, works.hp, g.player.hq)
		Weapon.resolve(g)
		s.credits = cash
		g.update(59 * Game.TICK)
		s.credits = cash
		g.update(Game.TICK)
		_check(s.size == (8 if cash == 1000 else 7), "Replacement budget")
		if cash == 1000:
			_check(s.credits == 0 and s.buildings.back().pos == works.pos and not s.buildings.back().ready,
					"Paid replacement on the same footprint")
			g.update(34)
			_check(s.buildings.back().working and s.size == 8, "Vehicle Works back online")


func _fog() -> void:
	var a := Game.new({"seed": 19})
	var b := Game.new({"seed": 19})
	var hidden: Dictionary = b.player.buildings[3]
	_check(not b.rival.detected(hidden.pos) and not b.rival.contacts(), "Hidden fixture")
	b.player.switch(hidden.id)
	b.player.credits += 3000
	for g in [a, b]:
		g.update(1)
	_check(a.rival.commander.snapshot() == b.rival.commander.snapshot(), "Unseen grid changed plans")
	_check(a.rival.units == b.rival.units and a.rival.projects == b.rival.projects and
		a.rival.credits == b.rival.credits, "Unseen activity changed orders")
	var radar := b.structure(b.rival, "radar", b.find(b.rival.hq).pos)
	b.refresh(b.rival, true)
	_check(b.rival.contacts().any(func(c): return c.id == 0 and c.kind == ""), "Anonymous radar blip")
	b.rival.switch(radar.id)


func _replay() -> void:
	var a := Game.new({"seed": 8, "rival_size": "large", "style": "air"})
	var b := Game.new(a.config)
	a.update(0.75)
	b.update(0.75)
	var checkpoint: Dictionary = b.rival.commander.snapshot()
	b.rival.commander = Commander.new()
	_check(b.rival.commander.restore(checkpoint), "Valid plan checkpoint")
	var invalid := checkpoint.duplicate(true)
	invalid.messengers.append({"ids": [null], "target": 0, "pos": Vector2.ZERO})
	_check(not b.rival.commander.restore(invalid), "Reject invalid pending orders")
	checkpoint.plan.sites.clear()
	_check(not b.rival.commander.restore(checkpoint), "Reject a plan without headquarters")
	a.update(15)
	for i in 15:
		b.update(1)
	_check(a.rival.commander.snapshot() == b.rival.commander.snapshot() and a.events == b.events,
		"Resume in the middle of planning")
	_check(a.rival.commander.state.plan.sites.size() == 22 and a.rival.commander.state.goal != 0,
		"Planned a large base and found the outpost")
	_check(a.phase == "prep" and not a.rival.commander.intent().is_empty() and
		a.rival.commander.next_attack().is_empty(), "No fixed departure during the truce")


func _recall() -> void:
	var g := Game.new()
	var s := g.rival
	g.update(3)
	s.declare_war()
	var hq: Dictionary = g.find(s.hq)
	Weapon.hit(g, hq, 6000, g.player.hq)
	g.update(1)
	var scout: Dictionary = g.find(s.vanguard)
	_check(scout and scout.order.type == "guard" and Terrain.distance(scout.order.pos, hq.pos) < 350,
		"Threatened HQ recalls scouts")


func _small_battery() -> void:
	var g := Game.new({"rival_size": "small"})
	var s := g.rival
	var st: Dictionary = s.commander.state
	var works: Dictionary = s.buildings.filter(func(b): return b.kind == "factory")[0]
	works.raising = 3
	g.finish_site(works)
	g.player.declare_war()
	g.time = 1200
	g.tick = 72000
	s.credits = 20000
	s.alloy = 600
	st.offensive = false
	st.air = {}
	st.failed = true
	st.counter = "barrage"
	g.spawn(s, "siege", st.plan.apron).level = 3
	g.refresh(s, true)
	s.crew_total = 30
	Industry.step(s, st)
	_check(works.queue == ["siege"], "Replace a lost Siege Vehicle")
	Industry.step(s, st)
	_check(works.queue == ["siege"], "Count the queued gun even when countering a defense")
	_check(s.untrain(works.id) == "", "Release the training line")
	var second := g.spawn(s, "siege", st.plan.apron)
	second.retreating = true
	st.plan.lean = g.tick + 600
	_check(Industry._regroup(s, st), "Enter emergency recruitment")
	Industry.step(s, st)
	_check(not works.queue, "A retreating gun still counts while regrouping")


# Lose each column at the enemy base. Allow time for replacement and
# review orders once a second without making the suite play a full match.
func _repeat_attacks(style: String) -> void:
	var g := Game.new({"rival_size": "small", "style": style})
	var s := g.rival
	var ai: Commander = s.commander
	var st := ai.state
	Fog.remember(s, g.find(g.player.hq))
	st.goal = g.player.hq
	st.need = 4
	g.player.declare_war()
	g.time = 19 * 60
	g.tick = int(g.time) * 60 + 31
	for attack in 3:
		for i in 2:
			g.spawn(s, "siege", st.plan.apron).level = 3
		g.refresh(s, true)
		s.crew_total = 30
		for second in 361:
			ai._field(g, s)
			if st.wave:
				break
			g.time += 1
			g.tick += 60
		_check(st.sortie == attack + 1 and not st.wave.is_empty(), style + " sends another pair after minute 18")
		if not st.wave:
			return
		for id in st.wave:
			g.remove(g.find(id))
		st.messengers.clear()
		g.time += 1
		g.tick += 60
		ai._field(g, s)
		if attack == 1:
			_check(st.rest == g.tick + 240 * 60, "Allow four minutes to recover after the second sortie")
		st.counter = "armor" if style != "air" else ""


# A controlled reserve lets the short suite check the dispatch boundary.
# The long tournament buys and trains every unit and plays to HQ loss.
func _column() -> void:
	var g := Game.new({"rival_size": "small"})
	var s := g.rival
	g.update(9)
	var apron: Vector2 = s.commander.state.plan.apron
	var first := g.spawn(s, "siege", apron)
	g.refresh(s, true)
	g.player.declare_war()
	g.update(1)
	_check(first.order.type != "attack" and s.commander.state.wave.is_empty(), "Wait for the column")
	var second := g.spawn(s, "siege", apron)
	g.refresh(s, true)
	s.crew_total = s.crew_used
	s.credits = 0
	s.commander._field(g, s)
	_check(not s.commander.state.wave, "Keep the only garrison home without a replacement fund")
	s.credits = 10000
	s.commander._field(g, s)
	_check(not s.commander.state.wave, "Refit a small outpost's only guns before the first assault")
	first.level = 3
	second.level = 3
	g.update(1)
	var attack: Dictionary = s.commander.next_attack()
	_check(attack.target == g.player.hq and attack.target in s.scouted and attack.size >= 2,
		"Commit against an observed HQ")
	_check(attack.get("in") == 20, "Give twenty seconds of warning")
	g.update(19)
	_check(not s.commander.state.wave and s.commander.next_attack().get("in") == 1, "Hold until departure")
	g.update(1)
	_check(s.commander.state.wave.size() == attack.size
			and s.commander.state.target == attack.target, "Leave on time with the announced force")
	_check(first.order.type == "attack" and first.order.target == second.order.target,
		"Commit both siege vehicles to the same target")


func _checkpoint() -> void:
	var g := Game.new({"rival_size": "large", "style": "shadow", "seed": 13})
	g.update(0.75)
	var data: Dictionary = bytes_to_var(var_to_bytes(Save.capture(g)))
	var copy := Save.restore(data, func(_game, _side): return Commander.new())
	_check(copy != null, "Resume a live Union")
	if not copy:
		return
	g.events.clear()
	g.update(10)
	copy.update(10)
	_check(g.events == copy.events and Save.capture(g) == Save.capture(copy),
		"Restored plans, scouting and production agree after 600 ticks")
	data.rival.commander.plan.pending.append("uninstalled")
	_check(Save.restore(data, func(_game, _side): return Commander.new()) == null,
		"Reject corrupt commander plans")


func _inherited() -> void:
	for name in ["war.iv", "ceasefire.iv"]:
		var file := FileAccess.open("res://tests/fixtures/skirmish-010/" + name, FileAccess.READ)
		var g := Legacy.convert(file.get_var(false), {}, func(_game, _side): return Commander.new())
		_check(g != null and g.rival.size == 3, "Take command of the original three sites")
		if not g:
			continue
		var s := g.rival
		var plan: Dictionary = s.commander.state.plan
		_check(not s.vanguard and s.units and plan.sites.size() == 3, "Keep the paid reserve")
		g.update(3)
		_check(plan.sites.size() == 14 and Routes.new(plan.sites, 40).route(plan.apron, Terrain.TANK_START).size() > 0,
			"Keep a route between the old refinery and the new barracks")
		g.update(27)
		_check(s.size >= 4 and s.buildings[3].kind == "power" and s.buildings[3].ready, "Buy power on the inherited site")
		var copy := Save.restore(Save.capture(g), func(_game, _side): return Commander.new())
		_check(copy != null and copy.rival.commander.snapshot() == s.commander.snapshot(), "Save the inherited plan")


func _services() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	var g := Game.new({"style": "shadow"})
	var s := g.rival
	var at := Vector2(8000, 3700)
	var bunker := g.structure(s, "bunker", at)
	var squad := g.spawn(s, "rocket", at - Vector2(210, 0))
	g.structure(s, "power", at + Vector2(700, 0))
	g.structure(s, "depot", at + Vector2(420, 0))
	var tank := g.spawn(s, "tank", at + Vector2(420, 320))
	var plant: Dictionary = s.buildings[1]
	plant.hp -= 200
	tank.hp = 20
	s.credits = 3000
	g.refresh(s, true)
	g.update(1)
	_check(tank.retreating and tank.order.type == "repair", "Pull a hurt tank back to a depot")
	g.update(3)
	_check(squad.inside == bunker.id, "Shelter rocket squads in a Bunker")
	_check(plant.hp > plant.max_hp - 200 and plant.mending, "Repair a damaged plant")
	var st: Dictionary = s.commander.state
	st.cut_off = true
	st.guarded = true
	st.launched = Siege.MOBILIZE * 60
	st.wave = [tank.id]
	st.forming = true
	st.goal = g.player.hq
	s.scouted[st.goal] = g.find(st.goal).duplicate()
	s.commander._support(s)
	_check(squad.inside == bunker.id, "Keep infantry under cover while the unescorted battery travels")
	st.last_positions[tank.id] = st.approach
	s.commander._support(s)
	_check(not squad.inside, "Release the Bunker as the lead vehicles reach the flank")

	g = Game.new({"style": "shadow"})
	var factory := g.structure(g.player, "factory", at)
	factory.hp = 900
	var engineer := g.spawn(g.rival, "engineer", at - Vector2(220, 0))
	for side in g.sides:
		g.refresh(side, true)
	g.player.declare_war()
	g.update(4)
	_check(factory.owner == "rival" and not g.find(engineer.id), "Capture a visible weakened works")


func _exposed() -> void:
	var g := Game.new({"commander": false})
	var gun: Dictionary = g.player.buildings[1]
	var site := {"pos": gun.pos + Vector2(250, 0)}
	g.rival.scouted.clear()
	_check(not Industry._exposed(g.rival, site), "Unknown gun cannot influence construction")
	g.rival.scouted[gun.id] = gun.duplicate(true)
	_check(Industry._exposed(g.rival, site), "Avoid rebuilding inside observed gun range")
	g.rival.scouted[gun.id].working = false
	_check(not Industry._exposed(g.rival, site), "A known power cut opens the site again")


func _raids() -> void:
	var g := Game.new({"style": "shadow"})
	var s := g.rival
	var ai: Commander = s.commander
	var hq := g.find(g.player.hq)
	var refinery: Dictionary = g.player.buildings[4].duplicate()
	s.scouted = {hq.id: hq, refinery.id: refinery}
	ai.state.plan.apron = hq.pos + Vector2.RIGHT * 1000
	refinery.pos = ai.state.plan.apron
	_check(ai._target(s, ai.state.need) == refinery.id, "An exposed refinery attracts an opening raid")
	ai.state.sortie = 1
	_check(ai._target(s, ai.state.need) == hq.id, "Replacement refineries cannot distract a full column forever")


func _wings() -> void:
	var g := Game.new({"rival_size": "medium"})
	var s := g.rival
	g.update(16)
	var ai: Commander = s.commander
	var st: Dictionary = ai.state
	g.player.declare_war()
	st.sortie = 2
	_check(Siege.active(s, st), "Use a second approach after two failed attacks")
	var hq: Dictionary = s.scouted[st.goal]
	var battery: Dictionary = s.scouted.values().filter(func(b): return b.kind == "power")[0]
	_check(Siege._battery(s, hq, battery.pos) == battery, "Silence a working plant first")
	var wounded := hq.duplicate()
	wounded.hp = 1000
	_check(not Siege._battery(s, wounded, battery.pos), "Stay on a damaged headquarters")
	st.target = st.goal
	st.wave = s.units.map(func(u): return u.id)
	st.initial = st.wave.size()
	st.forming = true
	st.launched = g.tick
	st.messengers.clear()
	Siege.assemble(g, s, st, ai._send)
	_check(st.wings[0].pos != st.wings[1].pos and st.wings[0].ids and st.wings[1].ids,
			"Both columns have a different approach")
	var data: Dictionary = bytes_to_var(var_to_bytes(Save.capture(g)))
	var copy := Save.restore(data, func(_game, _side): return Commander.new())
	_check(copy != null, "Save both columns before dispatch")
	if copy:
		g.events.clear()
		g.update(5)
		copy.update(5)
		_check(g.events == copy.events and Save.capture(g) == Save.capture(copy), "Both columns resume exactly")
	data.rival.commander.wings[1].ids = data.rival.commander.wings[0].ids
	_check(not Save.restore(data, func(_game, _side): return Commander.new()), "Reject a unit assigned to both columns")


func _lakeside() -> void:
	for seed in [41, 43]:
		var g := Game.new({"seed": seed, "rival_size": "medium"})
		g.player.commander = Commander.new("armor", "medium")
		var paid: Array = g.player.buildings.map(func(b): return b.pos)
		g.update(35)
		var plan: Dictionary = g.player.commander.state.plan
		_check(plan.has("threat") and plan.sites.size() == 14, "Plan against an observed nearby HQ")
		_check(paid == plan.sites.slice(0, paid.size()).map(func(b): return b.pos), "Keep the outpost intact")
		for b in plan.sites:
			if b.kind in ["factory", "district"]:
				_check(Terrain.distance(b.pos, plan.threat) > 960, "Shelter Housing and Vehicle Works")
		var st: Dictionary = g.player.commander.state
		g.player.declare_war()
		g.time = 1440.0
		g.tick = 1440 * 60
		var old: Vector2 = plan.apron
		g.player.commander._field(g, g.player)
		_check(plan.get("regrouped") and plan.apron != old and not Siege.forward(g.player, st),
				"Keep new siege vehicles away from the contested lane")
		_check(Siege.strength(g.player, st, 4) == 4, "Break a long recruiting deadlock")
		g.time = Siege.MOBILIZE
		g.tick = Siege.MOBILIZE * 60
		st.sortie = 2
		_check(Siege.strength(g.player, st, 4) >= 7, "Save for a fresh headquarters after two losses")
		g.player.scouted[st.goal].hp = 1200
		_check(Siege.strength(g.player, st, 4) == 4, "Finish a wounded headquarters without waiting")
		g.time = Siege.REINFORCE
		g.tick = Siege.REINFORCE * 60
		st.launched = g.tick - 1800
		g.player.scouted[st.goal].hp = 0.05 * g.player.scouted[st.goal].max_hp
		_check(Siege.strength(g.player, st, 2) == 2, "Release the reserve against a nearly ruined HQ")
		g.player.scouted[st.goal].hp *= 5
		_check(Siege.strength(g.player, st, 2) == 3, "Send a third gun past a recalled guard")
		g.player.lost.engineer = 2
		_check(Industry._exhausted(g.player, st, "engineer") and not Industry._exhausted(g.player, st, "siege"),
				"Stop feeding engineers into the contested lane without cutting siege production")


# Advance the field clock in isolated late-game tactical fixtures.
func _depart(g, s) -> void:
	for second in 21:
		if second:
			g.tick += 60
			g.time += 1
		s.commander._field(g, s)


func _standoff() -> void:
	var g := Game.new({"rival_size": "large"})
	var s := g.rival
	g.update(16)
	g.player.declare_war()
	g.time = Siege.FORWARD
	g.tick = Siege.FORWARD * 60
	var ai: Commander = s.commander
	var st: Dictionary = ai.state
	st.plan.erase("threat")
	st.sortie = 3
	var home: Vector2 = st.plan.apron
	for i in 15:
		g.spawn(s, "siege", home)
	g.refresh(s, true)
	_depart(g, s)
	_check(st.plan.has("battery") and st.plan.apron == home,
			"Keep the home guard post when the guns muster forward")
	_check(st.get("hook") and st.wings[0].ids.size() > st.wings[1].ids.size(),
			"Lead with a smaller diversion in a long siege")
	var restored := Commander.new()
	_check(restored.restore(ai.snapshot()) and restored.snapshot() == ai.snapshot(), "Save the diversion")
	var broken := ai.snapshot()
	broken.plan.battery = Vector2.INF
	_check(not restored.restore(broken), "Reject invalid field assembly points")
	var hq: Dictionary = g.find(s.hq)
	Weapon.hit(g, hq, hq.hp * 2 / 3, g.player.hq)
	ai._field(g, s)
	_check(not st.wave and st.messengers and st.messengers[0].pos == home,
			"Even a late push returns to headquarters below half health")
	# Large can afford a depot, but it must not turn every sortie into
	# another long return trip for repairs.
	hq.hp = hq.max_hp
	g.time = Siege.MOBILIZE
	g.tick = Siege.MOBILIZE * 60
	st.launched = g.tick - 21600
	st.rest = 0
	st.defend = 0
	st.initial = 0
	st.messengers.clear()
	_depart(g, s)
	_check(st.wave.size() >= 9 and not s.orders.retreat, "Stand ground after repeated delays at the depot")
	st.messengers.clear()
	st.forming = false
	st.commit = g.tick
	Siege.press(g, s, st, ai._send)
	_check(st.messengers.size() == st.wave.size() and st.messengers.all(
			func(order): return order.ids.size() == 1 and order.target == st.goal),
			"A Vanguard with no route cannot invalidate another gun's final order")
	_check(restored.restore(ai.snapshot()) and restored.snapshot() == ai.snapshot(),
			"Remember individual firing orders between ticks")
	g.time = Siege.REINFORCE
	g.tick = Siege.REINFORCE * 60
	st.wave = st.wave.slice(0, 2)
	st.messengers.clear()
	var survivors: Array = st.wave.duplicate()
	var exposed: Dictionary = s.scouted[st.goal]
	exposed.hp = exposed.max_hp * 0.6
	st.launched = g.tick - 45 * 60
	ai._field(g, s)
	var reinforcements: bool = not st.messengers.is_empty()
	for order in st.messengers:
		if order.target or order.ids.any(func(id): return id in survivors):
			reinforcements = false
		if order.pos != st.approach and order.pos not in st.last_positions.values():
			reinforcements = false
	_check(reinforcements and st.wave.size() > 3 and ai.next_attack().size == st.wave.size(),
			"Send fresh guns through a breach and update the reading without interrupting the survivors")
	exposed.hp = exposed.max_hp
	st.launched = g.tick - 91 * 60
	st.wave = survivors
	st.messengers.clear()
	ai._fight(g, s, [])
	_check(not st.wave and not st.messengers, "Prepare reinforcements without calling the last two guns home")
	st.wave = s.units.slice(0, 6).map(func(u): return u.id)
	st.initial = st.wave.size()
	st.target = st.goal
	s.size = st.limit + 1
	var target: Dictionary = s.scouted[st.goal]
	target.hp = target.max_hp
	Siege.assemble(g, s, st, ai._send)
	_check(st.get("hook", false) and st.wings[0].ids.size() > st.wings[1].ids.size(),
			"Exploit a captured foothold to split the enemy guard")
	s.size = st.limit
	st.messengers.clear()
	st.erase("wings")
	st.forming = true
	Siege.assemble(g, s, st, ai._send)
	_check(not st.forming and st.messengers.size() == st.wave.size() and st.messengers.all(
			func(order): return order.target == st.goal), "Change course when flanking leaves headquarters intact")
	st.messengers.clear()
	st.style = "shadow"
	st.forming = true
	st.erase("wings")
	target.hp = target.max_hp / 6
	Siege.assemble(g, s, st, ai._send)
	_check(st.forming and st.has("wings"), "Keep flanking cover for the larger army")
	st.messengers.clear()
	st.limit = 14
	st.erase("wings")
	Siege.assemble(g, s, st, ai._send)
	_check(not st.forming and st.messengers.size() == st.wave.size() and st.messengers.all(
			func(order): return order.target == st.goal), "Skip the long detour for the last salvos")
	# Put the far post on known open terrain. A blocked post would
	# suppress the maneuver at any health.
	target = target.duplicate()
	target.pos = Terrain.START[0] + Vector2.RIGHT * 1020
	st.plan.apron = target.pos + Vector2.from_angle(-0.25) * 880 / Terrain.GROUND
	st.plan.sites[0].pos = target.pos + Vector2.RIGHT * 1800
	target.hp = target.max_hp / 3
	_check(Siege._pass_guard(g, st, target, ai._send), "Pass the guard against a stronger HQ")
	target.hp = target.max_hp / 6
	_check(not Siege._pass_guard(g, st, target, ai._send),
			"Finish a short flanking move before the wounded HQ recovers")


func _lost_target() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	var g := Game.new({"commander": false})
	var s := g.player
	var site: Dictionary = g.rival.buildings[1]
	s.scouted[site.id] = site.duplicate(true)
	s.declare_war()
	var u: Dictionary = g.find(s.vanguard)
	_check(not s.sees(site.pos) and s.attack([u.id], site.id) == "", "March on a remembered site")
	g.update(1)
	var path: Array = u.path.duplicate()
	_check(g.rival.sell(site.id) == "", "Sell the hidden site")
	g.update(Game.TICK)
	_check(u.moving and u.order.type == "attack" and u.path == path, "A hidden sale cannot cancel a march")
	_check(s.attack([u.id], site.id) == "", "The same order is legal until the site is seen")
	var copy := Save.restore(bytes_to_var(var_to_bytes(Save.capture(g))))
	_check(copy != null, "Restore a march towards an absent building")
	if copy:
		g.events.clear()
		g.update(10)
		copy.update(10)
		_check(g.events == copy.events and Save.capture(g) == Save.capture(copy), "Replay 600 ticks in fog")
	for i in 100:
		g.update(0.5)
		if u.order.type != "attack":
			break
	_check(u.order.type == "guard" and u.order.pos == site.pos and not s.scouted.has(site.id),
			"Guard an empty site only after confirming the loss")

	g = Game.new({"rival_size": "small"})
	s = g.rival
	var ai: Commander = s.commander
	var st := ai.state
	var gun := g.spawn(s, "siege", st.plan.apron)
	g.refresh(s, true)
	g.player.declare_war()
	st.wave = [gun.id]
	st.initial = 1
	st.target = g.player.hq
	# Lose both the sighting and the fallback before the order arrives.
	s.scouted.erase(st.target)
	ai._send([gun.id], st.target, Vector2(-100, -100))
	ai._dispatch(s)
	s.scouted[st.target] = g.find(st.target).duplicate(true)
	var restored := Commander.new()
	_check(restored.restore(ai.snapshot()) and restored.state.route_retry[gun.id] == g.tick + 480,
			"Remember a failed route across a save")
	g.update(2)
	_check(not gun.moving, "Give a blocked formation time to clear")
	g.update(8)
	_check(gun.moving and gun.order.target == st.target, "Reissue a stalled column member's order")


func _change_flank() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	var g := Game.new({"rival_size": "medium", "style": "armor"})
	var s := g.rival
	var ai: Commander = s.commander
	var st := ai.state
	g.player.declare_war()
	g.time = Siege.MOBILIZE
	g.tick = Siege.MOBILIZE * 60
	st.goal = g.player.hq
	var target: Dictionary = g.find(st.goal).duplicate(true)
	s.scouted = {st.goal: target}
	target.hp = target.max_hp / 3
	st.plan.erase("threat")
	st.sortie = 3
	for i in 10:
		g.spawn(s, "siege", st.plan.apron)
	g.refresh(s, true)
	_depart(g, s)
	_check(st.wave and st.plan.has("battery"), "Send the battery past a recalled guard")
	var post: Vector2 = st.plan.battery
	st.wave.clear()
	ai._field(g, s)
	_check(st.plan.battery != post and st.plan.battery != st.plan.apron,
			"Replace a lost column on the opposite approach")
	var copy := Commander.new()
	_check(copy.restore(ai.snapshot()) and copy.snapshot() == ai.snapshot(), "Save the new approach")
	var bad := ai.snapshot()
	bad.plan.switched = 1
	_check(not copy.restore(bad), "Reject malformed flank orders")

	# One stranded escort at home can keep a fresh battery waiting
	# for the entire previous wave's timeout.
	var escort: Dictionary = g.find(s.vanguard)
	g.structure(s, "wall", escort.pos)
	g.refresh(s, true)
	st.wave = [escort.id]
	st.initial = 8
	st.messengers.clear()
	ai._send(st.wave, st.goal, target.pos)
	ai._dispatch(s)
	_check(not st.wave and not st.initial, "Release the reserve if its last escort has no route")

	_check(st.get("cut_off", false) and copy.restore(ai.snapshot()) and copy.snapshot() == ai.snapshot(),
			"Remember that Vanguard could not join the attack")
	st.style = "shadow"
	st.wave = s.units.filter(func(u): return u.kind == "siege").slice(0, 2).map(func(u): return u.id)
	st.initial = 2
	st.forming = true
	st.erase("wings")
	target.hp = target.max_hp / 6
	g.time = Siege.REINFORCE
	Siege.assemble(g, s, st, ai._send)
	_check(st.forming and st.has("wings"), "An unescorted pair keeps to the flank")


func _counterattack(short_lane: bool) -> void:
	var g := Game.new({"rival_size": "medium"})
	var s := g.rival
	g.update(16)
	g.player.declare_war()
	g.time = Siege.REINFORCE
	g.tick = Siege.REINFORCE * 60
	var ai: Commander = s.commander
	var st: Dictionary = ai.state
	if short_lane:
		st.plan.threat = g.find(g.player.hq).pos
	else:
		st.plan.erase("threat")
	st.sortie = 3
	var hq := g.find(s.hq)
	hq.hp = hq.max_hp / 3
	for i in 8:
		g.spawn(s, "siege", st.plan.apron)
	g.refresh(s, true)
	_depart(g, s)
	_check(st.wave.size() >= 7, "Counterattack with a full battery while headquarters repairs")
	st.danger = {"pos": hq.pos, "kind": "operator"}
	ai._field(g, s)
	_check(not st.wave.is_empty(), "A lone operator cannot turn an entire counterattack around")
	st.danger = {"pos": hq.pos, "kind": "tank"}
	ai._field(g, s)
	_check(not st.wave and st.reason.begins_with("Recall"), "Recall the counterattack when the guard sees a threat")
