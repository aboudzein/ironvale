extends RefCounted
## Air orders retain their destination through a trip home. No aircraft
## enters a ground navigation grid, including when it is on its pad.
const Terrain = preload("res://game/terrain.gd")
const Rules = preload("res://game/rules.gd")
const Approach = preload("approach.gd")
const Pads = preload("pads.gd")
const Damage = preload("../damage.gd")
const Movement = preload("../movement.gd")
const PASS := 500.0
const RELEASE := 80.0


static func order(g, s, ids: Array, action: String, pos: Vector2, target := 0, to := Rules.IDLE) -> String:
	if g.finished():
		return "Match complete"
	var ground := []
	var air := []
	for id in ids:
		if not id is int:
			return "Select your own units"
		var u: Dictionary = g.find(id)
		if u.get("owner") != s.id or not u.has("order"):
			return "Choose available units of your own"
		if u.layer != "air":
			if action == "home":
				return "Only aircraft can return home"
			if action == "patrol" and u.layer == "ground":
				return "Only aircraft and ships can patrol" if Terrain.coastal else "Only aircraft can patrol"
			ground.append(id)
		elif id not in air:
			air.append(id)
	if not ids:
		return "Select units first"
	if action == "patrol" and (not Terrain.inside(to) or to == pos):
		return "Choose two different points on the map"
	if action in ["move", "guard", "patrol"] and not Terrain.inside(pos):
		return "Outside the map"
	if air and action == "attack":
		if g.phase != "combat":
			return "Declare war first"
		var foe := Movement._known(g, s, target)
		if not foe:
			return "Scout an enemy target first"
		if foe.armor == "air" and air.any(func(id): return g.find(id).kind != "drone"):
			return "Choose a ground target"
		pos = foe.pos
	# Ground formation search can fail. Leave the whole selection untouched
	# until it has succeeded.
	if ground:
		var why := Movement.order(g, s, ground, action, pos, target, to)
		if why:
			return why
	air.sort()
	var offsets := _places(pos, air.size()) if action in ["move", "guard", "patrol"] else []
	for i in air.size():
		var u: Dictionary = g.find(air[i])
		var goal: Vector2 = offsets[i] if offsets else pos
		u.order = {"type": action, "target": target, "pos": goal}
		if action == "patrol":
			u.order.to = (to + (goal - pos)).clamp(Vector2.ZERO, Terrain.WORLD)
		if action in ["hold", "home"]:
			u.order.pos = u.pos
		u.run = {}
		u.chasing = false
		if u.flight != "circling":
			u.post = goal
		u.retreating = u.flight == "landing" or not u.home or not u.arms
		if u.flight == "parked":
			u.why = Pads.wait_reason(s, u, g.find(u.home))
	return ""


static func _places(goal: Vector2, count: int) -> Array:
	var points := []
	for ring in range(count + 1):
		var slots := maxi(1, ring * 6)
		for i in slots:
			var p := goal + Vector2.from_angle(TAU * i / slots) * (90 * ring) / Terrain.GROUND
			if Terrain.inside(p):
				points.append(p)
				if points.size() == count:
					return points
	return points


static func _park(g, u: Dictionary, b: Dictionary) -> void:
	u.pos = Pads.spot(b, u.pad)
	u.flight = "parked"
	u.order.erase("curve")
	u.order.erase("depart")
	if u.order.type == "home":
		u.order = {"type": "hold", "target": 0, "pos": u.pos}
	u.height = 0.0
	u.armor = "light"
	u.angle = Pads.heading(b)
	u.destination = Rules.IDLE
	u.moving = false
	u.retreating = false
	Pads.signal_event(g, u, "landed")
	var side = g.side(u.owner)
	u.why = Pads.wait_reason(side, u, b)
	side.sky.transfer_to(side.field, u)


