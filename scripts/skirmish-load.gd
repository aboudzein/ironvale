extends RefCounted
## Shared by the standalone benchmark and the interleaved release comparison.
const Terrain = preload("res://game/terrain.gd")


static func deploy(g) -> bool:
	for s in g.sides:
		var sign_x := 1 if s == g.player else -1
		var home: Vector2 = g.find(s.hq).pos
		# Keep both service crews, an engineer, a garrison, a refit and
		# standing orders active alongside the two armored columns.
		s.credits = 5000
		s.alloy = 100
		var service := Vector2(3500 if s == g.player else 12000, 3000)
		var depot: Dictionary = g.structure(s, "depot", service)
		for level in [2, 3]:
			depot.raising = level
			g.finish_site(depot)
		var bunker: Dictionary = g.structure(s, "bunker", service + Vector2(400, 0))
		bunker.hp = 500
		var rifle: Dictionary = g.spawn(s, "rifle", bunker.pos + Vector2(96, 0))
		var crew: Dictionary = g.spawn(s, "engineer", service - Vector2(122, 0))
		depot.hp = 800
		var tank: Dictionary = g.spawn(s, "tank", service + Vector2(135, 0))
		tank.hp = 20
		var scout: Dictionary = g.spawn(s, "scout", service + Vector2(650, 0))
		var hq: Dictionary = g.find(s.hq)
		hq.hp -= 1000
		for i in 60 - s.buildings.size():
			var offset := Vector2(i % 10 - 5, 2 + floori(i / 10.0)) * 220 / Terrain.GROUND
			g.structure(s, "power" if i % 5 == 0 else "cannon", home + offset)
		for i in 295:
			var offset := Vector2(sign_x * (55 + (i % 5) * 30), (floori(i / 5.0) - 30) * 66)
			var u: Dictionary = g.spawn(s, ["scout", "tank", "siege"][i % 3],
					Vector2(8060, 3660) + offset / Terrain.GROUND)
			u.hp = 100000
			u.max_hp = u.hp
			u.cooldown = (i % 30) * g.TICK
		g.refresh(s, true)
		s.orders.enabled = true
		s.orders.repair = true
		s.orders.fill = true
		for issue in [s.enter([rifle.id], bunker.id), s.mend([crew.id], depot.id),
				s.repair(hq.id), s.repair(tank.id), s.refit(scout.id)]:
			if issue:
				push_error(issue)
				return false
	g.player.declare_war()
	return true


static func valid(g) -> bool:
	for s in g.sides:
		if not g.find(s.hq).mending or not s.units[1].inside or s.units[3].hp != s.units[3].max_hp or s.units[4].level != 2:
			push_error("Service orders did not run")
			return false
	return g.units.size() == 600 and g.structures.size() == 120
