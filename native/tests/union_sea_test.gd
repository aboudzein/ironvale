extends "res://tests/skirmish_sea_test.gd"
const Commander = preload("res://game/skirmish/commander/commander.gd")
const Escort = preload("res://game/skirmish/commander/escort.gd")
const Navy = preload("res://game/skirmish/commander/navy.gd")
const Ports = preload("res://game/skirmish/commander/ports.gd")
const Signals = preload("res://game/skirmish/commander/signals.gd")
const Siege = preload("res://game/skirmish/commander/siege.gd")
const Industry = preload("res://game/skirmish/commander/industry.gd")
const Fog = preload("res://game/skirmish/fog.gd")
const Sound = preload("res://maps/kestrel-sound.json")


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(Sound.data))
	_starts()
	_passes()
	_column()
	_report()
	_perimeter()
	_ports()
	_armored_port()
	_mobilize()
	_restore_power()
	_late_crossing()
	_air_budget()
	_refits()
	_warnings()
	_resume_patrol()
	_submerging()
	_battery()
	_gun_range()
	_spotters()
	_radar_fire()
	_union_crossing(false)
	_union_crossing(true)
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


func _passes() -> void:
	var g := Game.new({"seed": 181})
	for s in g.sides:
		var plan := {"apron": g.find(s.vanguard).pos}
		var target: Vector2 = g.find(g.enemy(s.id).hq).pos
		var post := Siege.deploy(s, plan, target)
		check(post.x < target.x and post != plan.apron, "Both shores rally on the near side of the pass")


func _column() -> void:
	var g := Game.new({"style": "shadow", "seed": 181})
	var s = g.rival
	var ai: Commander = s.commander
	var target: Dictionary = g.find(g.player.hq)
	Fog.remember(s, target)
	g.player.declare_war()
	g.tick = 91
	ai._observe(g, s)
	var st := ai.state
	st.target = target.id
	st.aim = target.pos
	st.launched = 31
	var gun := g.spawn(s, "siege", st.plan.apron)
	st.wave = [gun.id, g.spawn(s, "tank", st.plan.apron).id, g.spawn(s, "rocket", st.plan.apron).id]
	st.initial = st.wave.size()
	check(s.attack(st.wave, target.id) == "", "Dispatch the mixed column")
	var report := ai.next_attack()
	check(Siege.gather(g, s, st, ai._send), "Stop on the actual route across the pass")
	if not st.has("march"):
		return
	var post: Vector2 = st.march.post
	check(Terrain.distance(post, target.pos) > 1400 and post.x < target.pos.x, "Gather outside the western perimeter")
	check(ai.next_attack() == report, "No new countdown or change of force")
	var saved := ai.snapshot()
	var invalid := ai.snapshot()
	invalid.march.post = Vector2.INF
	check(not ai.restore(invalid) and ai.restore(saved), "Validate the saved rendezvous")
	st = ai.state
	g.tick += 60
	st.last_positions[st.wave[1]] = post
	check(Siege.gather(g, s, st, ai._send), "Tanks wait for the guns")
	var timeout := ai.snapshot()
	for id in st.wave:
		st.last_positions[id] = post
	check(not Siege.gather(g, s, st, ai._send) and st.messengers.back().target == target.id, "Press together")
	ai.restore(timeout)
	g.tick = ai.state.march.until
	check(not Siege.gather(g, s, ai.state, ai._send), "A trapped gun cannot hold up the column indefinitely")
	ai.restore(saved)
	ai.state.forming = true
	g.tick = ai.state.launched + Siege.GATHER_LIMIT
	ai._fight(g, s, [])
	check(not ai.state.forming and ai.state.commit > g.tick, "No second wait at the same position")


func _report() -> void:
	var g := Game.new({"style": "shadow"})
	var s = g.rival
	var st: Dictionary = s.commander.state
	st.offensive = true
	st.wait_until = g.tick + 9000
	check(not Signals.awaiting_report(s, st), "No report from an empty Bureau")
	var u := g.spawn(s, "operator", st.plan.apron)
	check(Signals.awaiting_report(s, st), "Allow a field operator to reach its target")
	g.remove(u)
	check(not Signals.awaiting_report(s, st), "Stop waiting after losing the investigator")


