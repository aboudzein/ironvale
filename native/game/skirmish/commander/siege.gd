extends RefCounted
## A column that keeps reaching the same perimeter needs another route.
## All choices use our own scouts and the current army, including refits.
const Base = preload("base.gd")
const Routes = preload("res://game/skirmish/routes.gd")
const Terrain = preload("res://game/terrain.gd")
const Units = preload("res://game/catalogs/units.gd")
# Escalation only changes orders to units we have paid for.
const MOBILIZE := 26 * 60
const COMMIT := MOBILIZE - 5 * 60
const FORWARD := MOBILIZE - 2 * 60
const REINFORCE := MOBILIZE + 4 * 60
# Give coastal columns two minutes to march before reserving new guns
# for the landing and holding a road attack for its transport.
const JOINT_ASSAULT := 26 * 60
const LONG_APPROACH := 3000
const GATHER_LIMIT := 135 * 60


# Coastal columns have a longer road around the sound.
static func clock(state: Dictionary, phase: int) -> int:
	return phase - 2 * 60 if Terrain.coastal and state.get("limit", 8) > 8 else phase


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
	return state.limit > 8 and state.plan.has("threat") and s.game.time >= 720 \
			and s.game.phase == "combat" and s.scouted.has(state.goal)


# Get the battery out of the home guard's orbit after a long standoff.
# A field assembly point keeps the next group together off the main road.
static func forward(s, state: Dictionary) -> bool:
	return s.game.time >= clock(state, FORWARD) and not state.plan.has("threat") and active(s, state)


# Read a gun's own route after its departure order has taken effect.
# A straight line to the objective can put the rally point in the sea.
static func rendezvous(s, state: Dictionary) -> Vector2:
	if state.wave.size() < 3:
		return Vector2.INF
	var center: Vector2 = s.scouted.get(state.goal, s.scouted[state.target]).pos
	for u in s.units:
		if u.id not in state.wave or u.kind != "siege" or not u.path or Terrain.distance(u.pos, center) < LONG_APPROACH:
			continue
		var guns := Base.ground_guns(s)
		for radius in [1450, 2100, 2450]:
			var path := Routes.approach(u.pos, u.path, center, radius)
			if not path:
				continue
			var p: Vector2 = path.back()
			if absf(Terrain.distance(p, center) - radius) > 5 or Terrain.blocked(p, 160):
				continue
			if guns.any(func(b): return Terrain.distance(p, b.pos) < b.stats.range + 320):
				continue
			return p
		break
	return Vector2.INF


static func gather(g, s, state: Dictionary, send: Callable) -> bool:
	if g.tick - state.launched == 60:
		var post := rendezvous(s, state)
		if post.is_finite():
			state.march = {"post": post, "until": state.launched + GATHER_LIMIT}
			send.call(state.wave, 0, post)
	if not state.has("march"):
		return false
	var post: Vector2 = state.march.post
	var close := 0
	for p in state.last_positions.values():
		if Terrain.distance(p, post) < 360:
			close += 1
	if close:
		state.march.until = mini(state.march.until, g.tick + 50 * 60)
	if close * 6 < state.wave.size() * 5 and g.tick < state.march.until:
		state.reason = "Gather the column outside the perimeter"
		return true
	state.erase("march")
	if state.get("wings") and state.forming:
		for wing in state.wings:
			send.call(wing.ids.filter(func(id): return id in state.wave), 0, wing.pos)
		state.deployed = g.tick
	elif state.forming:
		state.approach = post
		state.deployed = g.tick
	else:
		send.call(state.wave, state.target, s.scouted[state.target].pos)
	return false


static func staging(plan: Dictionary, hq: Vector2, opposite := false) -> Vector2:
	var rear: Vector2 = ((plan.apron - hq) * Terrain.GROUND).normalized()
	for turn in [-1.15, -0.9, -1.45, -0.65, -0.4]:
		var p := hq + rear.rotated(-turn if opposite else turn) * 1300 / Terrain.GROUND
		if not Terrain.blocked(p, 140):
			return p
	return plan.apron


# Turning the same way from opposite shores puts one column on the
# far side of the base. Compare the two walks once, before rallying.
static func deploy(s, plan: Dictionary, hq: Vector2) -> Vector2:
	var first := staging(plan, hq)
	if not Terrain.coastal:
		return first
	var other := staging(plan, hq, true)
	if other == plan.apron:
		return first
	var routes: Routes = s.game.planner(s.id, Units.spec("siege").radius)
	var alternate := routes.route(plan.apron, other)
	if alternate:
		var direct := routes.route(plan.apron, first)
		if first == plan.apron or not direct or Routes.length_from(plan.apron, alternate) < Routes.length_from(plan.apron, direct):
			plan.reversed = true
			return other
	return first