static func step(g, s, u: Dictionary) -> void:
	var before: Vector2 = u.pos
	var b: Dictionary = g.find(u.home)
	var climb: float = g.TICK / (1.0 if u.kind == "drone" else 1.5)
	if not b:
		if u.flight != "circling":
			Pads.orphan(g, s, u, u.pos)
		if not u.home and not Pads.assign(g, s, u):
			u.left -= 1
			if u.left <= 0:
				u.hp = 0
				g.dead.append(u)
				return
			u.height = minf(1.0, u.height + climb)
			_circle(g, u, u.post)
			s.sky.moved(before, u.pos)
			return
		b = g.find(u.home)
	if u.flight == "rolling":
		var pad := Pads.spot(b, u.pad)
		var delta: Vector2 = (u.pos - b.pos) * Terrain.GROUND
		var lane := Vector2.from_angle(Pads.heading(b))
		var turn: Vector2 = b.pos + lane * ((pad - b.pos) * Terrain.GROUND).dot(lane) / Terrain.GROUND
		var next := turn if absf(delta.dot(lane) - ((turn - b.pos) * Terrain.GROUND).dot(lane)) > 0.01 else pad
		_move(u, next, 65.0 * g.TICK)
		s.field.moved(before, u.pos)
		if u.pos == pad:
			_park(g, u, b)
		return
	if u.flight == "parked":
		Pads.service(g, b, u)
		u.why = Pads.wait_reason(s, u, b)
		if u.order.type in ["hold", "home"] or u.arms < 1.0 or not Pads.eligible(s, u):
			return
		Pads.launch(g, u)
	if u.flight == "landing":
		u.height = maxf(0.0, u.height - climb)
		if u.height < 1e-9:
			_park(g, u, b)
		return
	u.height = minf(1.0, u.height + climb)
	if u.kind == "gunship":
		u.cooldown = maxf(0.0, u.cooldown - g.TICK)
	if Pads.below_line(s, u):
		u.retreating = true
		u.run = {}
		if u.order.type == "strike" or u.order.get("mark", false):
			u.order = {"type": "home", "target": 0, "pos": u.pos}
	if u.run:
		_pass(g, u)
	elif u.retreating or u.order.type in ["hold", "home"] or u.arms <= 0:
		u.order.erase("curve")
		u.destination = Pads.spot(b, u.pad)
		if _toward(g, u, u.destination):
			u.flight = "landing"
	else:
		_mission(g, s, u)
	s.sky.moved(before, u.pos)


static func _move(u: Dictionary, goal: Vector2, stride: float) -> void:
	var delta: Vector2 = (goal - u.pos) * Terrain.GROUND
	u.angle = delta.angle()
	u.pos = goal if delta.length() <= stride else u.pos + delta.normalized() * stride / Terrain.GROUND


static func _toward(g, u: Dictionary, goal: Vector2) -> bool:
	u.destination = goal
	var delta: Vector2 = (goal - u.pos) * Terrain.GROUND
	var stride: float = u.speed * g.TICK
	if delta.length() <= stride:
		u.pos = goal
		u.moving = false
		return true
	var turn: float = u.speed / u.turn if u.kind == "jet" else TAU
	u.angle = rotate_toward(u.angle, delta.angle(), turn * g.TICK)
	# Slow on a tight approach, so a point inside the turning circle
	# cannot trap the aircraft in a permanent orbit.
	var error := absf(angle_difference(u.angle, delta.angle()))
	if u.kind != "jet" or delta.length() < 520:
		# Inside the turn radius cap tangential speed as well. A fixed
		# fraction of cruise speed can sustain an orbit at any distance.
		stride *= maxf(0, cos(error))
		if error > 0.05:
			stride = minf(stride, delta.length() * turn * g.TICK * 0.8)
	u.moving = stride > 0
	u.pos = (u.pos + Vector2.from_angle(u.angle) * stride / Terrain.GROUND).clamp(Vector2.ZERO, Terrain.WORLD)
	return false


static func _circle(g, u: Dictionary, center: Vector2) -> void:
	var radius: float = u.get("turn", 110.0)
	var margin := Vector2.ONE * radius / Terrain.GROUND
	center = center.clamp(margin, Terrain.WORLD - margin)
	var offset: Vector2 = (u.pos - center) * Terrain.GROUND
	if offset.length() > radius * 1.5:
		_toward(g, u, center)
		return
	var angle: float = offset.angle() if offset.length_squared() > 0.01 else u.angle
	var goal := center + Vector2.from_angle(angle + 0.55) * radius / Terrain.GROUND
	_toward(g, u, goal.clamp(Vector2.ZERO, Terrain.WORLD))