func _perimeter() -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	var g := _bay()
	var s = g.rival
	for b in s.buildings.duplicate():
		if b.jobs.has("weapon"):
			g.remove(b)
	g.remove(g.find(s.vanguard))
	var home: Vector2 = g.find(s.hq).pos
	var gun := g.structure(s, "cannon", home + Vector2.RIGHT * 250)
	g.refresh(s, true)
	check(Industry._needed_at_home(s, gun), "Do not sell the last ground gun while the army is out")
	check(Industry._needed_at_home(s, gun, true), "Even a Bureau needs a guard")
	g.spawn(s, "tank", home + Vector2.RIGHT * 375)
	check(not Industry._needed_at_home(s, gun), "A mobile guard can relieve the gun")
	g.spawn(g.player, "tank", home + Vector2.RIGHT * 470)
	g.refresh(s, true)
	check(Industry._needed_at_home(s, gun), "Do not retire a gun in contact")
	check(not Industry._needed_at_home(s, gun, true), "A visitor cannot block the first Bureau in the truce")
	g.player.declare_war()
	check(Industry._needed_at_home(s, gun, true), "Keep the gun when the visitor can shoot")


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


func _armored_port() -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	var g := _bay()
	var s = g.rival
	var ai := Commander.new("armor", "medium")
	ai.prepare(g, s)
	ai._observe(g, s)
	var st := ai.state
	check(not st.sea.has("shipyard"), "Armor starts on land")
	g.tick = 1080 * 60
	g.time = 1080
	ai._observe(g, s)
	check(st.sea.has("shipyard") and st.plan.sites.any(func(b): return b.kind == "shipyard"),
			"Armor reserves a coastal lot at minute 18")
	if not st.sea.has("shipyard"):
		return
	check(not s.place("shipyard", st.sea.shipyard), "Armor can build on its chosen shore")
	var dock: Dictionary = s.buildings.back()
	g.update(47)
	s.lost.lander = 3
	st.sea.landings = 2
	Ports.train(s, {"shipyard": [dock]}, {"boat": 1}, st)
	check(dock.queue == ["lander"], "Replace a lost craft after repeated crossings")


func _mobilize() -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	var g := _bay()
	var s = g.rival
	var ai := Commander.new("armor", "large")
	ai.prepare(g, s)
	var st := ai.state
	st.goal = g.player.hq
	st.sea = {"shipyard": EAST, "joint": true}
	g.player.declare_war()
	Fog.remember(s, g.find(st.goal))
	check(Siege.clock(st, Siege.MOBILIZE) == 24 * 60 and Siege.clock(st, Siege.REINFORCE) == 28 * 60,
			"Mobilize the coastal army two minutes earlier")
	check(Siege.clock({"limit": 8}, Siege.MOBILIZE) == 26 * 60, "Keep the Small clock")
	g.time = Siege.clock(st, Siege.MOBILIZE)
	g.tick = 60 * int(g.time)
	var works: Dictionary = s.buildings.filter(func(b): return b.kind == "factory")[0]
	works.raising = 3
	g.finish_site(works)
	var mill := g.structure(s, "refinery", EAST + Vector2(460, -780))
	var dock := g.structure(s, "shipyard", EAST, PI)
	g.refresh(s, true)
	var sites := {"factory": [works], "refinery": [mill], "shipyard": [dock]}
	check(not Industry._battery(s, st, sites, {}), "The land column can move before the dock claims the budget")
	g.time = 26 * 60
	g.tick = 60 * int(g.time)
	check(Industry._battery(s, st, sites, {}) and dock.queue == ["lander"], "Replace the transport first")
	check(Industry._battery(s, st, sites, {"lander": 1}) and works.queue == ["siege"], "Field guns before optional upgrades")
	check(not Industry._battery(s, st, sites, {"lander": 1, "siege": 20}), "Release the budget after filling both groups")