# The recalled guard has seen the approach. A replacement column
# that must cross open ground needs a fresh assembly point, too.
static func switch_flank(s, state: Dictionary) -> bool:
	var plan: Dictionary = state.plan
	if not state.get("guarded") or s.game.time >= clock(state, REINFORCE) or plan.get("switched"):
		return false
	var hq: Dictionary = s.scouted[state.goal]
	if hq.hp * 2 >= hq.max_hp or Terrain.distance(hq.pos, plan.sites[0].pos) <= LONG_APPROACH:
		return false
	var post := staging(plan, hq.pos, not plan.get("reversed", false))
	if post == plan.apron:
		return false
	plan.battery = post
	plan.switched = true
	return true


# Sending each new gun straight to a distant battery exposes both the
# replacements and the wounded vehicles returning across the same pass.
static func long_road(state: Dictionary) -> bool:
	var plan: Dictionary = state.plan
	return plan.has("battery") and Terrain.distance(plan.battery, plan.apron) >= LONG_APPROACH


static func rally(s, state: Dictionary) -> Vector2:
	var plan: Dictionary = state.plan
	if not plan.has("battery") or long_road(state):
		return plan.apron
	# Only a large column needs this reserve. Once we are down to
	# quick reinforcements they must keep moving to the front.
	if state.limit == 22 and clock(state, MOBILIZE) * 60 <= state.launched and state.launched < clock(state, REINFORCE) * 60 \
			and not state.wave and s.scouted.has(state.goal):
		var home: Vector2 = plan.sites[0].pos
		if Terrain.distance(home, s.scouted[state.goal].pos) <= LONG_APPROACH:
			var rear: Vector2 = ((home - plan.apron) * Terrain.GROUND).normalized()
			var post := home + rear.rotated(-1.4) * 480 / Terrain.GROUND
			if not Terrain.blocked(post, 70):
				return post
	return plan.battery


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


# Forward posts can trade fire faster than factories replace or depots
# return wounded guns. Break that deadlock with the remaining battery.
static func _wide_front(s, state: Dictionary) -> bool:
	var hq: Dictionary = s.scouted[state.goal]
	return state.limit == 22 or Terrain.distance(hq.pos, state.plan.sites[0].pos) > LONG_APPROACH \
			or hq.hp * 2 < hq.max_hp


static func committed(s, state: Dictionary) -> bool:
	return s.game.time >= clock(state, MOBILIZE) and forward(s, state) \
			and (s.game.tick - state.launched >= 21600 or (s.game.time >= clock(state, REINFORCE) and _wide_front(s, state)))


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
		if s.game.time >= clock(state, MOBILIZE) and state.sortie >= 2 and hq.hp * 4 >= hq.max_hp * 3:
			wanted = maxi(wanted, 8 if waited < 21600 else 7)
	elif committed(s, state):
		wanted = 8 if state.limit == 22 else 6
		if s.game.time >= clock(state, REINFORCE):
			wanted -= 2
	elif s.game.time >= clock(state, REINFORCE) - 60:
		wanted -= 2
	# A long quiet interval with a full guard on both sides needs a
	# decisive attack before the batteries start skirmishing piecemeal.
	if s.game.time >= clock(state, COMMIT) and not reserve(s, state) and s.game.tick - state.launched >= 14400:
		wanted = mini(wanted, 8 if state.limit == 22 else 6)
	if s.game.time >= clock(state, REINFORCE) and active(s, state):
		var hq: Dictionary = s.scouted[state.goal]
		wanted = mini(wanted, 5)
		# Two guns can finish the last sliver. Against a recalled guard
		# and ongoing repairs, sending pairs only feeds the defenders.
		# Forward armor already turns straight in, bypassing the long
		# detour. Keep up the pressure while the defenders are repairing.
		var direct: bool = forward(s, state) and state.style == "armor"
		if hq.hp * (4 if direct else 10) < hq.max_hp:
			wanted = 2
		elif reserve(s, state) and hq.hp * 3 < hq.max_hp:
			wanted = 3
		elif not direct and forward(s, state) and hq.hp * 2 < hq.max_hp and state.sortie >= 4:
			# The guard has been recalled. Break through together instead
			# of losing another small group on the long approach.
			wanted = 7
	if s.crew_total - s.crew_used < 3 and not s.buildings.any(func(b): return "siege" in b.queue) \
			and not s.units.any(func(u): return u.kind == "siege" and u.refitting):
		wanted = mini(wanted, maxi(4, ready))
	return wanted


