extends RefCounted
## Only public map landmarks, the side's own records and its observations
## enter the plan. Orders in transit are part of the checkpoint too.
const Reserves = preload("reserves.gd")
const Navy = preload("navy.gd")
const Ports = preload("ports.gd")
const GunLine = preload("gun_line.gd")
const Rampart = preload("rampart.gd")
const Strategy = preload("strategy.gd")
const Sorties = preload("sorties.gd")
const Air = preload("air.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Siege = preload("siege.gd")
const Base = preload("base.gd")
const Industry = preload("industry.gd")
const Signals = preload("signals.gd")
const Terrain = preload("res://game/terrain.gd")
const STYLES := ["armor", "air", "shadow"]
# Field orders are reviewed once per second, including the launch tick.
const NOTICE := 20
var state := {}


func _init(style := "", size := "") -> void:
	state = _initial(style, size)


static func _initial(style: String, size: String) -> Dictionary:
	return {"style": style, "size": size, "reason": "Survey the approaches",
		"plan": {}, "started": [], "seen": {}, "objectives": [], "cursor": 0,
		"goal": 0, "target": 0, "need": 0, "wave": [], "initial": 0,
		"launched": 0, "rest": 0, "sortie": 0, "failed": false, "counter": "",
		"defend": 0, "commit": 0, "forming": false, "cause": "", "last_positions": {}, "approach": Vector2.ZERO,
		"messengers": [], "raid": [], "truck": {}, "sweep": 0, "escort": 0, "danger": {}, "limit": 0}


func snapshot() -> Dictionary:
	return state.duplicate(true)


func restore(data: Dictionary) -> bool:
	# Optional orders in the current plan may be absent in an earlier save.
	var required := _initial("", "")
	for key in required:
		if typeof(data.get(key)) != typeof(required[key]):
			return false
	if data.style not in STYLES or data.limit not in Base.LIMIT.values():
		return false
	var plan: Dictionary = data.plan
	if not plan.get("last_hp", 0) is int or not plan.get("recall_until", 0) is int:
		return false
	if not Base.valid_losses(plan):
		return false
	if not plan.get("sites") is Array or not plan.sites or plan.sites.size() > data.limit \
			or not plan.get("pending") is Array or plan.pending.size() + plan.sites.size() > data.limit:
		return false
	if plan.has("opening") and (not plan.opening is int or plan.opening < 1 or plan.opening > plan.sites.size()):
		return false
	if plan.has("protection") and (not plan.protection is Vector2 or not Terrain.inside(plan.protection)):
		return false
	if plan.has("threat") and (not plan.threat is Vector2 or not Terrain.inside(plan.threat)):
		return false
	if not plan.get("regrouped", false) is bool or not data.get("hook", false) is bool \
			or not plan.get("switched", false) is bool or not plan.get("reversed", false) is bool or not data.get("guarded", false) is bool:
		return false
	if not Rampart.valid(plan) or not Strategy.valid_assault(data.get("assault", {})):
		return false
	if not GunLine.valid(data.get("line", {})) or not Strategy.valid(data.get("strategy", {})) or not plan.get("strategic", false) is bool:
		return false
	if not Air.valid(data.get("air", {})) or not Signals.valid(data) or not data.get("offensive", false) is bool or not data.get("breached", false) is bool \
			or not plan.get("retry", false) is bool or (data.has("offensive") and not plan.has("retire")) \
			or not plan.get("retire", []) is Array:
		return false
	if not Ports.valid(data.get("sea", {})) or not Sorties.valid(data.get("air", {})):
		return false
	if data.has("sea") and (not Terrain.coastal or not Navy.valid(data.sea)):
		return false
	if data.get("strategy", {}).has("strike") and Strategy.announced(data):
		return false
	if Navy.pending(data) and (data.has("countdown") or data.get("air", {}).get("flight", {}).get("in", 0)):
		return false
	if not data.get("expected", 0) is int or data.get("expected", 0) < 0:
		return false
	if data.has("countdown") and (not data.countdown is int or data.countdown < 1 or data.countdown > NOTICE
			or data.escort < 0 or data.get("expected", 0) <= data.escort or data.wave or not data.target or not data.has("aim")):
		return false
	if data.has("aim") and (not data.aim is Vector2 or not Terrain.inside(data.aim)):
		return false
	if not data.get("cut_off", false) is bool:
		return false
	if plan.has("battery") and (not plan.battery is Vector2 or not Terrain.inside(plan.battery)):
		return false
	if data.has("march") and (not Terrain.coastal or not data.march is Dictionary \
			or not data.march.get("post") is Vector2 or not Terrain.inside(data.march.post) or not data.march.get("until") is int):
		return false
	if not data.get("deployed", 0) is int:
		return false
	if data.has("wings") and not Siege.valid(data.wings):
		return false
	if not plan.get("index") is int or plan.index < 0 or plan.index >= Base.POINTS \
			or not plan.get("best") is float or not is_finite(plan.best) or not plan.get("ore") is Array:
		return false
	for key in ["apron", "front", "point"]:
		if not plan.get(key) is Vector2 or not plan[key].is_finite():
			return false
	for b in plan.sites:
		if not b is Dictionary or not b.get("pos") is Vector2 or not Terrain.inside(b.pos) \
				or not b.get("kind") is String or not Buildings.spec(b.kind) \
				or Buildings.spec(b.kind).radius != b.get("radius") or not b.get("forward", false) is bool:
			return false
	for kind in plan.pending:
		if not kind is String or not Buildings.spec(kind):
			return false
	if plan.sites[0].kind != "hq" or not plan.get("lane", []) is Array or not data.approach.is_finite():
		return false
	for p in data.started + plan.get("retire", []) + data.objectives + plan.ore + plan.get("lane", []) + data.last_positions.values():
		if not p is Vector2 or not Terrain.inside(p):
			return false
	for order in data.messengers:
		if not order is Dictionary or not order.get("ids") is Array or order.ids.size() > 3 \
				or not order.get("target") is int or not order.get("pos") is Vector2 or not order.pos.is_finite():
			return false
		for id in order.ids:
			if not id is int or id <= 0:
				return false
	if not data.get("route_retry", {}) is Dictionary:
		return false
	for id in data.get("route_retry", {}):
		if not id is int or not data.route_retry[id] is int:
			return false
	if not data.get("shed", []) is Array:
		return false
	for id in data.wave + data.raid + data.get("shed", []):
		if not id is int or id <= 0:
			return false
	if data.truck and (not data.truck.get("at") is int or not data.truck.get("id") is int \
			or not data.truck.get("pos") is Vector2):
		return false
	if data.danger and not data.danger.get("pos") is Vector2:
		return false
	state = data.duplicate(true)
	# Older observations recorded all batteries completed in one second.
	if state.get("line", {}).get("built", []).size() > 2:
		state.line.built.resize(2)
	return true


func intent() -> String:
	return state.reason


func next_attack() -> Dictionary:
	if state.get("strategy", {}).has("strike"):
		var m: Dictionary = state.strategy.strike
		return {"by": "missile", "size": 1, "target": m.target, "pos": m.pos, "in": m["in"]}
	var air: Dictionary = state.get("air", {})
	var sea: Dictionary = state.get("sea", {})
	if sea.has("mission") and not state.has("countdown") and not air.get("flight", {}).get("in", 0):
		if sea.mission["in"] or ((not state.wave or sea.launched > state.launched) \
				and (not air.has("flight") or sea.launched > air.get("launched", 0))):
			return Navy.reading(sea.mission)
	if air.has("flight") and not state.has("countdown") and (air.flight["in"] or not state.wave or air.get("launched", 0) > state.launched):
		return Sorties.reading(air)
	# Old saves may contain a speculative size without a departure time.
	if not state.target or not state.has("aim") or (not state.wave and not state.has("countdown")):
		return {}
	return {"by": "ground", "size": state.wave.size() if state.wave else state.expected,
		"target": state.target, "pos": state.aim, "in": state.get("countdown", 0)}


func prepare(g, s) -> void:
	if not state.style:
		state.style = g.config.style
	if state.style not in STYLES:
		state.style = STYLES[posmod(g.config.seed, STYLES.size())]
	state.limit = Base.LIMIT.get(state.size if state.size else g.config.rival_size, 14)
	var home: Vector2 = g.find(s.hq).pos
	var apron: Vector2 = g.find(s.vanguard).get("pos", Vector2.INF)
	if apron == Vector2.INF:
		apron = Base.assembly(home, s.buildings, s.units)
	state.started = s.buildings.map(func(b): return b.pos)
	state.plan = Base.begin(s.buildings, [], apron, s.deposits)
	if state.limit > 8 and s.vanguard:
		state.plan.road = Rampart.route(s, state.plan, state.plan.front, 0)
	Base.modernize(state, _offensive(g))
	# Old saves can have an irregular cluster wedged between two lakes.
	# Try more positions at the same per-tick budget around existing sites.
	if not s.vanguard:
		state.plan.lane = Base.escape_route(apron, s.buildings)
	var starts: Array = Terrain.current.starts.duplicate()
	starts.sort_custom(func(a, b): return Terrain.distance(home, a) > Terrain.distance(home, b))
	for p in [Terrain.START[0]] + starts + Terrain.CAMPS:
		if Terrain.distance(p, home) > 750 and p not in state.objectives:
			state.objectives.append(p)
	# Sweep lanes after the authored starts, including arbitrary manual HQ drops.
	for y in range(400, int(Terrain.WORLD.y), 680):
		for x in range(400, int(Terrain.WORLD.x), 940):
			var point := Vector2(x, y)
			if not Terrain.blocked(point, 40):
				state.objectives.append(point)
	state.need = _strength(g)


func _offensive(g) -> bool:
	return state.style == "shadow" or posmod(hash([state.style, g.config.seed]), 2) == 0


func _strength(g) -> int:
	if state.limit == 8:
		return Industry.SMALL_BATTERY
	# Seed and style may rotate together. Mix them before reducing to
	# three sizes so a whole tournament does not get one fixed threshold.
	var variation := posmod(hash([g.config.seed, state.style]), 3)
	return (7 if state.limit == 14 else 10) + variation


func tick(g, s) -> void:
	if g.finished():
		return
	if not state.plan:
		prepare(g, s)
	if not state.has("offensive"):
		Base.modernize(state, _offensive(g))
	if g.tick == 1:
		state.plan.ore = s.deposits.duplicate()
		s.orders.change("auto/enabled/on")
		s.orders.change("auto/retreat/25")
	if state.plan.pending:
		Base.advance(state.plan)
	# A route request has a much higher cost than a bookkeeping pass.
	# Send small groups on separate ticks, even for a general recall.
	if g.tick % 15 == 0 and state.get("air", {}).has("ready"):
		Sorties.track(s, state.air)
	match g.tick % 60:
		1: Industry.step(s, state)
		6: _guard(s)
		11: _observe(g, s)
		21: _support(s)
		31:
			Strategy.step(s, state)
			if state.has("sea") and state.limit > 8 and g.time >= Siege.clock(state, Siege.MOBILIZE):
				Navy.Landing.prepare(s, state)
			_field(g, s)
			Sorties.step(s, state)
			if state.has("sea"):
				Navy.step(s, state)
				Ports.patrol(s, state)
		41: Signals.step(s, state)
		_:
			if not state.messengers.is_empty():
				_dispatch(s)


func _guard(s) -> void:
	Signals.guard(s, state)


func _send(ids: Array, target: int, pos: Vector2) -> void:
	for i in range(0, ids.size(), 3):
		state.messengers.append({"ids": ids.slice(i, i + 3), "target": target, "pos": pos})


func _dispatch(s) -> void:
	var order: Dictionary = state.messengers.pop_front()
	var ids := []
	var passengers: Array = state.get("sea", {}).get("troops", [])
	for u in s.units:
		if u.id in order.ids and not u.inside and not u.retreating and not u.refitting:
			if u.id in passengers:
				continue
			if order.target and u.kind == "flaktrack":
				# A Track cannot fire at a ground target. Sending one
				# mixed attack order would turn away the entire group.
				var rear: Vector2 = (state.plan.apron - order.pos) * Terrain.GROUND
				var post: Vector2 = order.pos + rear.limit_length(360) / Terrain.GROUND
				s.guard([u.id], post)
			else:
				ids.append(u.id)
	if not ids:
		return
	if order.target and s.attack(ids, order.target) == "":
		return
	if s.guard(ids, order.pos) == "":
		return
	# Both the assault route and the fallback formation failed. Let
	# the lane clear before another expensive search for the same unit.
	if order.target and ids.size() == 1 and ids[0] in state.wave:
		if not state.has("route_retry"):
			state.route_retry = {}
		state.route_retry[ids[0]] = s.game.tick + 480
	# A trapped escort can outlive every gun in the attack. If both
	# routes fail, the reserve need not wait for it to regroup.
	if s.game.time >= Siege.clock(state, Siege.MOBILIZE) and order.target and state.wave == ids and ids.size() == 1:
		state.cut_off = ids[0] == s.vanguard
		state.wave.clear()
		state.initial = 0


func _fleet() -> bool:
	return state.style != "armor" or state.limit > 8


func _air_plan(s, contacts: Array) -> void:
	Air.plan(s, state, contacts, not (state.limit == 8 and state.get("sea", {}).has("shipyard")))


func _observe(g, s) -> void:
	var hq: Dictionary = g.find(s.hq)
	var nearest := 850.0 if state.plan.has("threat") else 650.0
	var danger := {}
	var artillery := {}
	for b in s.scouted.values():
		if s.sees(b.pos):
			if not state.goal and not state.seen.has(b.id) and not b.fort:
				state.objectives.insert(mini(state.cursor, state.objectives.size()), b.pos)
			state.seen[b.id] = g.tick
		if b.kind == "hq":
			if not state.goal and g.time < 90 and state.limit > 8 and not state.plan.has("lane") \
					and state.plan.get("opening") == s.size and Terrain.distance(b.pos, hq.pos) < 1650:
				Base.shelter(state.plan, b.pos)
			state.goal = b.id
	var contacts: Array = s.contacts()
	if Terrain.coastal and not state.has("sea"):
		state.sea = {}
	_air_plan(s, contacts)
	var mobilize := Strategy.review(s, state)
	var guns := GunLine.observe(s, state, contacts)
	if (Terrain.coastal and Ports.observe(s, state, contacts, _fleet())) or mobilize or guns:
		Base.modernize(state, state.offensive)
	for c in contacts:
		if c.kind in ["truck", "freight"]:
			state.truck = {"id": c.id, "pos": c.pos, "at": g.tick}
			continue
		if c.kind in ["drone", "jet", "gunship"] or c.kind in Ports.HULLS:
			continue
		var d := Terrain.distance(c.pos, hq.pos)
		for t in s.trucks:
			d = minf(d, Terrain.distance(t.pos, c.pos) + 250)
		if c.kind == "siege" and d <= 750 and s.sees(c.pos):
			artillery = c
		if d < nearest:
			nearest = d
			danger = c
	# Do not let a passing scout distract the guard from siege fire.
	state.danger = artillery if artillery else danger
	if g.tick % 3600 == 11:
		if g.phase == "combat" and state.style == "shadow" and state.truck and not state.wave \
				and g.tick - state.truck.at < 3600 and _cover(s, state.truck.pos) == 0:
			var raiders := []
			for u in s.units:
				if u.kind == "scout" and not u.retreating:
					raiders.append(u.id)
			if raiders.size() >= 2:
				_raid(g, s, raiders)
				state.sweep = g.tick + 1800
		if state.failed:
			state.counter = state.cause if state.cause else "armor"
			state.need = _strength(g) + (2 if state.limit == 22 else 0)
			state.failed = false


func _support(s) -> void:
	var repair := {}
	for b in s.buildings:
		if b.hp < b.max_hp and b.ready and not b.mending:
			if not repair or b.kind == "hq" or (repair.kind != "hq" and b.hp < repair.hp):
				repair = b
		# In a prolonged siege take the launchers along as a second
		# echelon. Keep them in cover until the vehicles move out.
		if b.kind == "bunker" and state.wave and state.launched >= Siege.clock(state, Siege.MOBILIZE) * 60 and s.scouted.has(state.goal):
			# With Vanguard cut off, infantry would reach the recalled
			# guard alone. Draw it out as the guns reach the flank.
			if state.get("cut_off") and state.get("guarded") and state.forming and \
					state.last_positions.values().all(func(p): return Terrain.distance(p, state.approach) > 430):
				continue
			if b.garrison:
				var squad: Array = b.garrison.duplicate()
				if s.leave(b.id) == "":
					_send(squad, state.goal, s.scouted[state.goal].pos)
				return
			continue
		if b.kind == "bunker" and b.working and b.garrison.size() < b.stats.slots:
			for u in s.units:
				if u.kind in ["rocket", "rifle"] and u.id not in state.wave and not u.inside and u.order.type != "enter" and not u.retreating:
					s.enter([u.id], b.id)
					return
	if repair and (repair.kind == "hq" or s.credits >= 300):
		s.repair(repair.id)
	for u in s.units:
		if u.kind != "engineer" or u.moving or u.retreating or u.order.type in ["capture", "mend"]:
			continue
		if repair.get("kind") != "hq" and Reserves.mend(s, state, u):
			return
		if Industry.committed_sites(s) < state.limit:
			for b in s.scouted.values():
				if b.kind != "hq" and not b.fort and b.hp * 4 < b.max_hp and s.sees(b.pos):
					s.capture([u.id], b.id)
					return
		if repair:
			s.mend([u.id], repair.id)
			return


func _scout(g, s) -> void:
	if not state.objectives or g.tick < state.sweep:
		return
	var scout := {}
	if state.goal and not s.scouted.has(state.goal):
		state.goal = 0
	if state.goal:
		for u in s.units:
			if u.kind == "vanguard" and not u.moving and Terrain.distance(u.pos, state.plan.apron) > 650:
				s.guard([u.id], state.plan.apron)
				return
	for u in s.units:
		if u.kind in ["scout", "vanguard"] and not u.retreating and u.id not in state.wave and u.id not in state.raid:
			scout = u
			if u.kind == "scout":
				break
	if not scout or scout.moving:
		return
	if state.goal:
		if scout.kind == "scout" and Industry.explore_trade_route(s, scout):
			state.sweep = g.tick + 1800
			return
		if g.phase != "combat" or scout.kind == "vanguard" or state.limit == 8:
			if Terrain.distance(scout.pos, state.plan.apron) > 650:
				s.guard([scout.id], state.plan.apron)
			return
		var hq: Vector2 = s.scouted[state.goal].pos
		var flank := Vector2.from_angle(state.cursor * 2.4) * 820 / Terrain.GROUND
		state.cursor += 1
		s.move([scout.id], hq + flank)
		state.sweep = g.tick + 4500
		return
	var p: Vector2 = state.objectives[state.cursor % state.objectives.size()]
	state.cursor += 1
	s.move([scout.id], p)


func _target(s, strength: int) -> int:
	var silo := Strategy.hostile_silo(s)
	if silo:
		return silo
	var best := INF
	var id := 0
	for b in s.scouted.values():
		if b.kind == "bureau" and state.get("breached") and not state.get("replied"):
			return b.id
		if b.jobs.has("weapon") and s.weapon_owner(b) == s.id:
			continue
		if b.kind not in ["hq", "power"] and not b.jobs.has("truck") and not b.jobs.has("garrison") and not b.jobs.has("weapon"):
			continue
		var score := Terrain.distance(b.pos, state.plan.apron)
		if state.limit == 8 and state.counter == b.kind and b.working:
			score -= 2000
		if b.kind == "hq":
			score -= 1600 if strength >= state.need else 100
		elif b.jobs.has("truck"):
			# Leave repeated raids to scouts. A rebuilt refinery should
			# not divert every full column from a known headquarters.
			var raid: bool = state.style == "shadow" and (state.sortie == 0 or strength < state.need)
			score -= 900 if raid else 300
		elif b.working and (b.jobs.has("weapon") or b.jobs.has("garrison")):
			score -= 550 if state.counter else 200
		if score < best:
			best = score
			id = b.id
	return id


# Give nearby defenders the first shot at a raiding party. Do not
# pull a column already fighting at the other end of the road back.
func _hold_home(s, hq: Dictionary, available: Array) -> bool:
	var attackers := []
	for c in s.contacts():
		if Terrain.distance(c.pos, hq.pos) > 700:
			continue
		var spec: Dictionary = Industry.Units.spec(c.kind)
		if spec.get("layer") == "ground" and spec.damage and "ground" in spec.get("aims", ["ground"]):
			attackers.append(c)
	if not attackers:
		return false
	var guard := []
	for u in s.units:
		if u.id in available and u.id not in state.wave and u.damage and "ground" in u.aims \
				and Terrain.distance(u.pos, hq.pos) <= 1200:
			guard.append(u.id)
	var enemy: Dictionary = s.scouted[state.goal]
	if not guard or (enemy.hp * 8 < enemy.max_hp and attackers.size() >= 2 * guard.size()):
		return false
	if s.game.tick >= state.defend:
		var nearest: Dictionary = attackers.front()
		for c in attackers:
			if Terrain.distance(c.pos, hq.pos) < Terrain.distance(nearest.pos, hq.pos):
				nearest = c
		_send(guard, nearest.id, nearest.pos)
		state.defend = s.game.tick + 360
	return state.wave.is_empty()


func _field(g, s) -> void:
	# A recall or an interception cancels the orders immediately.
	var remaining: int = state.get("countdown", NOTICE + 1) - 1
	state.erase("countdown")
	var hq: Dictionary = g.find(s.hq)
	var available := []
	var siege := []
	var scouts := []
	var defenders := []
	var passengers: Array = state.get("sea", {}).get("troops", [])
	for u in s.units:
		if u.id in passengers:
			continue
		if u.layer != "ground" or u.kind == "operator" or u.inside or u.retreating or u.refitting or u.order.type == "enter":
			continue
		available.append(u.id)
		if u.kind == "siege":
			siege.append(u.id)
		elif u.kind == "scout":
			scouts.append(u.id)
		elif u.kind != "engineer":
			defenders.append(u.id)
	if state.wave:
		_track_losses(s, available)
	# A full heavy column that has already lost three assaults gets
	# Vanguard's cover. Keep it home when losses have cut the army down.
	var full_column := 10 if state.limit == 22 else 7
	var commit_guard: bool = state.limit == 8 or g.time >= Siege.clock(state, Siege.MOBILIZE) or (state.sortie >= 3 and siege.size() >= full_column)
	if Siege.long_road(state) and not state.danger:
		commit_guard = true
	if state.get("cut_off") and siege.size() <= 2:
		commit_guard = false
	if not commit_guard:
		defenders.erase(s.vanguard)
	var finish := Strategy.finish(s, state)
	if finish:
		if _hold_home(s, hq, available):
			state.reason = "Clear attackers from headquarters before marching"
			return
		defenders.clear()
		for u in s.units:
			if u.id in available and u.kind != "siege" and u.damage and "ground" in u.aims:
				defenders.append(u.id)
	var forward := Siege.forward(s, state)
	var reserve := Siege.reserve(s, state)
	# Once the guard has cleared the approach, do not sit on a full
	# battery for the entire repair. Leave lone operators to the guard.
	var threatened: bool = not state.danger.is_empty() and state.danger.get("kind") != "operator"
	var counterattack: bool = (forward or reserve) and g.time >= Siege.clock(state, Siege.REINFORCE) and not threatened \
			and hq.hp * 4 >= hq.max_hp and (siege.size() >= full_column or state.wave)
	# Losing health is evidence of fire even if the attacker is hidden.
	# A contact at a distant mine must not prolong the recall.
	var nearby: bool = threatened and Terrain.distance(state.danger.pos, hq.pos) <= 700
	if nearby or hq.hp < state.plan.get("last_hp", hq.max_hp):
		state.plan.recall_until = g.tick + 20 * 60
	state.plan.last_hp = hq.hp
	if g.phase == "combat" and hq.hp * 2 < hq.max_hp and not finish and not counterattack \
			and g.tick < state.plan.get("recall_until", 0):
		state.reason = "Recall every column to protect headquarters"
		state.wave.clear()
		state.raid.clear()
		if g.tick >= state.defend:
			state.messengers.clear()
			_send(available, 0, state.plan.apron)
			state.defend = g.tick + 600
		return
	if forward and not state.plan.has("battery"):
		state.plan.battery = Siege.deploy(s, state.plan, s.scouted[state.goal].pos)
		if not Siege.long_road(state):
			_send(siege.filter(func(id): return id not in state.wave), 0, state.plan.battery)
	if reserve and not state.plan.has("regrouped"):
		Siege.regroup(state)
		_send(siege.filter(func(id): return id not in state.wave), 0, state.plan.apron)
	if g.phase == "combat" and state.danger and not finish:
		if g.tick >= state.defend:
			var guard: Array = available.filter(func(id): return id not in state.wave and id not in state.raid)
			if reserve or forward:
				guard = guard.filter(func(id): return id not in siege)
			var delta: Vector2 = (state.danger.pos - hq.pos) * Terrain.GROUND
			if state.danger.get("kind") == "siege" and state.danger.get("id"):
				_send(guard, state.danger.id, state.danger.pos)
			else:
				_send(guard, 0, hq.pos + delta.limit_length(360) / Terrain.GROUND)
			state.defend = g.tick + 360
		if not state.wave and not reserve and not forward:
			state.reason = "Intercept a threat to the base or ore convoy"
			return
	elif not state.wave:
		if state.defend and g.tick >= state.defend:
			if forward:
				available = available.filter(func(id): return id not in siege)
			_send(available, 0, state.plan.apron)
			state.defend = 0
		else:
			_scout(g, s)
	if state.wave:
		Reserves.reinforce(s, state, siege, forward, reserve, _send)
		_fight(g, s, scouts)
		return
	if not state.initial and state.raid and g.tick >= state.sweep:
		_send(state.raid, 0, state.plan.apron)
		state.raid.clear()
	if state.initial:
		Strategy.regroup(state)
		if forward and Siege.switch_flank(s, state) and not Siege.long_road(state):
			_send(siege, 0, state.plan.battery)
		state.failed = true
		state.initial = 0
		# Give a small garrison time to regroup after repeated losses.
		# Sending each pair straight back pins both armies at the same gun.
		state.rest = g.tick + (240 * 60 if state.limit == 8 and state.sortie >= 2 else 1800)
		state.raid.clear()
	if state.limit > 8 and g.time >= 720 and s.crew_total - s.crew_used < 3 and siege.size() >= 4 and not s.builders_used \
			and not s.buildings.any(func(b): return "siege" in b.queue):
		state.need = mini(state.need, siege.size())
	if state.limit == 8 and remaining == NOTICE:
		# Older plans could wait forever for four guns on an empty road.
		state.need = Industry.SMALL_BATTERY
	# A short approach under constant fire needs a counterattack
	# while the ore road is still open, before the full column.
	if reserve and not state.sortie and s.lost.get("truck", 0) >= 2 and state.get("line", {}).get("ready"):
		state.need = mini(state.need, 4)
	var late := Siege.active(s, state)
	if late:
		state.need = Siege.strength(s, state, siege.size())
	# The Silo, its missile and the Bastion can occupy the treasury
	# for ten minutes. Use the escorted battery already in the field
	# once the Silo is paid for and home is clear.
	if not state.sortie and state.limit > 8 and not threatened and g.time >= 1080 and defenders.size() >= 2 \
			and (g.time >= 1440 or s.buildings.any(func(b): return b.kind == "silo")):
		state.need = mini(state.need, 4)
	# Score the objective for the assembled column. Keep its orders while
	# it gathers, even if a scout finds another gun closer to home.
	var target: Dictionary = s.scouted.get(state.target, {})
	if remaining == NOTICE or not target or (target.jobs.has("weapon") and s.weapon_owner(target) == s.id):
		remaining = NOTICE
		state.target = _target(s, maxi(state.need, siege.size()))
		# A small raid can still silence a traced Bureau. A full battery
		# in the final push has a better chance of taking headquarters.
		var decisive: bool = g.time >= Siege.clock(state, Siege.REINFORCE) and siege.size() >= 5
		if late and s.scouted.get(state.target, {}).get("kind") != "silo" and (decisive or s.scouted.get(state.target, {}).get("kind") != "bureau"):
			state.target = state.goal
		var obstruction := Strategy.obstacle(s, state)
		if finish or (late and not state.sortie and g.time >= 1440):
			state.target = state.goal
		elif obstruction:
			state.target = obstruction.id
		target = s.scouted.get(state.target, {})
	if not target:
		state.reason = "Scout likely headquarters sites"
		return
	state.aim = target.pos
	state.reason = "Gather siege vehicles to break " + (state.counter if state.counter else "the perimeter")
	if late:
		state.reason = "Reserve crew and upgrade siege vehicles for a two-sided assault"
	if g.phase != "combat" or g.tick + NOTICE * 60 < state.rest:
		return
	if Strategy.reserved(state, g.tick) or state.get("air", {}).get("flight", {}).get("in", 0) or Navy.pending(state):
		return
	if not _muster(s, target, siege.size(), defenders.size(), remaining):
		return
	if Siege.committed(s, state) or (late and g.time >= Siege.clock(state, Siege.COMMIT)):
		s.orders.change("auto/retreat/0")
	state.wave = (siege + defenders).slice(0, state.expected)
	state.expected = 0
	state.cause = ""
	state.last_positions.clear()
	state.initial = state.wave.size()
	state.launched = g.tick
	if state.has("sea"):
		state.sea.erase("wait_until")
	state.erase("march")
	state.erase("deployed")
	state.erase("route_retry")
	state.sortie += 1
	state.raid.clear()
	if target.kind == "bureau":
		state.replied = target.id
	state.commit = 0
	state.erase("wings")
	# Repeated direct attacks can pin both armies at a coastal pass.
	# Even a small armor column should regroup beyond it and turn
	# in from the weaker side after two failed attacks.
	var recalled: bool = g.time >= Siege.clock(state, Siege.MOBILIZE) and target.hp * 2 < target.max_hp
	var flank: bool = state.limit == 8 and state.sortie >= 3 and g.time >= 1080 and (Terrain.coastal or state.style != "armor" or recalled)
	state.forming = (state.limit > 8 or flank) and target.kind == "hq"
	if finish and target.kind == "hq":
		state.guarded = target.hp * 2 < target.max_hp
		state.forming = false
		state.reason = "Press the attack on the damaged headquarters"
		_send(state.wave, state.target, target.pos)
	elif Strategy.coordinate(s, state, target, _send):
		state.reason = "Gather outside the defended approach"
	elif state.get("assault", {}).get("count", 0) >= 2:
		state.forming = true
		state.approach = _approach(g, s, target.pos)
		_send(state.wave, 0, state.approach)
	elif late and target.kind == "hq":
		Siege.assemble(g, s, state, _send)
	elif state.forming:
		state.approach = _approach(g, s, target.pos)
		_send(state.wave, 0, state.approach)
	else:
		_send(state.wave, state.target, target.pos)


# Late arrivals stay in reserve. A lost escort can be replaced by another
# gun, but an extra rifleman cannot stand in for a promised siege vehicle.
func _muster(s, target: Dictionary, ready: int, escorts: int, remaining: int) -> bool:
	var g = s.game
	var guns := ready + (Industry.arriving(s, remaining) if remaining else 0)
	if remaining < NOTICE and (guns < state.expected - state.escort or guns + escorts < state.expected):
		remaining = NOTICE
		guns = ready + Industry.arriving(s, NOTICE)
	if remaining == NOTICE:
		# A crew shortage can cap the column as the last line finishes.
		var full: bool = s.crew_total - s.crew_used < 3 and guns >= 4 and state.limit > 8 \
				and g.time >= 720 and not s.builders_used
		# A scratch can change the objective, but it takes a battery
		# to finish a guarded base. Save pairs for the last sliver.
		var push: bool = target.kind == "hq" and Strategy.finish(s, state) and (
				ready >= 6 or (target.hp * 2 < target.max_hp and (ready >= 4 or (ready >= 2 and ready + escorts >= 5)))
				or (target.hp * 8 < target.max_hp and ready >= 2))
		if guns < state.need and not full and not push:
			return false
		if state.limit == 8 and not state.sortie and g.time < 1200 and (s.crew_total == s.crew_used or
				(state.offensive and s.buildings.any(func(b): return b.kind == "district"))):
			if not Industry.can_replace(s, NOTICE):
				state.reason = "Cover the cost of replacing the garrison and its Vehicle Works"
				return false
		if target.kind != "bureau" and not Strategy.finish(s, state) and Signals.awaiting_report(s, state) and state.wait_until > g.tick + NOTICE * 60:
			state.reason = "Wait for a report on the enemy base"
			return false
		if state.has("sea") and state.limit > 8 and g.time >= Siege.JOINT_ASSAULT and Navy.Landing.first(s, state, ready + Industry.arriving(s, 60)):
			return false
		state.escort = escorts
		state.expected = guns + escorts
	if remaining:
		state.countdown = remaining
	return remaining == 0


# Compare last positions with remembered fields of fire. Kills themselves
# carry no intelligence about an unseen shooter.
func _track_losses(s, available: Array) -> void:
	var positions := {}
	for u in s.units:
		if u.id in state.wave and u.id in available:
			positions[u.id] = u.pos
	for id in state.last_positions:
		if positions.has(id):
			continue
		Strategy.losses(state, state.last_positions[id])
		for b in Base.ground_guns(s):
			if Terrain.distance(b.pos, state.last_positions[id]) < maxf(b.stats.range, 330) + 180:
				state.cause = b.kind
	state.wave = positions.keys()
	state.last_positions = positions


# Assemble off the direct line of approach. A mass attack order across
# the entire map would put every gun on the same path into splash fire.
func _approach(g, s, target: Vector2) -> Vector2:
	var back: Vector2 = ((state.plan.apron - target) * Terrain.GROUND).normalized()
	var best := INF
	var result := target
	var radius := clampf(Terrain.distance(target, state.plan.apron) * 0.45, 760, 1350)
	var guns: Array = Base.ground_guns(s)
	var signum := 1 if (g.config.seed + state.sortie) % 2 else -1
	for turn in [2.05, -2.05, 1.65, -1.65, 1.1, -1.1, 0.6, -0.6, 0.0]:
		var p := target + back.rotated(turn * signum) * radius / Terrain.GROUND
		if Terrain.blocked(p, 115):
			continue
		var cost := 0.0
		if state.get("assault", {}).get("count", 0) >= 2:
			cost = maxf(0, 1700 - Terrain.distance(p, state.assault.last))
		for b in guns:
			cost += maxf(0, radius + 300 - Terrain.distance(b.pos, p))
		if cost < best:
			result = p
			best = cost
	return result


func _fight(g, s, scouts: Array) -> void:
	if not s.scouted.has(state.target):
		state.messengers = state.messengers.filter(func(order):
			return not order.ids.any(func(id): return id in state.wave))
		state.erase("wings")
		state.commit = 0
		state.forming = false
		state.erase("march")
		state.target = _target(s, state.wave.size())
		if state.target:
			_send(state.wave, state.target, s.scouted[state.target].pos)
	if state.target:
		state.aim = s.scouted[state.target].pos
	var battered: bool = state.wave.size() * 3 < state.initial
	if state.target and (s.scouted[state.target].hp < 1200 or (state.target == state.goal and Strategy.finish(s, state))):
		battered = false
	if state.get("wings"):
		battered = state.wave.size() <= 1 and state.wave.size() * 6 < state.initial and \
				state.target and s.scouted[state.target].hp * 2 >= s.scouted[state.target].max_hp
	# Leave the last gunners on target while the next column gathers.
	if state.launched >= Siege.clock(state, Siege.MOBILIZE) * 60 and g.time >= Siege.clock(state, Siege.REINFORCE) \
			and g.tick - state.launched > 5400 and state.wave.size() <= 2:
		state.reason = "Bring up the next battery"
		state.wave.clear()
		return
	if not state.target or battered or g.tick - state.launched > 14400:
		state.reason = "Withdraw the survivors and regroup"
		_send(state.wave + state.raid, 0, state.plan.apron)
		state.wave.clear()
		return
	if Terrain.coastal and not state.get("assault", {}).has("until") and Siege.gather(g, s, state, _send):
		return
	# A failed route or a lost secondary target can leave one member
	# idle. Do not interrupt staging, a firing line or orders in flight.
	if not state.forming and not state.commit and not state.messengers:
		var goal: Vector2 = s.scouted[state.target].pos
		for u in s.units:
			if u.id in state.wave and u.kind != "flaktrack" and not u.moving and u.order.type in ["hold", "guard"] \
					and g.tick >= state.get("route_retry", {}).get(u.id, 0) \
					and Terrain.distance(u.pos, goal) > u.range:
				_send([u.id], state.target, goal)
	if state.get("wings"):
		Siege.press(g, s, state, _send)
	elif state.forming:
		state.reason = "Assemble on the weaker flank"
		var ready := 0
		for p in state.last_positions.values():
			if Terrain.distance(p, state.approach) < 420:
				ready += 1
		# A coastal column is already at its flank. Do not start a new
		# ninety-second wait for the same stragglers at the same post.
		var elapsed: int = g.tick - state.launched
		var expired := elapsed >= Siege.GATHER_LIMIT if state.has("deployed") else elapsed > 5400
		if ready * 4 >= state.wave.size() * 3 or expired:
			state.forming = false
			var hq: Vector2 = s.scouted[state.target].pos
			var flank: Vector2 = ((state.approach - hq) * Terrain.GROUND).normalized()
			# A battered HQ pulls defenders to their front apron. If we
			# have the space, swing right round it before the final push.
			var goal: Dictionary = s.scouted[state.target]
			if goal.hp * 2 < goal.max_hp and Terrain.distance(state.approach, hq) > 1000:
				var rear: Vector2 = ((hq - state.plan.apron) * Terrain.GROUND).normalized()
				var behind := hq + rear.slerp(flank, 0.25) * 830 / Terrain.GROUND
				if not Terrain.blocked(behind, 100):
					# After repeated losses, split the rear guard's fire.
					if state.wave.size() < 10 and state.sortie >= 5:
						for i in range(0, state.wave.size(), 3):
							var turn: float = (float(i) / state.wave.size() - 0.4) * 2.8
							var post: Vector2 = hq + rear.rotated(turn) * 420 / Terrain.GROUND
							_send(state.wave.slice(i, i + 3), 0, post)
						state.commit = g.tick + 1440
					else:
						_send(state.wave, 0, behind)
						state.commit = g.tick + 810
					return
			# Guard a broad firing line first. Attack orders alone funnel
			# every siege vehicle onto the same spot under enemy splash.
			for i in range(0, state.wave.size(), 3):
				var angle: float = (float(i) / state.wave.size() - 0.4) * 2.5
				_send(state.wave.slice(i, i + 3), 0, hq + flank.rotated(angle) * 390 / Terrain.GROUND)
			state.commit = g.tick + 900
	elif state.commit and g.tick < state.commit:
		state.reason = "Clear defenders from the firing line"
	else:
		if state.commit:
			state.commit = 0
			_send(state.wave, state.target, s.scouted[state.target].pos)
		state.reason = "Press the attack on " + s.scouted[state.target].kind
	if not state.raid and scouts and g.tick - state.launched > 300:
		_raid(g, s, scouts)


func _raid(g, s, scouts: Array) -> void:
	var victim := {}
	var risk := INF
	for b in s.scouted.values():
		if not b.jobs.has("truck"):
			continue
		var cover := _cover(s, b.pos)
		if cover < risk:
			risk = cover
			victim = b
	if state.truck and g.tick - state.truck.at < 3600 and _cover(s, state.truck.pos) <= risk:
		victim = state.truck
	if victim:
		state.raid = scouts
		_send(scouts, victim.id, victim.pos)


func _cover(s, pos: Vector2) -> float:
	var risk := 0.0
	for gun in Base.ground_guns(s):
		risk += maxf(0, maxf(gun.stats.range, 330) + 200 - Terrain.distance(gun.pos, pos))
	return risk