func _restore_power() -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	var g := _bay()
	var s = g.rival
	var ai := Commander.new("armor", "medium")
	ai.prepare(g, s)
	var st := ai.state
	st.plan.retire = []
	var plants: Array = s.buildings.filter(func(b): return b.kind == "power")
	for i in 2:
		g.remove(plants.pop_back())
	for b in plants:
		b.raising = 3
		g.finish_site(b)
	var depot := g.structure(s, "depot", EAST + Vector2(640, -160))
	var shield := g.structure(s, "shield", EAST + Vector2(640, -560))
	st.plan.sites.append({"kind": "shield", "pos": shield.pos, "radius": shield.radius})
	g.refresh(s, true)
	s.supply = s.demand - 10
	check(s.size == st.limit, "No free lot for another plant")
	Industry._recover(s, st, {"depot": [depot], "shield": [shield], "power": plants}, {})
	check(not g.find(shield.id) and not g.find(depot.id).is_empty(), "Trade the Shield before the Depot")
	check(st.plan.sites.back().kind == "power" and s.buildings.any(func(b): return b.kind == "power" and b.raising),
			"Turn the old lot into a Power Plant")


func _late_crossing() -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	var g := Game.new({"style": "armor", "rival_size": "medium"})
	var s = g.rival
	var ai: Commander = s.commander
	var st := ai.state
	var hq := g.find(g.player.hq)
	Fog.remember(s, hq)
	g.player.declare_war()
	g.time = 31 * 60
	g.tick = 60 * int(g.time) + 31
	st.goal = hq.id
	st.air = {}
	st.sea = {"shipyard": EAST}
	for i in 8:
		g.spawn(s, "siege", st.plan.apron)
	g.refresh(s, true)
	ai._field(g, s)
	check(st.get("countdown") == 20 and st.expected >= 5, "The road can launch without a craft")
	st.erase("countdown")
	var craft := g.spawn(s, "lander", EAST + Vector2.LEFT * 190)
	for u in s.units:
		if u.kind == "siege" and craft.aboard.size() < craft.hold:
			u.inside = craft.id
			craft.aboard.append(u.id)
	Navy.Landing.prepare(s, st)
	Navy.Landing.prepare(s, st)
	check(st.sea.get("loaded") == g.tick and craft.aboard.size() == 4, "Wait at home with four guns aboard")
	if not st.sea.has("loaded"):
		return
	check(Navy.Landing.first(s, st, 4), "The loaded craft takes priority over the road")
	var saved := ai.snapshot()
	var bad := saved.duplicate(true)
	bad.sea.wait_until = "later"
	check(not ai.restore(bad), "Reject an invalid land deadline")
	bad = saved.duplicate(true)
	bad.sea.joint = 1
	check(not ai.restore(bad), "Reject an invalid fleet plan")
	check(ai.restore(saved), "Remember the column's wait")
	st = ai.state
	g.tick += 60 * 60
	check(not Navy.Landing.first(s, st, 4), "The column waits at most a minute for a stalled crossing")
	g.tick -= 60 * 60
	Navy.step(s, st)
	check(ai.next_attack().get("in") == 20 and ai.next_attack().get("by") == "sea",
			"Give the craft the first warning")
	for i in 20:
		g.tick += 60
		Navy.step(s, st)
	check(craft.order.type == "unload", "The craft sails after its own warning")
	g.tick += 60
	ai._field(g, s)
	check(ai.next_attack().get("in") == 20 and ai.next_attack().get("by") == "ground",
			"Give the road its own warning once the craft has sailed")


func _air_budget() -> void:
	Terrain.use_map(Terrain.decode(Sound.data))
	var g := Game.new({"style": "air", "rival_size": "large"})
	var s = g.rival
	var st: Dictionary = s.commander.state
	st.sea = {}
	st.air = {"tank": true, "ready": 1}
	Ports.observe(s, st, [], true)
	check(not st.sea.has("shipyard"), "Do not buy a second front as soon as the runway opens")
	Ports.observe(s, st, [{"kind": "boat"}], true)
	check(st.sea.has("shipyard") and st.sea.get("sighted"), "Air answers a visible fleet without waiting")


