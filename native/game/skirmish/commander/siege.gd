extends RefCounted
## A column that keeps reaching the same perimeter needs another route.
## All choices use our own scouts and the current army, including refits.
const Base = preload("base.gd")
const Terrain = preload("res://game/terrain.gd")
const Combat = preload("res://game/combat.gd")


static func valid(wings: Variant) -> bool:
	if not wings is Array or wings.size() != 2:
		return false
	var used := {}
	for wing in wings:
		if not wing is Dictionary or not wing.get("pos") is Vector2 or not Terrain.inside(wing.pos) \
				or not wing.get("ids") is Array:
			return false
		for id in wing.ids:
			if not id is int or id <= 0 or used.has(id):
				return false
			used[id] = true
	return true


static func active(s, state: Dictionary) -> bool:
	return state.limit > 8 and s.game.phase == "combat" and s.scouted.has(state.goal) \
			and (state.sortie >= 2 or s.game.time >= 1200)


# In a short lane two overextended guard posts can keep drawing fresh
# recruits into one another's guns. Form the next column behind the HQ.
static func reserve(s, state: Dictionary) -> bool:
	return state.plan.has("threat") and s.game.time >= 1440 and active(s, state)


# Get the battery out of the home guard's orbit after a long standoff.
# A field assembly point keeps the next group together off the main road.
static func forward(s, state: Dictionary) -> bool:
	return s.game.time >= 1680 and not state.plan.has("threat") and active(s, state)


static func staging(plan: Dictionary, hq: Vector2) -> Vector2:
	var rear: Vector2 = ((plan.apron - hq) * Terrain.GROUND).normalized()
	for turn in [-1.15, -0.9, -1.45, -0.65, -0.4]:
		var p := hq + rear.rotated(turn) * 1300 / Terrain.GROUND
		if not Terrain.blocked(p, 140):
			return p
	return plan.apron


static func regroup(state: Dictionary) -> void:
	var plan: Dictionary = state.plan
	var home: Vector2 = plan.sites[0].pos
	var rear: Vector2 = ((home - plan.threat) * Terrain.GROUND).normalized()
	for angle in [0.0, 0.5, -0.5, 1.0, -1.0, 1.4, -1.4]:
		var p := home + rear.rotated(angle) * 365 / Terrain.GROUND
		if Base.clear(p, 60, plan.sites):
			plan.apron = p
			break
	plan.regrouped = true


static func strength(s, state: Dictionary, ready: int) -> int:
	var wanted := 15 if state.limit == 22 else 10
	if reserve(s, state):
		var waited: int = s.game.tick - state.launched
		if waited >= 14400:
			wanted = mini(wanted, 5)
		if waited >= 21600:
			wanted = mini(wanted, 4)
		# A small reserve can finish an exposed base. Against a fresh
		# HQ that already repelled two columns, wait for heavier guns.
		var hq: Dictionary = s.scouted[state.goal]
		if s.game.time >= 1800 and state.sortie >= 2 and hq.hp * 4 >= hq.max_hp * 3:
			wanted = maxi(wanted, 8 if waited < 21600 else 7)
	elif s.game.time >= 1980:
		wanted -= 2
	if s.crew_total - s.crew_used < 3 and not s.buildings.any(func(b): return "siege" in b.queue) \
			and not s.units.any(func(u): return u.kind == "siege" and u.refitting):
		wanted = mini(wanted, maxi(4, ready))
	return wanted


static func strike(s, visible: Array, state: Dictionary) -> bool:
	# Look at at most eight likely centres. Splash should disable a
	# battery before it shoots through the whole approaching column.
	var best := 0
	var point := Vector2.ZERO
	var checked := 0
	for unit in visible:
		if unit.kind != "siege":
			continue
		var score := 0
		for other in visible:
			if Terrain.distance(unit.pos, other.pos) <= Combat.STRIKE_RADIUS:
				score += 3 if other.kind == "siege" else 1
		if score > best:
			best = score
			point = unit.pos
		checked += 1
		if checked >= 8:
			break
	if best >= 4 or (best and (state.wave or state.danger)):
		return s.strike(point) == ""
	var hq: Dictionary = s.scouted[state.goal]
	if state.wave and hq.hp < hq.max_hp and s.sees(hq.pos):
		return s.strike(hq.pos) == ""
	return not state.danger or state.danger.kind in ["scout", "vanguard"]