static func _target(g, s, origin: Vector2, reach: float) -> Dictionary:
	var field = g.enemy(s.id).field
	var first: Dictionary = field.first(origin, reach)
	if not first or s.sees(first.pos):
		return first
	for t in field.candidates(origin, reach):
		if t.hp > 0 and Terrain.distance(origin, t.pos) <= reach and s.sees(t.pos):
			return t
	return {}


static func _mission(g, s, u: Dictionary) -> void:
	var action: String = u.order.type
	var goal: Vector2 = u.order.pos
	var enemy := {}
	if u.order.get("mark", false) and (not s.orders.enabled or u.order.target not in s.orders.marks):
		u.order = {"type": "home", "target": 0, "pos": goal}
		return
	if action == "attack":
		enemy = Movement._known(g, s, u.order.target)
		if enemy and enemy.hp > 0 and (enemy.armor != "air" or u.kind == "drone"):
			goal = enemy.pos
			u.order.pos = goal
		elif enemy or s.sees(goal):
			u.order = {"type": "home", "target": 0, "pos": goal}
			return
	elif action == "patrol" and u.chasing:
		goal = u.order.to
	if u.kind != "drone" and g.phase == "combat" and (u.kind == "jet" or u.height >= 1.0 - 1e-9):
		if action not in ["attack", "strike"] and not u.order.has("start"):
			var origin: Vector2 = u.pos if action == "patrol" else goal
			enemy = _target(g, s, origin, 500 if u.kind == "jet" else u.range + Movement.LEASH)
		if u.kind == "jet" and (enemy or action in ["attack", "strike"] or u.order.has("start")):
			if not u.order.has("start"):
				_plan(u, enemy.pos if enemy else goal)
			_line_up(g, u)
			return
		if u.kind == "gunship" and enemy:
			_engage(g, u, enemy, goal)
			return
	if action == "patrol":
		if _toward(g, u, goal):
			u.chasing = not u.chasing
	elif u.kind == "gunship":
		_toward(g, u, goal)
	else:
		_circle(g, u, goal)


static func _engage(g, u: Dictionary, t: Dictionary, goal: Vector2) -> void:
	var delta: Vector2 = (u.pos - t.pos) * Terrain.GROUND
	var at: Vector2 = t.pos + delta.limit_length(220) / Terrain.GROUND
	if u.order.type in ["move", "guard"]:
		at = goal + ((at - goal) * Terrain.GROUND).limit_length(Movement.LEASH) / Terrain.GROUND
	_toward(g, u, at)
	if t.armor == "air" or t.get("hidden", false) or u.cooldown > 1e-9 or Terrain.distance(u.pos, t.pos) > u.range or not g.side(u.owner).sees(t.pos):
		return
	u.aim = u.pos.angle_to_point(t.pos)
	u.cooldown = u.interval
	u.arms = maxf(0.0, u.arms - u.interval / u.endurance)
	g.Weapon._shot(g, u, "rocket", u.pos, t)
	g.Weapon.hit(g, t, Damage.amount(u.weapon, t.armor, u.damage), u.id)


# Commit to fixed ground coordinates. Moving the approach every tick
# would let even a slow vehicle keep a jet turning indefinitely.
static func _plan(u: Dictionary, target: Vector2) -> void:
	var offset: Vector2 = (u.pos - target) * Terrain.GROUND
	var bearing := offset.angle()
	# At short range a pass from one side can save a full circuit.
	# Long approaches keep the direct bearing whenever possible.
	var close: bool = offset.length() < PASS + 2 * u.turn
	var best := INF
	for turn in [0, 1, -1, 2, -2, 3, -3, 4]:
		var axis := Vector2.from_angle(bearing + turn * TAU / 8.0)
		# At the boundary slide the release line inland. Each of the
		# six impacts still has a distinct point on a 160-unit line.
		var margin := axis.abs() * RELEASE / Terrain.GROUND
		var impact := target.clamp(margin, Terrain.WORLD - margin)
		var start := impact + axis * PASS / Terrain.GROUND
		if not Terrain.inside(start):
			continue
		var curve := Approach.plan(u, {"start": start, "impact": impact})
		var cost := Approach.length(curve)
		if u.height < 1 and cost < 1:
			cost += TAU * 4
		if cost < best:
			u.order.start = start
			u.order.impact = impact
			u.order.curve = curve
			best = cost
		if not close or best <= PI:
			break