func _refits() -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	var g := Game.new({"style": "shadow"})
	var s = g.rival
	var ai: Commander = s.commander
	for site in [["power", -260], ["refinery", 0], ["factory", 260]]:
		if not s.buildings.any(func(b): return b.kind == site[0]):
			g.structure(s, site[0], ai.state.plan.apron + Vector2(-420, site[1]))
	var craft := g.spawn(s, "lander", EAST + Vector2.LEFT * 240)
	var aboard := g.spawn(s, "siege", craft.pos)
	aboard.inside = craft.id
	craft.aboard.append(aboard.id)
	var waiting := g.spawn(s, "siege", ai.state.plan.apron)
	g.refresh(s, true)
	s.credits = 9000
	s.alloy = 200
	Industry.step(s, ai.state)
	check(waiting.refitting and not aboard.refitting, "A siege vehicle aboard must not hold up the refits ashore")


func _warnings() -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	var g := Game.new({"style": "shadow"})
	var s = g.rival
	var ai: Commander = s.commander
	var hull := g.spawn(s, "submarine", EAST + Vector2.LEFT * 240)
	var rig := g.structure(g.player, "offshore", Terrain.DEPOSITS[0])
	Fog.remember(s, rig)
	s.scouted[rig.id].kind = "pack_rig"
	check(Navy._objective(s, hull).get("id") == rig.id, "A submarine recognizes an extension rig")
	s.scouted[rig.id].kind = rig.kind
	g.player.declare_war()
	g.tick = 31
	ai._observe(g, s)
	Navy.step(s, ai.state)
	var report := {"by": "sea", "target": rig.id, "pos": rig.pos, "size": 1, "in": 20}
	check(ai.next_attack() == report, "Announce a submarine raid")
	if not ai.state.sea.has("mission"):
		return
	var invalid := ai.snapshot()
	invalid.sea.mission.ids.append(hull.id)
	check(not ai.restore(invalid), "A ship cannot be counted twice")
	check(ai.restore(ai.snapshot()), "Remember the warning")
	for second in 20:
		g.tick += 60
		Navy.step(s, ai.state)
		report["in"] -= 1
		check(ai.next_attack() == report, "Keep the announced hull and target")
	check(hull.order.type == "attack" and hull.order.target == rig.id, "The promised submarine sails")


func _resume_patrol() -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	var g := _bay()
	var s = g.rival
	g.structure(s, "shipyard", EAST, PI)
	var boat := g.spawn(s, "boat", Vector2(3020, 2190))
	g.refresh(s, true)
	boat.hp = 25
	s.orders.enabled = true
	g.update(1)
	check(boat.retreating and boat.order.type == "repair", "A wounded Patrol Boat goes to the slip")
	g.update(16)
	check(boat.hp == boat.max_hp and boat.order.type == "guard", "The crew returns a repaired boat to its old post")
	var state := {"sea": {"shipyard": EAST, "mission": {"ids": [boat.id]}}}
	Ports.patrol(s, state)
	check(boat.order.type == "guard", "Keep a ship assigned to a mission at its station")
	state.sea.erase("mission")
	Ports.patrol(s, state)
	check(boat.order.type == "patrol", "Resume the circuit after repairs")


func _submerging() -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	var g := Game.new({"style": "shadow"})
	var s = g.rival
	var ai: Commander = s.commander
	var hull := g.spawn(s, "submarine", EAST + Vector2.LEFT * 240)
	var contact := g.spawn(g.player, "submarine", EAST + Vector2.LEFT * 440)
	g.refresh(s, true)
	g.player.declare_war()
	g.tick = 31
	contact.hidden = false
	ai._observe(g, s)
	Navy.step(s, ai.state)
	check(ai.next_attack().get("target") == contact.id, "A surfaced submarine is a valid target")
	g.tick += 60
	contact.hidden = true
	Navy.step(s, ai.state)
	check(not ai.next_attack() and hull.order.type != "attack", "Lose the target as soon as it dives")


