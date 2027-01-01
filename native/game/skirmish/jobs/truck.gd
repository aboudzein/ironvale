extends "res://game/hauling.gd"
## The old shuttle uses a dock position as its home. Keep that geometry
## on the rig and expose a permanent refinery id on the combat record.
const Paths = preload("../routes.gd")
const Income = preload("income.gd")
const REPLACEMENT := 250
var dirty := true
var known := {}


func _sync(t: Dictionary) -> void:
	for key in ["pos", "angle", "state", "progress", "cargo", "dock", "ore", "mine"]:
		t[key] = t.rig[key]


func discover(g) -> void:
	for side in g.sides:
		if known.get(side.id) == side.intel.revision:
			continue
		known[side.id] = side.intel.revision
		var seen := []
		for p in Terrain.ORE:
			if side.intel.known(p):
				seen.append(p)
		if seen != side.deposits:
			side.deposits = seen
			dirty = true


func plan(g) -> void:
	dirty = false
	var planners := {}
	var loads := {}
	for b in g.structures:
		if not b.ready or not b.jobs.has("truck"):
			continue
		var side = g.side(b.owner)
		if not b.truck:
			if b.lost:
				if side.credits < REPLACEMENT or not b.working:
					b.wait = "Need 250 credits for a truck"
					if b.working:
						b.why = b.wait
					continue
				side.credits -= REPLACEMENT
				b.lost = false
			var truck := {"kind": "truck", "home": b.id, "rig": _new_truck(b.pos), "hp": 150,
				"max_hp": 150, "radius": Planner.RADIUS, "armor": "light", "slow": 0.0}
			g.register(side, truck, g.trucks, side.trucks)
			b.truck = truck.id
		var t: Dictionary = g.find(b.truck)
		t.level = b.level
		if not planners.has(b.owner):
			var obstacles := Paths.obstacles(g, b.owner)
			planners[b.owner] = [Planner.new(obstacles), obstacles]
		var pair: Array = planners[b.owner]
		_deposits.clear()
		for p in side.deposits:
			if loads.get(p, 0) < 2:
				_deposits.append(p)
		var rig: Dictionary = t.rig
		var free := _clear_site(rig.pos, pair[0], pair[1])
		if free != rig.pos:
			rig.pos = free
			rig.path = []
		_assign(rig, pair[0], b.radius)
		_sync(t)
		if t.ore != NONE:
			loads[t.ore] = loads.get(t.ore, 0) + 1
		b.wait = ""
		if t.state == "idle":
			b.wait = "Scout another ore field"
		elif t.state == "blocked":
			b.wait = "Truck route blocked"
		if b.working:
			b.why = b.wait
	for side in g.sides:
		g.index_field(side)


func advance(g) -> void:
	discover(g)
	if dirty:
		plan(g)
	for t in g.trucks:
		var b: Dictionary = g.find(t.home)
		if not b.working:
			continue
		var rig: Dictionary = t.rig
		match rig.state:
			"outbound", "returning":
				_drive(rig, g.TICK * (0.6 if t.slow > 0 else 1.0))
				g.side(t.owner).field.moved(t.pos, rig.pos)
			"loading":
				rig.angle = rotate_toward(rig.angle, _bearing(rig.pos, rig.ore), g.TICK * 4.6)
				rig.work += 1
				rig.progress = float(rig.work) / LOAD
				rig.cargo = rig.progress
				if rig.work == LOAD:
					var back: Array = rig.path.slice(0, -1)
					back.reverse()
					_depart(rig, back)
			"unloading":
				rig.angle = rotate_toward(rig.angle, dock_heading(rig), g.TICK * 4.6)
				rig.work += 1
				rig.progress = float(rig.work - LOAD) / UNLOAD
				rig.cargo = 1.0 - smoothstep(0.22, 0.80, rig.progress)
				if rig.work == LOAD + UNLOAD:
					Income.pay(g, g.side(t.owner), "delivery", b.stats.load, b.stats.alloy,
							{"home": b.id, "id": t.id, "pos": rig.dock})
					rig.work = 0
					rig.cargo = 0.0
					rig.deliveries += 1
					_depart(rig, rig.path.slice(1))
		t.slow = maxf(0.0, t.slow - g.TICK)
		_sync(t)