static func _line_up(g, u: Dictionary) -> void:
	var o: Dictionary = u.order
	if not o.has("start") or not Approach.advance(g, u):
		return
	o.erase("curve")
	o.erase("depart")
	u.run = {"from": o.start, "to": o.impact, "dropped": 0}
	o.erase("start")
	o.erase("impact")
	u.moving = true


static func _pass(g, u: Dictionary) -> void:
	var axis: Vector2 = ((u.run.to - u.run.from) * Terrain.GROUND).normalized()
	var along: float = ((u.pos - u.run.to) * Terrain.GROUND).dot(axis) + u.speed * g.TICK
	var next: Vector2 = u.run.to + axis * along / Terrain.GROUND
	u.pos = next.clamp(Vector2.ZERO, Terrain.WORLD)
	if u.pos != next and along >= 0:
		along = RELEASE
	u.destination = u.run.to
	while u.run.dropped < 6:
		var distance: float = -RELEASE + u.run.dropped * 32.0
		if distance > along:
			break
		var impact: Vector2 = (u.run.to + axis * distance / Terrain.GROUND).clamp(Vector2.ZERO, Terrain.WORLD)
		var shot: Dictionary = g.Weapon._shot(g, u, "bomb", u.pos, {"pos": impact, "id": u.order.target}, 0.2).duplicate()
		shot.merge({"damage": 100, "weapon": "bomb", "splash": u.splash})
		g.shots.append(shot)
		u.run.dropped += 1
		u.arms = 0.0
		u.cooldown = float(u.arm)
	if u.run.dropped == 6:
		u.run = {}
		u.retreating = true
		if u.order.type == "strike" or u.order.get("mark", false):
			u.order = {"type": "home", "target": 0, "pos": u.pos}


static func strike_ready(s) -> String:
	if s.game.phase != "combat":
		return "Declare war first"
	var times := []
	for u in s.aircraft:
		if u.kind != "jet" or not Pads.eligible(s, u):
			continue
		times.append(s.armed_in(u))
	if times.size() < 2:
		return "Needs two jets on their pads"
	times.sort()
	return "Jets armed in %d s" % times[1] if times[1] else ""


static func strike(g, s, pos: Vector2) -> String:
	var why := strike_ready(s)
	if why:
		return why
	if not Terrain.inside(pos) or not s.sees(pos):
		return "Scout the strike target first"
	var ready := []
	for u in s.aircraft:
		if u.kind == "jet" and Pads.eligible(s, u) and s.armed_in(u) == 0:
			ready.append([Terrain.distance(u.pos, pos), u.id])
	ready.sort()
	var ids := [ready[0][1], ready[1][1]]
	var lead: Dictionary = g.find(ids[0])
	lead.order = {}
	_plan(lead, pos)
	var center: Vector2 = lead.order.impact
	var axis: Vector2 = ((center - lead.order.start) * Terrain.GROUND).normalized()
	var across := axis.orthogonal() * 45 / Terrain.GROUND
	# Translate the pair as a whole at a map edge to retain 90 spacing.
	var last := center + axis * RELEASE / Terrain.GROUND
	var lower: Vector2 = last.min(lead.order.start) - across.abs()
	var upper: Vector2 = last.max(lead.order.start) + across.abs()
	var shift := (Terrain.WORLD - upper).min(Vector2.ZERO) - lower.min(Vector2.ZERO)
	var start: Vector2 = lead.order.start + shift
	var ticks := 90
	for i in 2:
		var u: Dictionary = g.find(ids[i])
		var offset := across * (2 * i - 1)
		var goal := (center + shift + offset).clamp(Vector2.ZERO, Terrain.WORLD)
		u.order = {"type": "strike", "target": 0, "pos": goal, "wing": ids[1 - i],
			"start": (start + offset).clamp(Vector2.ZERO, Terrain.WORLD), "impact": goal}
		u.order.curve = Approach.plan(u, u.order)
		ticks = maxi(ticks, ceili(Approach.length(u.order.curve) * u.turn / (u.speed * g.TICK)))
		u.retreating = false
		Pads.launch(g, u)
	for id in ids:
		g.find(id).order.depart = g.tick + ticks
	g.event(s, "strike", {"pos": pos, "ids": ids})
	return ""
