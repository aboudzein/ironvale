extends RefCounted
## Decide from our own alerts, crew, and the buildings on our map.
const Base = preload("base.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Terrain = preload("res://game/terrain.gd")


static func valid(state: Dictionary) -> bool:
	for key in ["replied", "report", "retry_hack", "next_move", "next_switch", "surplus", "wait_until", "settled", "tried", "probe", "refused"]:
		if not state.get(key, 0) is int:
			return false
	if not state.get("restart", {}) is Dictionary:
		return false
	for id in state.get("restart", {}):
		if not id is int or not state.restart[id] is int:
			return false
	return true


static func _defend(s) -> bool:
	if s.hackers.any(func(h): return h.op == "defend"):
		return true
	for b in s.buildings:
		if b.kind == "bureau" and b.working and not s.hackers.any(func(h): return h.seat and h.state == "idle"):
			if s.recruit(b.id) == "":
				break
	# A second seat may cost more than we have. Recall an investigator.
	for h in s.hackers:
		if not h.seat or h.rest:
			continue
		if h.op and s.hackers.any(func(other): return other.seat and other.state == "idle"):
			continue
		if h.op:
			s.unhack(h.id)
		if s.hack(h.id, "defend") == "":
			return true
	return false


static func guard(s, state: Dictionary, hire := true) -> void:
	var now: int = s.game.tick
	var restart: Dictionary = state.get("restart", {})
	for id in restart.keys():
		if now >= restart[id]:
			for b in s.buildings:
				if b.id == id and not b.on:
					s.switch(id)
			restart.erase(id)
	var victim := {}
	for b in s.buildings:
		if b.breaches and (not victim or b.spell.has("takeover")):
			victim = b
	if victim and not state.get("breached"):
		state.breached = true
		if hire and not state.offensive:
			Base.modernize(state, false)
	if not state.get("breached"):
		return
	var defended := hire and _defend(s)
	if not victim or victim.id == s.hq or now < state.get("next_switch", 0):
		return
	# Do not drop the grid or stop a busy line to interrupt a mere probe
	# if a defender can trace it. A turned gun is an immediate threat.
	if defended and not victim.spell.has("takeover") and (victim.queue or victim.kind in ["bureau", "power", "veil"]):
		return
	if victim.on and s.switch(victim.id) == "":
		restart[victim.id] = now + 180
		state.restart = restart
		state.next_switch = now + 900


# The way round a coast takes two minutes. There a wounded operator who
# walks home for repairs is as good as lost.
static func _repelled(s, state: Dictionary) -> int:
	var count: int = s.lost.get("operator", 0)
	if state.style == "shadow":
		count += floori(state.get("refused", 0) / 3.0)
	if Terrain.coastal and state.style == "shadow":
		for h in s.hackers:
			if h.unit and s.game.find(h.unit).retreating:
				count += 1
	return count


# Shadow needs a reading early. Other styles can afford to try the
# farther approaches, but should not keep sacrificing field operators.
static func stranded(s, state: Dictionary) -> bool:
	return state.offensive and not state.has("report") and _repelled(s, state) >= (2 if state.style == "shadow" else 6)


# After losing both approaches, move the Bureau onto explored ground.
# Keep the same slot in the plan and pay for the replacement through
# normal construction. A traced Bureau here is much easier to attack.
static func forward_site(s, state: Dictionary, site: Dictionary, target: Vector2, thorough := true) -> Vector2:
	var back: Vector2 = ((site.pos - target) * Terrain.GROUND).normalized()
	var reach: int = Buildings.stats("bureau").reach
	for distance in [reach - 80, reach - 430]:
		for turn in [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2]:
			var p: Vector2 = target + back.rotated(turn) * distance / Terrain.GROUND
			if _vacant(s, state, site, p):
				return p
	if not thorough or not Base.unread(state):
		return site.pos
	# A strait leaves little ground on our side of the target. Look all
	# the way round and closer in, away from the guns we know of.
	var danger: Array = Base.ground_guns(s)
	for distance in range(reach - 80, reach / 2, -150):
		for i in 32:
			var turn := ceili(i * 0.5) * (1 if i % 2 else -1) * TAU / 32
			var p: Vector2 = target + back.rotated(turn) * distance / Terrain.GROUND
			if _vacant(s, state, site, p, danger):
				return p
	return site.pos


# After a failed order under fog or a recent loss, leave room for
# the obstruction even if the next survey comes from another angle.
static func avoid(state: Dictionary, p: Vector2) -> bool:
	if Base.unread(state):
		for pos in state.plan.get("losses", {}):
			if Terrain.distance(pos, p) < 180:
				return true
	return false


static func blocked(s, state: Dictionary, p: Vector2) -> void:
	if Base.unread(state):
		state.plan.get_or_add("losses", {})[p] = {"last": s.game.tick, "until": 0}


static func _vacant(s, state: Dictionary, site: Dictionary, p: Vector2, danger := []) -> bool:
	if not s.intel.known(p) or avoid(state, p):
		return false
	for gun in danger:
		if Terrain.distance(gun.pos, p) < maxf(330, gun.stats.range) + 100:
			return false
	return not Base.exposed_lot(s, state.plan, p, "bureau") \
			and Base.clear(p, site.radius, state.plan.sites) and not s.problem("bureau", p)


static func _relocate(s, state: Dictionary, b: Dictionary, target: Vector2) -> bool:
	if b.queue or b.project or b.raising or s.builders_used >= s.builders_total or s.credits < Buildings.price("bureau"):
		return false
	for site in state.plan.sites:
		if site.pos != b.pos or site.kind != "bureau":
			continue
		# Looking everywhere takes a few milliseconds. Every ten seconds will do.
		var p := forward_site(s, state, site, target, s.game.tick % 600 < 60)
		if p == site.pos or not Base.may_sell(s, state.plan, b):
			return false
		# Only the construction order can find an unseen obstruction.
		# At the limit the crew must commit the exchange in one order.
		if state.style == "shadow" and s.size < state.limit:
			if s.place("bureau", p):
				blocked(s, state, p)
				return false
			s.sell(b.id)
		elif s.relocate(b.id, p):
			blocked(s, state, p)
			return false
		state.started.erase(site.pos)
		site.pos = p
		if Base.unread(state):
			site.forward = true
		state.started.append(p)
		return true
	return false


# After losing both approaches twice, let Shadow save for a Bureau
# within reach instead of paying a fifth operator to cross the same guns.
# On a coast one try on each side is enough.
static func saving_for_move(s, state: Dictionary, bureau: Dictionary) -> bool:
	return state.style == "shadow" and not state.has("report") and _repelled(s, state) >= (2 if Terrain.coastal or state.get("refused", 0) >= 3 else 4) \
			and s.scouted.has(state.goal) and Terrain.distance(bureau.pos, s.scouted[state.goal].pos) > bureau.stats.reach


static func _staff(s, state: Dictionary, objective: Dictionary) -> void:
	for b in s.buildings:
		if b.kind != "bureau" or not b.working:
			continue
		if Terrain.distance(b.pos, objective.pos) > b.stats.reach:
			if objective.id == state.goal and stranded(s, state) and _relocate(s, state, b, objective.pos):
				return
			# Do not keep paying for an operator to scout the same defended lane.
			if state.has("report") and s.lost.get("operator", 0) >= 2 and not state.wave:
				continue
			# The money is for the move. Hire again only when a look at the
			# whole coast has found no site.
			if saving_for_move(s, state, b) and (s.credits < Buildings.price("bureau") or
					s.builders_used >= s.builders_total or s.game.tick % 600 >= 60):
				continue
			# Repairs take a wounded operator off the road for minutes.
			var abroad: bool = s.hackers.any(func(h): return h.unit and not (Base.unread(state) and s.game.find(h.unit).retreating))
			if not b.queue and not abroad and s.credits >= 650:
				s.train(b.id, "operator")
		else:
			var wanted := 2 if state.style == "shadow" or state.get("breached") else 1
			var seats: int = s.hackers.filter(func(h): return h.seat == b.id).size()
			# A defender may already occupy the first seat in a rebuilt
			# Bureau. Get the missing reading before saving for another tank.
			var urgent := stranded(s, state)
			if seats < wanted and s.credits >= (1000 if seats and not urgent else 300):
				s.recruit(b.id)
		return


# Stop on the near side of the target, just inside signal range. A route
# that ends inside a known field of fire is a poor place to stand still.
static func _approach(s, state: Dictionary, u: Dictionary, b: Dictionary) -> bool:
	if u.moving or u.inside or u.retreating or s.game.tick < state.get("next_move", 0):
		return true
	state.next_move = s.game.tick + 600
	# Approach across the flank. Going straight in puts us within the
	# defenders' pursuit radius even when the destination is safe.
	var home: Vector2 = state.plan.sites[0].pos
	var back: Vector2 = ((home - b.pos) * Terrain.GROUND).normalized()
	var danger: Array = Base.ground_guns(s)
	var unread := Base.unread(state)
	var losses: int = s.lost.get("operator", 0)
	var flank := 1 if losses % 2 == 0 else -1
	var staging := Terrain.distance(u.pos, b.pos) > 1600
	var distance: float = 1250 if staging else u.hack_reach - 35
	var angle := 1.0 if staging else 1.45
	if losses % 4 >= 2:
		angle += 0.45
	for turn in [angle, angle + 0.45, angle - 0.45, -angle, -angle - 0.45, 0.0]:
		var p: Vector2 = b.pos + back.rotated(turn * flank) * distance / Terrain.GROUND
		if Terrain.blocked(p, u.radius) or danger.any(func(gun):
				return Terrain.distance(gun.pos, p) < maxf(330, gun.stats.range) + 100):
			continue
		# We came as close to this spot as the walls allow.
		if unread and Terrain.distance(u.pos, p) < 160:
			continue
		if s.move([u.id], p) == "":
			return true
	return false


# Guns cover every way to the headquarters. Waiting outside tells us
# nothing, so read whatever building is nearest. If all of them are
# covered too, stand where the fewest guns reach.
static func _settle(s, state: Dictionary, u: Dictionary) -> bool:
	if u.moving or u.inside or u.retreating:
		return false
	var near: Array = s.scouted.values().filter(func(b): return b.working)
	if near.any(func(b): return Terrain.distance(u.pos, b.pos) <= u.hack_reach):
		return true
	if s.game.tick < state.get("next_move", 0):
		return false
	state.next_move = s.game.tick + 600
	var danger: Array = Base.ground_guns(s)
	var spots := []
	for b in near:
		for i in 12:
			var p: Vector2 = b.pos + Vector2.from_angle(i * TAU / 12) * (u.hack_reach - 35) / Terrain.GROUND
			if Terrain.blocked(p, u.radius):
				continue
			var guns := 0
			for gun in danger:
				if Terrain.distance(gun.pos, p) < maxf(330, gun.stats.range) + 100:
					guns += 1
			# Keep just the six approaches we can try, with stable ties.
			var spot := [guns, roundi(Terrain.distance(u.pos, p)), b.id, i, p]
			var at := spots.bsearch(spot)
			if at < 6:
				spots.insert(at, spot)
				if spots.size() > 6:
					spots.pop_back()
	for spot in spots:
		if s.move([u.id], spot[4]) == "":
			break
	return false


# Allow the first column to wait for a real report, including an operator's
# journey. Cutting off the Bureau must not freeze the army indefinitely.
static func awaiting_report(s, state: Dictionary) -> bool:
	if state.sortie or not state.offensive or state.has("report") or state.danger:
		return false
	# A coastal journey can take most of the grace period. Only wait
	# for a field operator underway or in production, or a Bureau
	# investigator with a contact in range. A defender cannot report.
	if Terrain.coastal and not _investigator(s):
		return false
	if not state.has("wait_until"):
		if not s.buildings.any(func(b): return b.kind in ["district", "radar", "bureau"]):
			return false
		state.wait_until = s.game.tick + 150 * 60
	return s.game.tick < state.wait_until


static func _investigator(s) -> bool:
	for h in s.hackers:
		if h.op == "investigate":
			return true
		if h.op or h.rest:
			continue
		if h.unit and not s.game.find(h.unit).get("inside", 0):
			return true
		if h.seat and s.scouted.keys().any(func(id): return s.hackable(h.id, "investigate", id) == ""):
			return true
	return s.buildings.any(func(b): return b.kind == "bureau" and b.working and "operator" in b.queue)


static func _near(s, state: Dictionary) -> bool:
	if not state.wave or not s.scouted.has(state.target):
		return false
	var target: Vector2 = s.scouted[state.target].pos
	var reach := 2200 if state.target == state.goal and Base.Strategy.finish(s, state) else 1500
	var count := 0
	for u in s.units:
		if u.id in state.wave and Terrain.distance(u.pos, target) <= reach:
			count += 1
	return count * 3 >= state.wave.size()


static func _support(s, state: Dictionary, h: Dictionary, target: Dictionary) -> bool:
	if state.get("assault", {}).get("support") == target.id:
		for op in ["takeover", "open"]:
			if not s.hackable(h.id, op, target.id) and not s.hack(h.id, op, target.id):
				return true
	var priority := ["takeover", "open", "blackout", "lock"]
	if state.style == "armor" or state.counter in ["cannon", "tesla", "gatling", "mortar"]:
		priority = ["blackout", "open", "takeover", "lock"]
	elif state.style == "air":
		priority = ["lock", "takeover", "blackout", "open"]
	for op in priority:
		if op == "blackout" and state.get("surplus", 0) >= 150 and s.game.tick - state.get("report", 0) < 3600:
			continue
		var best := INF if op == "blackout" else 800.0
		var chosen := 0
		for b in s.scouted.values():
			if not b.working or s.hackable(h.id, op, b.id):
				continue
			var d := Terrain.distance(b.pos, target.pos)
			if d < best:
				best = d
				chosen = b.id
		if chosen and s.hack(h.id, op, chosen) == "":
			return true
	return false


# Try the next working building after a switch. A wall or gate is a
# last resort when the only thing in reach is the perimeter.
static func _read_any(s, state: Dictionary, h: Dictionary) -> bool:
	var settled: bool = h.unit and state.get("settled") == h.unit
	var doors := []
	var fort := 0
	for b in s.scouted.values():
		if not b.working or s.hackable(h.id, "investigate", b.id):
			continue
		if state.style == "shadow" and b.kind in ["wall", "gate"]:
			fort = b.id
			continue
		doors.append(b.id)
		if not settled:
			break
	if not doors and fort:
		doors.append(fort)
	if not doors:
		return false
	var door: int = doors[0]
	if settled:
		doors.sort()
		var next := doors.bsearch(state.get("tried", 0), false)
		door = doors[next % doors.size()]
	if s.hack(h.id, "investigate", door):
		return false
	var delay := 1200
	if settled:
		if state.has("report"):
			delay = 5400
		elif not state.has("tried"):
			delay = 300
		state.tried = door
	if Base.unread(state):
		state.probe = h.id
		delay = maxi(delay, mini(6, state.get("refused", 0)) * 1200)
	state.retry_hack = s.game.tick + delay
	return true


# A crew cut off before connecting gets one fast retry. Repeated
# failures space the alarms out and eventually justify moving closer.
static func _check_probe(s, state: Dictionary) -> void:
	var h: Dictionary = s.hacker(state.probe)
	if h and h.op == "investigate" and h.state == "breaking":
		return
	state.erase("probe")
	if h and h.op == "investigate" and h.state == "connected":
		state.erase("refused")
	elif h and Base.unread(state):
		state.refused = state.get("refused", 0) + 1


static func step(s, state: Dictionary) -> void:
	if not state.offensive or not s.scouted:
		return
	# A refinery can disconnect every probe. A known HQ cannot be
	# switched off, so take the first reading there before trying a theft.
	var close := _near(s, state)
	var objective: Dictionary = s.scouted.get(state.target, {})
	if not close and s.scouted.has(state.goal):
		objective = s.scouted[state.goal]
	if not objective:
		objective = s.scouted.values()[0]
	if state.has("probe"):
		_check_probe(s, state)
	_staff(s, state, objective)
	if not s.hackers:
		return
	var now: int = s.game.tick
	var poor: bool = s.game.phase == "combat" and s.credits < (900 if state.style == "shadow" else 500)
	var team: Array = s.hackers
	if Base.unread(state) and team.size() > 1:
		team = team.filter(func(h): return h.seat) + team.filter(func(h): return h.unit)
	for h in team:
		if h.rest or h.op == "defend":
			continue
		if h.op == "investigate" and h.state == "connected":
			var intel: Dictionary = s.reading(h.id)
			if intel:
				state.surplus = intel.supply - intel.demand
			# On the edge of a guarded base even a brief reading counts.
			if h.held >= 600 or (intel and state.get("settled") == h.unit and Base.unread(state)):
				state.report = now
				state.erase("refused")
		if h.op:
			if h.trace >= 0.85 or (h.op == "investigate" and (close or h.held >= 1200)) \
					or (h.op == "siphon" and (close or s.credits >= 1500)):
				s.unhack(h.id)
			else:
				continue
		if h.trace > 0.35:
			continue
		if h.unit:
			var u: Dictionary = s.game.find(h.unit)
			# After repairs it would walk back to the spot where it was shot.
			if u.moving and u.order.type == "guard" and Base.unread(state):
				s.hold([u.id])
			if Terrain.distance(u.pos, objective.pos) > u.hack_reach:
				var parked: bool = state.get("settled") == u.id
				if not parked and state.has("settled") and team.any(func(other): return other.unit == state.settled):
					continue
				# Check whether the guns are still there on each retry.
				if not parked or (Base.unread(state) and not u.moving and not u.retreating and not u.inside
						and now >= state.get("retry_hack", 0) and now >= state.get("next_move", 0)):
					if _approach(s, state, u, objective):
						if parked:
							state.erase("settled")
						continue
					if not Base.unread(state):
						continue
					state.settled = u.id
					state.next_move = now
				if not _settle(s, state, u):
					continue
		if close:
			_support(s, state, h, objective)
			continue
		if now < state.get("retry_hack", 0) and not (Base.unread(state) and state.get("refused", 0) and h.seat
				and objective.id == state.goal and not s.hackable(h.id, "investigate", state.goal)):
			continue
		if poor and state.has("report") and now - state.report < 3600:
			for b in s.scouted.values():
				if b.working and s.hack(h.id, "siphon", b.id) == "":
					break
		if not h.op and now - state.get("report", -3600) >= 3600:
			if s.hack(h.id, "investigate", objective.id) != "" and _read_any(s, state, h):
				continue
		if h.op:
			state.retry_hack = now + 1200