func _battery() -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	var g := _bay()
	var s = g.rival
	var dock := g.structure(s, "shipyard", EAST, PI)
	dock.raising = 3
	g.finish_site(dock)
	var gun := g.structure(g.player, "coastal", WEST - Vector2.RIGHT * 120)
	g.refresh(g.player, true)
	g.refresh(s, true)
	Fog.remember(s, gun)
	s.scouted[gun.id].kind = "pack_battery"
	check(Escort.batteries(s).any(func(b): return b.id == gun.id), "Recognize a battery by its hull aim")
	s.lost.submarine = 1
	var plan := {"style": "shadow", "sea": {"shipyard": EAST, "sighted": true}, "limit": 14, "goal": 0}
	Ports.train(s, {"shipyard": [dock]}, {"boat": 1}, plan)
	check(dock.queue == ["frigate"], "Shell a known battery before buying another submarine")


func _gun_range() -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	var g := _bay()
	var s = g.rival
	var frigate := g.spawn(s, "frigate", EAST + Vector2.LEFT * 220)
	var target := g.structure(g.player, "power", WEST - Vector2.RIGHT * 662)
	s.scouted.clear()
	g.spawn(s, "scout", target.pos + Vector2.UP * 150)
	g.refresh(s, true)
	s.scouted.clear()
	Fog.remember(s, target)
	check(not Navy._objective(s, frigate), "Leave clearance for the hull before promising a bombardment")
	frigate.range = 805
	check(Navy._objective(s, frigate).get("id") == target.id, "Long Barrels bring the same target into reach")


func _spotters() -> void:
	var g := Game.new({"commander": false})
	var s := g.rival
	var ship := g.spawn(s, "frigate", WEST + Vector2.RIGHT * 565)
	var gun := g.structure(g.player, "coastal", WEST - Vector2.RIGHT * 120)
	var plant := g.structure(g.player, "power", WEST - Vector2.RIGHT * 400)
	g.structure(g.player, "power", WEST + Vector2(-400, 300))
	g.refresh(g.player, true)
	g.refresh(s, true)
	Fog.remember(s, plant)
	check(not s.detected(plant.pos) and not Navy._objective(s, ship), "Remembered ground is not a firing solution")
	var spotter := g.spawn(s, "scout", WEST + Vector2(-280, 80))
	g.refresh(s, true)
	g.player.declare_war()
	Fog.remember(s, gun)
	var sea := {"shipyard": EAST, "ashore": g.tick, "escort": {"id": ship.id, "beach": WEST, "post": WEST + Vector2(1240, 0)}}
	check(not Navy._objective(s, ship), "No unsupported rush at a known coastal battery")
	check(Escort.step(s, sea) and ship.order.target == gun.id, "A spotted gun gets priority over a soft target")
	g.remove(spotter)
	g.refresh(s, true)
	check(Escort.step(s, sea) and ship.order.type == "guard", "Withdraw to the screen when the spotter is gone")
	g.spawn(s, "scout", WEST + Vector2(-280, 80))
	g.refresh(s, true)
	check(Escort.step(s, sea) and ship.order.target != gun.id, "Do not run the same battery twice")
	ship.hp = 1
	s.orders.change("auto/enabled/on")
	s.orders.change("auto/retreat/25")
	check(not Escort.step(s, sea) and not sea.has("escort"), "Respect the fleet retreat line")


func _radar_fire() -> void:
	var g := Game.new({"commander": false})
	var s := g.rival
	var ship := g.spawn(s, "frigate", WEST + Vector2.RIGHT * 565)
	var target := g.structure(g.player, "power", WEST - Vector2.RIGHT * 120)
	g.structure(s, "power", WEST + Vector2(-400, 900))
	var radar := g.structure(s, "radar", WEST + Vector2(-400, 1000))
	g.refresh(s, true)
	s.scouted.clear()
	Fog.remember(s, target)
	g.player.declare_war()
	check(not s.sees(target.pos) and Navy._objective(s, ship).get("id") == target.id,
			"Radar alone can spot a known building")
	var state := {"sortie": 0, "danger": true, "sea": {"shipyard": EAST, "launched": g.tick,
			"mission": {"target": target.id, "pos": target.pos, "in": 0, "ids": [ship.id]}}}
	check(not s.attack([ship.id], target.id), "Allow an attack with a working radar")
	s.switch(radar.id)
	Navy.step(s, state)
	check(not s.detected(target.pos) and not state.sea.has("mission") and ship.order.type != "attack",
			"Break off a bombardment when radar goes dark")
	s.switch(radar.id)
	state.sea = {"shipyard": EAST, "launched": g.tick, "retry": 999999,
			"mission": {"target": target.id, "pos": target.pos, "in": 0, "ids": [ship.id]}}
	check(not s.attack([ship.id], target.id), "Resume with radar")
	g.remove(target)
	g.update(1)
	Navy.step(s, state)
	check(not state.sea.has("mission") and not s.scouted.has(target.id), "End the raid when its target has fallen in the fog")