static func assemble(g, s, state: Dictionary, send: Callable) -> void:
	var hq: Vector2 = s.scouted[state.goal].pos
	var back: Vector2 = ((state.plan.apron - hq) * Terrain.GROUND).normalized()
	# A prolonged siege needs a feint. Show a small vanguard first,
	# then turn the veteran battery around the opposite shoulder.
	var feint := forward(s, state)
	var wings := []
	for signum in [-1, 1]:
		var post: Vector2 = state.plan.apron
		for turn in [1.55, 1.15, 1.95, 0.65, 0.3]:
			var p := hq + back.rotated(turn * signum) * 880 / Terrain.GROUND
			if not Terrain.blocked(p, 110):
				post = p
				break
		var ids := []
		if feint:
			var split: int = maxi(1, state.wave.size() / 5)
			ids = state.wave.slice(0, -split) if not wings else state.wave.slice(-split)
		else:
			for i in range(wings.size(), state.wave.size(), 2):
				ids.append(state.wave[i])
		wings.append({"pos": post, "ids": ids})
		send.call(ids, 0, post)
	state.wings = wings
	if feint:
		state.hook = true
	else:
		state.erase("hook")
	state.approach = wings[0].pos
	state.reason = "Close on headquarters from both flanks"


static func _battery(s, hq: Dictionary, post: Vector2) -> Dictionary:
	if hq.hp * 4 < hq.max_hp * 3:
		return {}
	var best := 1200.0
	var victim := {}
	for b in s.scouted.values():
		if not b.working or b.kind not in ["depot", "shield", "power"]:
			continue
		var score := Terrain.distance(post, b.pos) + Terrain.distance(hq.pos, b.pos) * 0.3
		if b.kind in ["depot", "shield"]:
			score -= 300
		if score < best:
			victim = b
			best = score
	return victim


static func _remaining(state: Dictionary, index: int) -> Array:
	return state.wings[index].ids.filter(func(id): return id in state.wave)


static func press(g, s, state: Dictionary, send: Callable) -> void:
	var hq: Dictionary = s.scouted[state.target]
	if state.forming:
		state.reason = "Close on headquarters from both flanks"
		var ready := 0
		for wing in state.wings:
			for id in wing.ids:
				if state.last_positions.has(id) and Terrain.distance(state.last_positions[id], wing.pos) < 430:
					ready += 1
		if ready * 4 < state.wave.size() * 3 and g.tick - state.launched < 4200:
			return
		state.forming = false
		if state.get("hook"):
			var flank: Vector2 = ((state.approach - hq.pos) * Terrain.GROUND).normalized()
			var away: Vector2 = ((hq.pos - state.plan.apron) * Terrain.GROUND).normalized()
			var post: Vector2 = hq.pos + away.slerp(flank, 0.24) * 760 / Terrain.GROUND
			if not Terrain.blocked(post, 90):
				state.reason = "Draw the guard away and bring the guns around the rear"
				send.call(_remaining(state, 1), hq.id, hq.pos)
				send.call(_remaining(state, 0), 0, post)
				state.commit = g.tick + 600
				return
		state.commit = g.tick + 660
		for wing in state.wings:
			var group: Array = wing.ids.filter(func(id): return id in state.wave)
			var target := _battery(s, hq, wing.pos)
			var flank: Vector2 = ((wing.pos - hq.pos) * Terrain.GROUND).normalized()
			if target:
				send.call(group.slice(0, 3), target.id, target.pos)
				group = group.slice(3)
			for i in range(0, group.size(), 3):
				var angle := (float(i) / group.size() - 0.4) * 1.8
				send.call(group.slice(i, i + 3), 0, hq.pos + flank.rotated(angle) * 415 / Terrain.GROUND)
		var engineers := []
		for u in s.units:
			if u.kind == "engineer" and not u.retreating and u.order.type != "capture":
				engineers.append(u.id)
		if engineers:
			send.call(engineers, 0, state.approach.lerp(hq.pos, 0.5))
		state.reason = "Cut power and repair cover"
	if state.commit and (g.tick >= state.commit or (not state.get("hook") and hq.hp * 4 < hq.max_hp * 3)):
		state.commit = 0
		state.reason = "Keep both columns on headquarters"
		send.call(state.wave, hq.id, hq.pos)
