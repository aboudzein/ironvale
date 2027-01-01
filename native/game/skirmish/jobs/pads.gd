extends RefCounted
## A queue holds pad indexes in production order. Only completed aircraft own numbered pads.
const Terrain = preload("res://game/terrain.gd")
const Rules = preload("res://game/rules.gd")
const FUEL := 3600
## Every building's model stands turned by this much, and its pads with it.
const TURN := 0.47


## Where the runway points, away from the hangar.
static func heading(b: Dictionary) -> float:
	return b.angle + TURN


static func spot(b: Dictionary, i: int) -> Vector2:
	var pair: Array = b.stats.spots[i]
	return b.pos + Vector2(pair[0], pair[1]).rotated(heading(b)) / Terrain.GROUND


static func door(b: Dictionary) -> Vector2:
	return b.pos + Vector2(-52, 0).rotated(heading(b)) / Terrain.GROUND


static func operating(b: Dictionary) -> bool:
	return b.working and not b.spell.has("lock") and b.hp > 0


static func below_line(s, u: Dictionary) -> bool:
	return s.orders.enabled and u.hp * 100 < u.max_hp * s.orders.retreat


static func eligible(s, u: Dictionary) -> bool:
	return u.flight == "parked" and u.hp > 0 and not below_line(s, u) and operating(s.game.find(u.home))


static func wait_reason(s, u: Dictionary, b: Dictionary) -> String:
	if u.order.type in ["hold", "home"]:
		return ""
	if not operating(b):
		return b.why
	if u.arms >= 1.0 and below_line(s, u):
		return s.Mend.pad_wait(s, u, b)
	return ""


static func available(b: Dictionary) -> int:
	if b.ready and b.hp > 0:
		for i in b.pads.size():
			if not b.pads[i] and i not in b.booked:
				return i
	return -1


static func bind(u: Dictionary, b: Dictionary, i: int) -> void:
	b.pads[i] = u.id
	u.home = b.id
	u.pad = i
	u.left = 0


static func release(g, u: Dictionary) -> void:
	var b: Dictionary = g.find(u.home)
	if b and u.pad >= 0 and u.pad < b.pads.size() and b.pads[u.pad] == u.id:
		b.pads[u.pad] = 0
	u.home = 0
	u.pad = -1


static func initialize(u: Dictionary) -> void:
	u.merge({"home": 0, "pad": -1, "flight": "flying", "arms": 1.0,
			"height": 1.0, "left": 0, "run": {}, "heard_at": -1, "why": ""})


static func roll(g, s, b: Dictionary, kind: String) -> bool:
	if not b.booked:
		return false
	var u: Dictionary = g.spawn(s, kind, door(b), heading(b))
	var i: int = b.booked.pop_front()
	bind(u, b, i)
	u.flight = "rolling"
	u.height = 0.0
	u.armor = "light"
	u.moving = true
	u.post = spot(b, i)
	u.destination = u.post
	var rally: Vector2 = b.rally if b.rally != Rules.IDLE else s.orders.rally
	if rally != Rules.IDLE:
		u.order = {"type": "guard", "target": 0, "pos": rally}
	s.intel.reset(s)
	g.index_field(s)
	var data: Dictionary = g.describe(u)
	data.site = b.id
	g.event(s, "trained", data)
	return true


static func signal_event(g, u: Dictionary, type: String) -> void:
	g.event(g.side(u.owner), type, {"id": u.id, "kind": u.kind, "pos": u.pos, "site": u.home})


static func launch(g, u: Dictionary) -> void:
	u.why = ""
	u.mending = false
	u.retreating = false
	u.flight = "flying"
	u.armor = "air"
	u.moving = true
	signal_event(g, u, "airborne")
	var side = g.side(u.owner)
	side.field.transfer_to(side.sky, u)


static func assign(g, s, u: Dictionary, exclude := 0) -> bool:
	var nearest := INF
	var choice := {}
	var pad := -1
	for b in s.buildings:
		if b.id == exclude or not b.jobs.has("pads") or available(b) < 0:
			continue
		for i in b.pads.size():
			if b.pads[i] or i in b.booked:
				continue
			var d := Terrain.distance(u.pos, spot(b, i))
			if d < nearest:
				nearest = d
				choice = b
				pad = i
	if pad < 0:
		return false
	bind(u, choice, pad)
	u.flight = "flying"
	u.retreating = true
	u.destination = spot(choice, pad)
	return true


static func orphan(g, s, u: Dictionary, center: Vector2, exclude := 0) -> void:
	if u.armor != "air":
		launch(g, u)
	release(g, u)
	u.run = {}
	u.order.erase("curve")
	if u.order.type == "strike":
		u.order = {"type": "home", "target": 0, "pos": u.pos}
	u.retreating = true
	u.moving = true
	if assign(g, s, u, exclude):
		return
	u.flight = "circling"
	u.post = center
	u.destination = center
	if not u.left:
		u.left = FUEL
		g.event(s, "alert", {"kind": "fuel", "id": u.id, "pos": u.pos})


static func evacuate(g, b: Dictionary) -> void:
	var s = g.side(b.owner)
	b.booked.clear()
	for u in s.aircraft:
		if u.home == b.id and u.hp > 0:
			orphan(g, s, u, b.pos, b.id)


static func service(g, b: Dictionary, u: Dictionary) -> void:
	if not operating(b) or u.arms >= 1.0:
		return
	if u.kind == "jet":
		u.cooldown = maxf(0, u.cooldown - g.TICK)
		if u.cooldown <= 1e-9:
			u.cooldown = 0.0
			u.arms = 1.0
	else:
		u.arms = minf(1.0, u.arms + g.TICK / u.arm)
		if u.arms > 1.0 - 1e-9:
			u.arms = 1.0
	if u.arms == 1.0:
		u.armed_tick = g.tick
		signal_event(g, u, "armed")