func _union_crossing(escorted: bool) -> void:
	Terrain.use_map(Terrain.decode(Bay.data))
	var g := Game.new({"style": "shadow", "rival_size": "medium"})
	var s = g.rival
	var ai: Commander = s.commander
	var hq := g.find(g.player.hq)
	Fog.remember(s, hq)
	var craft := g.spawn(s, "lander", EAST + Vector2.LEFT * 190)
	if escorted:
		g.spawn(s, "frigate", EAST + Vector2.LEFT * 400)
	var ids := []
	for i in 4:
		ids.append(g.spawn(s, "siege", ai.state.plan.apron).id)
	g.refresh(s, true)
	ai.state.sea = {"shipyard": EAST}
	g.player.declare_war()
	for i in 55:
		g.update(1)
		if ai.next_attack().get("by") == "sea":
			break
	var report := ai.next_attack()
	check(report.get("by") == "sea" and report.get("size") == (2 if escorted else 1) and report.get("in") == 20 \
			and report.get("target") == hq.id and craft.aboard.size() == 4, "Announce only the crossing hulls")
	if report.get("by") != "sea":
		return
	g.update(23)
	check(craft.order.type == "unload" and craft.moving, "Cross after twenty seconds")
	check(ai.state.sea.has("escort") == escorted, "Dispatch the announced escort with the craft")
	if escorted:
		var bad: Dictionary = ai.state.sea.duplicate(true)
		bad.escort.id += 1
		check(not Navy.valid(bad), "Only the announced escort belongs to the crossing")
		check(not Navy.valid({"batteries": ["5"]}), "Reject malformed battery memory")
	var crossing: Dictionary = ai.state.sea.mission.duplicate(true)
	var saved := Save.capture(g)
	var twin := Save.restore(bytes_to_var(var_to_bytes(saved)), func(_g, _s): return Commander.new())
	check(twin != null and twin.rival.commander.next_attack() == ai.next_attack(), "Resume a 0.15.0 crossing without loading time")
	var old := saved.duplicate(true)
	old.version = 5
	old.erase("strategic")
	for side in g.sides:
		old[side.id].orders.erase("scan")
		old[side.id].orders.erase("dome")
		for kind in ["reactor", "interceptor", "satellite", "silo", "bastion"]:
			old[side.id].orders.levels.erase(kind)
	var previous := Save.restore(old, func(_g, _s): return Commander.new())
	check(previous != null and previous.rival.commander.next_attack() == ai.next_attack(), "Resume a 0.14 crossing")
	if previous:
		previous.update(45)
		check(previous.find(craft.id).aboard.is_empty(), "The old landing reaches shore")
	if not twin:
		return
	for i in 45:
		g.update(1)
		twin.update(1)
		if ai.state.sea.has("ashore"):
			break
	check(craft.aboard.is_empty() and ids.all(func(id):
		var u := g.find(id)
		return u and not u.inside and u.order.target == hq.id), "All four walk off and press the announced target")
	check(Save.capture(g) == Save.capture(twin), "The restored landing follows the same orders")
	# Replay the review with one casualty on the beach.
	if not ai.state.sea.has("ashore"):
		return
	s.hold(ids)
	g.remove(g.find(ids.pop_front()))
	ai.state.sea.erase("ashore")
	ai.state.sea.mission = crossing
	Navy.step(s, ai.state)
	check(ids.all(func(id): return g.find(id).order.target == hq.id), "Survivors still advance after a beach casualty")
