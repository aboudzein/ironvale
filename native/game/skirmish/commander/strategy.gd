extends RefCounted
## Commit to the third tier only after paying for the first column.
## The enemy clock is public. Its position is not.
const Terrain = preload("res://game/terrain.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const SITES := ["reactor", "interceptor", "satellite", "silo", "bastion"]
const DEFENSE := ["radar", "lab", "interceptor"]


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
static func fit(state: Dictionary, kinds: Array) -> void:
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
			"yard", "depot", "flak", "skyguard", "skyguard", "coastal", "offshore", "bureau", "barracks", "shipyard"]:
		if kinds.size() <= state.limit:
			break
		if old == "power" and kinds.count(old) < 2:
			continue
		if old == "bureau" and state.style == "shadow" and not kinds.has("airfield") and not kinds.has("shipyard"):
			kinds.erase("barracks")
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
	var center: Vector2 = s.scouted.get(state.goal, {}).get("pos", state.objectives[0])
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
		var n: int = data.get("search", 0)
		var pos := center
		if n:
			pos += Vector2.from_angle((n - 1) * TAU / 4) * 510 / Terrain.GROUND
		s.scan(station.id, pos if Terrain.inside(pos) else center)
		data.search = (n + 1) % 5


# The warning belongs to one weapon and one observed objective. A new
# sighting can cancel it but never move the aim or inherit its countdown.
static func step(s, state: Dictionary) -> void:
	if not state.has("strategy") or s.game.phase != "combat":
		return
	var data: Dictionary = state.strategy
	var silo := {}
	var station := {}
	var hold := false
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
				if s.orders.dome != "both":
					s.orders.change("auto/dome/both")
	if station and (data.has("strike") or not silo or silo.clock or announced(state)):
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
	var target := _aim(s, silo.stats.reach)
	if station:
		# Verify this particular sighting, even if it was far outside
		# the base. A fresh scan can remove a sold site or reveal cover.
		if not target:
			_scan(s, state, station)
			return
		s.scan(station.id, target.pos)
		if not s.scouted.has(target.id) or not _safe(s, target.pos, silo.stats.reach):
			return
	if target and not s.fireable(silo.id, target.pos):
		data.strike = {"source": silo.id, "target": target.id, "pos": target.pos, "in": 20}
