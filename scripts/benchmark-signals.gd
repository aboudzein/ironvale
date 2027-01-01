extends SceneTree
## Run scripts/benchmark-signals.sh [baseline commit]. Timing is diagnostic.
const Load = preload("skirmish-load.gd")
const Terrain = preload("res://game/terrain.gd")
const Game = preload("res://game/skirmish/skirmish.gd")
const Fog = preload("res://game/skirmish/fog.gd")
const MAP = preload("res://maps/highland-reach.json")


func _operators(g: Game) -> bool:
	var targets := {}
	for s in g.sides:
		s.credits = 20000
		s.alloy = 500
		targets[s.id] = []
		var origin := Vector2(6350, 480 if s == g.player else 670)
		for i in 12:
			var kind: String = ["freight", "freight", "district", "bureau", "bureau", "bureau"][i] if i < 6 else "power"
			var pos := origin + Vector2((i % 4) * 205, floori(i / 4.0) * 395)
			if kind == "freight":
				pos = Vector2(5680 + i * 330, 540 if s == g.player else 980)
			var b := g.structure(s, kind, pos)
			targets[s.id].append(b)
			if kind != "power":
				for level in [2, 3]:
					b.raising = level
					g.finish_site(b)
		var scout := g.spawn(s, "scout", Vector2(5800, 90))
		g.refresh(s, true)
		g.remove(scout)
		g.refresh(s, true)
		for b in targets[s.id]:
			if b.kind == "freight":
				s.trade(b.id, "sell")
			if b.kind == "bureau":
				for i in 4:
					var issue: String = s.recruit(b.id)
					if issue:
						push_error(issue)
						return false
	for s in g.sides:
		for i in 12:
			var target: Dictionary = targets[g.enemy(s.id).id][i]
			Fog.remember(s, target)
			var issue: String = s.hack(s.hackers[i].id, "investigate", target.id)
			if issue:
				push_error(issue)
				return false
	g.update(8)
	g.events.clear()
	return true


func _active(g: Game) -> bool:
	for s in g.sides:
		var trucks: Array = s.trucks.filter(func(t): return t.kind == "freight")
		if s.hackers.size() != 12 or not s.hackers.all(func(h): return h.state == "connected"):
			return false
		if trucks.size() != 4 or trucks.any(func(t): return t.state == "blocked" or (not t.rig.deliveries and t.state == "idle")):
			return false
	return true


func _initialize() -> void:
	var old = load("res://released/skirmish/skirmish.gd")
	var land = load("res://released/terrain.gd")
	Terrain.use_map(Terrain.decode(MAP.data))
	land.use_map(land.decode(MAP.data))
	var samples := [[], []]
	for run in 3:
		var g := Game.new({"commander": false})
		var before = old.new({"commander": false})
		if not _operators(g) or not Load.deploy(before) or not Load.deploy(g) or not _active(g):
			push_error("Could not prepare the comparison")
			quit(1)
			return
		var games := [before, g]
		for i in 660:
			for j in 2:
				var k := (i + j + run) % 2
				var battle = games[k]
				var start := Time.get_ticks_usec()
				battle.update(Game.TICK)
				var elapsed := Time.get_ticks_usec() - start
				if i >= 60:
					samples[k].append(elapsed)
				battle.events.clear()
		if not Load.valid(g) or not Load.valid(before) or not _active(g):
			push_error("Both armies and all signal and freight jobs must remain active")
			quit(1)
			return
	for i in 2:
		samples[i].sort()
		print("%s: 1,800 ticks, median %.3f ms, p95 %.3f ms, max %.3f ms" % [
			["Baseline", "Signals and freight"][i], samples[i][899] / 1000.0,
			samples[i][1709] / 1000.0, samples[i].back() / 1000.0])
	quit()