static func assemble(g, s, state: Dictionary, send: Callable) -> void:
	var hq: Vector2 = s.scouted[state.goal].pos
	var back: Vector2 = ((state.plan.apron - hq) * Terrain.GROUND).normalized()
	# A prolonged siege needs a feint. Show a small vanguard first,
	# then turn the veteran battery around the opposite shoulder.
	var feint: bool = forward(s, state) or g.time >= clock(state, MOBILIZE)
	var wings := []
	var rear_assault: bool = g.time >= clock(state, MOBILIZE) and forward(s, state) and _wide_front(s, state)
	var target: Dictionary = s.scouted[state.goal]
	var unescorted: bool = state.get("cut_off", false) and state.wave.size() <= 3
	if g.time >= clock(state, MOBILIZE):
		state.guarded = target.hp * 2 < target.max_hp
		# Only capture can take us above the planned base size.
		# Use it to split the defense instead of circling the base.
		if s.size > state.limit and not state.guarded:
			rear_assault = false
		# If repeated flanking moves have barely scratched headquarters,
		# send the large battery straight in from its forward position.
		# When both attacks are coming through the passes, there is no
		# bombardment to wait for. Commit the next full column together.
		var by_land: bool = state.has("sea") and not state.sea.has("shipyard") and not state.sea.get("sighted")
		if rear_assault and state.limit == 22 and (g.time >= clock(state, REINFORCE) or by_land) and state.sortie >= 4 \
				and target.hp * 3 >= target.max_hp * 2:
			state.forming = false
			state.reason = "Break through from the forward battery"
			_focus(state, target, send)
			return
		# Skip the long detour past a recalled guard when only a
		# few hits are needed. Forward armor already turns straight in.
		# Large can cover both approaches with its second production line.
		if not unescorted and g.time >= clock(state, REINFORCE) and target.hp * 4 < target.max_hp \
				and (reserve(s, state) or (state.limit < 22 and state.style != "armor")):
			state.forming = false
			state.reason = "Finish the exposed headquarters"
			_focus(state, target, send)
			return
	var wounded: bool = target.hp * 2 < target.max_hp and (state.wave.size() > 3 or unescorted)
	var distance := 850
	var angles := [-2.64, -2.3, -1.95]
	if wounded:
		# Armor turns straight in. Lighter columns need room to pass
		# the recalled defenders before turning back to strike.
		if state.style == "armor" and not state.plan.get("switched"):
			distance = 940
			angles = [-2.3, -2.64, -1.95]
		elif Terrain.distance(target.pos, state.plan.sites[0].pos) > LONG_APPROACH:
			distance = 1320
			angles = [-1.98, -2.2, -1.6]
		else:
			distance = 1200
			angles = [-1.95, -2.2, -1.6]
	for signum in [-1, 1]:
		var post: Vector2 = state.plan.apron
		for turn in [1.55, 1.15, 1.95, 0.65, 0.3]:
			var p := hq + back.rotated(turn * signum) * 880 / Terrain.GROUND
			if not Terrain.blocked(p, 110):
				post = p
				break
		if rear_assault:
			# Swing wide on the same side as the field battery.
			for angle in angles:
				var reverse: bool = state.plan.get("switched", false) != state.plan.get("reversed", false)
				var turn: float = -angle if reverse else angle
				var deep: Vector2 = hq + back.rotated(turn + 0.31 * signum) * distance / Terrain.GROUND
				if not Terrain.blocked(deep, 92):
					post = deep
					break
		var ids := []
		if feint and not rear_assault:
			var split: int = maxi(1, state.wave.size() / 5)
			ids = state.wave.slice(0, -split) if not wings else state.wave.slice(-split)
		else:
			for i in range(wings.size(), state.wave.size(), 2):
				ids.append(state.wave[i])
		wings.append({"pos": post, "ids": ids})
		send.call(ids, 0, post)
	state.wings = wings
	if feint and not rear_assault:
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


