extends RefCounted
## Commit to the third tier only after paying for the first column.
## The enemy clock is public. Its position is not.
const Terrain = preload("res://game/terrain.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const SITES := ["reactor", "interceptor", "satellite", "silo", "bastion"]
const DEFENSE := ["radar", "lab", "interceptor"]


# Remember one point per column. Losses at home or a recalled column
# do not establish a defended approach somewhere across the map.
static func losses(state: Dictionary, p: Vector2) -> void:
	if state.limit == 8 or not state.has("aim") or Terrain.distance(state.plan.sites[0].pos, p) < 550:
		return
	var data: Dictionary = state.get_or_add("assault", {})
	if not data.has("loss") or Terrain.distance(p, state.aim) < Terrain.distance(data.loss, state.aim):
		data.loss = p


static func regroup(state: Dictionary) -> void:
	if not state.has("assault"):
		return
	var data: Dictionary = state.assault
	if data.has("loss"):
		var same: bool = data.has("last") and Terrain.distance(data.last, data.loss) < 1150
		state.assault = {"last": data.loss, "count": data.get("count", 0) + 1 if same else 1}
	else:
		state.erase("assault")


static func valid_assault(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	for key in ["loss", "last"]:
		if data.has(key) and (not data[key] is Vector2 or not Terrain.inside(data[key])):
			return false
	for key in ["count", "support", "until"]:
		if not data.get(key, 0) is int or data.get(key, 0) < 0:
			return false
	return data.get("count", 0) < 1 or data.has("last")


# Never compare against unseen live health. An old sighting can be
# wrong, but a column already announced keeps its promised target.
static func finish(s, state: Dictionary) -> bool:
	var enemy: Dictionary = s.scouted.get(state.goal, {})
	if not enemy or enemy.kind != "hq" or s.game.phase != "combat":
		return false
	var home: Dictionary = s.game.find(s.hq)
	# Compare remaining shares across levels. A nearly healthy
	# level-one base is not a reason to abandon a level-three one.
	return enemy.hp * 3 < enemy.max_hp or (enemy.hp * 2 < enemy.max_hp and
			enemy.hp * home.max_hp < home.hp * enemy.max_hp)


static func obstacle(s, state: Dictionary) -> Dictionary:
	var data: Dictionary = state.get("assault", {})
	if data.get("count", 0) < 2 or (not data.has("support") and finish(s, state)):
		return {}
	if data.has("support"):
		return s.scouted.get(data.support, {})
	var best := INF
	var chosen := {}
	for b in s.scouted.values():
		var gun: bool = b.jobs.has("weapon") and "ground" in b.stats.aims and s.weapon_owner(b) != s.id
		if not b.working or not (gun or b.jobs.has("garrison") or b.jobs.has("gate")):
			continue
		var d := Terrain.distance(b.pos, data.last)
		if d > maxf(800, b.stats.get("range", 0) + 240):
			continue
		var score: float = d - (b.stats.get("range", 0) if gun else 0)
		if score < best:
			best = score
			chosen = b
	return chosen


# Send the guns to a holding point outside the blast. With a long
# approach, open the second warning only once the column is in reach.
static func coordinate(s, state: Dictionary, target: Dictionary, send: Callable) -> bool:
	if state.get("assault", {}).get("count", 0) < 2:
		return false
	var data: Dictionary = state.assault
	var gun := obstacle(s, state)
	if not gun or gun.id != target.id:
		return false
	data.support = gun.id
	var missile: bool = s.buildings.any(func(b): return b.kind == "silo" and b.working and b.clock <= 1200 and _safe(s, gun.pos, b.stats.reach))
	if not missile and not s.hackers and not s.aircraft.any(func(u): return u.kind == "jet"):
		return false
	var back: Vector2 = ((state.plan.apron - gun.pos) * Terrain.GROUND).normalized()
	var distance := maxf(850, gun.stats.get("range", 0) + 200)
	for turn in [0.0, -0.35, 0.35, -0.65, 0.65, -0.95, 0.95, -1.3, 1.3]:
		var post: Vector2 = gun.pos + back.rotated(turn) * distance / Terrain.GROUND
		if Terrain.blocked(post, 110):
			continue
		state.approach = post
		state.forming = false
		# The twenty-second missile or flight warning starts on a
		# separate tick from the ground departure. Never wait forever
		# for a Silo that loses power or a runway that falls.
		data.until = s.game.tick + (65 if missile else 28) * 60
		state.commit = data.until
		send.call(state.wave, 0, post)
		return true
	return false


static func _cover(s, state: Dictionary, gun: Dictionary, projector: Dictionary) -> void:
	var ids := []
	var lead := Vector2.ZERO
	for u in s.units:
		if u.id not in state.wave or u.inside or u.kind != "siege" or Terrain.distance(u.pos, gun.pos) > 970:
			continue
		if not ids:
			lead = u.pos
		if Terrain.distance(lead, u.pos) < projector.stats.reach:
			ids.append(u.id)
	if ids.size() >= 3:
		s.protect(projector.id, lead, ids)


static func valid(data: Variant) -> bool:
	if not data is Dictionary or not data.get("alarm", false) is bool or not data.get("full", false) is bool \
			or not data.get("launched", 0) is int or not data.get("search", 0) is int or data.get("search", 0) not in range(5):
		return false
	if not data.has("strike"):
		return true
	var m: Variant = data.strike
	return m is Dictionary and m.get("source") is int and m.source > 0 and m.get("target") is int and m.target > 0 \
			and m.get("pos") is Vector2 and Terrain.inside(m.pos) and m.get("in") is int and m["in"] in range(1, 21)


static func review(s, state: Dictionary) -> bool:
	var data: Dictionary = state.get("strategy", {})
	var changed := false
	if not data.get("alarm"):
		for clock in s.countdowns():
			if clock.side != s.id and (clock.runs or not clock.left):
				data.alarm = true
				changed = true
				break
	if state.limit > 8 and not data.get("full") and s.buildings.any(
			func(b): return b.kind == "factory" and b.working and b.level == 3):
		var guns := 0
		for u in s.units:
			if u.kind == "siege" and not u.inside:
				guns += 1
		if guns >= 2 or s.credits >= 15000:
			data.full = true
			changed = true
	if changed:
		state.strategy = data
	return changed


# Plans can change again when the first aircraft or ship comes into view.
# Keep the prerequisites, the troops' housing and any occupied runway.
static func fit(state: Dictionary, kinds: Array, unread := false) -> void:
	if not state.has("strategy"):
		return
	if state.limit == 8:
		kinds.assign(["hq", "power", "refinery", "factory", "district", "radar", "lab", "interceptor"])
		return
	var additions := ["lab"]
	if state.strategy.get("full"):
		additions.append_array(SITES)
	else:
		additions.append("interceptor")
	for kind in additions:
		if kind not in kinds:
			kinds.append(kind)
	# On fourteen lots, the ninth conventional site is the style's
	# production line. On twenty-two lots keep a second ore road.
	for old in ["freight", "shield", "bunker", "gatling", "cannon", "cannon", "veil", "power", "power",
			"yard", "depot", "flak", "skyguard", "skyguard", "coastal", "offshore", "bureau", "barracks", "shipyard", "bastion", "district"]:
		if kinds.size() <= state.limit:
			break
		if old in ["power", "district"] and kinds.count(old) < 2:
			continue
		# A full Medium base with a runway needs the Bastion lot for its dock.
		if old == "shipyard" and "shipyard" in kinds and state.get("sea", {}).get("joint") and "bastion" in kinds:
			kinds.erase("bastion")
		elif old == "bureau" and (unread or (state.style == "shadow" and not kinds.has("airfield") and not kinds.has("shipyard"))):
			# Skip the Bureau. The Barracks comes next and the Bastion
			# or second District can give up the last lot for a runway.
			continue
		else:
			kinds.erase(old)


static func safe(plan: Dictionary, kind: String, pos: Vector2) -> bool:
	if kind == "interceptor" and Terrain.distance(plan.sites[0].pos, pos) > Buildings.stats(kind).reach:
		return false
	for site in plan.sites:
		if kind == "reactor" or site.kind == "reactor":
			if Terrain.distance(site.pos, pos) <= Buildings.stats("reactor").blast_reach:
				return false
	return true


static func reserved(state: Dictionary, tick: int) -> bool:
	var data: Dictionary = state.get("strategy", {})
	return data.has("strike") or data.get("launched") == tick


static func announced(state: Dictionary) -> bool:
	return state.has("countdown") or state.get("air", {}).get("flight", {}).get("in", 0) > 0 \
			or state.get("sea", {}).get("mission", {}).get("in", 0) > 0


static func hostile_silo(s) -> int:
	for clock in s.countdowns():
		if clock.side != s.id and (clock.runs or not clock.left) and s.scouted.has(clock.id):
			return clock.id
	return 0


static func _safe(s, pos: Vector2, reach: float) -> bool:
	for u in s.units:
		if not u.inside and Terrain.distance(u.pos, pos) <= reach:
			return false
	for b in s.buildings:
		if Terrain.distance(b.pos, pos) <= reach:
			return false
	for dome in s.domes():
		if dome.side != s.id and Terrain.distance(dome.pos, pos) <= dome.radius:
			return false
	var rounds := 0
	for b in s.scouted.values():
		if b.jobs.has("intercept") and b.working and Terrain.distance(b.pos, pos) <= b.stats.reach:
			rounds += b.rounds if s.sees(b.pos) else b.stats.rounds
	return rounds < 3


static func _aim(s, reach: float) -> Dictionary:
	var best := 0.0
	var chosen := {}
	var values := {"power": 5, "reactor": 7, "hq": 3, "silo": 9, "interceptor": 5, "bastion": 4}
	var targets := []
	for b in s.scouted.values():
		if b.kind in values or (b.jobs.has("weapon") and s.weapon_owner(b) != s.id):
			targets.append(b)
	for b in targets:
		if not _safe(s, b.pos, reach):
			continue
		var score := 0.0
		for other in targets:
			var d := Terrain.distance(other.pos, b.pos)
			if d <= reach:
				score += values.get(other.kind, 5) * (1.0 - 0.8 * d / reach)
		if score > best:
			best = score
			chosen = b
	return chosen


# Refresh the actual approach shortly before departure. With no
# coordinates for a hostile clock, search around the last known base.
static func _scan(s, state: Dictionary, station: Dictionary) -> void:
	var data: Dictionary = state.strategy
	if data.has("strike"):
		s.scan(station.id, data.strike.pos)
	elif state.get("countdown", 99) <= 5:
		s.scan(station.id, state.aim)
	elif announced(state):
		for mission in [state.get("air", {}).get("flight", {}), state.get("sea", {}).get("mission", {})]:
			if mission.get("in", 0) in range(1, 6):
				s.scan(station.id, mission.pos)
				break
	elif data.get("alarm") and not hostile_silo(s):
		_search(s, state, station)


# A covered HQ is a starting point for reconnaissance. Without a
# sighting, try the same public starting sites as a ground scout.
static func _search(s, state: Dictionary, station: Dictionary) -> void:
	var n: int = state.strategy.get("search", 0)
	var base: Dictionary = s.scouted.get(state.goal, {})
	for b in s.scouted.values():
		if b.kind == "hq":
			base = b
			break
	var pos: Vector2
	if base:
		pos = base.pos
		if n:
			var edge := pos + Vector2.from_angle((n - 1) * TAU / 4) * 510 / Terrain.GROUND
			if Terrain.inside(edge):
				pos = edge
	elif state.objectives:
		pos = state.objectives[n % state.objectives.size()]
	else:
		return
	if not s.scan(station.id, pos):
		state.strategy.search = (n + 1) % 5


# The warning belongs to one weapon and one observed objective. A new
# sighting can cancel it but never move the aim or inherit its countdown.
static func step(s, state: Dictionary) -> void:
	if not state.has("strategy") or s.game.phase != "combat":
		return
	var data: Dictionary = state.strategy
	var silo := {}
	var station := {}
	var hold := false
	var gun := obstacle(s, state)
	var assisting: bool = gun and state.wave and state.assault.has("until")
	for clock in s.countdowns():
		if clock.side != s.id and clock.left <= 3600 and (clock.runs or not clock.left):
			hold = true
	for m in s.missiles():
		if m.side != s.id:
			hold = true
	for b in s.buildings:
		if not b.working:
			continue
		match b.kind:
			"silo":
				if data.has("strike"):
					if b.id == data.strike.source:
						silo = b
				elif not silo or (silo.clock and not b.clock):
					silo = b
			"satellite":
				if not b.ready_in and not station:
					station = b
			"interceptor":
				if b.ration != hold:
					s.ration(b.id, hold)
			"bastion":
				if assisting and not hold and not b.ready_in and s.game.tick >= state.commit - 120:
					_cover(s, state, gun, b)
				if s.orders.dome != "both":
					s.orders.change("auto/dome/both")
	if station and assisting and not data.has("strike") and (not silo or silo.clock):
		s.scan(station.id, gun.pos)
	elif station and (data.has("strike") or not silo or silo.clock or announced(state)):
		_scan(s, state, station)
	if data.has("strike"):
		var strike: Dictionary = data.strike
		strike["in"] -= 1
		if not silo or silo.id != strike.source or s.fireable(silo.id, strike.pos) \
				or not s.scouted.has(strike.target) or not _safe(s, strike.pos, silo.stats.reach):
			data.erase("strike")
		elif not strike["in"]:
			if not s.fire_silo(silo.id, strike.pos):
				data.launched = s.game.tick
			data.erase("strike")
		return
	if not silo or silo.clock or announced(state):
		return
	var target := {}
	if gun:
		if not assisting or not _safe(s, gun.pos, silo.stats.reach) or s.game.tick + 32 * 60 > state.assault.until:
			return
		if not s.units.any(func(u): return u.id in state.wave and u.kind == "siege" and Terrain.distance(u.pos, gun.pos) < 4500):
			return
		target = gun
	else:
		if finish(s, state) and _safe(s, s.scouted[state.goal].pos, silo.stats.reach):
			target = s.scouted[state.goal]
		else:
			target = _aim(s, silo.stats.reach)
	if station:
		# Verify this particular sighting, even if it was far outside
		# the base. A fresh scan can remove a sold site or reveal cover.
		if target:
			s.scan(station.id, target.pos)
			if not s.scouted.has(target.id) or not _safe(s, target.pos, silo.stats.reach):
				return
		else:
			_search(s, state, station)
			target = _aim(s, silo.stats.reach)
	if target and not s.fireable(silo.id, target.pos):
		if assisting:
			state.commit = s.game.tick + 32 * 60
		data.strike = {"source": silo.id, "target": target.id, "pos": target.pos, "in": 20}
