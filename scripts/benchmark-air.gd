extends SceneTree
## Run scripts/check-air.sh benchmark. Same workload as benchmark-skirmish
## with a second front. Both versions move 60 of 300 units each past
## twenty armed sites. In 0.12 these are vehicles and ground defenses.
const Load = preload("skirmish-load.gd")
const Terrain = preload("res://game/terrain.gd")
const Game = preload("res://game/skirmish/skirmish.gd")
const MAP = preload("res://maps/highland-reach.json")


func _wing(g, s, air: bool) -> void:
	var sign_x := 1 if s == g.player else -1
	var center := Vector2(6650, 3660)
	var sites: Array = s.buildings.filter(func(b): return b.kind == "cannon")
	for i in 60:
		g.remove(s.units.back())
	for i in 30:
		g.remove(sites.pop_back())
	for i in 20:
		var kind: String = (["skyguard", "flak"] if air else ["missile", "gatling"])[i % 2]
		var gun: Dictionary = g.structure(s, kind, center + Vector2(100 * sign_x, (i - 10) * 120) / Terrain.GROUND)
		gun.max_hp = 100000
		gun.hp = gun.max_hp
		gun.cooldown = (i % 20) * g.TICK
	for i in 10:
		var b: Dictionary = g.structure(s, "airfield" if air else "factory", g.find(s.hq).pos + Vector2(i * 300, -400) / Terrain.GROUND)
		b.raising = 3
		g.finish_site(b)
		for j in 6:
			var p := center + Vector2(150 * sign_x, (j * 10 + i - 30) * 40) / Terrain.GROUND
			var kind: String = (["jet", "gunship", "drone"] if air else ["siege", "tank", "scout"])[j % 3]
			var u: Dictionary = g.spawn(s, kind, p)
			u.hp = 100000
			u.max_hp = u.hp
			var route := [p + Vector2(150, 360), p - Vector2(150, 360)]
			if air:
				Game.Pads.bind(u, b, j)
				s.patrol([u.id], route[0], route[1])
			else:
				u.order.type = "move"
				g.Movement.follow(u, route + route + route + route)
	for b in s.buildings:
		if b.kind == "refinery":
			b.hp = 100000
			b.max_hp = b.hp
		if b.kind == "power":
			b.raising = 3
			g.finish_site(b)
	g.refresh(s, true)


func _initialize() -> void:
	var old = load("res://released/skirmish/skirmish.gd")
	var land = load("res://released/terrain.gd")
	Terrain.use_map(Terrain.decode(MAP.data))
	land.use_map(land.decode(MAP.data))
	var samples := [[], []]
	var cpu := [[], []]
	var launches := []
	var transfer_cpu := []
	for run in 3:
		var g := Game.new({"commander": false})
		var before = old.new({"commander": false})
		if not Load.deploy(before) or not Load.deploy(g):
			quit(1)
			return
		for s in g.sides:
			_wing(g, s, true)
			_wing(before, before.side(s.id), false)
		# The synthetic routes are supplied after both rosters are final.
		for s in before.sides:
			for u in s.units.slice(-60):
				u.route_revision = before.layout_revision
		var games := [before, g]
		for i in 660:
			for j in 2:
				var k := (i + j + run) % 2
				var battle = games[k]
				var used := _cpu()
				var start := Time.get_ticks_usec()
				battle.update(Game.TICK)
				var elapsed := Time.get_ticks_usec() - start
				if i >= 60:
					samples[k].append(elapsed)
					cpu[k].append(_cpu() - used)
				battle.events.clear()
		if not Load.valid(g) or not Load.valid(before):
			push_error("Population changed: %d units, %d structures. Lost %s, %s" % [g.units.size(), g.structures.size(), g.player.lost, g.rival.lost])
			quit(1)
			return
		for i in 10:
			var used := _cpu()
			var start := Time.get_ticks_usec()
			for u in g.player.aircraft.slice(0, 30):
				Game.Flight._park(g, u, g.find(u.home))
				Game.Pads.launch(g, u)
			launches.append(Time.get_ticks_usec() - start)
			transfer_cpu.append(_cpu() - used)
	for i in 2:
		var label: String = ["Baseline", "Air"][i]
		_summary(label, samples[i])
		if cpu[i].max() > 0:
			_summary(label + " CPU", cpu[i])
	_summary("30 landings and 30 takeoffs", launches)
	if transfer_cpu.max() > 0:
		_summary("Transfers CPU", transfer_cpu)
	_siege()
	quit()


# The headless runner can share a build host. Report wall time always,
# plus time on the CPU when the kernel provides per-thread accounting.
func _cpu() -> float:
	if OS.get_name() != "Linux":
		return 0
	var f := FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
	return float(f.get_line().get_slice(" ", 0)) / 1000.0 if f else 0.0


func _summary(label: String, samples: Array) -> void:
	samples.sort()
	var n := samples.size()
	print("%s: %d, median %.3f ms, p95 %.3f ms, max %.3f ms" % [
		label, n, samples[ceili(n * 0.5) - 1] / 1000.0, samples[ceili(n * 0.95) - 1] / 1000.0, samples.back() / 1000.0])


func _siege() -> void:
	var g := Game.new({"commander": false})
	for side in g.sides:
		var home: Vector2 = g.find(side.hq).pos
		for i in range(-9, 10):
			for sign_i in [-1, 1]:
				g.structure(side, "wall", home + Vector2(i, sign_i * 10) * 40 / Terrain.GROUND)
				g.structure(side, "wall", home + Vector2(sign_i * 10, i) * 40 / Terrain.GROUND)
		for i in 4:
			g.structure(side, "wall", home + Vector2.from_angle(PI / 4 + i * PI / 2).sign() * 400 / Terrain.GROUND)
		for i in 6:
			var jet := g.spawn(side, "jet", g.find(g.enemy(side.id).hq).pos)
			jet.hp = 100000
			jet.max_hp = jet.hp
			Game.Pads.orphan(g, side, jet, jet.pos)
		g.refresh(side, true)
	g.player.declare_war()
	var wall := []
	var cpu := []
	for i in 600:
		var before := _cpu()
		var start := Time.get_ticks_usec()
		g.update(Game.TICK)
		wall.append(Time.get_ticks_usec() - start)
		cpu.append(_cpu() - before)
		g.events.clear()
	_summary("Closed bases and six jets without pads per side", wall)
	if cpu.max() > 0:
		_summary("Closed bases CPU", cpu)