# Keep out of overlapping fire. Score a handful of positions with the
# guns our scouts actually saw. Each pair gets its own firing position
# to avoid losing the whole battery to an airstrike.
static func _envelop(g, s, state: Dictionary, hq: Dictionary, send: Callable) -> void:
	var rear: Vector2 = ((hq.pos - state.plan.apron) * Terrain.GROUND).normalized()
	var best := INF
	var aim := rear
	var guns: Array = Base.ground_guns(s)
	for turn in [0.0, 0.65, -0.65, 1.3, -1.3, 1.95, -1.95]:
		var p: Vector2 = hq.pos + rear.rotated(turn) * 430 / Terrain.GROUND
		if Terrain.blocked(p, 55):
			continue
		var cost := Terrain.distance(p, state.approach) * 0.15
		for b in guns:
			cost += maxf(0, maxf(b.stats.range, 400) + 230 - Terrain.distance(b.pos, p))
		if cost < best:
			best = cost
			aim = rear.rotated(turn)
	for i in range(0, state.wave.size(), 2):
		var turn: float = (float(i + 1) / state.wave.size() - 0.5) * 2.3
		var at: Vector2 = hq.pos + aim.rotated(turn) * 430 / Terrain.GROUND
		if Terrain.blocked(at, 45):
			at = hq.pos + aim * 430 / Terrain.GROUND
		send.call(state.wave.slice(i, i + 2), 0, at)
	state.commit = g.tick + 720
	state.reason = "Spread the guns onto the exposed side of headquarters"


# A building can trap a returning Vanguard. An unreachable path then
# rejects an entire attack order, including guns already in position.
# Dispatch the final focus fire one route at a time on separate ticks.
static func _focus(state: Dictionary, hq: Dictionary, send: Callable) -> void:
	for id in state.wave:
		send.call([id], hq.id, hq.pos)


static func _pass_guard(g, state: Dictionary, hq: Dictionary, send: Callable) -> bool:
	var direct: bool = state.style == "armor" and state.initial > 3 and not state.plan.get("switched")
	if hq.hp * 2 >= hq.max_hp or direct:
		return false
	# On a short approach the wings have already reached the rear.
	# A second detour gives the defenders time to repair and turn.
	if not (state.get("cut_off") and state.initial <= 3) and hq.hp * 4 < hq.max_hp \
			and Terrain.distance(hq.pos, state.plan.sites[0].pos) <= LONG_APPROACH:
		return false
	var rear: Vector2 = ((hq.pos - state.plan.apron) * Terrain.GROUND).normalized()
	var distance := 670
	var seconds := 5
	if state.initial > 3:
		if Terrain.distance(hq.pos, state.plan.sites[0].pos) > LONG_APPROACH:
			distance = 1030
			seconds = 17
		else:
			# Avoid crossing the approach of the next battery in a short lane.
			rear = rear.rotated(0.25)
			distance = 1020
			seconds = 16
	var point: Vector2 = hq.pos + rear * distance / Terrain.GROUND
	if Terrain.blocked(point, 70):
		return false
	state.reason = "Slip around the recalled guard"
	send.call(state.wave, 0, point)
	state.commit = g.tick + seconds * 60
	return true


static func press(g, s, state: Dictionary, send: Callable) -> void:
	var hq: Dictionary = s.scouted[state.target]
	if state.forming:
		state.reason = "Close on headquarters from both flanks"
		var ready := 0
		for wing in state.wings:
			for id in wing.ids:
				if state.last_positions.has(id) and Terrain.distance(state.last_positions[id], wing.pos) < 430:
					ready += 1
		if ready * 4 < state.wave.size() * 3 and g.tick - state.get("deployed", state.launched) < 4200:
			return
		state.forming = false
		if reserve(s, state) and g.time >= 1200 and not state.get("hook"):
			state.reason = "Concentrate fire from both sides of headquarters"
			_focus(state, hq, send)
			return
		if state.launched >= clock(state, MOBILIZE) * 60:
			if not state.get("hook"):
				if _pass_guard(g, state, hq, send):
					return
				state.reason = "Fire from behind the main gun line"
				_focus(state, hq, send)
			else:
				_envelop(g, s, state, hq, send)
			return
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
	var exposed: bool = state.launched < clock(state, MOBILIZE) * 60 and not state.get("hook") and hq.hp * 4 < hq.max_hp * 3
	if state.commit and (g.tick >= state.commit or exposed):
		state.commit = 0
		state.reason = "Keep both columns on headquarters"
		if state.launched >= clock(state, MOBILIZE) * 60:
			_focus(state, hq, send)
		else:
			send.call(state.wave, hq.id, hq.pos)
