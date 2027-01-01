extends RefCounted
const Terrain = preload("res://game/terrain.gd")


static func replenish(s, b: Dictionary) -> void:
	if not b.manual:
		b.ration = s.game.enemy(s.id).buildings.any(func(t): return t.has("clock") and t.ready)
	if b.rounds < b.stats.rounds:
		b.cooldown -= s.game.TICK
		if b.cooldown <= 1e-9:
			b.rounds += 1
			b.cooldown = float(b.stats.reload) if b.rounds < b.stats.rounds else 0.0


static func step(g, state) -> void:
	var incoming := []
	var spent := []
	for id in state.sticks.keys():
		if state.sticks[id] <= g.tick:
			state.sticks.erase(id)
	for shot in g.shots:
		if shot.weapon == "bomb" and state.sticks.has(shot.id):
			spent.append(shot)
		elif shot.flight <= 1.000001 and shot.weapon in ["bomb", "siege", "rocket"]:
			incoming.append({"shot": shot, "left": roundi(shot.flight * 60)})
	for m in state.launches:
		if m.left <= 61:
			incoming.append({"shot": m, "left": m.left})
	# A salvo has one firing id and one firing tick. The six bombs on
	# one pass are released over successive ticks, until the jet pulls up.
	incoming.sort_custom(func(a, b): return a.left < b.left if a.left != b.left else a.shot.id < b.shot.id)
	var stopped := {}
	for item in incoming:
		var shot: Dictionary = item.shot
		if stopped.has(shot.id):
			spent.append(shot)
			continue
		var what := "missile"
		if shot.has("weapon"):
			what = "shell" if shot.get("kind") == "mortar" else ("bomb" if shot.weapon == "bomb" else "rocket")
		if not _meet(g, shot, what):
			continue
		if what == "missile":
			state.launches.erase(shot)
		else:
			spent.append(shot)
			stopped[shot.id] = true
			if what == "bomb":
				state.sticks[shot.id] = g.tick + 60
	for shot in spent:
		g.shots.erase(shot)


static func _meet(g, shot: Dictionary, what: String) -> bool:
	var side = g.enemy(shot.side)
	var need := 3 if what == "missile" else 1
	var offers := []
	for b in side.buildings:
		if not b.has("ration") or not b.working or b.hp <= 0 or b.spell.has("takeover") \
				or Terrain.distance(b.pos, shot.to) > b.stats.reach:
			continue
		var give := mini(need, b.rounds - (3 if b.ration and what != "missile" else 0))
		if give <= 0:
			continue
		offers.append([b, give])
		need -= give
		if not need:
			break
	if need:
		return false
	for offer in offers:
		var b: Dictionary = offer[0]
		if b.rounds == b.stats.rounds:
			b.cooldown = float(b.stats.reload)
		b.rounds -= offer[1]
		for s in g.sides:
			if s == side or (s.sees(shot.to) and s.sees(b.pos)):
				g.event(s, "intercepted", {"what": what, "pos": shot.to, "from": b.pos, "by": b.id})
	return true
